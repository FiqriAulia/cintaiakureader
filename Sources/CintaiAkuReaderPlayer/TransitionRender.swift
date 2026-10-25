import Foundation
import CoreGraphics

/// Penggambaran gaya transisi (§25): penutup bertopeng per piksel (tirai, peta aturan) dan gulir. Bentuk visual DUGAAN; struktur dan pemetaan kelas dari exe.
extension SceneRenderer {
    /// Cakupan 0…1 di piksel (x, y) (y dari atas).
    static func coverAlpha(style: TransitionStyle, x: Int, y: Int, q: Double, reveal: Bool, rule: [UInt8]?) -> Double {
        switch style {
        case .fade, .scroll, .wave, .mosaic, .scrollCross, .turn: return q
        case .curtain: return TransitionMask.curtain(x: x, q: q, reveal: reveal)
        case .rule: return rule.map { TransitionMask.rule(value: $0[y * width + x], q: q) } ?? q
        }
    }

    /// Apakah gaya ini memakai topeng per piksel (bukan seragam).
    static func isPixelMasked(_ style: TransitionStyle, assets: GameAssets) -> Bool {
        switch style {
        case .curtain: return true
        case .rule(let i): return assets.ruleMap(i) != nil
        default: return false
        }
    }

    private final class CoverCache {
        static let shared = CoverCache()
        private var store: [String: CGImage] = [:]
        private var order: [String] = []
        private let lock = NSLock()
        func get(_ k: String) -> CGImage? { lock.lock(); defer { lock.unlock() }; return store[k] }
        func put(_ k: String, _ v: CGImage) {
            lock.lock(); defer { lock.unlock() }
            if store[k] == nil { order.append(k) }
            store[k] = v
            while order.count > 48 { store[order.removeFirst()] = nil }
        }
    }

    private static func cacheKey(_ style: TransitionStyle, _ q: Double, _ reveal: Bool, _ white: Bool) -> String {
        "\(style)|\(Int((q * 255).rounded()))|\(reveal)|\(white)"
    }

    /// Resolusi penutup (setengah layar: 400×300, digambar membesar dengan interpolasi; tepi lunak tidak butuh 800×600 dan hemat 4× kerja per frame).
    static let coverW = 400, coverH = 300

    private static func makeImage(_ px: [UInt8], _ w: Int = width, _ h: Int = height) -> CGImage? {
        guard let prov = CGDataProvider(data: Data(px) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: prov, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Tabel alfa per nilai peta (0…255) untuk kemajuan `q` (aturan) — satu pencarian tabel per piksel.
    private static func ruleTable(q: Double) -> [UInt8] {
        (0..<256).map { UInt8((min(1, max(0, TransitionMask.rule(value: UInt8($0), q: q))) * 255).rounded()) }
    }

    /// Alfa 0…255 per kolom penuh (800; tirai: profil petak 20 px tidak terwakili di setengah-resolusi).
    private static func curtainColumns(q: Double, reveal: Bool) -> [UInt8] {
        (0..<width).map { UInt8((min(1, max(0, TransitionMask.curtain(x: $0, q: q, reveal: reveal))) * 255).rounded()) }
    }

    /// Penutup satu warna (hitam/putih) dengan alfa per piksel menurut gaya, resolusi 400×300. Jalur cepat: tabel alfa + penunjuk mentah.
    static func coverImage(style: TransitionStyle, q: Double, reveal: Bool, white: Bool, assets: GameAssets) -> CGImage? {
        let key = cacheKey(style, q, reveal, white)
        if let c = CoverCache.shared.get(key) { return c }
        var words = [UInt32](repeating: 0, count: coverW * coverH)
        func word(_ a: UInt8) -> UInt32 { white ? (UInt32(a) << 24 | UInt32(a) << 16 | UInt32(a) << 8 | UInt32(a)) : UInt32(a) << 24 }
        switch style {
        case .rule(let i):
            guard let rule = assets.ruleMap(i) else { return nil }
            let lut = ruleTable(q: q).map(word)
            words.withUnsafeMutableBufferPointer { out in
                rule.withUnsafeBufferPointer { r in lut.withUnsafeBufferPointer { l in
                    for y in 0..<coverH { let src = (y * 2) * width, dst = y * coverW
                        for x in 0..<coverW { out[dst + x] = l[Int(r[src + x * 2])] } }
                } }
            }
        case .curtain:
            // 800×1 (diperbesar vertikal oleh penggambar); tirai selalu menutup dengan hitam
            let col = curtainColumns(q: q, reveal: reveal).map { word($0) }
            guard let img = makeImage(col.withUnsafeBufferPointer { Array(UnsafeRawBufferPointer($0)) }, width, 1) else { return nil }
            CoverCache.shared.put(key, img)
            return img
        default:
            let w = word(UInt8((min(1, max(0, q)) * 255).rounded()))
            for k in 0..<words.count { words[k] = w }
        }
        let px = words.withUnsafeBufferPointer { Array(UnsafeRawBufferPointer($0)) }
        guard let img = makeImage(px, coverW, coverH) else { return nil }
        CoverCache.shared.put(key, img)
        return img
    }

    /// Gambar satu adegan (dunia) ke gambar lepas.
    static func worldImage(_ scene: SceneState, assets: GameAssets, options: Options) -> CGImage? {
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let g = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        g.setFillColor(CGColor(red: 0.05, green: 0.05, blue: 0.08, alpha: 1)); g.fill(CGRect(x: 0, y: 0, width: width, height: height))
        g.interpolationQuality = .high
        drawWorld(scene, in: g, assets: assets, options: options)
        return g.makeImage()
    }

    /// Offset gulir (CG, y ke atas) untuk kemajuan `q`: dunia baru datang dari arah (dx, dy) dan bergerak ke 0 (`CScrollFade` draw: offset = lerp(arah × layar, 0)) [K].
    static func scrollOffset(_ style: TransitionStyle, q: Double) -> CGSize {
        guard case .scroll(let d) = style, q > 0 else { return .zero }
        let v = TransitionStyle.scrollVector(d)
        return CGSize(width: CGFloat(v.dx * Double(width) * q), height: CGFloat(-v.dy * Double(height) * q))
    }
}

// MARK: gelombang (CWaveFade, §30/§38)
extension SceneRenderer {
    /// Amplitudo geser maksimum (px) `CWaveFade` (`FUN_00498ad0`): `sinT·faktor >> (9 − amp)` dengan faktor 0…256 → `256 / 2^(9 − amp)` = 16 px pada `amp` = 5 [V]; × penutup `q` (faktor = 256·q).
    static func waveAmplitude(amp: Int, cover q: Double) -> Double { 16 * pow(2, Double(amp - 5)) * min(1, max(0, q)) }

    /// Tabel exe `FUN_00527d80`: `sinT[i] = round(1024·sin(2π·i/65536))`, `cosT` serupa.
    private static let sinT: [Int32] = (0..<65536).map { Int32((1024 * sin(2 * Double.pi * Double($0) / 65536)).rounded()) }
    private static let cosT: [Int32] = (0..<65536).map { Int32((1024 * cos(2 * Double.pi * Double($0) / 65536)).rounded()) }
    /// Per piksel (800×600, pusat (400, 300)): jarak ×1024 dari pusat (`FUN_00431760` = hypot·1024) dan indeks sudut tabel (`FUN_004986e0` = atan2 dalam 1/1024°, ×64/360 → indeks 0…65535).
    private static let polar: (r: [Int32], ang: [Int32]) = {
        var r = [Int32](repeating: 0, count: width * height), a = [Int32](repeating: 0, count: width * height)
        for y in 0..<height { for x in 0..<width {
            let dx = Double(x - 400), dy = Double(y - 300)
            r[y * width + x] = Int32((hypot(dx, dy) * 1024).rounded())
            var deg = atan2(dy, dx) * 180 / Double.pi; if deg < 0 { deg += 360 }
            a[y * width + x] = Int32((Int(deg * 1024) << 6) / 360 & 0xffff)
        } }
        return (r, a)
    }()

    /// Distorsi `CWaveFade` [V dari `FUN_00498ad0`, klip asli CALL 833]: gelombang cincin dari PUSAT layar (400, 300): arah geser = RADIAL (sudut piksel dari pusat), besar = `sinT[((r − t)·2^freq)·8/360]·faktor >> (9 − amp)`;
    /// piksel tujuan (x, y) mengambil sumber (x − dx, y − dy) (tetangga terdekat); di luar gambar = `fill` (hitam/putih; exe: permukaan sebelumnya diisi sekali). `factor` 0…256 (= 256·penutup q), `t` 0…256 = jalur cincin
    /// (1 px per satuan; masuk-hitam: t = 256(1−q), masuk-putih/keluar-putih: t = 256q). Panjang gelombang = 2880 / 2^freq px (freq 5 → 90 px).
    static func waveDistort(_ img: CGImage, factor: Int, amp: Int, freq: Int, t: Int, white: Bool = false) -> CGImage? {
        guard factor > 0, let cs = CGColorSpace(name: CGColorSpace.sRGB) else { return img }
        let w = width, h = height
        var src = [UInt32](repeating: 0, count: w * h), dst = [UInt32](repeating: white ? 0xFFFFFFFF : 0xFF000000, count: w * h)
        guard let c = CGContext(data: &src, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return img }
        c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        let sh = 9 - min(9, max(0, amp)), f = min(9, max(0, freq)), tt = t << 10
        let (rr, aa) = polar
        sinT.withUnsafeBufferPointer { sinP in cosT.withUnsafeBufferPointer { cosP in
            rr.withUnsafeBufferPointer { rP in aa.withUnsafeBufferPointer { aP in
                src.withUnsafeBufferPointer { sP in dst.withUnsafeMutableBufferPointer { dP in
                    for y in 0..<h {
                        for x in 0..<w {
                            let k = y * w + x
                            let X = ((Int(rP[k]) - tt) << f) & ~7
                            let idx = (X * 8 / 360) & 0xffff
                            let m = (Int(sinP[idx]) * factor) >> sh
                            let a = Int(aP[k])
                            let dx = (((Int(cosP[a]) * m) >> 10) + 0x200) >> 10
                            let dy = (((Int(sinP[a]) * m) >> 10) + 0x200) >> 10
                            let sx = x - dx, sy = y - dy
                            if sx >= 0, sy >= 0, sx < w, sy < h { dP[k] = sP[sy * w + sx] }
                        }
                    }
                } }
            } }
        } }
        guard let out = CGContext(data: &dst, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return img }
        return out.makeImage()
    }
}

// MARK: mosaik (CMosaicFade, §31)
extension SceneRenderer {
    /// Pikselkan `img` dengan blok `block` px (≥ 1): perkecil ke (W/blok × H/blok) lalu perbesar tanpa interpolasi — seperti `FUN_00496690` (permukaan sumber dikecilkan lalu digambar ulang) [V struktur; filter perkecil D].
    static func pixelate(_ img: CGImage, block: Double) -> CGImage? {
        guard block > 1.01, let cs = CGColorSpace(name: CGColorSpace.sRGB) else { return img }
        let w = img.width, h = img.height
        let sw = max(1, Int((Double(w) / block).rounded())), sh = max(1, Int((Double(h) / block).rounded()))
        guard let small = CGContext(data: nil, width: sw, height: sh, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return img }
        small.interpolationQuality = .medium
        small.draw(img, in: CGRect(x: 0, y: 0, width: sw, height: sh))
        guard let s = small.makeImage(), let big = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return img }
        big.interpolationQuality = .none
        big.draw(s, in: CGRect(x: 0, y: 0, width: w, height: h))
        return big.makeImage()
    }
}
