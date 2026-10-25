import Foundation
import CoreGraphics
import ImageIO

/// Berkas `.nmv` NeXAS Majikoi S: animasi overlay (judul tanggal, bilah letterbox, garis fokus, efek pertarungan, video jurus khusus).
/// Format (hasil pembongkaran 248 sampel; TERVERIFIKASI visual untuk keempat varian, kepastian arah baris `flag 0` SEDANG):
/// ```
/// u16  flag                  0, 3 atau 4 (cara menyimpan frame)
/// 'GraF' u32 w, u32 h, u8 bpp (3 = tanpa alfa, 4 = dengan alfa), u32 size, payload[size]      frame pertama, t = 0
/// 'GraK' u32 time_ms, u32 size, payload[size]                                                 frame berikutnya (tiap frame lengkap, bukan delta)
/// ```
/// Payload per varian (`flag`, `bpp`) — jumlah berkas di Majikoi S: (3,4) 150, (3,3) 49, (4,4) 41, (0,4) 8:
/// - (0,4): zlib → `w*h*4` byte RGBA tak-premultiplied, baris dari BAWAH (DIB); bisa ada ekor nol (`驚き23`: +1200 byte) yang diabaikan;
/// - (3,4): zlib → bidang alfa `w*h` byte lalu satu berkas JPEG penuh (warna). Alfa dikode selisih horizontal per baris
///   (nilai = alfa[x] − alfa[x−1] mod 256, mulai 0 tiap baris), disimpan dari baris BAWAH; JPEG dari atas;
/// - (3,3): zlib → hanya JPEG, tanpa alfa (video jurus khusus layar penuh; efek `エア・*` abu-abu di latar hitam → cocok untuk campur aditif);
/// - (4,4): TANPA zlib: `u32 n`, JPEG warna (n byte), lalu JPEG skala-abu alfa sampai akhir payload.
public struct NmvFile {
    public struct Chunk { var time: Int; var offset: Int; var size: Int }
    public let flag: Int
    public let width: Int, height: Int
    /// `true` bila berkas membawa alfa (bpp 4); `false` = frame opak penuh.
    public let hasAlpha: Bool
    public private(set) var frameTimes: [Int] = []
    private var chunks: [Chunk] = []
    private let data: Data

    public var frameCount: Int { chunks.count }
    /// Waktu frame terakhir (ms); animasi tidak berulang setelahnya.
    public var duration: Int { frameTimes.last ?? 0 }

    public init(_ d: Data) throws {
        data = d
        let b = d.startIndex
        guard d.count >= 2 + 17 else { throw CintaiAkuReaderError.corruptData("nmv terlalu pendek") }
        func u32(_ o: Int) -> Int { Int(d[b + o]) | Int(d[b + o + 1]) << 8 | Int(d[b + o + 2]) << 16 | Int(d[b + o + 3]) << 24 }
        flag = Int(d[b]) | Int(d[b + 1]) << 8
        guard [0, 3, 4].contains(flag) else { throw CintaiAkuReaderError.corruptData("nmv flag \(flag) tidak dikenal") }
        guard d[b + 2..<b + 6].elementsEqual("GraF".utf8) else { throw CintaiAkuReaderError.corruptData("nmv tanpa GraF") }
        width = u32(6); height = u32(10)
        let bpp = Int(d[b + 14])
        guard width > 0, height > 0, width <= 4096, height <= 4096, bpp == 3 || bpp == 4 else { throw CintaiAkuReaderError.corruptData("nmv header GraF aneh") }
        guard bpp == 4 || flag == 3 else { throw CintaiAkuReaderError.corruptData("nmv flag \(flag) dengan bpp \(bpp) tidak dikenal") }
        hasAlpha = bpp == 4
        var o = 2
        while o + 8 <= d.count {
            if d[b + o..<b + o + 4].elementsEqual("GraF".utf8) {
                let size = u32(o + 13)
                guard o + 17 + size <= d.count else { throw CintaiAkuReaderError.corruptData("nmv GraF terpotong") }
                chunks.append(Chunk(time: 0, offset: o + 17, size: size)); o += 17 + size
            } else if d[b + o..<b + o + 4].elementsEqual("GraK".utf8) {
                guard o + 12 <= d.count else { throw CintaiAkuReaderError.corruptData("nmv GraK terpotong") }
                let size = u32(o + 8)
                guard o + 12 + size <= d.count else { throw CintaiAkuReaderError.corruptData("nmv GraK terpotong") }
                chunks.append(Chunk(time: u32(o + 4), offset: o + 12, size: size)); o += 12 + size
            } else { throw CintaiAkuReaderError.corruptData("nmv chunk tak dikenal di \(o)") }
        }
        frameTimes = chunks.map(\.time)
    }

    /// Indeks frame yang tampil pada `ms` (tetap di frame terakhir sesudah selesai).
    public func frameIndex(atMS ms: Int) -> Int {
        var lo = 0, hi = frameTimes.count - 1
        while lo < hi { let mid = (lo + hi + 1) / 2; if frameTimes[mid] <= ms { lo = mid } else { hi = mid - 1 } }
        return lo
    }

    /// JPEG → RGBX (`w*h*4`, baris dari atas); `gray`: hanya kanal pertama yang berarti.
    private func decodeJPEG(_ jpeg: Data) throws -> [UInt8] {
        guard let src = CGImageSourceCreateWithData(jpeg as CFData, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil),
              img.width == width, img.height == height else { throw CintaiAkuReaderError.corruptData("JPEG frame nmv tak terbaca atau ukuran beda") }
        var rgb = [UInt8](repeating: 0, count: width * height * 4)
        let ok = rgb.withUnsafeMutableBytes { p -> Bool in
            guard let ctx = CGContext(data: p.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard ok else { throw CintaiAkuReaderError.corruptData("konteks JPEG nmv gagal") }
        return rgb
    }

    /// RGBA tak-premultiplied `width*height*4`, baris dari atas.
    public func rgba(frame i: Int) throws -> [UInt8] {
        guard chunks.indices.contains(i) else { throw CintaiAkuReaderError.corruptData("frame nmv di luar rentang") }
        let c = chunks[i]
        let n = width * height
        func payload() -> Data { data.subdata(in: (data.startIndex + c.offset)..<(data.startIndex + c.offset + c.size)) }
        func inflated() throws -> Data {
            try payload().withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> Data in
                try Inflate.zlibDecode(raw, maxSize: n * 6 + 4096)
            }
        }
        if flag == 4 {
            let p = payload()
            guard p.count > 8 else { throw CintaiAkuReaderError.corruptData("frame nmv flag 4 terlalu pendek") }
            let b = p.startIndex
            let cn = Int(p[b]) | Int(p[b + 1]) << 8 | Int(p[b + 2]) << 16 | Int(p[b + 3]) << 24
            guard cn > 0, 4 + cn < p.count else { throw CintaiAkuReaderError.corruptData("frame nmv flag 4: ukuran JPEG warna \(cn)") }
            var out = try decodeJPEG(p.subdata(in: (b + 4)..<(b + 4 + cn)))
            let alpha = try decodeJPEG(p.subdata(in: (b + 4 + cn)..<p.endIndex))
            for k in 0..<n { out[k * 4 + 3] = alpha[k * 4] }
            return out
        }
        let inf = try inflated()
        if flag == 0 {
            guard inf.count >= n * 4 else { throw CintaiAkuReaderError.corruptData("frame nmv flag 0 ukuran \(inf.count)") }
            var out = [UInt8](repeating: 0, count: n * 4)
            inf.withUnsafeBytes { (s: UnsafeRawBufferPointer) in
                for y in 0..<height {
                    let src = (height - 1 - y) * width * 4
                    for k in 0..<(width * 4) { out[y * width * 4 + k] = s[src + k] }
                }
            }
            // film mentah (flag 0): RGB tersimpan TERBALIK — garis konsentrasi `集中線*.nmv` hitam di berkas tetapi PUTIH di rekaman game asli (Majikoi S Windows, adegan "<kalimat>") [V rekaman]
            for k in stride(from: 0, to: out.count, by: 4) where out[k + 3] > 0 { out[k] = 255 &- out[k]; out[k + 1] = 255 &- out[k + 1]; out[k + 2] = 255 &- out[k + 2] }
            return out
        }
        if !hasAlpha {
            var out = try decodeJPEG(inf)
            for k in 0..<n { out[k * 4 + 3] = 255 }
            return out
        }
        guard inf.count > n + 4 else { throw CintaiAkuReaderError.corruptData("frame nmv flag 3 terlalu pendek") }
        var out = try decodeJPEG(inf.subdata(in: (inf.startIndex + n)..<inf.endIndex))
        let w = width, h = height
        inf.withUnsafeBytes { (s: UnsafeRawBufferPointer) in
            out.withUnsafeMutableBufferPointer { o in
                guard let sp = s.bindMemory(to: UInt8.self).baseAddress, let op = o.baseAddress else { return }
                for y in 0..<h {
                    var acc: UInt8 = 0
                    let srow = sp + (h - 1 - y) * w, orow = op + y * w * 4 + 3
                    for x in 0..<w { acc = acc &+ srow[x]; orow[x * 4] = acc }
                }
            }
        }
        return out
    }

    /// Frame sebagai CGImage (RGBA tak-premultiplied → dikonversi ke premultiplied untuk CoreGraphics).
    public func image(frame i: Int) throws -> CGImage {
        var px = try rgba(frame: i)
        px.withUnsafeMutableBufferPointer { b in
            guard let p = b.baseAddress else { return }
            var k = 0
            let n = b.count
            while k < n {
                let a = Int(p[k + 3])
                if a != 255 { p[k] = UInt8((Int(p[k]) * a + 127) / 255); p[k + 1] = UInt8((Int(p[k + 1]) * a + 127) / 255); p[k + 2] = UInt8((Int(p[k + 2]) * a + 127) / 255) }
                k += 4
            }
        }
        let cfData = Data(px) as CFData
        guard let prov = CGDataProvider(data: cfData),
              let img = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                provider: prov, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { throw CintaiAkuReaderError.corruptData("CGImage nmv gagal") }
        return img
    }
}
