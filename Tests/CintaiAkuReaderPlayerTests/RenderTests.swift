import XCTest
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import AVFoundation
import CintaiAkuReader
@testable import CintaiAkuReaderPlayer

/// (c) satu entri pendek dari script cerita yang punya latar + sprite + BGM + voice, untuk uji render.
final class RenderTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    static var outDir: URL {
        URL(fileURLWithPath: ProcessInfo.processInfo.environment["CINTAIAKUREADER_RENDER_DIR"] ?? NSTemporaryDirectory())
    }

    static func writePNG(_ img: CGImage, name: String) throws -> URL {
        let url = outDir.appendingPathComponent(name)
        let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, img, nil)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return url
    }

    static func tutorialName() -> String { PlayerTestEnv.assets.library.list().first { $0.lowercased().hasPrefix("act_t") }! }

    func testShortEntryRendersBackgroundSpriteMessageAndPlaysAudio() throws {
        let a = PlayerTestEnv.assets
        let rec = RecordingAudio(loadData: true)
        let e = PlayerEngine(assets: a, audio: rec)
        XCTAssertTrue(e.start(script: Self.tutorialName(), entry: 105))
        e.resume()
        XCTAssertEqual(e.status, .waitingClick)            // pesan pertama
        XCTAssertNotNil(e.scene.message)
        // setelah pesan pertama: latar dan (paling sedikit) satu sprite sudah ada, BGM dan voice diminta
        var shots: [URL] = []
        shots.append(try Self.writePNG(try XCTUnwrap(SceneRenderer.composite(e.scene, assets: a)), name: "player-c-1.png"))
        e.click(); e.click()
        shots.append(try Self.writePNG(try XCTUnwrap(SceneRenderer.composite(e.scene, assets: a)), name: "player-c-3.png"))
        XCTAssertNotNil(e.scene.background)
        XCTAssertFalse(e.scene.sprites.isEmpty)
        XCTAssertTrue(e.scene.sprites.values.allSatisfy { $0.png != nil }, "sprite tanpa PNG")
        XCTAssertNotNil(e.scene.bgm)
        XCTAssertTrue(rec.events.contains { if case .bgm = $0 { return true } else { return false } })
        XCTAssertTrue(rec.events.contains { if case .voice = $0 { return true } else { return false } })
        XCTAssertEqual(rec.missing, [], "aset audio tidak ditemukan")
        e.runAutoClicking()
        XCTAssertEqual(e.status, .waitingChoice)                       // pilihan 0xa9: menunggu choose(slot)
        XCTAssertEqual(e.stats.messages, 5)
        print(PlayerTestEnv.report(e, label: "act_t#105"), "\n  screenshot:", shots.map(\.path))
    }

    /// Latar dipakai penuh (800×600) sehingga komposit berbeda dari kanvas kosong; sprite memengaruhi piksel bawah-tengah.
    func testCompositeUsesBackgroundAndSprites() throws {
        let a = PlayerTestEnv.assets
        let e = PlayerEngine(assets: a)
        e.start(script: Self.tutorialName(), entry: 105); e.resume(); e.click(); e.click()
        func pixels(_ s: SceneState) throws -> [UInt8] {
            let img = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: .init(labels: false, message: false)))
            XCTAssertEqual([img.width, img.height], [800, 600])
            return Array(try XCTUnwrap(img.dataProvider?.data as Data?))
        }
        var empty = SceneState()
        let blank = try pixels(empty)
        var bgOnly = e.scene; bgOnly.sprites = [:]
        let withBg = try pixels(bgOnly)
        let full = try pixels(e.scene)
        XCTAssertNotEqual(blank, withBg)
        XCTAssertNotEqual(withBg, full)
        empty.background = e.scene.background
        XCTAssertEqual(try pixels(empty), withBg)
    }

    /// OGG Vorbis: AVAudioPlayer memutar dari Data di memori (macOS 26.7 diuji; iOS BELUM).
    func testOggDecodesFromMemory() throws {
        let a = PlayerTestEnv.assets
        for name in ["SE002.ogg", "BGM01.ogg", "B00010002.ogg"] {
            let d = try XCTUnwrap(a.data(name), name)
            let p = try AVAudioPlayer(data: d)
            XCTAssertGreaterThan(p.duration, 0.05, name)
        }
    }
}

import SwiftUI

extension RenderTests {
    /// Render seluruh PlayerView (SwiftUI) ke PNG: memeriksa bahwa view dan banner tersusun tanpa galat.
    @MainActor
    func testPlayerViewRendersToImage() throws {
        let model = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio(), random: LCGRandom(seed: 3))
        model.engine.start(script: Self.tutorialName(), entry: 105)
        model.click(); model.engine.resume(); model.click(); model.click(); model.refresh()
        let view = PlayerView(model: model).frame(width: 1180, height: 700).background(Color(white: 0.15))
        let r = ImageRenderer(content: view)
        r.scale = 1
        let img = try XCTUnwrap(r.cgImage)
        XCTAssertEqual([img.width, img.height], [1180, 700])
        _ = try Self.writePNG(img, name: "player-view.png")
    }
}
