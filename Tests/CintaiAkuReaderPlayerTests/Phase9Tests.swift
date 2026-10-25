import XCTest
import CoreGraphics
import CintaiAkuReader
@testable import CintaiAkuReaderPlayer

/// Perbaikan fase 8b (bug laporan pengguna): gaya jendela `0x157`, keadaan "tersembunyi", kartu teks (`0x44` bendera a4). docs/script-format.md §18.
final class WindowStyleAndHiddenTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func startEngine() -> PlayerEngine {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()); e.boot(); e.chooseLayer(14); return e
    }
    private func vm() throws -> ScriptInterpreter { let s = try XCTUnwrap(PlayerTestEnv.assets.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }
    private func pixels(_ s: SceneState, simple: Bool = true, message: Bool = true) throws -> [UInt8] {
        let img = try XCTUnwrap(SceneRenderer.composite(s, assets: PlayerTestEnv.assets, options: .init(labels: false, message: message, waitIcon: false, toolbar: false, simpleWindow: simple)))
        return [UInt8](try XCTUnwrap(img.dataProvider?.data as Data?))
    }

    /// Urutan CALL 316…352 alur Start: keadaan tersembunyi sesudah tiap CALL (id fungsi dan hasil saja). Diturunkan dari tulisan `g_SceneHidden` di exe:
    /// keluarga transisi keluar → 1; transisi masuk, `0xae`, `0xaf` → 0.
    func testHiddenStateTraceCall316To352() throws {
        let e = startEngine()
        var trace: [(Int, Int, Bool)] = []
        for n in 316...352 {
            XCTAssertTrue(e.runUntilCall(n), "CALL \(n)")
            let f = try XCTUnwrap(e.log.last { $0.index == n }).function
            trace.append((n, f, e.scene.hidden))
        }
        let expectedFunctions: [Int: Int] = [316: 0x64, 322: 0xbb, 323: 0x157, 324: 0x159, 327: 0xae, 328: 0xba, 330: 0x159, 341: 0xbb, 343: 0xae, 344: 0xba, 350: 0xd6, 352: 0x159]
        for (n, f) in expectedFunctions { XCTAssertEqual(trace.first { $0.0 == n }?.1, f, "fungsi CALL \(n)") }
        for (n, _, h) in trace {
            let expected = (322...326).contains(n) || (341...342).contains(n)
            XCTAssertEqual(h, expected, "tersembunyi sesudah CALL \(n)")
        }
        // overlay hitam penuh bertahan sampai transisi masuk berikutnya (`0xae` hanya menurunkan bendera)
        XCTAssertEqual(e.scene.overlayAlpha, 0)
    }

    /// CALL 352 (`message(65,-1,…)` sesudah `0x157 [1,0]`): jendela pesan gaya simple tampil di bawah; tanpa teks tengah-layar; berbeda dari jendela normal.
    func testCall352UsesSimpleWindowNotCenteredCaption() throws {
        let e = startEngine()
        XCTAssertTrue(e.runUntilCall(352))
        XCTAssertEqual(e.log.last { $0.index == 352 }?.function, 0x159)
        XCTAssertEqual(e.scene.windowStyle, 1); XCTAssertTrue(e.scene.windowOpen)
        let m = try XCTUnwrap(e.scene.message)
        XCTAssertFalse(m.name.isEmpty); XCTAssertNil(m.face)
        let withMsg = try pixels(e.scene), noMsg = try pixels(e.scene, message: false)
        // bagian atas (y < 420) identik dengan adegan tanpa pesan: tidak ada teks tengah-layar
        var diffTop = 0
        for y in 0..<420 { for x in 0..<800 { let i = (y * 800 + x) * 4; if withMsg[i] != noMsg[i] || withMsg[i + 1] != noMsg[i + 1] { diffTop += 1 } } }
        XCTAssertEqual(diffTop, 0)
        // panel bawah ada (berbeda dari tanpa pesan) dan berbeda dari panel normal
        let normal = try pixels(e.scene, simple: false)
        var diffPanel = 0, diffKinds = 0
        for y in 430..<590 { for x in 30..<770 { let i = (y * 800 + x) * 4; if withMsg[i + 1] != noMsg[i + 1] { diffPanel += 1 }; if withMsg[i + 1] != normal[i + 1] { diffKinds += 1 } } }
        XCTAssertGreaterThan(diffPanel, 20_000)
        XCTAssertGreaterThan(diffKinds, 10_000)
    }

    /// CALL 305/324 (`message(25, 15971, …)` di gaya 1): wajah pembicara tetap tampil di jendela simple (laporan pengguna: kepala di awal alur Start).
    func testSimpleWindowStillDrawsFace() throws {
        let e = startEngine()
        XCTAssertTrue(e.runUntilCall(305))
        XCTAssertEqual(e.scene.windowStyle, 0)      // `0x157(0,0)` CALL 302 membuka jendela; `0x157(1,0)` CALL 304 diabaikan (exe `FUN_0043ad90`), jadi gaya normal [V klip]
        let m = try XCTUnwrap(e.scene.message)
        XCTAssertNotNil(m.face)
        var noFace = e.scene; noFace.message?.face = nil
        let a = try pixels(e.scene), b = try pixels(noFace)
        var diff = 0
        for y in 440..<600 { for x in 0..<190 { let i = (y * 800 + x) * 4; if a[i] != b[i] || a[i + 1] != b[i + 1] { diff += 1 } } }
        XCTAssertGreaterThan(diff, 5000)
    }

    /// Gaya 0 (CALL ~305 `act_r`-style: jendela normal) tidak berubah oleh opsi simple; gaya 1 dengan opsi 0 = normal (`DAT_0063294c`).
    func testWindowStyleMappingAndOption() throws {
        let e = startEngine()
        XCTAssertTrue(e.runUntilCall(352))
        var s0 = e.scene; s0.windowStyle = 0
        XCTAssertEqual(try pixels(s0, simple: true), try pixels(s0, simple: false), "gaya 0 tidak bergantung opsi")
        XCTAssertEqual(try pixels(e.scene, simple: false), try pixels(s0, simple: false), "gaya 1 dengan opsi 0 sama dengan normal")
        XCTAssertNotEqual(try pixels(e.scene, simple: true), try pixels(s0, simple: true))
    }

    /// Korpus: `0x157` a0 hanya 0 atau 1; a1 selalu 0; gaya 1 hampir tak pernah bersama sprite berwajah (angka dari `cintaiakureader-cli winstats`).
    func testCorpusWindowBeginArguments() throws {
        let a = PlayerTestEnv.assets
        var a0: [Int32: Int] = [:], a1: [Int32: Int] = [:], style1Total = 0, style1WithSprite = 0
        for n in a.library.list() where n.lowercased().hasSuffix(".bin") {
            guard let f = try? ScriptFile(data: try a.library.read(n)) else { continue }
            var style: Int32 = -1
            for c in f.calls() {
                if c.function == 0x157, c.args.count >= 2 { a0[c.args[0].signed, default: 0] += 1; a1[c.args[1].signed, default: 0] += 1; style = c.args[0].signed }
                else if c.function == 0x158 { style = -1 }
                else if c.function == 0x159, style == 1, c.args.count > 3 { style1Total += 1; if c.args[1].signed >= 0 { style1WithSprite += 1 } }
            }
        }
        print("0x157 a0: \(a0.sorted { $0.key < $1.key }) a1: \(a1) | pesan gaya 1: \(style1Total), dengan id sprite ≥ 0: \(style1WithSprite)")
        XCTAssertEqual(Set(a0.keys), [0, 1]); XCTAssertEqual(Set(a1.keys), [0])
        XCTAssertEqual(a0[1], 604)
        XCTAssertLessThan(style1WithSprite * 100, style1Total)
    }

    /// `0xaf` = `FUN_00450310`: `g_SceneHidden ← 0` (bagian objek global tidak ditiru).
    func testFunction0xafClearsHiddenFlag() throws {
        let e = startEngine()
        e.scene.hidden = true
        _ = e.call(function: 0xaf, args: [], flags: [], interpreter: try vm())
        XCTAssertFalse(e.scene.hidden)
        XCTAssertEqual(PlayerFunctions.support(0xaf), .approximated)
    }
}

final class CardBlendTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func pixels(_ s: SceneState, key: Bool = false) throws -> [UInt8] {
        let img = try XCTUnwrap(SceneRenderer.composite(s, assets: PlayerTestEnv.assets, options: .init(labels: false, message: false, waitIcon: false, toolbar: false, keyImageLayers: key)))
        return [UInt8](try XCTUnwrap(img.dataProvider?.data as Data?))
    }

    /// CALL 314–318: `0xb2` (kecerahan latar → 0) + `0xb7` membuat latar hitam penuh sebelum kartu `EF_07C_*` (CALL 315); teks putih di tengah di atas hitam.
    func testCardIsShownOnFullyBlackBackdrop() throws {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()); e.boot(); e.chooseLayer(14)
        XCTAssertTrue(e.runUntilCall(311))
        XCTAssertEqual(e.scene.background?.brightness, 1)
        XCTAssertTrue(e.runUntilCall(318))
        XCTAssertEqual(e.scene.background?.brightness, 0)
        let card = try XCTUnwrap(e.scene.images[100])
        XCTAssertEqual(card.alpha, 1); XCTAssertEqual(card.flags, 0)
        let keyed = try pixels(e.scene, key: true), opaque = try pixels(e.scene, key: false)
        XCTAssertEqual(keyed, opaque, "di atas latar hitam, kartu transparan dan opak tampak sama")
        func px(_ x: Int, _ y: Int) -> [UInt8] { Array(keyed[(y * 800 + x) * 4..<(y * 800 + x) * 4 + 3]) }
        for (x, y) in [(5, 5), (790, 590), (400, 100), (100, 300), (700, 220), (400, 480)] { XCTAssertEqual(px(x, y), [0, 0, 0], "(\(x),\(y))") }
        var bright = 0
        for y in 250..<350 { for x in 250..<550 where keyed[(y * 800 + x) * 4] > 230 { bright += 1 } }
        XCTAssertGreaterThan(bright, 500, "teks putih tampil")
    }

    /// `0xb2` bertahap pada jam nyata: 100 → 60 frame; `0xb7` menahan skrip sampai selesai; `0xae` mengembalikan kecerahan 1.
    func testBgBrightnessTweenWaitAndReset() throws {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio())
        e.boot(); e.chooseLayer(14)
        XCTAssertTrue(e.runUntilCall(311))
        e.realtime = true
        let vm = try { let s = try XCTUnwrap(PlayerTestEnv.assets.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }()
        _ = e.call(function: 0xb2, args: [100, 0, 0], flags: [0, 0, 0], interpreter: vm)
        XCTAssertEqual(e.scene.background?.brightness ?? 0, 1, accuracy: 1e-9, "a2 = 0: tanpa tunggu, belum berubah")
        e.advance(frames: 30)
        XCTAssertEqual(e.scene.background?.brightness ?? 0, 0.5, accuracy: 0.02)
        let r = e.call(function: 0xb7, args: [], flags: [], interpreter: vm)
        XCTAssertTrue(r.yield, "0xb7 menahan skrip selama tween latar berjalan")
        e.advance(frames: 40)
        XCTAssertEqual(e.scene.background?.brightness ?? 1, 0, accuracy: 1e-9)
        // 0xae: latar baru, kecerahan 1
        e.realtime = false
        _ = e.call(function: 0xae, args: [2, 0, 100, 100, 100], flags: [0, 0, 0, 0, 0], interpreter: vm)
        XCTAssertEqual(e.scene.background?.brightness, 1)
    }

    /// Kecerahan latar 0…1 menggelapkan latar saja, bukan sprite/gambar; tersimpan dalam JSON dan simpanan lama (tanpa kunci) tetap terbaca.
    func testBrightnessRenderingAndCodable() throws {
        var s = SceneState()
        s.background = BackgroundState(index: 0, file: "HG010000.bmp", overlay: "", overlayX: 0, overlayY: 0, brightness: 0.5)
        let half = try pixels(s)
        s.background?.brightness = 1
        let full = try pixels(s)
        let i = (300 * 800 + 400) * 4
        XCTAssertEqual(Double(half[i]), Double(full[i]) * 0.5, accuracy: 3)
        s.background?.brightness = 0
        XCTAssertEqual(Array(try pixels(s)[i..<i + 3]), [0, 0, 0])
        let enc = try JSONEncoder().encode(BackgroundState(index: 1, file: "A.bmp", overlay: "", brightness: 0.25))
        XCTAssertEqual(try JSONDecoder().decode(BackgroundState.self, from: enc).brightness, 0.25)
        let old = #"{"index":1,"file":"A.bmp","overlay":"","overlayX":0,"overlayY":0}"#
        XCTAssertEqual(try JSONDecoder().decode(BackgroundState.self, from: Data(old.utf8)).brightness, 1)
    }

    /// Bendera a4 bit 4 → gambar polos (hitam tetap opak) walau opsi kunci-hitam menyala.
    func testFlagBit4DrawsPlainOpaque() throws {
        var s = SceneState()
        s.background = BackgroundState(index: 0, file: "HG010000.bmp", overlay: "", overlayX: 0, overlayY: 0)
        var im = ImageState(layer: 100, file: "EF_07C_01.bmp", x: 0, y: 200, flags: 4); im.alpha = 1
        s.images[100] = im
        let plain = try pixels(s, key: true)
        im.flags = 0; s.images[100] = im
        let keyed = try pixels(s, key: true)
        let i = (205 * 800 + 20) * 4
        XCTAssertEqual(Array(plain[i..<i + 3]), [0, 0, 0])
        XCTAssertNotEqual(Array(keyed[i..<i + 3]), [0, 0, 0])
    }

    func testImageStateDecodesOldSaveWithoutFlags() throws {
        let json = #"{"layer":100,"file":"A.bmp","x":0,"y":200,"isAnimation":false,"spmGroup":0,"alpha":1,"clickable":false,"enabled":false}"#
        let im = try JSONDecoder().decode(ImageState.self, from: Data(json.utf8))
        XCTAssertEqual(im.flags, 0); XCTAssertEqual(im.alpha, 1)
        let round = try JSONDecoder().decode(ImageState.self, from: JSONEncoder().encode(ImageState(layer: 1, file: "B.bmp", x: 2, y: 3, flags: 5)))
        XCTAssertEqual(round.flags, 5)
    }
}

/// `0x123` swapSpriteLayers: layer berbendera standpos ≠ 0 (di luar layar) membuang sprite yang digeser ke sana (`Func123_SwapSpriteLayers` 0x44b920).
final class SwapSpriteLayersTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func engine() -> PlayerEngine { PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()) }
    private func vm() throws -> ScriptInterpreter { let s = try XCTUnwrap(PlayerTestEnv.assets.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }
    private func sprite(_ layer: Int, _ id: Int) -> SpriteState { SpriteState(layer: layer, spriteId: id, png: "X.png", variant: 0, positionArg: 0) }
    private func swap(_ e: PlayerEngine, _ a: Int32, _ b: Int32) throws { _ = e.call(function: 0x123, args: [a, b, 50, 0], flags: [0, 0, 0, 0], interpreter: try vm()) }

    func testStandPosFlagsOfOffscreenAndVisibleLayers() {
        let t = PlayerTestEnv.assets.resolver.tables.standPos
        XCTAssertEqual(t.count, 87)
        for l in [0, 1, 29, 30, 58, 59] { XCTAssertNotEqual(t[l].flag, 0, "layer \(l) di luar layar") }
        for l in [28, 51, 52, 53, 54, 55, 56, 57, 86] { XCTAssertEqual(t[l].flag, 0, "layer \(l) terlihat") }
    }

    func testSwapOutToOffscreenLayerDiscardsSprite() throws {
        let e = engine(); e.scene.sprites[57] = sprite(57, 1)
        try swap(e, 57, 30)
        XCTAssertNil(e.scene.sprites[57]); XCTAssertNil(e.scene.sprites[30])
    }

    func testSwapInFromOffscreenLayerMovesSprite() throws {
        let e = engine(); e.scene.sprites[30] = sprite(30, 7)
        try swap(e, 30, 57)
        XCTAssertEqual(e.scene.sprites[57]?.spriteId, 7); XCTAssertEqual(e.scene.sprites[57]?.layer, 57); XCTAssertNil(e.scene.sprites[30])
    }

    func testSwapBetweenVisibleLayersExchangesAndKeepsBoth() throws {
        let e = engine(); e.scene.sprites[57] = sprite(57, 1); e.scene.sprites[53] = sprite(53, 2)
        try swap(e, 57, 53)
        XCTAssertEqual(e.scene.sprites[57]?.spriteId, 2); XCTAssertEqual(e.scene.sprites[53]?.spriteId, 1)
        e.scene.sprites[53] = nil
        try swap(e, 57, 53)
        XCTAssertNil(e.scene.sprites[57]); XCTAssertEqual(e.scene.sprites[53]?.spriteId, 2)
    }

    /// Alur Start CALL 800 (kelompok Miyako/ibu): hanya satu sprite berdiri (layer 57), tidak ada sprite sisa yang "diparkir" di layer luar layar.
    func testStartFlowAtCall800ShowsSingleStandingSprite() throws {
        let e = engine(); e.boot(); e.chooseLayer(14)
        XCTAssertTrue(e.runUntilCall(800))
        XCTAssertEqual(e.scene.sprites.keys.sorted(), [57])
        XCTAssertEqual(e.scene.sprites[57]?.spriteId, 7758)
        // di sepanjang CALL 690–800 tidak pernah ada sprite di layer berbendera standpos ≠ 0 sesudah sebuah `0x123`
        let e2 = engine(); e2.boot(); e2.chooseLayer(14)
        let flags = PlayerTestEnv.assets.resolver.tables.standPos
        for n in 690...800 {
            XCTAssertTrue(e2.runUntilCall(n))
            if e2.log.last(where: { $0.index == n })?.function == 0x123 {
                for l in e2.scene.sprites.keys where l < flags.count { XCTAssertEqual(flags[l].flag, 0, "CALL \(n): sprite di layer luar layar \(l)") }
            }
        }
    }
}
