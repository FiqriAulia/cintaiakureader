import XCTest
import CintaiAkuReader
@testable import CintaiAkuReaderPlayer

/// Fase 8: efek berwaktu, transisi (adegan tersembunyi), getar, keterangan tengah-layar, bar kontrol.
final class EffectTimelineTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func vm() throws -> ScriptInterpreter { let s = try XCTUnwrap(PlayerTestEnv.assets.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }
    private func call(_ e: PlayerEngine, _ f: Int, _ a: [Int32]) throws -> ScriptHostResult {
        e.call(function: f, args: a, flags: Array(repeating: 0, count: a.count), interpreter: try vm())
    }
    private func titleEngine(realtime: Bool) -> PlayerEngine {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()); e.realtime = realtime; return e
    }
    /// Jalankan (klik otomatis; maju 1 frame saat menunggu efek) sampai CALL ke-n selesai.
    private func drive(_ e: PlayerEngine, untilCall n: Int) {
        e.stopAfterCall = n
        var guardLoops = 200_000
        while e.stats.calls < n, guardLoops > 0 {
            guardLoops -= 1
            switch e.status {
            case .waitingClick: e.click()
            case .waitingEffect: e.advance(frames: 1)
            default: e.stopAfterCall = nil; return
            }
        }
        e.stopAfterCall = nil
    }

    // MARK: satuan waktu dan tween

    func testGameFramesFormula() {
        XCTAssertEqual(gameFrames(1), 1); XCTAssertEqual(gameFrames(0), 0); XCTAssertEqual(gameFrames(50), 30)
        XCTAssertEqual(gameFrames(100), 60); XCTAssertEqual(gameFrames(300), 180); XCTAssertEqual(gameFrames(700), 420)
        XCTAssertEqual(gameFrames(0x10000 | 50), 30)       // bit tinggi = mode, bukan durasi
    }

    func testTweenInterpolatesLinearlyAndEaseInQuadratically() {
        var t = Tween(target: .overlay, from: 0, to: 1, start: 10, duration: 30)
        XCTAssertEqual(t.value(at: 10), 0); XCTAssertEqual(t.value(at: 25), 0.5, accuracy: 1e-9); XCTAssertEqual(t.value(at: 40), 1); XCTAssertEqual(t.value(at: 99), 1)
        XCTAssertFalse(t.finished(at: 39)); XCTAssertTrue(t.finished(at: 40))
        t.easeIn = true
        let inExpected: Double = 15.0 * 16.0 / 930.0
        XCTAssertEqual(t.value(at: 25), inExpected, accuracy: 1e-9, "CCounter mode 1: k(k+1)/(n(n+1))")
        XCTAssertEqual(t.value(at: 40), 1); XCTAssertEqual(t.value(at: 10), 0)
        t.easeIn = false; t.easeOut = true
        let outExpected: Double = 15.0 * 46.0 / 930.0
        XCTAssertEqual(t.value(at: 25), outExpected, accuracy: 1e-9, "CCounter mode 2: k(2n−k+1)/(n(n+1))")
        XCTAssertGreaterThan(t.value(at: 25), 0.5, "perlambatan: lebih dari separuh jalan di separuh waktu")
        XCTAssertEqual(t.value(at: 40), 1); XCTAssertEqual(t.value(at: 10), 0)
    }

    // MARK: tabel transisi

    func testTransitionTableMatchesExeScan() {
        let t = TransitionTable.table
        XCTAssertEqual(t.count, TransitionTable.list.count)
        let black = t.filter { if case .exit(let w) = $0.value.kind { return !w } else { return false } }.keys.sorted()
        let white = t.filter { if case .exit(let w) = $0.value.kind { return w } else { return false } }.keys.sorted()
        XCTAssertEqual(black, [0xbb, 0xc2, 0xc9, 0xd0, 0xd7, 0xe1, 0xe3, 0xe8, 0xea, 0xec])
        XCTAssertEqual(white, [0xbd, 0xbf, 0xc4, 0xc6, 0xcb, 0xcd, 0xd2, 0xd4, 0xd9, 0xdb, 0xde, 0xe5, 0xee])
        XCTAssertEqual(t.values.filter { $0.kind == .enter }.count, t.count - black.count - white.count)
        XCTAssertEqual(t[0xba]?.nowait, 1); XCTAssertEqual(t[0xe2]?.nowait, 2); XCTAssertEqual(t[0xe3]?.nowait, 2); XCTAssertEqual(t[0xd6]?.nowait, 2); XCTAssertNil(t[0xf5])      // `0xf1…0xf5` bukan transisi (§40)
    }

    // MARK: kondisi akhir (tanpa waktu nyata)

    func testExitBlackHidesSceneInstantlyWithoutRealtimeAndEnterRevealsIt() throws {
        let e = titleEngine(realtime: false)
        e.scene.background = BackgroundState(index: 0, file: "HG010000.bmp", overlay: "")      // exe: transisi masuk hanya menurunkan g_SceneHidden bila indeks latar ≥ 0
        _ = try call(e, 0xbb, [100, 0])
        XCTAssertTrue(e.scene.hidden); XCTAssertFalse(e.scene.hiddenWhite); XCTAssertEqual(e.scene.overlayAlpha, 1)
        _ = try call(e, 0xbd, [0, 0])                                     // keluar-putih
        XCTAssertTrue(e.scene.hiddenWhite)
        _ = try call(e, 0xba, [100, 0])
        XCTAssertFalse(e.scene.hidden); XCTAssertEqual(e.scene.overlayAlpha, 0)
        // tanpa latar (indeks −1) bendera tersembunyi tidak diturunkan
        let n = titleEngine(realtime: false)
        _ = try call(n, 0xbb, [100, 0]); _ = try call(n, 0xba, [100, 0])
        XCTAssertTrue(n.scene.hidden)
    }

    func testImageFadeFinalStatesWithoutRealtime() throws {
        let e = titleEngine(realtime: false)
        e.boot()                                   // menu judul: layer 14…19 masing-masing 0x45 lalu 0x64 (50, 3, 100)
        let l = try XCTUnwrap(e.scene.images.keys.sorted().first)
        XCTAssertEqual(e.scene.images[l]?.alpha, 1)
        _ = try call(e, 0x64, [Int32(l), 50, 3, 0, 0, 0])
        XCTAssertEqual(e.scene.images[l]?.alpha, 0)
        _ = try call(e, 0x64, [Int32(l), 50, 3, 40, 0, 0])
        XCTAssertEqual(try XCTUnwrap(e.scene.images[l]).alpha, 0.4, accuracy: 1e-9)
    }

    // MARK: alur Start dari judul

    /// Sekitar CALL 324 (`message` sesudah `0xbb [0,0]`): layar hitam, kartu (layer 100) alfa 0, jendela pesan gaya "simple" (gaya 1) di bawah; tengah layar tetap hitam polos.
    func testStartFlowAtCall324ShowsBlackScreenWithSimpleWindowAndNoCard() throws {
        let e = titleEngine(realtime: false)
        e.boot(); e.chooseLayer(14)
        XCTAssertTrue(e.runUntilCall(324))
        XCTAssertEqual(e.stats.calls, 324)
        XCTAssertEqual(e.log.last { $0.function >= 0 }?.function, 0x159)
        XCTAssertEqual(e.scene.overlayAlpha, 1); XCTAssertFalse(e.scene.hiddenWhite)
        XCTAssertEqual(e.scene.windowStyle, 1)
        XCTAssertNotNil(e.scene.message)
        XCTAssertEqual(e.scene.images[100]?.alpha ?? 0, 0)                   // kartu sudah memudar (0x64 … 0)
        let img = try XCTUnwrap(SceneRenderer.composite(e.scene, assets: PlayerTestEnv.assets, options: .init(labels: false, waitIcon: false)))
        let d = [UInt8](try XCTUnwrap(img.dataProvider?.data as Data?))
        func px(_ x: Int, _ y: Int) -> [UInt8] { Array(d[(y * 800 + x) * 4..<(y * 800 + x) * 4 + 3]) }
        for (x, y) in [(10, 10), (790, 10), (100, 300), (400, 300), (700, 120), (400, 400)] { XCTAssertEqual(px(x, y), [0, 0, 0], "(\(x),\(y))") }
        // jendela di bawah: ada piksel yang bukan hitam di area panel (y 430…590) dan teks terang
        var light = 0
        for y in 470...510 { for x in 160..<700 where d[(y * 800 + x) * 4] > 200 { light += 1 } }
        XCTAssertGreaterThan(light, 50)
    }

    /// Kartu: setelah `0x44` + fade-in (CALL 316) alfa 1; setelah fade-out (CALL 320) alfa 0; `0xf 300` di antaranya.
    func testCardFadesInThenOutInStartFlow() throws {
        let e = titleEngine(realtime: false)
        e.boot(); e.chooseLayer(14)
        XCTAssertTrue(e.runUntilCall(316))
        XCTAssertEqual(try XCTUnwrap(e.scene.images[100]).alpha, 1)
        XCTAssertTrue(e.runUntilCall(320))
        XCTAssertEqual(try XCTUnwrap(e.scene.images[100]).alpha, 0)
    }

    // MARK: waktu nyata

    func testRealtimeCardFadeTakes30FramesAndWaitHoldsTheScript() throws {
        let e = titleEngine(realtime: true)
        e.boot()
        // boot: tombol judul memudar masuk (0x64 [.., 50, 3, 100]) lalu menu 0xab; jalankan waktu sampai menu tampil
        for _ in 0..<2000 where e.status == .waitingEffect { e.advance(frames: 1) }
        XCTAssertEqual(e.status, .waitingMenu)
        XCTAssertTrue(e.scene.images.values.allSatisfy { $0.alpha == 1 })
        e.chooseLayer(14)
        drive(e, untilCall: 317)                                              // 0x64 [100,50,3,100] sudah dimulai, 0x7e menunggu
        XCTAssertEqual(e.stats.calls, 317)
        XCTAssertEqual(e.status, .waitingEffect)
        let a0 = try XCTUnwrap(e.scene.images[100]).alpha
        XCTAssertEqual(a0, 0, accuracy: 1e-9)
        e.advance(frames: 15)
        XCTAssertEqual(try XCTUnwrap(e.scene.images[100]).alpha, 0.5, accuracy: 0.04)
        e.advance(frames: 14)
        XCTAssertEqual(e.status, .waitingEffect)                             // belum 30 frame
        e.advance(frames: 1)
        XCTAssertGreaterThan(e.stats.calls, 317)                             // 30 frame: skrip lanjut (CALL berikut: 0xf 300 = tunggu 180 frame lagi)
        XCTAssertEqual(e.log.last { $0.function >= 0 }?.function, 0xf)
        XCTAssertEqual(try XCTUnwrap(e.scene.images[100]).alpha, 1, accuracy: 1e-9)
    }

    func testWaitFunction0xFHoldsForTheComputedNumberOfFrames() throws {
        let e = titleEngine(realtime: true)
        e.start(script: "System.bin", entry: 0)
        var r = try call(e, 0xf, [60, 0])                                   // 60 × 3/5 = 36 frame
        XCTAssertTrue(r.yield)
        XCTAssertEqual(e.waitCheck?(), false)
        e.advance(frames: 35); XCTAssertEqual(e.waitCheck?(), false)
        e.advance(frames: 1); XCTAssertEqual(e.waitCheck?(), true)
        e.waitCheck = nil
        let e2 = titleEngine(realtime: false)                                // tanpa waktu nyata: tidak menunggu
        r = try call(e2, 0xf, [60, 0]); XCTAssertFalse(r.yield)
    }

    func testClickWhileWaitingForEffectSkipsToFinalState() throws {
        let e = titleEngine(realtime: true)
        e.boot(); for _ in 0..<2000 where e.status == .waitingEffect { e.advance(frames: 1) }
        e.chooseLayer(14); drive(e, untilCall: 317)
        XCTAssertEqual(e.status, .waitingEffect)
        e.click()
        XCTAssertGreaterThan(e.stats.calls, 317)
        XCTAssertEqual(try XCTUnwrap(e.scene.images[100]).alpha, 1, accuracy: 1e-9)
    }

    func testCrossfadeFromOldSceneOnEnterTransition() throws {
        let e = titleEngine(realtime: true)
        _ = try call(e, 0xae, [922, 0, 100, 100, 100])
        _ = try call(e, 0xba, [0, 1])                                       // masuk instan: latar pertama
        e.skipEffects()
        _ = try call(e, 0xae, [2, 0, 100, 100, 100])                        // latar baru, adegan lama menjadi crossFrom saat transisi masuk
        XCTAssertNil(e.scene.crossFrom)
        _ = try call(e, 0xba, [100, 1])
        XCTAssertNotNil(e.scene.crossFrom); XCTAssertEqual(e.scene.crossAlpha, 1)
        e.advance(frames: 30)
        XCTAssertEqual(e.scene.crossAlpha, 0.5, accuracy: 0.05)
        e.advance(frames: 30)
        XCTAssertEqual(e.scene.crossAlpha, 0); XCTAssertNil(e.scene.crossFrom)
    }

    func testSpriteFadesInOverTheArgumentFrames() throws {
        let e = titleEngine(realtime: true)
        e.start(script: "System.bin", entry: 0)
        let r = try call(e, 0x120, [57, 218, 0, 20, 0, 0, 100, 100, 100])    // fade 20 → 12 frame; a4 = 0 → tunggu
        XCTAssertTrue(r.yield)
        XCTAssertEqual(try XCTUnwrap(e.scene.sprites[57]).alpha, 0)
        e.advance(frames: 6); XCTAssertEqual(try XCTUnwrap(e.scene.sprites[57]).alpha, 0.5, accuracy: 0.01)
        e.advance(frames: 6); XCTAssertEqual(try XCTUnwrap(e.scene.sprites[57]).alpha, 1, accuracy: 1e-9)
        XCTAssertEqual(e.waitCheck?(), true)
        // sprite yang sudah ada: gambar diganti dengan CROSSFADE (`FUN_00422440`, 12 frame), alfa objek tetap 1; a4 = 0 → skrip menunggu sampai crossfade selesai (exe menunggu di kedua jalur)
        let r2 = try call(e, 0x120, [57, 4880, 0, 20, 0, 0, 100, 100, 100])
        XCTAssertTrue(r2.yield); XCTAssertEqual(try XCTUnwrap(e.scene.sprites[57]).alpha, 1)
        XCTAssertNotNil(e.scene.sprites[57]?.crossFrom); XCTAssertEqual(e.scene.sprites[57]?.crossAlpha, 1)
        e.advance(frames: 12)
        XCTAssertNil(e.scene.sprites[57]?.crossFrom); XCTAssertEqual(e.waitCheck?(), true)
    }

    func testHideSpriteFadesOutThenRemoves() throws {
        let e = titleEngine(realtime: true)
        e.start(script: "System.bin", entry: 0)
        _ = try call(e, 0x120, [57, 218, 0, 20, 1, 0, 100, 100, 100]); e.skipEffects()
        let r = try call(e, 0x122, [-1, 0, 20, 0])
        XCTAssertTrue(r.yield)
        e.advance(frames: 6); XCTAssertEqual(try XCTUnwrap(e.scene.sprites[57]).alpha, 0.5, accuracy: 0.01)
        e.advance(frames: 6); XCTAssertNil(e.scene.sprites[57])
        let e2 = titleEngine(realtime: false)                                 // tanpa waktu nyata: hapus seketika
        e2.start(script: "System.bin", entry: 0)
        _ = try call(e2, 0x120, [57, 218, 0, 20, 1, 0, 100, 100, 100]); _ = try call(e2, 0x122, [-1, 0, 20, 0])
        XCTAssertNil(e2.scene.sprites[57])
    }

    func testMoveSpriteTweensTheOffsetOverTheArgumentFrames() throws {
        let e = titleEngine(realtime: true)
        e.start(script: "System.bin", entry: 0)
        _ = try call(e, 0x120, [57, 218, 0, 20, 1, 0, 100, 100, 100]); e.skipEffects()
        let r = try call(e, 0x127, [57, 10, 0, 100, 0, 1])                  // 10 × 3/5 = 6 frame; tunggu
        XCTAssertTrue(r.yield)
        e.advance(frames: 3); XCTAssertEqual(try XCTUnwrap(e.scene.sprites[57]).offsetY, 50)
        e.advance(frames: 3)
        XCTAssertEqual(try XCTUnwrap(e.scene.sprites[57]).offsetY, 100); XCTAssertEqual(try XCTUnwrap(e.scene.sprites[57]).offsetX, 0)
        XCTAssertEqual(e.waitCheck?(), true)
        let h = titleEngine(realtime: false)                                  // tanpa waktu nyata: keadaan akhir
        h.start(script: "System.bin", entry: 0)
        _ = try call(h, 0x120, [57, 218, 0, 20, 1, 0, 100, 100, 100]); _ = try call(h, 0x127, [57, 10, -100, 0, 0, 0])
        XCTAssertEqual(try XCTUnwrap(h.scene.sprites[57]).offsetX, -100)
    }

    func testSetLayerFrameSwitchesTheAnimationPartOfAnAnimationLayer() throws {
        let e = titleEngine(realtime: false)
        e.boot()
        let l = try XCTUnwrap(e.scene.images.values.first { $0.isAnimation }).layer
        _ = try call(e, 0x84, [Int32(l), 3, -1])
        XCTAssertEqual(e.scene.images[l]?.spmGroup, 3)
        _ = try call(e, 0x84, [Int32(l), 9999, -1])                           // di luar jangkauan: tetap
        XCTAssertEqual(e.scene.images[l]?.spmGroup, 3)
        _ = try call(e, 0x84, [Int32(l) + 50, 3, -1])                         // layer tak ada: tak berbuat apa-apa
    }

    // MARK: getar

    func testShakeFixedHorizontalDirectionMovesOnlyAlongX() {
        var s = ShakeState(flags: 0x4, amplitude: 8, durationFrames: 0, periodFrames: 4)
        for _ in 0..<20 { s.step { _ in XCTFail("arah tetap tidak memakai acak"); return 0 } ; XCTAssertEqual(s.offset.y, 0, accuracy: 1e-9); XCTAssertLessThanOrEqual(abs(s.offset.x), 8.0001) }
        XCTAssertFalse(s.isDecaying); XCTAssertFalse(s.finished)
    }

    func testShakeDecaysLinearlyToZeroAndFinishes() {
        var s = ShakeState(flags: 0x10, amplitude: 16, durationFrames: 30, periodFrames: 1)
        XCTAssertTrue(s.isDecaying)
        for _ in 0..<15 { s.step { _ in 0 } }
        XCTAssertEqual(s.amplitude, 8, accuracy: 0.01)
        for _ in 0..<15 { s.step { _ in 0 } }
        XCTAssertTrue(s.finished); XCTAssertEqual(s.amplitude, 0, accuracy: 1e-9)
    }

    func testShakeRandomDirectionUsesTheRandomSourceInRangeAndAlternatesSides() {
        var asked: [Int] = []
        var s = ShakeState(flags: 1, amplitude: 10, durationFrames: 0, periodFrames: 1)
        for _ in 0..<6 { s.step { n in asked.append(n); return 0x1000 } }
        XCTAssertEqual(Set(asked), [0x8000])                                  // rand & 0x7fff → [0, 0x8000)
        XCTAssertEqual(asked.count, 6)
        XCTAssertGreaterThan(hypot(s.offset.x, s.offset.y), 0)
    }

    func testShakeFlagsToAngles() {
        XCTAssertEqual(ShakeState.fixedAngle(0x4), 0); XCTAssertEqual(ShakeState.fixedAngle(0x10), 0x4000)
        XCTAssertEqual(ShakeState.fixedAngle(0x2), 0x8000); XCTAssertEqual(ShakeState.fixedAngle(0x8), 0xc000)
        XCTAssertEqual(ShakeState.fixedAngle(0x14), 0x2000); XCTAssertNil(ShakeState.fixedAngle(1))
    }

    func testEngineShakeDecaysOnASpriteAndStopsInHeadlessMode() throws {
        let e = titleEngine(realtime: true)
        e.start(script: "System.bin", entry: 0)
        _ = try call(e, 0x120, [57, 218, 0, 20, 1, 0, 100, 100, 100]); e.skipEffects()
        _ = try call(e, 0x131, [57, 50, 1, 8, 1, 0, 0])
        XCTAssertNotNil(e.shakes[57])
        var maxOffset = 0.0
        for _ in 0..<30 { e.advance(frames: 1); let s = try XCTUnwrap(e.scene.sprites[57]); maxOffset = max(maxOffset, hypot(s.shakeDX, s.shakeDY)) }
        XCTAssertGreaterThan(maxOffset, 0.5); XCTAssertLessThanOrEqual(maxOffset, 8.0001)
        XCTAssertNil(e.shakes[57]); XCTAssertEqual(e.scene.sprites[57]?.shakeDX, 0)
        let h = titleEngine(realtime: false)
        h.start(script: "System.bin", entry: 0)
        _ = try call(h, 0x120, [57, 218, 0, 20, 1, 0, 100, 100, 100]); _ = try call(h, 0x131, [57, 50, 1, 8, 1, 0, 0])
        XCTAssertNil(h.shakes[57])
    }

    // MARK: render

    func testOverlayCoversBackgroundSpritesAndImagesButNotAnimationsOrCaption() throws {
        let a = PlayerTestEnv.assets
        var s = SceneState()
        s.background = BackgroundState(index: 922, file: a.resolver.background(922)!.entry.file, overlay: "")
        s.overlayAlpha = 1
        var card = ImageState(layer: 100, file: "messagebox.png", x: 100, y: 100); card.alpha = 1
        s.images[100] = card
        let img = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: .init(labels: false, message: false, waitIcon: false)))
        let d = [UInt8](try XCTUnwrap(img.dataProvider?.data as Data?))
        func px(_ x: Int, _ y: Int) -> [UInt8] { Array(d[(y * 800 + x) * 4..<(y * 800 + x) * 4 + 3]) }
        XCTAssertEqual(px(700, 50), [0, 0, 0])                                // latar tertutup
        XCTAssertFalse((100..<510).contains { x in px(x, 160) != [0, 0, 0] })  // gambar berkas ikut tertutup (klip asli CALL 641–644); hanya animasi `0x45` di atas penutup
        var anim = ImageState(layer: 101, file: "TitleMenu.spm", x: 0, y: 0, isAnimation: true); anim.alpha = 1; anim.spmGroup = 0; s.images[101] = anim
        _ = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: .init(labels: false, message: false, waitIcon: false)))
        s.hiddenWhite = true
        let w = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: .init(labels: false, message: false, waitIcon: false)))
        let dw = [UInt8](try XCTUnwrap(w.dataProvider?.data as Data?))
        XCTAssertEqual(Array(dw[(50 * 800 + 700) * 4..<(50 * 800 + 700) * 4 + 3]), [255, 255, 255])
    }

    func testControlBarIsDrawnFromInterfaceDataAtTheBottomRight() throws {
        let a = PlayerTestEnv.assets
        let doc = try XCTUnwrap(a.spmDocument("Interface.spm"))
        XCTAssertEqual(a.sysInt(187), 195)
        let part = try XCTUnwrap(a.partIndex(of: 32, in: doc))
        let cell = try XCTUnwrap(doc.parts[part].cells.first)
        XCTAssertEqual(doc.pngName(cell)?.lowercased(), "controlbar.png"); XCTAssertEqual(cell.dest.width, 605); XCTAssertEqual(cell.dest.height, 30)
        XCTAssertEqual(195 + 605, 800)                                       // bar rata ke tepi kanan
        XCTAssertEqual(a.buttonRows.count, 310)
        XCTAssertEqual(a.buttonRows[11].help, "Save menu"); XCTAssertEqual(a.buttonRows[12].help, "Load menu"); XCTAssertEqual(a.buttonRows[13].help, "Config menu")
        let off = try XCTUnwrap(SceneRenderer.composite(SceneState(), assets: a, options: .init(labels: false, message: false, waitIcon: false, toolbar: false)))
        let on = try XCTUnwrap(SceneRenderer.composite(SceneState(), assets: a, options: .init(labels: false, message: false, waitIcon: false, toolbar: true)))
        let d0 = [UInt8](try XCTUnwrap(off.dataProvider?.data as Data?)), d1 = [UInt8](try XCTUnwrap(on.dataProvider?.data as Data?))
        var minX = 800, maxX = -1, minY = 600, maxY = -1
        for y in 0..<600 { for x in 0..<800 where d0[(y * 800 + x) * 4..<(y * 800 + x) * 4 + 4] != d1[(y * 800 + x) * 4..<(y * 800 + x) * 4 + 4] { minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y) } }
        XCTAssertGreaterThanOrEqual(minX, 195); XCTAssertLessThanOrEqual(maxX, 799); XCTAssertGreaterThanOrEqual(minY, 570); XCTAssertLessThanOrEqual(maxY, 599)
    }

    func testChoiceButtonImageUsesSelectMenuSlicesAndIsOf47PixelHeight() throws {
        let img = try XCTUnwrap(SceneRenderer.choiceButtonImage(label: "Tes", width: 300, assets: PlayerTestEnv.assets))
        XCTAssertEqual([img.width, img.height], [300, 47])
        let d = [UInt8](try XCTUnwrap(img.dataProvider?.data as Data?))
        // tengah-kiri bukan transparan (kotak tosca)
        XCTAssertGreaterThan(d[(23 * 300 + 60) * 4 + 3], 200)
    }
}

/// Fase 8 (D): mesin ketik, auto, skip, backlog, simpan/muat.
final class BasicControlTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func sorted() -> JSONEncoder { let e = JSONEncoder(); e.outputFormatting = .sortedKeys; return e }
    private func engine(realtime: Bool, entry: Int32 = 400, script: String = "act_r") -> PlayerEngine {
        let a = PlayerTestEnv.assets
        let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.realtime = realtime
        let name = a.library.list().first { $0.lowercased().hasPrefix(script) }!
        e.start(script: name, entry: entry)
        return e
    }
    /// Maju (frame demi frame) sampai pesan pertama menunggu klik dengan teks belum tampil (realtime).
    private func toFirstMessage(_ e: PlayerEngine) {
        e.resume()
        var n = 0
        while e.status == .waitingEffect, n < 5000 { e.advance(frames: 1); n += 1 }
    }

    func testTypewriterRevealsPerExeTimingAndFirstClickCompletesIt() throws {
        let e = engine(realtime: true)
        toFirstMessage(e)
        XCTAssertEqual(e.status, .waitingClick)
        var m = try XCTUnwrap(e.scene.message)
        XCTAssertEqual(m.shown, 0); XCTAssertFalse(m.isFullyShown)
        let total = m.displayText.utf16.count
        e.advance(frames: 10)
        m = try XCTUnwrap(e.scene.message); XCTAssertEqual(m.shown, TextTiming.visibleUnits(of: m.displayText, afterFrames: 10, speed: 16)); XCTAssertEqual(m.shown, min(10, total))
        let calls = e.stats.calls
        e.click()                                                         // klik pertama: teks lengkap, skrip belum maju
        m = try XCTUnwrap(e.scene.message); XCTAssertTrue(m.isFullyShown); XCTAssertEqual(e.stats.calls, calls); XCTAssertEqual(e.status, .waitingClick)
        e.click()                                                         // klik kedua: maju
        XCTAssertGreaterThan(e.stats.calls, calls)
        XCTAssertGreaterThan(total, 5)
    }

    func testHeadlessMessagesAreShownCompletelyAtOnce() throws {
        let e = engine(realtime: false)
        e.resume()
        XCTAssertTrue(try XCTUnwrap(e.scene.message).isFullyShown)
    }

    func testAutoModeClicksAfterTheDelayThatDependsOnTextLength() throws {
        let e = engine(realtime: true)
        e.autoWaitsForVoice = false                                          // bagian jeda teks saja; menunggu suara diuji di `AutoVoiceWaitTests`
        toFirstMessage(e)
        e.autoMode = true
        let len = try XCTUnwrap(e.scene.message).displayText.utf16.count
        let before = e.stats.messages
        e.advance(frames: len + 2)                                          // teks lengkap (1 frame per huruf ASCII pada kecepatan 16)
        e.advance(frames: TextTiming.autoDelayFrames(characters: len, speed: e.autoSpeed) - 5)
        XCTAssertEqual(e.stats.messages, before)                           // belum
        e.advance(frames: 30)
        XCTAssertGreaterThan(e.stats.calls, 0)
        XCTAssertGreaterThanOrEqual(e.stats.messages, before + 1)           // sudah maju ke pesan berikut (atau efek)
    }

    func testReadKeysAreRecordedAndSkipOnlyPassesReadText() throws {
        // putaran 1: baca semua pesan segmen (headless: klik otomatis) → kunci "sudah dibaca"
        let a = engine(realtime: false); var firstKeys = Set<String>()
        a.onReadKeysChanged = { firstKeys = $0 }
        a.resume(); a.runAutoClicking()
        XCTAssertEqual(a.status, .quit)
        XCTAssertGreaterThan(firstKeys.count, 3)
        XCTAssertEqual(a.backlog.count, a.stats.messages)
        // putaran 2: skip + kunci terbaca → melewati semua pesan tanpa klik
        let b = engine(realtime: true); b.setReadKeys(firstKeys); b.skipMode = true
        b.resume()
        for _ in 0..<600 where b.status != .quit { b.advance(frames: 1) }
        XCTAssertEqual(b.status, .quit)
        // putaran 3: skip tanpa kunci terbaca berhenti di pesan pertama
        let c = engine(realtime: true); c.skipMode = true
        c.resume(); for _ in 0..<600 where c.status != .quit && c.status != .waitingClick { c.advance(frames: 1) }
        for _ in 0..<30 { c.advance(frames: 1) }
        XCTAssertEqual(c.status, .waitingClick)
        XCTAssertEqual(c.stats.messages, 1)
        c.skipUnread = true
        for _ in 0..<600 where c.status != .quit { c.advance(frames: 1) }
        XCTAssertEqual(c.status, .quit)
    }

    func testSaveLoadRoundTripContinuesIdentically() throws {
        let a = engine(realtime: false)
        a.resume()
        a.click(); a.click()                                               // beberapa pesan; berhenti di pesan ke-3
        XCTAssertEqual(a.status, .waitingClick)
        let save = try XCTUnwrap(a.makeSave())
        let json = try JSONEncoder().encode(save)
        let back = try JSONDecoder().decode(PlayerEngine.SaveFile.self, from: json)
        XCTAssertEqual(back.scene, save.scene)
        XCTAssertEqual(try sorted().encode(back.vm), try sorted().encode(save.vm))
        // lanjutkan mesin asli
        let logBefore = a.log.count
        a.runAutoClicking()
        let aTail = a.log[logBefore...].filter { $0.function >= 0 }.map { "\($0.function):\($0.args)" }
        // mesin baru memuat simpanan, lalu melanjutkan
        let b = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio())
        XCTAssertTrue(b.load(back))
        XCTAssertEqual(b.status, .waitingClick); XCTAssertEqual(b.scene, save.scene)
        b.runAutoClicking()
        let bTail = b.log.filter { $0.function >= 0 }.map { "\($0.function):\($0.args)" }
        XCTAssertEqual(aTail, bTail)
        XCTAssertEqual(a.status, b.status); XCTAssertEqual(a.scene, b.scene)
        XCTAssertGreaterThan(aTail.count, 10)
    }

    func testSaveIsRefusedUnlessWaitingForAClick() {
        let e = engine(realtime: false)
        XCTAssertNil(e.makeSave())                                         // .ready
    }

    func testScriptStateCodableRoundTripKeepsTheSnapshot() throws {
        let e = engine(realtime: false); e.resume()
        let st = try XCTUnwrap(e.ctx?.vm.snapshot())
        let st2 = try JSONDecoder().decode(ScriptInterpreter.State.self, from: JSONEncoder().encode(st))
        XCTAssertEqual([st2.pc, Int(st2.a), Int(st2.b), Int(st2.statement)], [st.pc, Int(st.a), Int(st.b), Int(st.statement)])
        XCTAssertEqual(try sorted().encode(st2), try sorted().encode(st))
    }

    func testPartialTextDrawsFewerPixelsThanFullText() throws {
        let a = PlayerTestEnv.assets
        func render(_ shown: Int) throws -> Int {
            var s = SceneState(); s.windowOpen = true
            var m = MessageState(name: "", text: "mmmmmmmmmmmmmmmmmmmm", voice: nil, characterId: -1, spriteId: -1, face: nil, approximated: false); m.shown = shown
            s.message = m
            let img = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: .init(labels: false, waitIcon: false)))
            let d = [UInt8](try XCTUnwrap(img.dataProvider?.data as Data?))
            var dark = 0
            for y in 470...505 { for x in 150..<780 where d[(y * 800 + x) * 4] < 25 && d[(y * 800 + x) * 4 + 1] < 30 { dark += 1 } }
            return dark
        }
        let none = try render(0), half = try render(10), full = try render(20)
        // none = piksel gelap bawaan jendela/garis (bukan teks); teks = selisih terhadap none
        XCTAssertGreaterThan(half, none); XCTAssertGreaterThan(full, half)
        XCTAssertEqual(Double(half - none) / Double(full - none), 0.5, accuracy: 0.12)
    }

    func testToolbarButtonRectsAreInsideTheBarAndCoverTheElevenButtons() throws {
        let r = SceneRenderer.toolbarButtonRects(assets: PlayerTestEnv.assets)
        XCTAssertEqual(r.map(\.id), Array(3...13))
        for b in r { XCTAssertGreaterThanOrEqual(b.rect.minX, 195); XCTAssertLessThanOrEqual(b.rect.maxX, 800); XCTAssertGreaterThanOrEqual(b.rect.minY, 570); XCTAssertLessThanOrEqual(b.rect.maxY, 600) }
        XCTAssertTrue(zip(r, r.dropFirst()).allSatisfy { $0.rect.minX < $1.rect.minX })      // urut kiri → kanan
    }
}

/// Perbaikan fase 8: UI harus menggambar ulang saat teks mengetik dan tidak boleh "berhenti" tanpa pesan.
final class UIRefreshTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func makeModel(entry: Int32 = 400) -> PlayerModel {
        MainActor.assumeIsolated {
            let m = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio())
            let a = PlayerTestEnv.assets
            let name = a.library.list().first { $0.lowercased().hasPrefix("act_r") }!
            m.engine.start(script: name, entry: entry); m.engine.resume()
            return m
        }
    }

    /// Jam palsu: kecepatan 16: `shown` naik 1 per frame untuk huruf ASCII (1/8 frame × 8 satuan per huruf, `TextTiming`) sampai panjang teks; klik pertama melengkapi teks.
    func testFakeClockTypewriterRevealsOneUnitPerFrameForAsciiAtDefaultSpeed() throws {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()); e.realtime = true
        let name = PlayerTestEnv.assets.library.list().first { $0.lowercased().hasPrefix("act_r") }!
        e.start(script: name, entry: 400); e.resume()
        for _ in 0..<3000 where e.status == .waitingEffect { e.advance(frames: 1) }
        XCTAssertEqual(e.status, .waitingClick)
        let text = try XCTUnwrap(e.scene.message).displayText
        let total = text.utf16.count
        XCTAssertEqual(e.textSpeed, 16)
        var f = 0
        while f < total + 6 {
            f += 1
            e.advance(frames: 1)
            let expected = TextTiming.visibleUnits(of: text, afterFrames: f, speed: 16)
            XCTAssertEqual(try XCTUnwrap(e.scene.message).shown, expected, "frame \(f)")
        }
        XCTAssertTrue(try XCTUnwrap(e.scene.message).isFullyShown)
        // teks baru dimulai lagi dari 0 dan klik pertama melengkapinya
        e.click(); for _ in 0..<3000 where e.status == .waitingEffect { e.advance(frames: 1) }
        XCTAssertEqual(try XCTUnwrap(e.scene.message).shown, 0)
        e.advance(frames: 3); XCTAssertEqual(try XCTUnwrap(e.scene.message).shown, TextTiming.visibleUnits(of: try XCTUnwrap(e.scene.message).displayText, afterFrames: 3, speed: 16))
        e.click(); XCTAssertTrue(try XCTUnwrap(e.scene.message).isFullyShown)
    }

    /// Gejala "teks kosong sampai diklik": tiap `tick()` yang mengubah teks harus menggambar ulang (revision naik).
    func testModelRedrawsOnEveryTickThatChangesTheVisibleScene() throws {
        let m = makeModel()
        MainActor.assumeIsolated {
            for _ in 0..<3000 where m.engine.status == .waitingEffect { m.tick() }
            XCTAssertEqual(m.engine.status, .waitingClick)
            XCTAssertEqual(m.engine.scene.message?.shown, 0)
            var stale = 0, changes = 0
            for _ in 0..<80 {
                let before = m.engine.scene, rev = m.revision
                m.tick()
                if m.engine.scene != before { changes += 1; if m.revision == rev { stale += 1 } }
            }
            XCTAssertGreaterThan(changes, 10)
            XCTAssertEqual(stale, 0, "\(stale) dari \(changes) perubahan adegan tidak menggambar ulang")
        }
    }

    /// Saat menunggu efek lalu skrip lanjut ke langkah berikut yang juga menunggu (status sama), layar harus tetap diperbarui.
    func testModelRedrawsWhenOneWaitEndsAndTheNextWaitBegins() throws {
        let m = makeModel(entry: 400)
        MainActor.assumeIsolated {
            var stale = 0, changes = 0
            for _ in 0..<2500 {
                let before = m.engine.scene, rev = m.revision
                m.tick()
                if m.engine.status == .waitingClick, let msg = m.engine.scene.message, msg.isFullyShown { m.click() }
                if m.engine.scene != before { changes += 1; if m.revision == rev { stale += 1 } }
                if m.engine.status == .quit { break }
            }
            XCTAssertGreaterThan(changes, 50)
            XCTAssertEqual(stale, 0)
        }
    }
}

/// Perbaikan: alur otomatis (jam 60 fps, klik hanya pada pesan) maju sendiri pada langkah non-pesan; polaritas bool tunggu cocok dengan exe.
final class AutonomousFlowTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func realtimeEngine() -> PlayerEngine {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()); e.realtime = true; return e
    }
    private func vm() throws -> ScriptInterpreter { let s = try XCTUnwrap(PlayerTestEnv.assets.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }
    private func call(_ e: PlayerEngine, _ f: Int, _ a: [Int32]) throws -> ScriptHostResult {
        e.call(function: f, args: a, flags: Array(repeating: 0, count: a.count), interpreter: try vm())
    }

    /// Alur Start: 400 pesan; tanpa satu pun klik pada langkah non-pesan, tanpa berhenti-tanpa-pesan, tanpa efek yang melewati batas.
    func testStartFlowAdvancesByItselfBetweenMessages() throws {
        let e = realtimeEngine(); e.boot()
        for _ in 0..<3000 where e.status == .waitingEffect { e.advance(frames: 1) }
        e.chooseLayer(14)
        let r = e.simulateUI(maxMessages: 400)
        XCTAssertTrue(e.stalls.isEmpty, "\(e.stalls)")
        XCTAssertTrue(r.overruns.isEmpty)
        XCTAssertEqual(r.emptyTextClicks, 0)
        XCTAssertEqual(r.clicks, e.stats.messages - 1 - (e.stats.ignoredTags["k"] ?? 0))      // satu klik per pesan, kecuali pesan `@k` (lanjut tanpa klik); tidak ada klik lain
        XCTAssertGreaterThanOrEqual(e.stats.messages, 400)
        XCTAssertGreaterThan(e.stats.calls, 2000)
        XCTAssertGreaterThan(r.frames, 10_000)                                  // efek dan tunggu benar-benar memakan waktu (bukan dilewati)
    }

    func testActRSegmentRunsToTheEndWithoutStalls() throws {
        let e = realtimeEngine()
        let name = PlayerTestEnv.assets.library.list().first { $0.lowercased().hasPrefix("act_r") }!
        e.start(script: name, entry: 400); e.resume()
        let r = e.simulateUI()
        XCTAssertEqual(r.status, .quit)
        XCTAssertTrue(e.stalls.isEmpty); XCTAssertTrue(r.overruns.isEmpty)
        XCTAssertEqual(r.clicks, e.stats.messages - (e.stats.ignoredTags["k"] ?? 0))      // 15 pesan; pesan `@k` tanpa klik
        XCTAssertEqual(e.stats.calls, 83)
    }

    /// Beberapa entri cerita lain (yang dipakai ChoiceTests) sampai pilihan: tidak ada stall dan efek selalu selesai sendiri.
    func testOtherStoryEntriesReachTheirChoiceWithoutStalls() throws {
        for (prefix, entry) in ChoiceTests.entries {
            let e = realtimeEngine()
            let name = PlayerTestEnv.assets.library.list().first { $0.lowercased().hasPrefix(prefix) }!
            e.start(script: name, entry: entry); e.resume()
            let r = e.simulateUI(maxFrames: 200_000)
            XCTAssertEqual(r.status, .waitingChoice, "\(prefix)#\(entry): \(r.status)")
            XCTAssertTrue(e.stalls.isEmpty, "\(prefix)#\(entry): \(e.stalls)"); XCTAssertTrue(r.overruns.isEmpty)
        }
    }

    /// Diagnostik: menunggu klik tanpa pesan dan efek yang tak akan selesai dicatat (CALL, id, status, sisa efek).
    func testDiagnosticsRecordAStallThatHasNoMessage() throws {
        let e = realtimeEngine()
        e.start(script: "System.bin", entry: 0)
        e.status = .waitingClick; e.scene.message = nil; e.pending = .waitClick
        e.diagnoseStop()
        let s = try XCTUnwrap(e.stalls.last)
        XCTAssertEqual(s.status, "waitingClick"); XCTAssertTrue(s.reason.contains("tanpa pesan"))
        XCTAssertTrue(e.log.last?.description.hasPrefix("DIAG") ?? false)
        e.pending = nil; e.status = .waitingEffect; e.waitCheck = { false }
        e.diagnoseStop()
        XCTAssertTrue(e.stalls.last?.reason.contains("tak akan selesai") ?? false)
        e.waitCheck = nil
    }

    // MARK: polaritas bool tunggu (exe)

    func testImageAndSpriteWaitFunctionsFinishTheEffectWhenTheFlagIsSet() throws {
        let e = realtimeEngine(); e.start(script: "System.bin", entry: 0)
        _ = try call(e, 0x44, [100, 0, 0, 0, 0, 0, 100, 100, 100])             // tak ada string: tak membuat layer; buat manual
        e.scene.images[100] = ImageState(layer: 100, file: "messagebox.png", x: 0, y: 0)
        _ = try call(e, 0x64, [100, 50, 3, 100, 0, 0])
        XCTAssertEqual(e.scene.images[100]?.alpha, 0)
        var r = try call(e, 0x7e, [100, 0]);  XCTAssertTrue(r.yield)            // a1 = 0 → tunggu
        e.skipEffects()
        e.scene.images[100]?.alpha = 0
        _ = try call(e, 0x64, [100, 50, 3, 100, 0, 0])
        r = try call(e, 0x7e, [100, 1]); XCTAssertFalse(r.yield)                // a1 ≠ 0 → selesai sekarang
        XCTAssertEqual(e.scene.images[100]?.alpha, 1); XCTAssertFalse(e.hasActiveEffects)
        _ = try call(e, 0x120, [57, 218, 0, 20, 1, 0, 100, 100, 100]); e.skipEffects()
        _ = try call(e, 0x131, [57, 50, 1, 8, 1, 0, 0]); XCTAssertNotNil(e.shakes[57])
        r = try call(e, 0x13c, [57, 0]); XCTAssertTrue(r.yield)                 // a1 = 0 → tunggu getar meluruh
        e.waitCheck = nil; e.pending = nil
        r = try call(e, 0x13c, [57, 1]); XCTAssertFalse(r.yield)
        XCTAssertNil(e.shakes[57])
    }

    func testSkipModeMakesEffectsInstantAndWaitsDisappear() throws {
        let e = realtimeEngine(); e.skipMode = true; e.start(script: "System.bin", entry: 0)
        var r = try call(e, 0xbb, [100, 0]); XCTAssertFalse(r.yield); XCTAssertEqual(e.scene.overlayAlpha, 1)
        r = try call(e, 0xf, [700, 0]); XCTAssertFalse(r.yield)
        r = try call(e, 0x120, [57, 218, 0, 20, 0, 0, 100, 100, 100]); XCTAssertFalse(r.yield); XCTAssertEqual(e.scene.sprites[57]?.alpha, 1)
    }

    /// Indeks argumen bool "jangan tunggu" tiap transisi dan bool tunggu fungsi lain: di seluruh korpus selalu 0 atau 1 (bukan angka lain = indeks benar).
    func testWaitFlagArgumentsInTheCorpusAreAlwaysZeroOrOne() throws {
        let a = PlayerTestEnv.assets
        var checked = 0
        // hanya bendera TUNGGU (bool murni); bendera antrean (0x127 a4, 0x131 a5) diuji ≠ 0 di exe dan bernilai 0–20 di data
        let flagIndex: [Int: [Int]] = [0x64: [5], 0x4f: [5], 0x127: [5], 0x131: [6], 0x7e: [1], 0x6e: [1], 0x13c: [1]]
        for n in a.library.list() where n.lowercased().hasSuffix(".bin") {
            guard let f = try? ScriptFile(data: try a.library.read(n)) else { continue }
            for c in f.calls() {
                var idx: [Int] = flagIndex[c.function] ?? []
                if let t = TransitionTable.table[c.function] { idx = [t.nowait] }
                for i in idx where i < c.args.count {
                    checked += 1
                    XCTAssertTrue([0, 1].contains(c.args[i].signed), "0x\(String(c.function, radix: 16)) a\(i) = \(c.args[i].signed) di \(n.prefix(5))")
                }
            }
        }
        XCTAssertGreaterThan(checked, 3000)
    }
}
