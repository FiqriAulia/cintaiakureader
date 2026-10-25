import XCTest
import CoreGraphics
@testable import CintaiAkuReaderPlayer

/// Config ▸ Message ▸ Text color: nama kelompok di pil kiri digambar dengan warna teks kelompok itu (klip asli), dan berubah saat penggeser digeser.
@MainActor final class ConfigColorLabelTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func rgb(_ c: CGColor) -> [Double] { (c.components ?? []).prefix(3).map { Double($0) } }

    func testGroupLabelsTakeTheirDefaultColors() throws {
        let s = PlayerSettings()
        func top(_ g: Int) -> [Double]? { ConfigUI.nameTint(group: g, settings: s, assets: a).map { rgb($0.0.0) } }
        let yamato = try XCTUnwrap(top(0)), kazuko = try XCTUnwrap(top(2)), yukie = try XCTUnwrap(top(4)), shouichi = try XCTUnwrap(top(6))
        XCTAssertGreaterThan(yamato[2], yamato[0])                                             // Yamato: biru pucat
        XCTAssertGreaterThan(kazuko[0], kazuko[2])                                             // Kazuko: salmon/merah
        XCTAssertTrue(yukie[1] > yukie[0] && yukie[1] > yukie[2])                              // Yukie: hijau
        XCTAssertTrue(shouichi[0] > shouichi[1] && shouichi[1] > shouichi[2])                  // Shouichi: oranye
        XCTAssertNil(top(10))                                                                  // "Other" (putih) = gaya krem bawaan
    }

    func testMovingASliderChangesTheLabelColor() throws {
        var s = PlayerSettings()
        let before = try XCTUnwrap(ConfigUI.nameTint(group: 0, settings: s, assets: a)).0.0
        ConfigStore.setSlider(&s, 200, 0, max: 16)                                            // R kelompok 0 → 0
        ConfigStore.setSlider(&s, 202, 16, max: 16)                                           // B → penuh
        let after = try XCTUnwrap(ConfigUI.nameTint(group: 0, settings: s, assets: a)).0.0
        XCTAssertNotEqual(rgb(before), rgb(after))
        XCTAssertLessThan(rgb(after)[0], rgb(before)[0])
    }

    func testRenderedLabelPixelsDifferBetweenDifferentColors() throws {
        func labelPixels(_ r: Int) throws -> [UInt8] {
            let m = PlayerModel(assets: a, audio: NullAudio())
            m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-ccl-\(UUID().uuidString)")
            m.frameSource = FixedFrames(1)
            m.engine.realtime = true; m.engine.boot(); for _ in 0..<600 { m.tick() }
            m.openConfig()
            var st = m.settings; ConfigStore.setSlider(&st, 200, r, max: 16); ConfigStore.setSlider(&st, 202, 16 - r, max: 16); m.settings = st
            var c = try XCTUnwrap(m.config); c.tab = 1; c.scroll = 1300; m.config = c; m.refresh()
            let img = try XCTUnwrap(m.frame)
            var px = [UInt8](repeating: 0, count: img.width * img.height * 4)
            let ctx = CGContext(data: &px, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: img.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
            var out = [UInt8]()
            for y in 112..<134 { for x in 45..<140 { let i = (y * img.width + x) * 4; out += [px[i], px[i + 1], px[i + 2]] } }
            return out
        }
        let warm = try labelPixels(16), cool = try labelPixels(0)
        var diff = 0; for i in 0..<warm.count { diff += abs(Int(warm[i]) - Int(cool[i])) }
        XCTAssertGreaterThan(diff, 2000, "label tidak berubah warna saat penggeser digeser")
    }
}
