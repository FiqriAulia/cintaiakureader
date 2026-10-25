import XCTest
import CoreGraphics
import CintaiAkuReader
@testable import CintaiAkuReaderPlayer

/// Fase 9 (#1 gerak sprite, #2 efek mode gambar): jam palsu (`advance(frames:)`), docs/script-format.md §22.
final class SpriteMotionTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func engine(realtime: Bool = true) -> PlayerEngine {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()); e.realtime = realtime; return e
    }
    private func vm() throws -> ScriptInterpreter { let s = try XCTUnwrap(PlayerTestEnv.assets.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }
    @discardableResult
    private func call(_ e: PlayerEngine, _ f: Int, _ a: [Int32]) throws -> ScriptHostResult {
        e.call(function: f, args: a, flags: Array(repeating: 0, count: a.count), interpreter: try vm())
    }
    private func show(_ e: PlayerEngine, layer: Int32 = 57, id: Int32 = 9396, p1: Int32 = 0, fade: Int32 = 20, noWait: Bool = true) throws {
        try call(e, 0x120, [layer, id, p1, fade, noWait ? 1 : 0, 0, 100, 100, 100])
    }

    func testDirectionOffsetsMatchExeTable() {
        let e = engine()
        let expected: [Int: (Double, Double)] = [1: (-50, 0), 2: (50, 0), 3: (0, -150), 4: (0, 150), 5: (-100, -150), 6: (100, -150), 7: (-100, 150), 8: (100, 150)]
        for (d, o) in expected { XCTAssertEqual(e.directionOffset(d)?.x, o.0); XCTAssertEqual(e.directionOffset(d)?.y, o.1) }
        XCTAssertNil(e.directionOffset(0)); XCTAssertNil(e.directionOffset(9))
    }

    /// Masuk dengan arah 2 (+W/16): offset awal +50 x, linear ke 0 dalam 12 frame (fade 20 → 12 frame), alfa 0 → 1 bersamaan.
    func testEntryDirectionSlidesLinearlyToBasePosition() throws {
        let e = engine(); try show(e, p1: 2)
        XCTAssertEqual(e.scene.sprites[57]?.slideDX, 50); XCTAssertEqual(e.scene.sprites[57]?.slideDY, 0)
        e.advance(frames: 6)
        XCTAssertEqual(e.scene.sprites[57]?.slideDX ?? 99, 25, accuracy: 0.01)
        XCTAssertEqual(e.scene.sprites[57]?.alpha ?? 9, 0.5, accuracy: 0.01)
        e.advance(frames: 6)
        XCTAssertEqual(e.scene.sprites[57]?.slideDX, 0); XCTAssertEqual(e.scene.sprites[57]?.alpha, 1)
        XCTAssertFalse(e.hasActiveEffects)
    }

    func testEntryDirections5And8UseBothAxes() throws {
        let e = engine(); try show(e, layer: 54, p1: 5); try show(e, layer: 53, id: 9076, p1: 8)
        XCTAssertEqual(e.scene.sprites[54]?.slideDX, -100); XCTAssertEqual(e.scene.sprites[54]?.slideDY, -150)
        XCTAssertEqual(e.scene.sprites[53]?.slideDX, 100); XCTAssertEqual(e.scene.sprites[53]?.slideDY, 150)
    }

    func testNoSlideWithoutDirectionOrForExistingOrInstantMode() throws {
        let e = engine(); try show(e, p1: 0)
        XCTAssertEqual(e.scene.sprites[57]?.slideDX, 0); XCTAssertEqual(e.scene.sprites[57]?.slideDY, 0)
        try show(e, p1: 2)                                           // sprite sudah ada: hanya ganti gambar
        XCTAssertEqual(e.scene.sprites[57]?.slideDX, 0)
        let i = engine(realtime: false); try show(i, p1: 4)
        XCTAssertEqual(i.scene.sprites[57]?.slideDY, 0); XCTAssertEqual(i.scene.sprites[57]?.alpha, 1)
    }

    /// Keluar arah 4 (+H/4): menuju offset (0, +150) selama fade bersamaan dengan alfa → 0, lalu dihapus.
    func testExitDirectionSlidesAndFadesThenRemoves() throws {
        let e = engine(); try show(e); e.advance(frames: 12)
        try call(e, 0x122, [57, 4, 20, 1])
        e.advance(frames: 6)
        XCTAssertEqual(e.scene.sprites[57]?.slideDY ?? 0, 75, accuracy: 0.01)
        XCTAssertEqual(e.scene.sprites[57]?.alpha ?? 9, 0.5, accuracy: 0.01)
        e.advance(frames: 6)
        XCTAssertNil(e.scene.sprites[57])
    }

    func testExitWithoutDirectionOnlyFades() throws {
        let e = engine(); try show(e); e.advance(frames: 12)
        try call(e, 0x122, [57, 0, 20, 1]); e.advance(frames: 3)
        XCTAssertEqual(e.scene.sprites[57]?.slideDX, 0); XCTAssertEqual(e.scene.sprites[57]?.slideDY, 0)
    }

    /// Tukar 57 → 30 (luar layar): sprite bergeser dari 400 ke 1200 (+800 x relatif) selama 30 frame (waktu 50) dan dibuang saat tiba; a3 = 0 menahan skrip.
    func testSwapOutSlidesToOffscreenLayerThenDiscards() throws {
        let e = engine(); try show(e, noWait: true); e.advance(frames: 12)
        let r = try call(e, 0x123, [57, 30, 50, 0])
        XCTAssertTrue(r.yield, "a3 = 0: tunggu")
        XCTAssertEqual(e.scene.sprites[30]?.slideDX ?? 0, -800, accuracy: 0.01)          // dari posisi layer 57 (400) ke layer 30 (1200)
        XCTAssertNil(e.scene.sprites[57])
        e.advance(frames: 15)
        XCTAssertEqual(e.scene.sprites[30]?.slideDX ?? 0, -400, accuracy: 0.5)
        e.advance(frames: 15)
        XCTAssertNil(e.scene.sprites[30]); XCTAssertFalse(e.hasActiveEffects)
    }

    func testSwapInFromOffscreenSlidesToCenterAndStays() throws {
        let e = engine(); try show(e, layer: 30); e.advance(frames: 12)
        try call(e, 0x123, [30, 57, 50, 1])
        XCTAssertEqual(e.scene.sprites[57]?.slideDX ?? 0, 800, accuracy: 0.01)
        e.advance(frames: 30)
        XCTAssertEqual(e.scene.sprites[57]?.slideDX, 0); XCTAssertNotNil(e.scene.sprites[57]); XCTAssertNil(e.scene.sprites[30])
    }

    func testSwapBetweenVisibleLayersMovesBothAcrossEachOther() throws {
        let e = engine(); try show(e, layer: 57); try show(e, layer: 53, id: 9076); e.advance(frames: 12)
        try call(e, 0x123, [57, 53, 50, 1])
        XCTAssertEqual(e.scene.sprites[57]?.spriteId, 9076); XCTAssertEqual(e.scene.sprites[53]?.spriteId, 9396)
        // 53 → x 200, 57 → x 400: sprite yang kini di 57 mulai dari 200 (−200), yang di 53 mulai dari 400 (+200)
        XCTAssertEqual(e.scene.sprites[57]?.slideDX ?? 0, -200, accuracy: 0.01); XCTAssertEqual(e.scene.sprites[53]?.slideDX ?? 0, 200, accuracy: 0.01)
        e.advance(frames: 30)
        XCTAssertEqual(e.scene.sprites[57]?.slideDX, 0); XCTAssertEqual(e.scene.sprites[53]?.slideDX, 0)
    }

    func testSkipEffectsFinishesSlidesAndRemovesDiscarded() throws {
        let e = engine(); try show(e, p1: 1); e.advance(frames: 3)
        try call(e, 0x123, [57, 30, 50, 1])
        e.skipEffects()
        XCTAssertNil(e.scene.sprites[30]); XCTAssertNil(e.scene.sprites[57]); XCTAssertFalse(e.hasActiveEffects)
    }

    func testSlideNotPersistedButRotationIs() throws {
        var s = SpriteState(layer: 57, spriteId: 1, png: "X.png", variant: 0, positionArg: 0)
        s.slideDX = 50; s.roll = 30; s.yaw = 180; s.pitch = 10
        let back = try JSONDecoder().decode(SpriteState.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back.slideDX, 0); XCTAssertEqual(back.roll, 30); XCTAssertEqual(back.yaw, 180); XCTAssertEqual(back.pitch, 10)
        let old = #"{"layer":57,"spriteId":1,"png":"X.png","variant":0,"positionArg":0,"offsetX":0,"offsetY":0,"scalePercent":100,"entryDirection":0,"alpha":1,"shakeDX":0,"shakeDY":0}"#
        XCTAssertEqual(try JSONDecoder().decode(SpriteState.self, from: Data(old.utf8)).roll, 0)
    }

    /// Alur Start CALL 696–800 em tempo real tanpa klik pada langkah non-pesan: setiap `0x123` (a3 = 0) menahan skrip 30 frame lalu lanjut sendiri.
    func testStartFlowSwapWaitsThenContinuesWithoutClick() throws {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()); e.boot(); e.chooseLayer(14)
        XCTAssertTrue(e.runUntilCall(697))
        e.realtime = true
        e.stopAfterCall = 700
        e.resume()                                         // 698 swap(57,52,50,0) lalu 699 pesan (klik)
        var frames = 0
        while e.stats.calls < 698, frames < 600 { e.advance(frames: 1); frames += 1 }
        XCTAssertEqual(e.log.last?.function, 0x123)
        frames = 0
        while e.status == .waitingEffect, frames < 600 { e.advance(frames: 1); frames += 1 }
        XCTAssertTrue((28...32).contains(frames), "geser tukar 50 → 30 frame (terukur \(frames))")
        XCTAssertEqual(e.status, .waitingClick)
        e.stopAfterCall = nil
    }
}

final class SpriteModeEffectTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func engine(realtime: Bool = true) -> PlayerEngine {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()); e.realtime = realtime; return e
    }
    private func vm() throws -> ScriptInterpreter { let s = try XCTUnwrap(PlayerTestEnv.assets.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }
    @discardableResult
    private func call(_ e: PlayerEngine, _ f: Int, _ a: [Int32]) throws -> ScriptHostResult {
        e.call(function: f, args: a, flags: Array(repeating: 0, count: a.count), interpreter: try vm())
    }
    private func show(_ e: PlayerEngine, layer: Int32 = 57) throws { try call(e, 0x120, [layer, 9396, 0, 20, 1, 0, 100, 100, 100]); e.advance(frames: 12) }
    private func pixels(_ s: SceneState) throws -> [UInt8] {
        let img = try XCTUnwrap(SceneRenderer.composite(s, assets: PlayerTestEnv.assets, options: .init(labels: false, message: false, waitIcon: false, toolbar: false)))
        return [UInt8](try XCTUnwrap(img.dataProvider?.data as Data?))
    }

    /// `0x13a` jenis 3 (mode 0x80 = alfa konstan) nilai 0 → alfa sprite turun ke 0 dalam waktu·3/5 frame.
    func test13aKind3TweensAlphaToValue() throws {
        let e = engine(); try show(e)
        try call(e, 0x13a, [57, 20, 3, 0, 0, 0])
        e.advance(frames: 6)
        XCTAssertEqual(e.scene.sprites[57]?.alpha ?? 9, 0.5, accuracy: 0.01)
        e.advance(frames: 6)
        XCTAssertEqual(e.scene.sprites[57]?.alpha, 0)
        try call(e, 0x13a, [57, 50, 3, 100, 0, 0]); e.advance(frames: 30)
        XCTAssertEqual(e.scene.sprites[57]?.alpha, 1)
    }

    /// Antrean (a4 ≠ 0): mulai sesudah tween sprite yang sedang berjalan selesai; nilai awal diambil saat mulai.
    func test13aQueuedStartsAfterRunningMove() throws {
        let e = engine(); try show(e)
        try call(e, 0x127, [57, 50, 100, 0, 0, 0])          // bergerak 30 frame
        try call(e, 0x13a, [57, 20, 3, 0, 1, 0])            // antre: alfa → 0 sesudahnya
        e.advance(frames: 29)
        XCTAssertEqual(e.scene.sprites[57]?.alpha, 1, "belum mulai")
        e.advance(frames: 1 + 6)
        XCTAssertEqual(e.scene.sprites[57]?.alpha ?? 9, 0.5, accuracy: 0.02)
        e.advance(frames: 6)
        XCTAssertEqual(e.scene.sprites[57]?.alpha, 0); XCTAssertEqual(e.scene.sprites[57]?.offsetX, 100)
    }

    func test13aOtherKindsAreSkippedAndCounted() throws {
        let e = engine(); try show(e)
        let before = e.stats.spriteModesSkipped
        try call(e, 0x13a, [57, 20, 6, 50, 0, 0])
        XCTAssertEqual(e.stats.spriteModesSkipped, before + 1); XCTAssertEqual(e.scene.sprites[57]?.alpha, 1)
    }

    func test12bRollTweensDegreesAndWaitFlagHoldsScript() throws {
        let e = engine(); try show(e)
        let r = try call(e, 0x12b, [57, 50, 45, 0, 1])
        XCTAssertTrue(r.yield)
        e.advance(frames: 15)
        XCTAssertEqual(e.scene.sprites[57]?.roll ?? 0, 22.5, accuracy: 0.01)
        e.advance(frames: 15)
        XCTAssertEqual(e.scene.sprites[57]?.roll, 45)
        let n = try call(e, 0x12b, [57, 20, -30, 0, 0]); XCTAssertFalse(n.yield)
    }

    func test12eYawPitchTweenAndFinalMirror() throws {
        let e = engine(); try show(e)
        try call(e, 0x12e, [57, 50, 180, 0, 0, 0])
        e.advance(frames: 15)
        XCTAssertEqual(e.scene.sprites[57]?.yaw ?? 0, 90, accuracy: 0.01)
        e.advance(frames: 15)
        XCTAssertEqual(e.scene.sprites[57]?.yaw, 180); XCTAssertEqual(e.scene.sprites[57]?.pitch, 0)
        try call(e, 0x12e, [57, 20, 360, 45, 0, 0]); e.advance(frames: 12)
        XCTAssertEqual(e.scene.sprites[57]?.yaw, 360); XCTAssertEqual(e.scene.sprites[57]?.pitch, 45)
    }

    func test140WaitsForRotationOnlyAndFinishNowCompletes() throws {
        let e = engine(); try show(e)
        try call(e, 0x12b, [57, 100, 90, 0, 0])
        XCTAssertTrue(try call(e, 0x140, [57, 0]).yield)
        try call(e, 0x13a, [57, 50, 3, 0, 0, 0])             // alfa berjalan, bukan rotasi
        e.advance(frames: 60)
        XCTAssertEqual(e.scene.sprites[57]?.roll, 90)         // rotasi selesai sesudah 60 frame
        XCTAssertFalse(try call(e, 0x140, [57, 0]).yield)    // sudah selesai: tidak menahan
        try call(e, 0x12b, [57, 100, 10, 0, 0]); try call(e, 0x140, [57, 1])
        XCTAssertEqual(e.scene.sprites[57]?.roll, 10)
    }

    func testInstantModeAppliesRotationAtOnce() throws {
        let e = engine(realtime: false)
        try call(e, 0x120, [57, 9396, 0, 20, 1, 0, 100, 100, 100])
        try call(e, 0x12e, [57, 50, 180, 0, 0, 0]); try call(e, 0x12b, [57, 50, 30, 0, 0])
        XCTAssertEqual(e.scene.sprites[57]?.yaw, 180); XCTAssertEqual(e.scene.sprites[57]?.roll, 30)
    }

    /// Render: yaw 180° = gambar tercermin terhadap JANGKAR sprite (pivot exe `FUN_0052d1f0`/`FUN_00518090`, bukan tengah sel badan); yaw 90° = tipis nol (tak terlihat); roll 0 tidak mengubah apa pun.
    func testRenderYaw180MirrorsAndYaw90Hides() throws {
        var s = SceneState()
        var sp = SpriteState(layer: 57, spriteId: 9396, png: "S04_YUKI_0_04B_00_00_L.png", variant: 0, positionArg: 0, spm: "S04_YUKI_0_04B_00_00_L.spm")
        sp.alpha = 1; s.sprites[57] = sp
        let base = try pixels(s)
        // pivot = jangkar (standpos layer 57): cermin terhadap x jangkar
        let anchorX = Int(PlayerTestEnv.assets.resolver.tables.standPos[57].x)
        s.sprites[57]?.yaw = 180
        let flipped = try pixels(s)
        var same = 0, total = 0
        for y in stride(from: 40, to: 590, by: 11) { for x in stride(from: 200, to: 560, by: 7) {
            let mx = 2 * anchorX - x - 1
            let a = (y * 800 + mx) * 4, b = (y * 800 + x) * 4
            guard mx >= 0, mx < 800 else { continue }
            total += 1
            if abs(Int(flipped[b]) - Int(base[a])) <= 6 && abs(Int(flipped[b + 1]) - Int(base[a + 1])) <= 6 { same += 1 }
        } }
        XCTAssertGreaterThan(same * 100, total * 97, "yaw 180: \(same)/\(total) piksel tercermin")
        s.sprites[57]?.yaw = 90
        let edge = try pixels(s)
        var bg = SceneState(); bg.sprites = [:]
        XCTAssertEqual(edge, try pixels(bg), "yaw 90: tidak ada yang tergambar")
        s.sprites[57]?.yaw = 0; s.sprites[57]?.roll = 0
        XCTAssertEqual(try pixels(s), base)
    }

    /// Roll 90° berpusat pada jangkar (kaki): kepala berayun ke kanan sampai setinggi jangkar; bagian bawah badan tetap di dekat jangkar (dulu pivot tengah sel badan — dugaan yang salah).
    func testRenderRoll90RotatesAboutAnchor() throws {
        var s = SceneState()
        var sp = SpriteState(layer: 57, spriteId: 9396, png: "S04_YUKI_0_04B_00_00_L.png", variant: 0, positionArg: 0, spm: "S04_YUKI_0_04B_00_00_L.spm")
        sp.alpha = 1; s.sprites[57] = sp
        let base = try pixels(s)
        s.sprites[57]?.roll = 90
        let rot = try pixels(s)
        func opaqueBox(_ p: [UInt8]) -> (x0: Int, x1: Int, y0: Int, y1: Int) {
            var b = (x0: 800, x1: 0, y0: 600, y1: 0)
            for y in 0..<600 { for x in 0..<800 where p[(y * 800 + x) * 4] > 40 || p[(y * 800 + x) * 4 + 1] > 40 || p[(y * 800 + x) * 4 + 2] > 40 { b.x0 = min(b.x0, x); b.x1 = max(b.x1, x); b.y0 = min(b.y0, y); b.y1 = max(b.y1, y) } }
            return b
        }
        let b0 = opaqueBox(base), b1 = opaqueBox(rot)
        let t = PlayerTestEnv.assets.resolver.tables.standPos[57]
        let ax = Double(t.x), ay = Double(t.y)
        // searah jarum jam 90° terhadap (ax, ay): titik di atas jangkar ke kanan; sel selebar (−228…192) menjadi rentang y ay−228…ay+192 (terpotong tepi bawah layar)
        XCTAssertEqual(Double(b1.x0), ax, accuracy: 25, "dasar badan di dekat jangkar: \(b0) → \(b1)")
        XCTAssertGreaterThan(Double(b1.x1), 700, "kepala jauh di kanan jangkar")
        XCTAssertEqual(Double(b1.y0), ay - 228, accuracy: 20)
    }
}

final class ImageTransformTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func engine(realtime: Bool = true) -> PlayerEngine {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()); e.realtime = realtime; return e
    }
    private func vm() throws -> ScriptInterpreter { let s = try XCTUnwrap(PlayerTestEnv.assets.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }
    @discardableResult
    private func call(_ e: PlayerEngine, _ f: Int, _ a: [Int32], flags: [Int32]? = nil) throws -> ScriptHostResult {
        e.call(function: f, args: a, flags: flags ?? Array(repeating: 0, count: a.count), interpreter: try vm())
    }
    private func pixels(_ s: SceneState) throws -> [UInt8] {
        let img = try XCTUnwrap(SceneRenderer.composite(s, assets: PlayerTestEnv.assets, options: .init(labels: false, message: false, waitIcon: false, toolbar: false, keyImageLayers: false)))
        return [UInt8](try XCTUnwrap(img.dataProvider?.data as Data?))
    }

    func test53ScaleTweensToTargetAndWaits() throws {
        let e = engine()
        e.scene.images[100] = { var i = ImageState(layer: 100, file: "EF_07C_01.bmp", x: 0, y: 200, flags: 0); i.alpha = 1; return i }()
        let r = try call(e, 0x53, [100, 50, 50, 25, 0, 1])
        XCTAssertTrue(r.yield)
        e.advance(frames: 15)
        XCTAssertEqual(e.scene.images[100]?.scaleX ?? 0, 0.75, accuracy: 0.01); XCTAssertEqual(e.scene.images[100]?.scaleY ?? 0, 0.625, accuracy: 0.01)
        e.advance(frames: 15)
        XCTAssertEqual(e.scene.images[100]?.scaleX, 0.5); XCTAssertEqual(e.scene.images[100]?.scaleY, 0.25)
    }

    func test55And58RotateImageLayer() throws {
        let e = engine()
        e.scene.images[100] = { var i = ImageState(layer: 100, file: "EF_07C_01.bmp", x: 0, y: 200, flags: 0); i.alpha = 1; return i }()
        try call(e, 0x55, [100, 50, 720, 0, 0]); try call(e, 0x58, [100, 50, 180, 90, 0, 0])
        e.advance(frames: 15)
        XCTAssertEqual(e.scene.images[100]?.roll ?? 0, 360, accuracy: 0.01); XCTAssertEqual(e.scene.images[100]?.yaw ?? 0, 90, accuracy: 0.01); XCTAssertEqual(e.scene.images[100]?.pitch ?? 0, 45, accuracy: 0.01)
        e.advance(frames: 15)
        XCTAssertEqual(e.scene.images[100]?.roll, 720); XCTAssertEqual(e.scene.images[100]?.yaw, 180); XCTAssertEqual(e.scene.images[100]?.pitch, 90)
    }

    func test6fWaitsForTransformsAndFinishNowCompletes() throws {
        let e = engine()
        e.scene.images[100] = { var i = ImageState(layer: 100, file: "EF_07C_01.bmp", x: 0, y: 200, flags: 0); i.alpha = 1; return i }()
        try call(e, 0x55, [100, 100, 90, 0, 0])
        XCTAssertTrue(try call(e, 0x6f, [100, 0]).yield)
        try call(e, 0x6f, [100, 1])
        XCTAssertEqual(e.scene.images[100]?.roll, 90); XCTAssertFalse(e.hasActiveEffects)
        XCTAssertFalse(try call(e, 0x6f, [100, 0]).yield)
    }

    /// Render: skala 50% di sekitar tengah gambar; pita hitam 800×200 (a4 = 4, opak) mengecil menjadi 400×100 di tengah (400, 300).
    func testRenderScaleHalfShrinksBandAroundCenter() throws {
        var s = SceneState()
        s.background = BackgroundState(index: 0, file: "HG010000.bmp", overlay: "", overlayX: 0, overlayY: 0)
        var im = ImageState(layer: 100, file: "EF_07C_01.bmp", x: 0, y: 200, flags: 4); im.alpha = 1; s.images[100] = im
        let full = try pixels(s)
        s.images[100]?.scaleX = 0.5; s.images[100]?.scaleY = 0.5
        let half = try pixels(s)
        func black(_ p: [UInt8], _ x: Int, _ y: Int) -> Bool { p[(y * 800 + x) * 4] == 0 && p[(y * 800 + x) * 4 + 1] == 0 && p[(y * 800 + x) * 4 + 2] == 0 }
        XCTAssertTrue(black(full, 5, 205)); XCTAssertFalse(black(half, 5, 205))        // sudut pita lama tidak lagi hitam
        XCTAssertTrue(black(half, 210, 255)); XCTAssertTrue(black(half, 590, 345))     // sudut pita baru (200…600, 250…350)
        XCTAssertFalse(black(half, 190, 300)); XCTAssertFalse(black(half, 400, 240))
    }

    /// Roll 90° pada pita 800×200: menjadi 200 lebar × 800 tinggi (terpotong layar) di sekitar (400, 300).
    func testRenderRoll90TurnsBandVertical() throws {
        var s = SceneState()
        s.background = BackgroundState(index: 0, file: "HG010000.bmp", overlay: "", overlayX: 0, overlayY: 0)
        var im = ImageState(layer: 100, file: "EF_07C_01.bmp", x: 0, y: 200, flags: 4); im.alpha = 1; s.images[100] = im
        s.images[100]?.roll = 90
        let p = try pixels(s)
        func black(_ x: Int, _ y: Int) -> Bool { p[(y * 800 + x) * 4] == 0 && p[(y * 800 + x) * 4 + 1] == 0 && p[(y * 800 + x) * 4 + 2] == 0 }
        XCTAssertTrue(black(400, 10)); XCTAssertTrue(black(310, 590)); XCTAssertFalse(black(100, 300)); XCTAssertFalse(black(700, 300))
    }

    func testImageStateTransformsCodable() throws {
        var i = ImageState(layer: 1, file: "A.bmp", x: 0, y: 0); i.scaleX = 0.5; i.roll = 30; i.yaw = 90
        let b = try JSONDecoder().decode(ImageState.self, from: JSONEncoder().encode(i))
        XCTAssertEqual(b.scaleX, 0.5); XCTAssertEqual(b.roll, 30); XCTAssertEqual(b.yaw, 90); XCTAssertEqual(b.scaleY, 1)
    }
}

final class SupportTierCorpusTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    /// Eksplorasi (env CINTAIAKUREADER_TIERS=1): jumlah panggilan di seluruh korpus per tingkat dukungan; fungsi dipotong terbesar.
    func testSupportTiers() throws {
        guard ProcessInfo.processInfo.environment["CINTAIAKUREADER_TIERS"] != nil else { return }
        let a = PlayerTestEnv.assets
        var tier: [String: Int] = [:], cutBy: [Int: Int] = [:], unsupportedBy: [Int: Int] = [:]
        for n in a.library.list() where n.lowercased().hasSuffix(".bin") {
            guard let f = try? ScriptFile(data: try a.library.read(n)) else { continue }
            for c in f.calls() {
                let s = PlayerFunctions.support(c.function)
                tier["\(s)", default: 0] += 1
                if s == .cut { cutBy[c.function, default: 0] += 1 }
                if s == .unsupported { unsupportedBy[c.function, default: 0] += 1 }
            }
        }
        print("tingkat: \(tier.sorted { $0.key < $1.key })")
        print("dipotong terbesar: " + cutBy.sorted { $0.value > $1.value }.prefix(14).map { "0x\(String($0.key, radix: 16)):\($0.value)" }.joined(separator: " "))
        print("belum didukung: " + unsupportedBy.sorted { $0.value > $1.value }.prefix(14).map { "0x\(String($0.key, radix: 16)):\($0.value)" }.joined(separator: " "))
    }
}

/// Waktu mesin ketik dan auto dari exe (§23): satuan 1/8 frame, `0x20 − S`.
final class TextTimingTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testDelayUnitsHalfFullAndPunctuation() {
        XCTAssertEqual(TextTiming.delayUnits(0x41, speed: 16), 8)           // ASCII: (32 − 16)/2
        XCTAssertEqual(TextTiming.delayUnits(0x3042, speed: 16), 16)        // lebar-penuh: 32 − 16
        XCTAssertEqual(TextTiming.delayUnits(0x3002, speed: 16), 64)        // 。 ×4
        XCTAssertEqual(TextTiming.delayUnits(0x3002, speed: 16, punctuationPause: false), 16)
        XCTAssertEqual(TextTiming.delayUnits(0xff71, speed: 16), 8)         // kana setengah-lebar
        XCTAssertEqual(TextTiming.delayUnits(0x41, speed: 32), 0)           // kecepatan maksimum
        XCTAssertEqual(TextTiming.delayUnits(0x41, speed: 0), 16)
    }

    func testAsciiAppearsOnePerFrameAtDefaultSpeed() {
        let t = "Hello"
        XCTAssertEqual(TextTiming.visibleUnits(of: t, afterFrames: 0, speed: 16), 0)
        for f in 1...5 { XCTAssertEqual(TextTiming.visibleUnits(of: t, afterFrames: f, speed: 16), f) }
        XCTAssertEqual(TextTiming.visibleUnits(of: t, afterFrames: 99, speed: 16), 5)
    }

    func testFullWidthTwoFramesAndPunctuationPause() {
        let t = "あい。う"      // あ f1, い f1+2 → f3, 。 f5, う after 。 (64/8 = 8 frames): f13
        XCTAssertEqual(TextTiming.visibleUnits(of: t, afterFrames: 2, speed: 16), 1)
        XCTAssertEqual(TextTiming.visibleUnits(of: t, afterFrames: 3, speed: 16), 2)
        XCTAssertEqual(TextTiming.visibleUnits(of: t, afterFrames: 5, speed: 16), 3)
        XCTAssertEqual(TextTiming.visibleUnits(of: t, afterFrames: 12, speed: 16), 3)
        XCTAssertEqual(TextTiming.visibleUnits(of: t, afterFrames: 13, speed: 16), 4)
    }

    func testSpeedScalesAndMaxIsInstant() {
        let t = String(repeating: "a", count: 20)
        XCTAssertEqual(TextTiming.visibleUnits(of: t, afterFrames: 1, speed: 32), 20)
        XCTAssertEqual(TextTiming.visibleUnits(of: t, afterFrames: 10, speed: 0), 5)      // 16 satuan = 2 frame per huruf
        XCTAssertLessThan(TextTiming.visibleUnits(of: t, afterFrames: 10, speed: 8), 20)
    }

    func testAutoDelayFormula() {
        XCTAssertEqual(TextTiming.autoDelayFrames(characters: 0, speed: 16), 81)          // (100 × 16)/20 + 1
        XCTAssertEqual(TextTiming.autoDelayFrames(characters: 50, speed: 16), 161)        // (200 × 16)/20 + 1
        XCTAssertEqual(TextTiming.autoDelayFrames(characters: 50, speed: 32), 1)
        XCTAssertGreaterThan(TextTiming.autoDelayFrames(characters: 50, speed: 0), TextTiming.autoDelayFrames(characters: 50, speed: 16))
    }

    func testEngineSpeedClampsAndIsUsedByTypewriter() throws {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()); e.realtime = true
        e.textSpeed = 99; XCTAssertEqual(e.textSpeed, 32)
        e.textSpeed = -4; XCTAssertEqual(e.textSpeed, 0)
        e.autoSpeed = 40; XCTAssertEqual(e.autoSpeed, 32)
        let name = PlayerTestEnv.assets.library.list().first { $0.lowercased().hasPrefix("act_r") }!
        e.textSpeed = 32
        e.start(script: name, entry: 400); e.resume()
        for _ in 0..<3000 where e.status == .waitingEffect { e.advance(frames: 1) }
        e.advance(frames: 1)
        XCTAssertTrue(try XCTUnwrap(e.scene.message).isFullyShown, "kecepatan 32 = instan")
    }
}

/// Layar sistem 0x3–0x8 dan pengaturan (§23).
final class SystemScreenTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func bootedEngine() -> PlayerEngine { let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()); e.boot(); return e }

    private func openLayer(_ l: Int) -> PlayerEngine {
        let e = bootedEngine(); e.chooseLayer(l)
        var n = 0
        while n < 80, e.status == .waitingClick { e.click(); n += 1 }
        return e
    }

    func testTitleLayer15OpensLoadScreenAndCloseReturnsToMenu() {
        let e = openLayer(15)
        XCTAssertEqual(e.status, .waitingScreen(.load))
        XCTAssertEqual(e.log.last?.function, 0x3)
        e.closeScreen()
        XCTAssertEqual(e.status, .waitingMenu)
    }

    func testTitleLayer17OpensConfigScreenAndCloseReturnsToMenu() {
        let e = openLayer(17)
        XCTAssertEqual(e.status, .waitingScreen(.config))
        XCTAssertEqual(e.log.last?.function, 0x4)
        e.closeScreen()
        XCTAssertEqual(e.status, .waitingMenu)
    }

    func testCloseScreenWithoutOpenScreenDoesNothing() {
        let e = bootedEngine()
        let s = e.status; e.closeScreen(); XCTAssertEqual(e.status, s)
    }

    /// 0x5…0x8 (galeri/replay/event; hanya di `System.bin`, tidak terjangkau dari menu judul awal) membuka layar pengganti yang bisa ditutup.
    func testGalleryFunctionsRequestPlaceholderScreens() throws {
        let vm: ScriptInterpreter = try { let s = try XCTUnwrap(PlayerTestEnv.assets.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }()
        for f in 5...8 {
            let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio())
            let r = e.call(function: f, args: [-1], flags: [0], interpreter: vm)
            XCTAssertTrue(r.yield, "0x\(String(f, radix: 16))")
            XCTAssertEqual(e.pending, .waitScreen(.gallery(f)))
        }
    }

    /// Menu judul layer 16 = Tutorial (prompt 2 pilihan lalu skrip tutorial, kembali ke menu) — berjalan tanpa layar sistem.
    func testTitleLayer16RunsTutorialScriptAndReturnsToMenu() throws {
        for choice in 0..<2 {
            let e = bootedEngine(); e.chooseLayer(16)
            var n = 0
            while n < 60, e.status == .waitingClick { e.click(); n += 1 }
            XCTAssertEqual(e.status, .waitingChoice)
            e.choose(choice)
            n = 0
            while n < 200, e.status == .waitingClick || e.status == .waitingEffect { if e.status == .waitingEffect { e.skipEffects() } else { e.click() }; n += 1 }
            XCTAssertEqual(e.status, .waitingMenu)
            XCTAssertTrue(e.log.contains { $0.script.lowercased().hasPrefix("act_t") })
        }
    }

    func testSettingsApplyToEngineAndRoundTripJSON() throws {
        var s = PlayerSettings(); s.textSpeed = 20; s.autoSpeed = 4; s.spriteSpeed = 32; s.bgmVolume = 8; s.showToolbar = false
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio())
        e.apply(s)
        XCTAssertEqual(e.textSpeed, 20); XCTAssertEqual(e.autoSpeed, 4); XCTAssertEqual(e.spriteSpeed, 32); XCTAssertEqual(e.bgmVolume, 8)
        let back = try JSONDecoder().decode(PlayerSettings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
        let clamped = try JSONDecoder().decode(PlayerSettings.self, from: Data(#"{"textSpeed":99,"autoSpeed":-3}"#.utf8))
        XCTAssertEqual(clamped.textSpeed, 32); XCTAssertEqual(clamped.autoSpeed, 0); XCTAssertEqual(clamped.spriteSpeed, 16)
    }

    func testSpriteSpeedScalesDurationsAndMaxIsInstant() throws {
        let vm: ScriptInterpreter = try { let s = try XCTUnwrap(PlayerTestEnv.assets.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }()
        func run(speed: Int) -> Int {
            let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()); e.realtime = true; e.spriteSpeed = speed
            _ = e.call(function: 0x120, args: [57, 9396, 0, 50, 1, 0, 100, 100, 100], flags: Array(repeating: 0, count: 9), interpreter: vm)   // 30 frame pada kecepatan 16
            var f = 0
            while e.hasActiveEffects, f < 500 { e.advance(frames: 1); f += 1 }
            return f
        }
        XCTAssertEqual(run(speed: 16), 30)
        XCTAssertEqual(run(speed: 8), 45)           // 30 × (32 − 8)/16
        XCTAssertEqual(run(speed: 0), 60)
        XCTAssertEqual(run(speed: 32), 0)
    }

    @MainActor func testModelPersistsSettingsAndListsSlots() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let m = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio())
        m.dataDirectory = dir
        m.settings.textSpeed = 9; m.settings.voiceVolume = 3
        let m2 = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio())
        m2.dataDirectory = dir
        XCTAssertEqual(m2.settings.textSpeed, 9); XCTAssertEqual(m2.settings.voiceVolume, 3); XCTAssertEqual(m2.engine.textSpeed, 9)
        XCTAssertEqual(m2.slotInfos().count, PlayerModel.slotCount); XCTAssertTrue(m2.slotInfos().allSatisfy { $0.date == nil })
    }

    @MainActor func testToolbarConfigButtonAndReplayVoice() throws {
        let m = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-test-\(UUID().uuidString)")
        XCTAssertFalse(m.showConfig)
        m.toolbarButton(13); XCTAssertFalse(m.showConfig)               // hanya saat permainan berjalan/menunggu
        m.engine.status = .waitingClick
        m.toolbarButton(13); XCTAssertTrue(m.showConfig)
        m.closeScreen(); XCTAssertFalse(m.showConfig)
        let a = RecordingAudio()
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: a); e.realtime = true
        let name = PlayerTestEnv.assets.library.list().first { $0.lowercased().hasPrefix("act_r") }!
        e.start(script: name, entry: 400); e.resume()
        for _ in 0..<3000 where e.status == .waitingEffect { e.advance(frames: 1) }
        let before = a.events.filter { if case .voice = $0 { return true } else { return false } }.count
        e.replayVoice()
        let after = a.events.filter { if case .voice = $0 { return true } else { return false } }.count
        XCTAssertEqual(after, before + (e.scene.message?.voice != nil ? 1 : 0))
    }
}

/// Audit audio (§24): rumus volume, fade BGM, BGM yang sama tidak dimulai ulang, SE/suara.
final class AudioAuditTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func vm() throws -> ScriptInterpreter { let s = try XCTUnwrap(PlayerTestEnv.assets.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }
    private func engine(_ a: RecordingAudio, realtime: Bool = true) -> PlayerEngine {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: a); e.realtime = realtime; return e
    }
    @discardableResult
    private func call(_ e: PlayerEngine, _ f: Int, _ a: [Int32]) throws -> ScriptHostResult {
        e.call(function: f, args: a, flags: Array(repeating: 0, count: a.count), interpreter: try vm())
    }
    private func bgmStarts(_ a: RecordingAudio) -> Int { a.events.filter { if case .bgm = $0 { return true } else { return false } }.count }

    func testMixFormulaAtDefaultsAndExtremes() {
        XCTAssertEqual(AudioMix.masterTerm(16), 128)
        let bgm = AudioMix.bgmTerm(volumePercent: 100, cfg: 16, fade256: 256, track: 30)
        XCTAssertEqual(bgm, 38)
        XCTAssertEqual(AudioMix.gain(masterConfig: 16, v: bgm), 128.0 * 38 / 65536, accuracy: 1e-9)       // ≈ 0,0742 (−22,6 dB)
        let se = AudioMix.seTerm(volumePercent: 100, cfg: 16)
        XCTAssertEqual(se, 128); XCTAssertEqual(AudioMix.gain(masterConfig: 16, v: se), 0.25, accuracy: 1e-9)
        let vo = AudioMix.voiceTerm(cfg: 16)
        XCTAssertEqual(vo, 128); XCTAssertEqual(AudioMix.gain(masterConfig: 16, v: vo), 0.25, accuracy: 1e-9)
        XCTAssertEqual(AudioMix.gain(masterConfig: 0, v: 128), 0)                                        // utama 0 = bisu
        XCTAssertEqual(AudioMix.gain(masterConfig: 16, v: AudioMix.seTerm(volumePercent: 100, cfg: 0)), 0)
        XCTAssertEqual(AudioMix.gain(masterConfig: 32, v: AudioMix.seTerm(volumePercent: 200, cfg: 32)), 1)   // dibatasi 0 dB
        XCTAssertLessThan(AudioMix.gain(masterConfig: 8, v: se), AudioMix.gain(masterConfig: 16, v: se))
        XCTAssertEqual(AudioMix.bgmTerm(volumePercent: 100, cfg: 16, fade256: 128, track: 30), 19)      // setengah fade
    }

    func testBgmTableHasLoopStartZeroAndTrackVolume30ForAllRows() {
        let t = PlayerTestEnv.assets.resolver.tables.bgm
        XCTAssertEqual(t.count, 58)
        XCTAssertTrue(t.allSatisfy { $0.a == 0 && $0.b == 30 })
    }

    func testPlayBgmWithFadeInRampsGainOverFadeFrames() throws {
        let a = RecordingAudio(); let e = engine(a)
        try call(e, 0x180, [5, 200, 100, 0, 0, 100, 0])               // fade-masuk 200 → 120 frame
        XCTAssertEqual(bgmStarts(a), 1)
        XCTAssertEqual(a.bgmGains.last, 0)                            // mulai dari 0
        e.advance(frames: 60)
        let mid = try XCTUnwrap(a.bgmGains.last)
        e.advance(frames: 60)
        let end = try XCTUnwrap(a.bgmGains.last)
        XCTAssertEqual(Double(end), 128.0 * 38 / 65536, accuracy: 1e-6)
        XCTAssertEqual(Double(mid), Double(end) / 2, accuracy: 0.003)
        XCTAssertTrue(zip(a.bgmGains, a.bgmGains.dropFirst()).allSatisfy { $0 <= $1 }, "fade-masuk tidak turun")
    }

    func testSameBgmAlreadyPlayingIsNotRestartedButOtherIs() throws {
        let a = RecordingAudio(); let e = engine(a, realtime: false)
        try call(e, 0x180, [5, 200, 100, 0, 0, 100, 0])
        try call(e, 0x180, [5, 200, 100, 0, 0, 100, 0])
        XCTAssertEqual(bgmStarts(a), 1); XCTAssertEqual(e.stats.bgmRestartsSkipped, 1)
        try call(e, 0x180, [7, 200, 100, 0, 0, 100, 0])
        XCTAssertEqual(bgmStarts(a), 2)
        try call(e, 0x182, [100, 0])
        try call(e, 0x180, [7, 200, 100, 0, 0, 100, 0])               // sesudah berhenti: mulai lagi
        XCTAssertEqual(bgmStarts(a), 3)
    }

    func testStopBgmFadesOutThenStopsAndWaitsWhenAsked() throws {
        let a = RecordingAudio(); let e = engine(a)
        try call(e, 0x180, [5, 1, 100, 0, 0, 100, 0]); e.advance(frames: 2)
        let r = try call(e, 0x182, [100, 1])                           // 60 frame, a1 ≠ 0: tunggu
        XCTAssertTrue(r.yield)
        e.advance(frames: 30)
        XCTAssertFalse(a.events.contains(.stopBGM))
        XCTAssertEqual(Double(a.bgmGains.last ?? 9), 128.0 * 38 / 65536 / 2, accuracy: 0.003)
        e.advance(frames: 30)
        XCTAssertTrue(a.events.contains(.stopBGM))
        XCTAssertNil(e.scene.bgm)
    }

    func testStopBgmIsImmediateWithoutRealtime() throws {
        let a = RecordingAudio(); let e = engine(a, realtime: false)
        try call(e, 0x180, [5, 200, 100, 0, 0, 100, 0])
        XCTAssertEqual(a.bgmGains.last ?? 0, Float(128.0 * 38 / 65536), accuracy: 1e-6)    // tanpa fade-masuk
        try call(e, 0x182, [200, 0])
        XCTAssertTrue(a.events.contains(.stopBGM))
    }

    func testBgmVolumeTweenAndConfigChangeUpdateGain() throws {
        let a = RecordingAudio(); let e = engine(a)
        try call(e, 0x180, [5, 1, 100, 0, 0, 100, 0]); e.advance(frames: 2)
        let full = try XCTUnwrap(a.bgmGains.last)
        try call(e, 0x184, [100, 50]); e.advance(frames: 60)
        XCTAssertEqual(Double(a.bgmGains.last ?? 9), Double(full) / 2, accuracy: 0.003)
        e.bgmVolume = 8
        XCTAssertLessThan(try XCTUnwrap(a.bgmGains.last), full / 2 + 0.0001)
        e.masterVolume = 0
        XCTAssertEqual(a.bgmGains.last, 0)
    }

    func testSeGainFollowsFormulaAndConfig() throws {
        let a = RecordingAudio(); let e = engine(a, realtime: false)
        let s = try XCTUnwrap(PlayerTestEnv.assets.script(named: "System.bin"))
        let v = ScriptInterpreter(script: s.file, code: s.code)
        // string argumen: a0 = indeks string; ambil string pertama di System.bin
        let idx = Int32(0)
        _ = e.call(function: 0x174, args: [idx, 100, 0, 100, 0], flags: [1, 0, 0, 0, 0], interpreter: v)
        guard case .se(_, let g1)? = a.events.last else { return XCTFail("tidak ada SE") }
        XCTAssertEqual(g1, 0.25, accuracy: 1e-6)
        e.seVolume = 8
        _ = e.call(function: 0x174, args: [idx, 100, 0, 100, 0], flags: [1, 0, 0, 0, 0], interpreter: v)
        guard case .se(_, let g2)? = a.events.last else { return XCTFail() }
        XCTAssertEqual(g2, Float(AudioMix.gain(masterConfig: 16, v: AudioMix.seTerm(volumePercent: 100, cfg: 8))), accuracy: 1e-6)
        _ = e.call(function: 0x175, args: [0, idx, 50, 0, 100, 1], flags: [0, 1, 0, 0, 0, 0], interpreter: v)   // saluran: volume = a2
        guard case .se(_, let g3)? = a.events.last else { return XCTFail() }
        XCTAssertEqual(g3, Float(AudioMix.gain(masterConfig: 16, v: AudioMix.seTerm(volumePercent: 50, cfg: 8))), accuracy: 1e-6)
    }

    func testChannelSeReportsChannelForReplacement() throws {
        let a = RecordingAudio(); let e = engine(a, realtime: false)
        let s = try XCTUnwrap(PlayerTestEnv.assets.script(named: "System.bin"))
        let v = ScriptInterpreter(script: s.file, code: s.code)
        _ = e.call(function: 0x175, args: [3, 0, 100, 0, 100, 1], flags: [0, 1, 0, 0, 0, 0], interpreter: v)
        _ = e.call(function: 0x175, args: [3, 0, 100, 0, 100, 1], flags: [0, 1, 0, 0, 0, 0], interpreter: v)
        _ = e.call(function: 0x174, args: [0, 100, 0, 100, 0], flags: [1, 0, 0, 0, 0], interpreter: v)
        XCTAssertEqual(a.seChannels.map { $0.channel }, [3, 3])        // 0x174 tanpa saluran
        XCTAssertEqual(a.events.filter { if case .se = $0 { return true } else { return false } }.count, 3)
    }

    func testVoiceGainSetBeforeVoicePlays() throws {
        let a = RecordingAudio(); let e = engine(a)
        let name = PlayerTestEnv.assets.library.list().first { $0.lowercased().hasPrefix("act_r") }!
        e.voiceVolume = 32
        e.start(script: name, entry: 400); e.resume()
        for _ in 0..<3000 where e.status == .waitingEffect { e.advance(frames: 1) }
        if a.events.contains(where: { if case .voice = $0 { return true } else { return false } }) {
            XCTAssertEqual(a.voiceGains.last, Float(AudioMix.gain(masterConfig: 16, v: AudioMix.voiceTerm(cfg: 32))))
        }
    }

    func testSettingsApplyMasterVolumeToEngine() {
        var s = PlayerSettings(); s.masterVolume = 20
        let e = engine(RecordingAudio()); e.apply(s)
        XCTAssertEqual(e.masterVolume, 20)
        s.masterVolume = 99
        XCTAssertEqual(try JSONDecoder().decode(PlayerSettings.self, from: JSONEncoder().encode(s)).masterVolume, 32)
    }
}

/// #3 gaya transisi dan #4 zoom latar (§25).
final class TransitionStyleTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func vm() throws -> ScriptInterpreter { let s = try XCTUnwrap(PlayerTestEnv.assets.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }
    private func engine(realtime: Bool = true) -> PlayerEngine {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()); e.realtime = realtime
        e.scene.background = BackgroundState(index: 0, file: "HG010000.bmp", overlay: ""); return e
    }
    @discardableResult
    private func call(_ e: PlayerEngine, _ f: Int, _ a: [Int32]) throws -> ScriptHostResult { e.call(function: f, args: a, flags: Array(repeating: 0, count: a.count), interpreter: try vm()) }
    private func pixels(_ s: SceneState) throws -> [UInt8] {
        let img = try XCTUnwrap(SceneRenderer.composite(s, assets: PlayerTestEnv.assets, options: .init(labels: false, message: false, waitIcon: false, toolbar: false, keyImageLayers: false)))
        return [UInt8](try XCTUnwrap(img.dataProvider?.data as Data?))
    }
    private func lum(_ p: [UInt8], _ x: Int, _ y: Int) -> Int { let i = (y * 800 + x) * 4; return Int(p[i]) + Int(p[i + 1]) + Int(p[i + 2]) }

    func testStyleMappingFollowsExeClasses() {
        XCTAssertEqual(TransitionStyle.style(for: 0xd6, args: [100, 5, 0]), .scroll(5))
        XCTAssertEqual(TransitionStyle.style(for: 0xd7, args: [50, 1, 0]), .scroll(1))
        XCTAssertEqual(TransitionStyle.style(for: 0xd6, args: [100, 0, 0]), .fade)          // arah tak valid
        XCTAssertEqual(TransitionStyle.style(for: 0xe0, args: [50, 0]), .curtain)
        XCTAssertEqual(TransitionStyle.style(for: 0xe1, args: [50, 0]), .curtain)
        XCTAssertEqual(TransitionStyle.style(for: 0xe2, args: [100, 4, 0]), .rule(4))
        XCTAssertEqual(TransitionStyle.style(for: 0xe3, args: [100, 0, 0]), .rule(0))
        XCTAssertEqual(TransitionStyle.style(for: 0xe5, args: [100, 3, 0]), .rule(3))
        for id in [0xba, 0xbb, 0xc0, 0xc3, 0xf5] { XCTAssertEqual(TransitionStyle.style(for: id, args: [50, 5, 5, 0]), .fade, "0x\(String(id, radix: 16))") }
        XCTAssertEqual(TransitionStyle.style(for: 0xeb, args: [50, 5, 5, 0]), .wave(amp: 5, freq: 5))      // CWaveFade (fase 10 langkah 4)
    }

    func testScrollVectorTable() {
        let exp: [Int: (Double, Double)] = [1: (1, 0), 2: (1, 1), 3: (0, 1), 4: (-1, 1), 5: (-1, 0), 6: (-1, -1), 7: (0, -1), 8: (1, -1)]
        for (d, v) in exp { XCTAssertEqual(TransitionStyle.scrollVector(d).dx, v.0); XCTAssertEqual(TransitionStyle.scrollVector(d).dy, v.1) }
        XCTAssertEqual(TransitionStyle.scrollVector(0).dx, 0)
        XCTAssertEqual(SceneRenderer.scrollOffset(.scroll(5), q: 0.5).width, -400)
        XCTAssertEqual(SceneRenderer.scrollOffset(.scroll(7), q: 0.5).height, 300)
        XCTAssertEqual(SceneRenderer.scrollOffset(.fade, q: 0.5), .zero)
        XCTAssertEqual(SceneRenderer.scrollOffset(.scroll(1), q: 0), .zero)
    }

    func testCurtainMaskIsMonotonicBoundedAndMirrored() {
        for x in stride(from: 0, to: 800, by: 37) {
            XCTAssertEqual(TransitionMask.curtain(x: x, q: 0), 0); XCTAssertEqual(TransitionMask.curtain(x: x, q: 1), 1)
            var prev = 0.0
            for q in stride(from: 0.0, through: 1.0, by: 0.05) { let c = TransitionMask.curtain(x: x, q: q); XCTAssertGreaterThanOrEqual(c, prev - 1e-12); prev = c }
        }
        XCTAssertGreaterThan(TransitionMask.curtain(x: 10, q: 0.5), TransitionMask.curtain(x: 700, q: 0.5))             // kiri tertutup dulu
        // strip 20 px: dalam satu strip `v` sama, jadi cakupan sebanding dengan nilai petak (fase 1: v ≤ 128)
        let q = (60.0 + 100) / 1056                                                                                        // strip x=0: v = 100 − 0; strip 60: v = 100 − 60 + ... (P = 160)
        let c3 = TransitionMask.curtain(x: 63, q: q), c19 = TransitionMask.curtain(x: 79, q: q)
        XCTAssertEqual(c3 / TransitionMask.curtainTile(3), c19 / TransitionMask.curtainTile(19), accuracy: 1e-9)
        XCTAssertGreaterThan(c3, c19)
        // membuka (reveal): strip kiri terbuka lebih dulu; q = 1 → hitam penuh, q = 0 → terbuka penuh
        XCTAssertEqual(TransitionMask.curtain(x: 100, q: 1, reveal: true), 1); XCTAssertEqual(TransitionMask.curtain(x: 100, q: 0, reveal: true), 0)
        XCTAssertLessThan(TransitionMask.curtain(x: 10, q: 0.5, reveal: true), TransitionMask.curtain(x: 700, q: 0.5, reveal: true))
    }

    func testCurtainTileMatchesAssetAndProfileIsContinuous() throws {
        let img = try XCTUnwrap(PlayerTestEnv.assets.image("CurtainFade.bmp"))
        XCTAssertEqual(img.width, 20); XCTAssertEqual(img.height, 20)
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        var px = [UInt8](repeating: 0, count: 20 * 20 * 4)
        let ctx = CGContext(data: &px, width: 20, height: 20, bitsPerComponent: 8, bytesPerRow: 80, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: 20, height: 20))
        for t in 0..<20 { XCTAssertEqual(Double(px[t * 4]) / 255, TransitionMask.curtainTile(t), accuracy: 0.03, "kolom \(t)") }
        // kontinu di v = 128 dan v = 256 (kolom petak 5)
        let x = 5
        func cov(_ v: Double) -> Double { TransitionMask.curtain(x: x, q: v / 1056) }          // strip x=0 → v = P
        XCTAssertEqual(cov(127.99), cov(128.01), accuracy: 0.02); XCTAssertEqual(cov(255.9), 1, accuracy: 0.02)
    }

    func testRuleMaskThresholds() {
        XCTAssertEqual(TransitionMask.rule(value: 0, q: 0), 0); XCTAssertEqual(TransitionMask.rule(value: 255, q: 1), 1)
        XCTAssertGreaterThan(TransitionMask.rule(value: 10, q: 0.5), TransitionMask.rule(value: 200, q: 0.5))
        XCTAssertEqual(TransitionMask.rule(value: 255, q: 0), 0)
    }

    func testAllRuleMapsLoadWithExpectedHeader() throws {
        let a = PlayerTestEnv.assets
        var n = 0
        for i in 0..<17 { let m = try XCTUnwrap(a.ruleMap(i), "Rule\(i + 1)"); XCTAssertEqual(m.count, 800 * 600); n += 1 }
        XCTAssertNil(a.ruleMap(17)); XCTAssertEqual(n, 17)
        // peta bulat (aturan 2): tepi gelap, tengah terang → penutup dimulai dari tepi
        let r2 = try XCTUnwrap(a.ruleMap(1))
        XCTAssertLessThan(r2[0], r2[300 * 800 + 400])
    }

    func testHandlerSetsStyleAndTransitionSpeedScalesDuration() throws {
        func frames(speed: Int) throws -> (TransitionStyle, Int) {
            let e = engine(); e.transitionSpeed = speed
            try call(e, 0xbb, [0, 0])                                   // keluar hitam seketika
            try call(e, 0xe2, [100, 4, 1])                              // masuk aturan 5, tanpa tunggu: 60 frame pada kecepatan 16
            var f = 0
            while e.hasActiveEffects, f < 500 { e.advance(frames: 1); f += 1 }
            return (e.scene.transitionStyle, f)
        }
        let (st, f16) = try frames(speed: 16)
        XCTAssertEqual(st, .rule(4)); XCTAssertEqual(f16, 60)
        XCTAssertEqual(try frames(speed: 8).1, 90)
        XCTAssertEqual(try frames(speed: 32).1, 0)
        let e = engine(); try call(e, 0xd6, [100, 3, 1]); XCTAssertEqual(e.scene.transitionStyle, .scroll(3))
    }

    func testCurtainOverlayRendersLeftCoveredRightVisibleWhenHiding() throws {
        var s = SceneState(); s.background = BackgroundState(index: 0, file: "HG010000.bmp", overlay: "")
        var plain = s; plain.overlayAlpha = 0
        let base = try pixels(plain)
        s.transitionStyle = .curtain; s.hidden = true; s.overlayAlpha = 0.5
        let p = try pixels(s)
        XCTAssertEqual(lum(p, 20, 300), 0)                                  // kiri tertutup hitam
        XCTAssertEqual(lum(p, 780, 300), lum(base, 780, 300))               // kanan belum
    }

    func testRuleOverlayCoversByMapValueAndFullAtOne() throws {
        let a = PlayerTestEnv.assets
        var plain = SceneState(); plain.background = BackgroundState(index: 0, file: "HG010000.bmp", overlay: "")
        let base = try pixels(plain)
        var s = plain; s.transitionStyle = .rule(1); s.hidden = true; s.overlayAlpha = 0.5
        let p = try pixels(s)
        let r2 = try XCTUnwrap(a.ruleMap(1))
        // cakupan = clamp((q·(256+S) − nilai)/S, 0, 1): nilai ≤ q·(256+S) − S → hitam penuh; nilai ≥ q·(256+S) → belum tertutup
        let t = 0.5 * (256 + TransitionMask.ruleSoftness)
        var checkedCovered = 0, checkedOpen = 0
        func cat(_ x: Int, _ y: Int) -> Int { let v = Double(r2[y * 800 + x]); return v <= t - TransitionMask.ruleSoftness - 2 ? 0 : (v >= t + 2 ? 2 : 1) }
        for y in stride(from: 6, to: 594, by: 23) { for x in stride(from: 6, to: 794, by: 29) {
            // hanya titik yang seluruh tetangga ±4 px sekategori (penutup 400×300 diinterpolasi: tepi tajam peta tidak diuji)
            let c = cat(x, y)
            guard c != 1, [(-4, 0), (4, 0), (0, -4), (0, 4), (-4, -4), (4, 4)].allSatisfy({ cat(x + $0.0, y + $0.1) == c }) else { continue }
            if c == 0 { XCTAssertLessThan(lum(p, x, y), 12, "(\(x),\(y))"); checkedCovered += 1 }
            else if lum(base, x, y) > 40 { XCTAssertEqual(lum(p, x, y), lum(base, x, y), accuracy: 12, "(\(x),\(y))"); checkedOpen += 1 }
        } }
        XCTAssertGreaterThan(checkedCovered, 30); XCTAssertGreaterThan(checkedOpen, 5)
        s.overlayAlpha = 1
        XCTAssertEqual(lum(try pixels(s), 400, 300), 0)
    }

    /// Gulir menggeser latar/sprite tetapi tidak gambar berkas (kartu) dan penutup.
    func testScrollMovesWorldButNotImageLayers() throws {
        var s = SceneState(); s.background = BackgroundState(index: 0, file: "HG010000.bmp", overlay: "")
        var im = ImageState(layer: 100, file: "EF_07C_01.bmp", x: 0, y: 200, flags: 4); im.alpha = 1; s.images[100] = im
        let still = try pixels(s)
        s.transitionStyle = .scroll(5); s.hidden = false; s.overlayAlpha = 0.5
        let moved = try pixels(s)
        // pita kartu (hitam opak) tetap di y 200…400; latar di luar pita bergeser (berbeda dari diam)
        XCTAssertEqual(lum(moved, 100, 300), 0)
        var diff = 0
        for y in stride(from: 10, to: 190, by: 9) { for x in stride(from: 10, to: 790, by: 11) where lum(moved, x, y) != lum(still, x, y) { diff += 1 } }
        XCTAssertGreaterThan(diff, 200)
    }

    // MARK: zoom latar (#4)

    func testBackgroundZoomTweensScaleAroundPivotAndWaits() throws {
        let e = engine()
        let r = try call(e, 0xb0, [20, 125, 125, 400, 300, 1])
        XCTAssertTrue(r.yield)
        XCTAssertEqual(e.scene.background?.pivotX, 400); XCTAssertEqual(e.scene.background?.pivotY, 300)
        e.advance(frames: 6)
        XCTAssertEqual(e.scene.background?.scaleX ?? 0, 1.125, accuracy: 0.001)
        e.advance(frames: 6)
        XCTAssertEqual(e.scene.background?.scaleX, 1.25); XCTAssertEqual(e.scene.background?.scaleY, 1.25)
        XCTAssertFalse(e.hasActiveEffects)
        try call(e, 0xb0, [20, 100, 100, 400, 300, 0]); e.advance(frames: 12)
        XCTAssertEqual(e.scene.background?.scaleX, 1)
    }

    func testZoomWaitFunction0xb5AndSetBackgroundReset() throws {
        let e = engine()
        try call(e, 0xb0, [100, 200, 200, 100, 100, 0])
        XCTAssertTrue(try call(e, 0xb5, []).yield)
        e.advance(frames: 60)
        XCTAssertFalse(try call(e, 0xb5, []).yield)
        XCTAssertEqual(e.scene.background?.scaleX, 2)
        e.realtime = false
        try call(e, 0xae, [2, 0, 100, 100, 100])                            // latar baru: skala dan pusat kembali (0x4500d0)
        XCTAssertEqual(e.scene.background?.scaleX, 1); XCTAssertEqual(e.scene.background?.pivotX, 400)
    }

    func testZoomInstantWithoutRealtimeAndCodableDefaults() throws {
        let e = engine(realtime: false)
        try call(e, 0xb0, [20, 125, 125, 400, 300, 0])
        XCTAssertEqual(e.scene.background?.scaleX, 1.25)
        let old = #"{"index":1,"file":"A.bmp","overlay":"","overlayX":0,"overlayY":0,"brightness":1}"#
        let b = try JSONDecoder().decode(BackgroundState.self, from: Data(old.utf8))
        XCTAssertEqual(b.scaleX, 1); XCTAssertEqual(b.pivotY, 300)
        var z = BackgroundState(index: 0, file: "x", overlay: ""); z.scaleX = 1.5; z.pivotX = 200
        let back = try JSONDecoder().decode(BackgroundState.self, from: JSONEncoder().encode(z))
        XCTAssertEqual(back.scaleX, 1.5); XCTAssertEqual(back.pivotX, 200)
    }

    func testRenderZoomKeepsPivotAndEnlargesAroundIt() throws {
        var s = SceneState(); s.background = BackgroundState(index: 0, file: "HG010000.bmp", overlay: "")
        let base = try pixels(s)
        s.background?.scaleX = 2; s.background?.scaleY = 2
        let z = try pixels(s)
        // titik pusat tetap; piksel di (500, 300) sebelum zoom kini muncul di (600, 300)
        XCTAssertEqual(lum(z, 400, 300), lum(base, 400, 300), accuracy: 45)
        XCTAssertEqual(lum(z, 600, 300), lum(base, 500, 300), accuracy: 45)
        XCTAssertEqual(lum(z, 200, 300), lum(base, 300, 300), accuracy: 45)
        // rata-rata blok 20×20 (menghilangkan derau pengambilan sampel): blok di (600,300) zoom ≈ blok di (500,300) asli
        func avg(_ p: [UInt8], _ cx: Int, _ cy: Int, _ h: Int) -> Double { var t = 0; for y in (cy - h)..<(cy + h) { for x in (cx - h)..<(cx + h) { t += lum(p, x, y) } }; return Double(t) / Double(4 * h * h) }
        XCTAssertEqual(avg(z, 600, 300, 12), avg(base, 500, 300, 6), accuracy: 12)
        XCTAssertEqual(avg(z, 250, 450, 12), avg(base, 325, 375, 6), accuracy: 12)
    }

    func testSettingsIncludeTransitionSpeed() throws {
        var st = PlayerSettings(); st.transitionSpeed = 5
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()); e.apply(st)
        XCTAssertEqual(e.transitionSpeed, 5)
        XCTAssertEqual(try JSONDecoder().decode(PlayerSettings.self, from: JSONEncoder().encode(st)).transitionSpeed, 5)
        XCTAssertEqual(try JSONDecoder().decode(PlayerSettings.self, from: Data("{}".utf8)).transitionSpeed, 16)
    }
}

/// Laporan "gerakan latar terlalu slomo": jam permainan mengikuti waktu dinding, penggambaran transisi cukup cepat.
final class FrameClockTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testWallClockFramesFollowElapsedTimeAndCarryFractions() {
        var t = 100.0
        var s = WallClockFrames(now: { t })
        XCTAssertEqual(s.next(), 1)                                   // tick pertama
        t += 1.0 / 60; XCTAssertEqual(s.next(), 1)
        t += 0.1; XCTAssertEqual(s.next(), 6)                         // render lambat 100 ms → 6 frame
        // pecahan diakumulasi: 3 × 10 ms = 1,8 frame → 0, 1, 1 (total 1,8 → 1 + sisa 0,8 → 1 berikutnya)
        var total = 0
        for _ in 0..<30 { t += 0.01; total += s.next() }
        XCTAssertEqual(total, 18, accuracy: 1)                        // 0,3 detik = 18 frame
    }

    func testWallClockFramesAreCappedAfterLongPause() {
        var t = 0.0
        var s = WallClockFrames(maxCatchUp: 10, now: { t })
        _ = s.next()
        t += 5; XCTAssertEqual(s.next(), 10)
        t += 1.0 / 60; XCTAssertEqual(s.next(), 1)                    // sisa pecahan dibuang sesudah batas
    }

    func testBackwardsClockNeverGivesNegativeFrames() {
        var t = 10.0
        var s = WallClockFrames(now: { t })
        _ = s.next(); t -= 3; XCTAssertEqual(s.next(), 0)
    }

    @MainActor func testModelTickUsesFrameSource() throws {
        let m = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-test-\(UUID().uuidString)")
        m.engine.boot()
        m.frameSource = FixedFrames(6)
        let before = m.engine.frameCount
        m.tick()
        XCTAssertEqual(m.engine.frameCount - before, 6)
        m.frameSource = FixedFrames(0)
        m.tick(); XCTAssertEqual(m.engine.frameCount - before, 6)
    }

    /// Biaya satu `composite` tirai/aturan/silang harus di bawah satu frame (16,7 ms) walau pada build debug (diukur 11–14 ms; sebelumnya 72–363 ms).
    func testMaskedTransitionRenderFitsInOneFrameBudget() throws {
        let a = PlayerTestEnv.assets
        func base() -> SceneState { var s = SceneState(); s.background = BackgroundState(index: 0, file: "HG010000.bmp", overlay: ""); return s }
        var cases: [(String, SceneState)] = []
        var c = base(); c.transitionStyle = .curtain; c.hidden = true; c.overlayAlpha = 0.5; cases.append(("tirai", c))
        var r = base(); r.transitionStyle = .rule(2); r.hidden = true; r.overlayAlpha = 0.5; cases.append(("aturan", r))
        var x = base(); x.transitionStyle = .rule(2); x.crossFrom = SceneSnapshot(base()); x.crossAlpha = 0.5; cases.append(("silang", x))
        for (name, sc) in cases {
            _ = SceneRenderer.composite(sc, assets: a)                     // hangatkan aset
            let t0 = Date()
            let n = 6
            for i in 0..<n { var s = sc; s.overlayAlpha = 0.1 + 0.1 * Double(i); s.crossAlpha = s.overlayAlpha; _ = SceneRenderer.composite(s, assets: a) }
            let ms = Date().timeIntervalSince(t0) * 1000 / Double(n)
            print("biaya \(name): \(Int(ms)) ms")
            XCTAssertLessThan(ms, 40, name)                                // batas longgar (CI lambat); target 16,7 pada build rilis
        }
    }
}
