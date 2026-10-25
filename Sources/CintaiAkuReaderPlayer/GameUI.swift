import Foundation
import CoreGraphics
import CoreText
import CintaiAkuReader

// Dasar layar sistem (fase 10, langkah 2): tipe masukan, widget klik, dan penggambar bagian `Interface.spm`.
// Tidak ada API platform di sini (hanya CoreGraphics/CoreText); UI SwiftUI/AppKit hanya meneruskan peristiwa penunjuk.

public enum PointerButton: Equatable { case left, right, middle }

/// Pengenal widget yang bisa diklik pada kanvas 800×600.
public enum UIWidgetID: Hashable {
    case slotRow(Int)            // baris slot terlihat 0…9
    case scrollUp, scrollDown, barLock
    case tab(Int)                // 0…4 = loncat ke slot 1/25/50/75/otomatis (button.dat 36…40)
    case mode(Int)               // 0 pindah, 1 hapus, 2 ubah nama (button.dat 41…43)
    case configTab(Int)          // 0…3 = sistem/pesan/suara/tombol (button.dat 44…47)
    case configDefault           // button.dat 48
    case option(Int)             // id button.dat sebuah pilihan Config
    case slider(Int)             // id button.dat sebuah penggeser Config
    case scrollBar
    case dialogYes, dialogNo, dialogCheck
    case back
    case item(Int)               // butir galeri (indeks global)
    case modeTab(Int)            // 0…3 = tombol bar mode ekstra (button.dat 60…63)
    case bar(Int)                // tombol bar lain menurut id button.dat (bar suara 49…54, slideshow 55…58)
    case other(String)
}

public struct UIWidget: Equatable {
    public var id: UIWidgetID
    public var rect: CGRect      // kanvas 800×600, sumbu y ke bawah
    public var help: String = ""
    public init(id: UIWidgetID, rect: CGRect, help: String = "") { self.id = id; self.rect = rect; self.help = help }
}

/// Penggambar bagian `Interface.spm` dan teks untuk layar sistem. Koordinat: sumbu y ke bawah (sudut kiri-atas = (0,0)); jangkar sebuah gerakan =
/// titik asal bagian `.spm` (tombol Config/angka slot berpusat di jangkar karena `dest` bernilai negatif; tombol bar berawal di jangkar) [V dari rect `dest`].
enum GameUI {
    static let W = 800.0, H = 600.0

    static func partIndex(_ motion: Int, assets: GameAssets) -> (SpmDocument, Int)? {
        guard let doc = assets.spmDocument("Interface.spm"), let p = assets.uiPartIndex(of: motion, in: doc) else { return nil }
        return (doc, p)
    }

    /// Gambar gerakan `motion` dengan jangkar `p`; mengembalikan kotak gabungan sel pada kanvas (nil bila tak ada).
    @discardableResult
    static func draw(motion: Int, at p: CGPoint, in g: CGContext, assets: GameAssets, alpha: CGFloat = 1) -> CGRect? {
        guard let (doc, part) = partIndex(motion, assets: assets) else { return nil }
        if alpha < 1 { g.saveGState(); g.setAlpha(alpha) }
        SceneRenderer.drawUiPart(doc, part: part, at: p, in: g, assets: assets)
        if alpha < 1 { g.restoreGState() }
        return bounds(motion: motion, at: p, assets: assets)
    }

    static func bounds(motion: Int, at p: CGPoint, assets: GameAssets) -> CGRect? {
        guard let (doc, part) = partIndex(motion, assets: assets) else { return nil }
        var box: CGRect?
        for c in doc.parts[part].cells {
            let r = CGRect(x: p.x + Double(c.dest.left), y: p.y + Double(c.dest.top), width: Double(c.dest.width), height: Double(c.dest.height))
            box = box.map { $0.union(r) } ?? r
        }
        return box
    }

    /// Irisan gambar sebuah gerakan (sel pertama) dari PNG sumber.
    static func slice(motion: Int, assets: GameAssets) -> CGImage? {
        guard let (doc, part) = partIndex(motion, assets: assets), let c = doc.parts[part].cells.first, let nm = doc.pngName(c), let img = assets.image(nm) else { return nil }
        return img.cropping(to: CGRect(x: Int(c.src.left), y: Int(c.src.top), width: c.src.width, height: c.src.height))
    }

    /// Kursor tetikus game (`Mouse.png`, `Interface.spm` 95 = jenis 1, 96 = jenis 2; 41×43, ujung pedang di kiri-atas) [V data; titik panas = pojok kiri-atas K].
    static func cursor(type: Int, assets: GameAssets) -> CGImage? { slice(motion: 94 + type, assets: assets) }

    /// Gambar bagian ke-`index` dari `.spm` nama (BGMName/PlayBGMName: 57 bagian = judul lagu sebagai gambar 20 px) dengan sudut kiri-atas di `p`; false bila tak ada.
    @discardableResult
    static func drawNamePart(file: String, index: Int, at p: CGPoint, in g: CGContext, assets: GameAssets) -> CGSize? {
        guard let doc = assets.spmDocument(file), index >= 0, index < doc.parts.count, let c = doc.parts[index].cells.first else { return nil }
        // `dest` sel nama = (−160, −10, 320×20): bagian berpusat di jangkarnya; `p` = sudut kiri-atas yang diminta pemanggil, jadi jangkar = p − dest.origin.
        // Dulu `p` dipakai langsung sebagai jangkar: judul lagu di mode musik tergambar 160 px terlalu kiri (terpotong di tepi layar) dan 10 px terlalu atas [laporan foto iPad].
        SceneRenderer.drawUiPart(doc, part: index, at: CGPoint(x: p.x - Double(c.dest.left), y: p.y - Double(c.dest.top)), in: g, assets: assets)
        return CGSize(width: Double(c.dest.width), height: Double(c.dest.height))
    }

    /// Gambar `img` di kotak `r` (sumbu y ke bawah).
    static func draw(_ img: CGImage, in r: CGRect, ctx g: CGContext) {
        g.draw(img, in: CGRect(x: r.minX, y: H - r.maxY, width: r.width, height: r.height))
    }

    // MARK: bingkai gelembung (HelpChip.png 3×3; dipakai CHelpChip dan CSaveInfo — vtable bersama [V])

    /// Gelembung 9-irisan: sudut kiri-atas 10×10, kanan-atas 13×10, kiri-bawah 10×14, kanan-bawah 13×14 (ukuran bagian `Interface.spm` 86…94 [V]).
    static func helpChip(_ r: CGRect, in g: CGContext, assets: GameAssets) {
        guard let tl = slice(motion: 86, assets: assets), let tm = slice(motion: 87, assets: assets), let tr = slice(motion: 88, assets: assets),
              let ml = slice(motion: 89, assets: assets), let mm = slice(motion: 90, assets: assets), let mr = slice(motion: 91, assets: assets),
              let bl = slice(motion: 92, assets: assets), let bm = slice(motion: 93, assets: assets), let br = slice(motion: 94, assets: assets) else { return }
        let lw = Double(tl.width), rw = Double(tr.width), th = Double(tl.height), bh = Double(bl.height)
        g.saveGState(); g.interpolationQuality = .none
        draw(mm, in: CGRect(x: r.minX + lw, y: r.minY + th, width: r.width - lw - rw, height: r.height - th - bh), ctx: g)
        draw(tm, in: CGRect(x: r.minX + lw, y: r.minY, width: r.width - lw - rw, height: th), ctx: g)
        draw(bm, in: CGRect(x: r.minX + lw, y: r.maxY - bh, width: r.width - lw - rw, height: bh), ctx: g)
        draw(ml, in: CGRect(x: r.minX, y: r.minY + th, width: lw, height: r.height - th - bh), ctx: g)
        draw(mr, in: CGRect(x: r.maxX - rw, y: r.minY + th, width: rw, height: r.height - th - bh), ctx: g)
        draw(tl, in: CGRect(x: r.minX, y: r.minY, width: lw, height: th), ctx: g)
        draw(tr, in: CGRect(x: r.maxX - rw, y: r.minY, width: rw, height: th), ctx: g)
        draw(bl, in: CGRect(x: r.minX, y: r.maxY - bh, width: lw, height: bh), ctx: g)
        draw(br, in: CGRect(x: r.maxX - rw, y: r.maxY - bh, width: rw, height: bh), ctx: g)
        g.restoreGState()
    }

    /// Tooltip tombol: HelpChip berisi satu baris teks cyan bertepi gelap, berpusat di atas `rect`, 4 px di atasnya (klip asli: ±472…668 × 548…568 di atas tombol TITLE) [V klip].
    static func tooltip(_ text: String, above rect: CGRect, in g: CGContext, assets: GameAssets) {
        let size: CGFloat = 16
        let w = measure(text, size: size, assets: assets) + 24, h = 22.0
        var x = rect.midX - w / 2
        x = min(max(2, x), 798 - w)
        var y = rect.minY - 4 - h
        if y < 2 { y = rect.maxY + 4 }
        helpChip(CGRect(x: x, y: y, width: w, height: h), in: g, assets: assets)
        self.text(text, x: x + 12, top: y + 2, size: size, in: g, assets: assets, gradient: helpText)
    }

    /// Gagang bilah gulir kanan (`Interface.spm` 27 atas, 28 tengah, 29 bawah; 20×10 dari `ScrollBarButton.png`) pada jalur y 35…535, x = 775: `pos` 0…1 = posisi, `size` 0…1 = bagian terlihat [V klip: gagang krem di bilah kanan].
    static func scrollThumb(pos: Double, size: Double, in g: CGContext, assets: GameAssets) {
        guard size < 0.999, let top = slice(motion: 27, assets: assets), let mid = slice(motion: 28, assets: assets), let bot = slice(motion: 29, assets: assets) else { return }
        let track = 500.0, h = max(24, min(track, size * track))
        let y = 35 + min(1, max(0, pos)) * (track - h), x = 775.0
        g.saveGState(); g.interpolationQuality = .none
        draw(mid, in: CGRect(x: x, y: y + 10, width: 20, height: h - 20), ctx: g)
        draw(top, in: CGRect(x: x, y: y, width: 20, height: 10), ctx: g)
        draw(bot, in: CGRect(x: x, y: y + h - 10, width: 20, height: 10), ctx: g)
        g.restoreGState()
    }

    // MARK: teks

    enum Align { case left, center, right }

    /// Teks berfont game. `top` = sisi atas kotak teks (sumbu y ke bawah); `x` = tepi kiri/tengah/kanan menurut `align`. Warna isi gradien (atas, bawah) + tepi gelap [D: warna].
    @discardableResult
    static func text(_ s: String, x: Double, top: Double, size: CGFloat, align: Align = .left, in g: CGContext, assets: GameAssets,
                     gradient: (CGColor, CGColor)? = nil, outline: CGColor? = nil, maxWidth: Double? = nil, cellHalf: Double? = nil, tracking: Double = 0) -> Double {
        guard !s.isEmpty else { return 0 }
        let font = assets.font(size: size)
        var attrs: [CFString: Any] = [kCTFontAttributeName: font]
        if tracking != 0 { attrs[kCTKernAttributeName] = tracking }
        var line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, s as CFString, attrs as CFDictionary))
        let k = cellHalf.map { Double(SceneRenderer.TextStyle.xScale(for: font, cellHalf: CGFloat($0))) } ?? Double(SceneRenderer.TextStyle.xScale(for: font))
        var w = CTLineGetTypographicBounds(line, nil, nil, nil) * k
        if let mw = maxWidth, w > mw {                                   // potong dengan elipsis supaya tidak menabrak kolom lain
            var chars = Array(s)
            while chars.count > 1, w > mw {
                chars.removeLast()
                line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, (String(chars) + "…") as CFString, [kCTFontAttributeName: font] as CFDictionary))
                w = CTLineGetTypographicBounds(line, nil, nil, nil) * k
            }
        }
        var asc: CGFloat = 0, desc: CGFloat = 0
        _ = CTLineGetTypographicBounds(line, &asc, &desc, nil)
        let left: Double
        switch align { case .left: left = x; case .center: left = x - w / 2; case .right: left = x - w }
        SceneRenderer.drawStyled(line, font: font, x: left, baseline: H - (top + Double(asc)), in: g, gradient: gradient, outline: outline)
        return w
    }

    static func measure(_ s: String, size: CGFloat, assets: GameAssets) -> Double {
        let font = assets.font(size: size)
        let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, s as CFString, [kCTFontAttributeName: font] as CFDictionary))
        return CTLineGetTypographicBounds(line, nil, nil, nil) * Double(SceneRenderer.TextStyle.xScale(for: font))
    }

    /// Bungkus kata ke lebar `width` px (ukuran sebenarnya setelah skala horizontal font game).
    static func wrap(_ s: String, size: CGFloat, width: Double, assets: GameAssets) -> [String] {
        var lines: [String] = [], cur = ""
        for w in s.split(separator: " ", omittingEmptySubsequences: true) {
            let t = cur.isEmpty ? String(w) : cur + " " + w
            if measure(t, size: size, assets: assets) > width, !cur.isEmpty { lines.append(cur); cur = String(w) } else { cur = t }
        }
        if !cur.isEmpty { lines.append(cur) }
        return lines
    }

    static let cream: (CGColor, CGColor) = (CGColor(red: 1, green: 1, blue: 0.97, alpha: 1), CGColor(red: 0.86, green: 0.9, blue: 0.84, alpha: 1))
    static let orange: (CGColor, CGColor) = (CGColor(red: 1, green: 0.74, blue: 0.4, alpha: 1), CGColor(red: 1, green: 0.42, blue: 0.12, alpha: 1))
    static let yellow: (CGColor, CGColor) = (CGColor(red: 1, green: 1, blue: 0.5, alpha: 1), CGColor(red: 0.84, green: 0.84, blue: 0.1, alpha: 1))
    /// Warna teks gelembung bantuan/tooltip (`CHelpChip`): cyan terang bertepi gelap, di atas bingkai krem [V klip asli: label bantuan Config/bar kontrol]. Dulu `drawHelp` (bantuan tombol bar kontrol dan
    /// Config) memakai tinta gelap `ink`, sehingga teks tampak hitam di iPad (laporan pemain 22 Okt); `tooltip(_:above:)` sudah memakai cyan ini.
    static let helpText: (CGColor, CGColor) = (CGColor(red: 0.4, green: 0.97, blue: 0.97, alpha: 1), CGColor(red: 0.1, green: 0.68, blue: 0.74, alpha: 1))

    /// Satu konteks bitmap 800×600 baru (sRGB, alfa premultiplied).
    static func makeContext() -> CGContext? {
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let g = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        g.interpolationQuality = .high
        return g
    }

    /// Latar menu (`CMenuBG`, `FUN_0045ed10`): adegan, diisi warna (`system.dat` kolom 19/20/21 × 16 = hitam bawaan) dengan alfa kolom 22 × 8 (= 128/256), lalu `Interlace.png`
    /// (800×600, baris selang-seling hitam/transparan) dengan alfa kolom 23 × 8 [V dari kode; animasi masuk tidak ditiru]. Objek adegan sendiri tidak disembunyikan di sini:
    /// pemanggil menggambar adegan tanpa jendela pesan (exe menyembunyikan objek adegan saat masuk menu, `FUN_004539b0`).
    static func dimBackground(_ scene: CGImage?, assets: GameAssets, in g: CGContext) {
        g.setFillColor(CGColor(red: 0.04, green: 0.06, blue: 0.07, alpha: 1)); g.fill(CGRect(x: 0, y: 0, width: W, height: H))
        if let s = scene { g.draw(s, in: CGRect(x: 0, y: 0, width: W, height: H)) }
        // Majikoi S: warna/alfa latar menu = penggeser Config S 127–129 (R, G, B 0…16 × 16), 131 (alfa × 8/256), 132 (alfa garis × 8/256) [V exe `FUN_0050a180`: `DAT_0082a124/128/12c × 16`,
        // `DAT_0082a130/134 × 8`; bawaan dari `system.dat` kolom 158–162 = 0, 0, 0, 16, 16]; kolom 19…23 S bukan itu.
        let m = assets.isMajikoiS ? menuBG : nil
        func c(_ i: Int) -> CGFloat { m.map { CGFloat($0.rgb[i - 19]) / 255 } ?? CGFloat(min(255, assets.sysInt(i) * 16)) / 255 }
        let a1 = m.map { CGFloat($0.alpha) / 256 } ?? CGFloat(min(255, assets.sysInt(22) * 8)) / 256
        let a2 = m.map { CGFloat($0.interlace) / 256 } ?? CGFloat(min(255, assets.sysInt(23) * 8)) / 256
        g.setFillColor(CGColor(red: c(19), green: c(20), blue: c(21), alpha: a1)); g.fill(CGRect(x: 0, y: 0, width: W, height: H))
        if let il = assets.image("Interlace.png") {
            g.saveGState(); g.setAlpha(a2); g.interpolationQuality = .none
            g.draw(il, in: CGRect(x: 0, y: 0, width: W, height: H)); g.restoreGState()
        }
    }

    /// Latar menu Majikoi S dari pengaturan (`PlayerModel` memperbaruinya tiap `settings` berubah).
    struct MenuBackground { var rgb = [0, 0, 0], alpha = 128, interlace = 128 }
    nonisolated(unsafe) static var menuBG = MenuBackground()
    static func updateMenuBG(_ s: PlayerSettings, assets: GameAssets) {
        guard assets.isMajikoiS else { return }
        func v(_ id: Int) -> Int { ConfigStore.slider(s, id, assets: assets) }
        menuBG = MenuBackground(rgb: [v(1127), v(1128), v(1129)].map { min(255, $0 * 16) }, alpha: min(255, v(1131) * 8), interlace: min(255, v(1132) * 8))
    }

    /// Kotak `r` (sumbu y ke bawah) berisi titik `p`.
    static func hit(_ widgets: [UIWidget], at p: CGPoint) -> UIWidget? { widgets.last { $0.rect.contains(p) } }
}

/// Bar sistem `CSystemBar` (295×30, `Interface.spm` 34; tombol `button.dat` 27 "Return to the Title Screen", 28 "Quit the game", 29 "Close menu" di x 25/105/185) [V].
/// Dipasang di bawah layar menu/Config/galeri sebagai jalan keluar yang terlihat; letak rata kanan x = 505 [V klip asli], y 570 [K].
enum SystemBarUI {
    /// Letak x dari data (`GameAssets.barX(.system)`: S kolom 381, Majikoi 1 kolom 190; = 505, rata kanan 800 − 295; klip asli: TITLE/EXIT/BACK di x ≈ 535…770).
    static func origin(_ assets: GameAssets) -> CGPoint { CGPoint(x: assets.barX(.system), y: 570) }
    static func draw(in g: CGContext, assets: GameAssets, hover: UIWidgetID? = nil) {
        let origin = origin(assets)
        GameUI.draw(motion: 34, at: origin, in: g, assets: assets)
        for id in 27...29 {
            let r = assets.buttonRows[id]
            GameUI.draw(motion: r.motion, at: CGPoint(x: origin.x + r.x.d, y: origin.y + r.y.d), in: g, assets: assets, alpha: hover == .bar(id) ? 1 : 0.92)
        }
    }
    static func widgets(assets: GameAssets) -> [UIWidget] {
        let origin = origin(assets)
        return (27...29).compactMap { id in
            let r = assets.buttonRows[id]
            return GameUI.bounds(motion: r.motion, at: CGPoint(x: origin.x + r.x.d, y: origin.y + r.y.d), assets: assets).map { UIWidget(id: .bar(id), rect: $0, help: r.help) }
        }
    }
}
