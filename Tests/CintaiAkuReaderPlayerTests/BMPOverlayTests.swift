import XCTest
import CoreGraphics
import CintaiAkuReader
@testable import CintaiAkuReaderPlayer

/// Dekoder BMP (meniru pemuat exe, §17.2) dan penggambaran overlay `0xae` dengan hitam murni transparan.
final class BMPDecoderTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    /// BMP sintetis; `rows` dari atas ke bawah, tiap piksel [b,g,r] (24) atau [b,g,r,a] (32).
    static func makeBMP(width: Int, height: Int, bpp: Int, rows: [[[UInt8]]], palette: [[UInt8]] = [], topDown: Bool = false) -> Data {
        let stride = ((bpp * width + 31) / 32) * 4
        let palBytes = palette.count * 4
        var d = Data([0x42, 0x4d])
        func le32(_ v: Int) { d.append(contentsOf: [UInt8(v & 255), UInt8(v >> 8 & 255), UInt8(v >> 16 & 255), UInt8(v >> 24 & 255)]) }
        func le16(_ v: Int) { d.append(contentsOf: [UInt8(v & 255), UInt8(v >> 8 & 255)]) }
        le32(54 + palBytes + stride * height); le32(0); le32(54 + palBytes)
        le32(40); le32(width); le32(topDown ? -height : height); le16(1); le16(bpp); le32(0); le32(stride * height); le32(2835); le32(2835); le32(palette.count); le32(0)
        for p in palette { d.append(contentsOf: p + [0]) }
        let order = topDown ? Array(0..<height) : Array((0..<height).reversed())
        for y in order {
            var row = rows[y].flatMap { $0 }
            while row.count < stride { row.append(0) }
            d.append(contentsOf: row)
        }
        return d
    }

    func testInfoReadsHeader() {
        let d = Self.makeBMP(width: 2, height: 1, bpp: 24, rows: [[[1, 2, 3], [4, 5, 6]]])
        XCTAssertEqual(BMPDecoder.info(d), .init(width: 2, height: 1, bitsPerPixel: 24, compression: 0, dibSize: 40, topDown: false))
        XCTAssertNil(BMPDecoder.info(Data([0x89, 0x50, 0x4e, 0x47] + [UInt8](repeating: 0, count: 40))))
    }

    func test24BitBlackIsTransparentOnlyWhenKeyed() {
        // atas: hitam, merah; bawah: biru-tua (0,0,1), putih
        let d = Self.makeBMP(width: 2, height: 2, bpp: 24, rows: [[[0, 0, 0], [0, 0, 255]], [[1, 0, 0], [255, 255, 255]]])
        let k = BMPDecoder.rgba(d, keyBlack: true)!
        XCTAssertEqual(Array(k.pixels[0..<4]), [0, 0, 0, 0], "hitam murni → alfa 0")
        XCTAssertEqual(Array(k.pixels[4..<8]), [255, 0, 0, 255], "merah opak (urutan RGB)")
        XCTAssertEqual(k.pixels[11], 255, "hampir hitam (0,0,1) tetap opak")
        XCTAssertEqual(Array(k.pixels[12..<16]), [255, 255, 255, 255])
        let n = BMPDecoder.rgba(d, keyBlack: false)!
        XCTAssertEqual(n.pixels[3], 255, "tanpa kunci hitam: opak")
    }

    func test32BitFileAlphaIsIgnored() {
        // alfa berkas 0 dan 128 → pemuat exe menimpa dengan 0xff (FUN_004fcf50); salin ke permukaan menjaga piksel
        let d = Self.makeBMP(width: 2, height: 1, bpp: 32, rows: [[[10, 20, 30, 0], [0, 0, 0, 128]]])
        for key in [false, true] {
            let r = BMPDecoder.rgba(d, keyBlack: key)!
            XCTAssertEqual(Array(r.pixels[0..<4]), [30, 20, 10, 255])
            XCTAssertEqual(Array(r.pixels[4..<8]), [0, 0, 0, 255], "32-bit hitam tetap opak (hanya 24/16/8-bit memakai kunci hitam)")
        }
    }

    func test8BitPaletteAndTopDown() {
        let pal: [[UInt8]] = [[0, 0, 0], [0, 255, 0]] // BGR
        let d = Self.makeBMP(width: 2, height: 2, bpp: 8, rows: [[[1], [0]], [[0], [1]]], palette: pal, topDown: true)
        let r = BMPDecoder.rgba(d, keyBlack: true)!
        XCTAssertEqual(Array(r.pixels[0..<4]), [0, 255, 0, 255])
        XCTAssertEqual(r.pixels[7], 0, "indeks 0 = hitam → transparan")
        XCTAssertEqual(r.pixels[11], 0)
        XCTAssertEqual(Array(r.pixels[12..<16]), [0, 255, 0, 255])
    }

    func testRejectsTruncatedAndRLE() {
        var d = Self.makeBMP(width: 4, height: 4, bpp: 24, rows: Array(repeating: Array(repeating: [1, 1, 1], count: 4), count: 4))
        XCTAssertNotNil(BMPDecoder.rgba(d, keyBlack: false))
        d.removeLast(10)
        XCTAssertNil(BMPDecoder.rgba(d, keyBlack: false))
        var rle = Self.makeBMP(width: 1, height: 1, bpp: 8, rows: [[[0]]], palette: [[0, 0, 0]])
        rle[30] = 1
        XCTAssertNil(BMPDecoder.rgba(rle, keyBlack: false))
    }

    func testCGImageHasTransparentHole() throws {
        let d = Self.makeBMP(width: 2, height: 1, bpp: 24, rows: [[[0, 0, 0], [9, 9, 9]]])
        let img = try XCTUnwrap(BMPDecoder.image(d, keyBlack: true))
        XCTAssertEqual(img.width, 2); XCTAssertEqual(img.alpha(at: 0, 0), 0); XCTAssertEqual(img.alpha(at: 1, 0), 255)
    }
}

extension CGImage {
    func alpha(at x: Int, _ y: Int) -> Int { rgba(at: x, y).3 }
    func rgba(at x: Int, _ y: Int) -> (Int, Int, Int, Int) {
        var px = [UInt8](repeating: 0, count: 4)
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let c = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.draw(self, in: CGRect(x: -x, y: -(height - 1 - y), width: width, height: height))
        return (Int(px[0]), Int(px[1]), Int(px[2]), Int(px[3]))
    }
}

final class OverlayRenderTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    /// Dengan data asli: piksel hitam murni overlay tidak menimpa latar; piksel berwarna menimpa. visual.dat 266 → overlay 240×230 di (127,117).
    func testOverlayBlackDoesNotOverwriteBackground() throws {
        let a = PlayerTestEnv.assets
        let v = a.resolver.tables.visual[266]
        guard !v.overlay.isEmpty, let bg = a.image(v.file), let ov = a.overlayImage(v.overlay), let raw = a.image(v.overlay) else { throw XCTSkip("data game tidak tersedia") }
        XCTAssertEqual(ov.width, 240); XCTAssertEqual(ov.height, 230)
        var scene = SceneState(); scene.background = BackgroundState(index: 266, file: v.file, overlay: v.overlay, overlayX: 127, overlayY: 117)
        let out = try XCTUnwrap(SceneRenderer.composite(scene, assets: a, options: .init(labels: false, message: false, waitIcon: false, toolbar: false)))
        var plain = SceneState(); plain.background = BackgroundState(index: 266, file: v.file, overlay: "", overlayX: 0, overlayY: 0)
        let base = try XCTUnwrap(SceneRenderer.composite(plain, assets: a, options: .init(labels: false, message: false, waitIcon: false, toolbar: false)))
        XCTAssertEqual(bg.width, 800)
        var blackSame = 0, blackTotal = 0, colorDiff = 0, colorTotal = 0
        for y in stride(from: 0, to: 230, by: 3) {
            for x in stride(from: 0, to: 240, by: 3) {
                let r = raw.rgba(at: x, y)
                let o = out.rgba(at: 127 + x, 117 + y), b = base.rgba(at: 127 + x, 117 + y)
                if r.0 == 0 && r.1 == 0 && r.2 == 0 { blackTotal += 1; if o == b { blackSame += 1 } }
                else { colorTotal += 1; if o != b { colorDiff += 1 } }
            }
        }
        print("overlay 266: hitam \(blackSame)/\(blackTotal) sama dengan latar; berwarna \(colorDiff)/\(colorTotal) berbeda dari latar")
        XCTAssertGreaterThan(blackTotal, 1000)
        XCTAssertEqual(blackSame, blackTotal, "piksel hitam overlay tidak boleh mengubah latar")
        XCTAssertGreaterThan(colorDiff * 10, colorTotal * 7, "piksel berwarna overlay menggantikan latar")
    }

    func testBackgroundWithoutOverlayStaysOpaqueBlackAllowed() throws {
        // latar disalin polos (FUN_0050e9d0): tidak memakai kunci hitam → gambar latar tetap opak
        let a = PlayerTestEnv.assets
        guard let img = a.image("black.bmp") else { throw XCTSkip("black.bmp tidak ada") }
        XCTAssertEqual(img.alpha(at: 0, 0), 255)
    }
}

final class BMP32CorpusTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    /// Semua BMP 32-bit di arsip: `GameAssets.image` (dekoder sendiri) harus opak penuh; ImageIO dilaporkan sebagai pembanding (angka saja).
    func testAll32BitBMPsAreOpaque() throws {
        let a = PlayerTestEnv.assets
        var n32 = 0, imageIOHonorsAlpha = 0, opaque = 0
        for name in a.library.list() where name.lowercased().hasSuffix(".bmp") {
            guard let d = a.data(name), let inf = BMPDecoder.info(d), inf.bitsPerPixel == 32 else { continue }
            n32 += 1
            let img = try XCTUnwrap(a.image(name))
            var ok = true
            for y in stride(from: 0, to: img.height, by: 5) { for x in stride(from: 0, to: img.width, by: 5) where img.alpha(at: x, y) != 255 { ok = false } }
            if ok { opaque += 1 }
            if let src = CGImageSourceCreateWithData(d as CFData, nil), let io = CGImageSourceCreateImageAtIndex(src, 0, nil),
               ![.none, .noneSkipFirst, .noneSkipLast].contains(io.alphaInfo) { imageIOHonorsAlpha += 1 }
        }
        print("BMP 32-bit: \(n32), dekoder sendiri opak penuh: \(opaque), ImageIO membawa kanal alfa: \(imageIOHonorsAlpha)")
        XCTAssertEqual(n32, 7)
        XCTAssertEqual(opaque, n32)
    }
}
