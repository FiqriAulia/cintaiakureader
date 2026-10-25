import Foundation
import CoreGraphics

/// Dekoder BMP sendiri yang meniru pemuat exe (docs/script-format.md §17.2). TERVERIFIKASI dari kode:
/// - `FUN_004fcf50` (pembaca berkas): 32-bit → byte alfa SETIAP piksel ditimpa 0xff (alfa berkas diabaikan);
/// - `FUN_00512530` (salin ke permukaan 32-bit): 24/16/8-bit → piksel RGB (0,0,0) menjadi ARGB 0 (alfa 0), selain itu alfa 0xff; 32-bit → tetap opak;
///   16-bit memakai RGB565.
/// Alfa 0 hanya berarti bila rutin gambar membaca alfa piksel (gambar overlay `0xae`: `FUN_004245b0` argumen ke-4 ≠ 0 → slot +0x54 → `FUN_005082c0`:
/// alfa 0xff = salin, 0 = lewati, selain itu campur). Latar (argumen ke-4 = 0, mode 0) disalin polos (`FUN_0050e9d0`) → hitam tetap hitam.
public enum BMPDecoder {
    public struct Info: Equatable {
        public var width: Int, height: Int, bitsPerPixel: Int, compression: Int, dibSize: Int
        public var topDown: Bool
    }

    public static func info(_ d: Data) -> Info? {
        guard d.count >= 26, d[d.startIndex] == 0x42, d[d.startIndex + 1] == 0x4d else { return nil }
        func u32(_ o: Int) -> Int { Int(d[d.startIndex + o]) | Int(d[d.startIndex + o + 1]) << 8 | Int(d[d.startIndex + o + 2]) << 16 | Int(d[d.startIndex + o + 3]) << 24 }
        func u16(_ o: Int) -> Int { Int(d[d.startIndex + o]) | Int(d[d.startIndex + o + 1]) << 8 }
        let dib = u32(14)
        guard dib >= 40, d.count >= 14 + 40 else { return nil }
        let w = Int(Int32(truncatingIfNeeded: u32(18))), h = Int(Int32(truncatingIfNeeded: u32(22)))
        return Info(width: w, height: abs(h), bitsPerPixel: u16(28), compression: u32(30), dibSize: dib, topDown: h < 0)
    }

    /// RGBA 8-bit tak-premultiplied → bufer; nil bila format tak didukung (kompresi RLE, bpp selain 8/16/24/32).
    /// `keyBlack`: piksel RGB (0,0,0) mendapat alfa 0 (8/16/24-bit, seperti exe); 32-bit selalu opak.
    public static func rgba(_ d: Data, keyBlack: Bool) -> (width: Int, height: Int, pixels: [UInt8])? {
        guard let inf = info(d), inf.width > 0, inf.height > 0, inf.compression == 0 || inf.compression == 3 else { return nil }
        let base = d.startIndex
        func u32(_ o: Int) -> Int { Int(d[base + o]) | Int(d[base + o + 1]) << 8 | Int(d[base + o + 2]) << 16 | Int(d[base + o + 3]) << 24 }
        let offBits = u32(10)
        let bpp = inf.bitsPerPixel
        guard [8, 16, 24, 32].contains(bpp) else { return nil }
        let stride = ((bpp * inf.width + 31) / 32) * 4
        guard offBits + stride * inf.height <= d.count else { return nil }
        var palette: [(UInt8, UInt8, UInt8)] = []
        if bpp == 8 {
            var n = u32(14 + 32); if n == 0 { n = 256 }
            let po = 14 + inf.dibSize
            guard po + n * 4 <= d.count else { return nil }
            for i in 0..<n { palette.append((d[base + po + i * 4 + 2], d[base + po + i * 4 + 1], d[base + po + i * 4])) }
        }
        var out = [UInt8](repeating: 0, count: inf.width * inf.height * 4)
        for y in 0..<inf.height {
            let srcRow = inf.topDown ? y : inf.height - 1 - y
            let ro = base + offBits + srcRow * stride
            for x in 0..<inf.width {
                var r: UInt8 = 0, g: UInt8 = 0, b: UInt8 = 0
                var opaque = true
                switch bpp {
                case 32: b = d[ro + x * 4]; g = d[ro + x * 4 + 1]; r = d[ro + x * 4 + 2]
                case 24: b = d[ro + x * 3]; g = d[ro + x * 3 + 1]; r = d[ro + x * 3 + 2]; opaque = (r | g | b) != 0 || !keyBlack
                case 16:
                    let v = Int(d[ro + x * 2]) | Int(d[ro + x * 2 + 1]) << 8
                    r = UInt8((v >> 11 & 0x1f) << 3); g = UInt8((v >> 5 & 0x3f) << 2); b = UInt8((v & 0x1f) << 3)
                    opaque = v != 0 || !keyBlack
                default:
                    (r, g, b) = palette[min(Int(d[ro + x]), palette.count - 1)]
                    opaque = (r | g | b) != 0 || !keyBlack
                }
                let o = (y * inf.width + x) * 4
                out[o] = r; out[o + 1] = g; out[o + 2] = b; out[o + 3] = opaque ? 255 : 0
            }
        }
        return (inf.width, inf.height, out)
    }

    public static func image(_ d: Data, keyBlack: Bool) -> CGImage? {
        guard let (w, h, px) = rgba(d, keyBlack: keyBlack) else { return nil }
        var pm = px
        // premultiply (alfa hanya 0/255, jadi piksel transparan menjadi hitam polos)
        for i in stride(from: 0, to: pm.count, by: 4) where pm[i + 3] == 0 { pm[i] = 0; pm[i + 1] = 0; pm[i + 2] = 0 }
        guard let prov = CGDataProvider(data: Data(pm) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: prov, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
