import XCTest
@testable import CintaiAkuReaderPlayer
@testable import CintaiAkuReader

/// Menu layer `0xab` (menu judul): tombol yang ditunjuk/disentuh membesar dan memutih (video asli); tombol lain tidak berubah.
@MainActor final class MenuHoverTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func bytes(_ s: SceneState, hover: Int?) throws -> [UInt8] {
        var o = SceneRenderer.Options(labels: false, waitIcon: false, toolbar: false); o.hoverLayer = hover
        let img = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: o))
        var b = [UInt8](repeating: 0, count: 800 * 600 * 4)
        let c = CGContext(data: &b, width: 800, height: 600, bitsPerComponent: 8, bytesPerRow: 3200, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.draw(img, in: CGRect(x: 0, y: 0, width: 800, height: 600)); return b
    }

    func testHoveredTitleButtonIsLargerAndWhiterAndOthersUnchanged() throws {
        let e = PlayerEngine(assets: a, audio: NullAudio()); e.boot()
        XCTAssertEqual(e.status, .waitingMenu)
        let l = try XCTUnwrap(e.scene.images[14]); XCTAssertTrue(l.isButton)
        let r = try XCTUnwrap(SceneRenderer.spmPartBounds(file: l.file, group: l.spmGroup, anchor: CGPoint(x: l.x, y: l.y), assets: a))
        let base = try bytes(e.scene, hover: nil), hov = try bytes(e.scene, hover: 14)
        // di luar kotak tombol (diperbesar sedikit) tidak ada perbedaan
        var outsideDiff = 0, insideDiff = 0
        for y in 0..<600 { for x in 0..<800 {
            let o = (y * 800 + x) * 4
            let d = abs(Int(base[o]) - Int(hov[o])) + abs(Int(base[o + 1]) - Int(hov[o + 1])) + abs(Int(base[o + 2]) - Int(hov[o + 2]))
            guard d > 12 else { continue }
            if r.insetBy(dx: -r.width * 0.2, dy: -r.height * 0.4).contains(CGPoint(x: x, y: y)) { insideDiff += 1 } else { outsideDiff += 1 }
        } }
        XCTAssertEqual(outsideDiff, 0, "hanya tombol yang ditunjuk berubah")
        XCTAssertGreaterThan(insideDiff, 100)
        // lebar teks (bidang piksel yang berbeda dari adegan tanpa tombol itu) membesar
        var without = e.scene; without.images[14] = nil
        let bg = try bytes(without, hover: nil)
        func width(_ b: [UInt8]) -> Int {
            var lo = 800, hi = 0
            for y in Int(r.minY) - 10..<Int(r.maxY) + 10 { for x in Int(r.minX) - 30..<Int(r.maxX) + 30 {
                let o = (y * 800 + x) * 4
                if abs(Int(b[o]) - Int(bg[o])) + abs(Int(b[o + 1]) - Int(bg[o + 1])) + abs(Int(b[o + 2]) - Int(bg[o + 2])) > 40 { lo = min(lo, x); hi = max(hi, x) }
            } }
            return hi - lo
        }
        let w0 = width(base), w1 = width(hov)
        XCTAssertGreaterThan(Double(w1), Double(w0) * 1.08, "tombol membesar (\(w0) → \(w1))")
        // lebih putih: rata-rata kecerahan area tombol naik
        func bright(_ b: [UInt8]) -> Int { var s = 0; for y in Int(r.minY)..<Int(r.maxY) { for x in Int(r.minX)..<Int(r.maxX) { let o = (y * 800 + x) * 4; s += Int(b[o]) + Int(b[o + 1]) + Int(b[o + 2]) } }; return s }
        XCTAssertGreaterThan(bright(hov), bright(base))
    }
}
