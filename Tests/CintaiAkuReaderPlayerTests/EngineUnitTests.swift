import XCTest
import CoreGraphics
import CintaiAkuReader
@testable import CintaiAkuReaderPlayer

final class EngineUnitTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    // MARK: teks pesan

    func testParseMessageText() {
        let a = parseMessageText("@vT00440001 Hello@nWorld")
        XCTAssertEqual(a, ParsedMessage(text: "Hello\nWorld", voice: "T00440001", ignoredTags: [:]))
        let b = parseMessageText("@vB00011164@a hi")
        XCTAssertEqual(b.voice, "B00011164"); XCTAssertEqual(b.text, " hi"); XCTAssertEqual(b.ignoredTags, ["a": 1])
        let c = parseMessageText("@hS25_X_0_00A text@k and@w0500 more")
        XCTAssertEqual(c.text, " text and more"); XCTAssertEqual(c.ignoredTags, ["h": 1, "k": 1, "w": 1])
        XCTAssertEqual(parseMessageText("a@ b").text, "a@ b")
        XCTAssertEqual(parseMessageText("plain").voice, nil)
    }

    // MARK: acak

    func testLCGRandomIsDeterministicAndHalfOpen() {
        var a = LCGRandom(seed: 7), b = LCGRandom(seed: 7)
        var seen = Set<Int>()
        for _ in 0..<5000 {
            let x = a.next(below: 25); XCTAssertEqual(x, b.next(below: 25)); XCTAssertTrue((0..<25).contains(x)); seen.insert(x)
        }
        XCTAssertEqual(seen, Set(0..<25))   // [0,n): semua nilai tercapai, n sendiri tidak
        var z = LCGRandom(seed: 1); XCTAssertEqual(z.next(below: 1), 0); XCTAssertEqual(z.next(below: 0), 0)
    }

    func testEnginePassesRequestedRangeToInjectedRandomSource() {
        let r = FixedRandom([3, 9])
        let e = PlayerEngine(assets: PlayerTestEnv.assets, random: r)
        e.requestExit(); e.resume()
        XCTAssertEqual(r.asked, [25, 106])
        XCTAssertEqual(Int(e.lastCall(0x16c)!.args[0]), 90)
    }

    // MARK: boot (a)

    func testBootNumbersAreStable() throws {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio())
        e.boot()
        XCTAssertEqual(e.status, .waitingMenu)                     // menu judul 0xab: menunggu klik layer
        XCTAssertEqual(e.stats.calls, 90)
        XCTAssertEqual(e.stats.supportedCalls, 90)                 // fase 6: tidak ada fungsi tak didukung di boot
        XCTAssertEqual(e.stats.unsupported, [:])
        XCTAssertEqual(e.stats.randCalls, 2)
        // local call + return: 0x16e lalu 0x16f lalu goto lokal; kedalaman frame maks 1
        let i16e = e.log.firstIndex { $0.function == 0x16e }!, i16f = e.log.firstIndex { $0.function == 0x16f }!
        XCTAssertLessThan(i16e, i16f)
        XCTAssertEqual(e.stats.maxFrameDepth, 1)
        XCTAssertEqual(e.log[i16f + 1].function, 0x16c)
        // menu 0xab: callback = entri 4 (parameter nAction, nObjectNo), layer awal = nSelectResultStorage = 0, tanpa batal
        let m = try XCTUnwrap(e.layerMenu)
        XCTAssertEqual([m.callbackEntry, m.initialLayer], [4, 0]); XCTAssertFalse(m.cancelAllowed)
        let buttons = e.scene.images.values.filter(\.isButton)
        XCTAssertEqual(buttons.count, 5)
        XCTAssertEqual(Set(buttons.map { $0.file.lowercased() }), ["titlemenu.spm"])
        XCTAssertTrue(buttons.allSatisfy(\.isAnimation))
    }

    /// Klik tombol menu judul: callback entri 4 dijalankan (jenis 2, id layer), A ← id layer, lalu script lanjut (nSelect = id layer).
    func testTitleMenuClickRunsCallbackAndWritesLayerIdToNSelect() throws {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio())
        e.boot()
        let layers = e.scene.images.values.filter(\.isButton).map(\.layer).sorted()
        XCTAssertEqual(layers.count, 5)
        let pick = layers[2]
        e.chooseLayer(pick)
        XCTAssertEqual(e.stats.menuSelections, 1); XCTAssertEqual(e.stats.callbacksRun, 1)
        XCTAssertTrue(e.log.contains { $0.function == -1 && $0.description.contains("A ← \(pick)") })
        XCTAssertNotEqual(e.status, .waitingMenu)
    }

    /// Klik pada layer yang bukan tombol (atau status salah) diabaikan.
    func testMenuIgnoresInvalidClicks() {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio())
        e.choose(0); e.chooseLayer(0); e.cancelMenu()
        XCTAssertEqual(e.status, .ready)
        e.boot()
        e.chooseLayer(9999); e.cancelMenu(); e.choose(0)    // layer tak ada; batal tidak diizinkan; bukan menu pilihan
        XCTAssertEqual(e.status, .waitingMenu); XCTAssertEqual(e.stats.menuSelections, 0)
    }

    func testNoFunctionHasAnUnknownReturnAnymore() {
        XCTAssertEqual(PlayerFunctions.unknownReturn, [])         // 0xa9/0xab = 0 + penulis A ditemukan (§13); 0x34/0x15f/0xc fase 5
        for f in [0x34, 0x33, 0x15f, 0xc, 0xa9, 0xab, 0x6c, 0x2e, 0x1e] { XCTAssertEqual(PlayerFunctions.support(f), .verified, "0x\(String(f, radix: 16))") }
        XCTAssertEqual(PlayerFunctions.support(0x159), .verified)
        XCTAssertEqual(PlayerFunctions.support(0x157), .approximated)   // dugaan-kuat, bukan terverifikasi
        XCTAssertEqual(PlayerFunctions.support(0x127), .approximated)   // fase 8
        XCTAssertEqual(PlayerFunctions.support(0x176), .approximated)   // objek animasi: pengembalian 0/1 = dugaan (audit korpus act_t)
    }

    // MARK: aset

    func testAssetResolutionUsesEnginePolicyAndTables() throws {
        let a = PlayerTestEnv.assets
        XCTAssertEqual(a.library.policy, .firstWins)
        XCTAssertEqual(a.bootSlots.map { $0.name.lowercased() }.prefix(2), ["system.bin", "system.bin"])
        XCTAssertTrue(a.bootSlots[2].name.lowercased().hasPrefix("act_r_"))
        XCTAssertEqual(a.bootSlots.map(\.entry), [0, 0, 0])
        XCTAssertEqual(a.eventRows.count, 156)
        XCTAssertEqual(a.library.locate("black.bmp")?.archive.url.lastPathComponent, "System.pac")   // entri pertama menang
        XCTAssertEqual(a.resolver.bgm(0)?.entry.id, "BGM01")
        XCTAssertNotNil(a.resolver.bgm(0)?.file)
        let bg = try XCTUnwrap(a.resolver.background(715)); XCTAssertEqual(bg.entry.file.lowercased(), "black.bmp")
        let img = try XCTUnwrap(a.image("black.bmp")); XCTAssertEqual([img.width, img.height], [800, 600])
        XCTAssertNotNil(a.resolver.sprite(16572)?.png)
        XCTAssertNil(a.resolver.sprite(999_999))
        XCTAssertNil(a.script(named: "tidak-ada.bin"))
        XCTAssertNotNil(a.script(named: "SYSTEM.BIN"))   // tak peka huruf
        XCTAssertTrue(a.script(named: "system.bin") != nil && a.script(named: "System.bin")!.name == a.script(named: "SYSTEM.BIN")!.name)
    }

    // MARK: perilaku

    func testStartWithUnknownScriptOrEntryReportsClearStop() {
        let e = PlayerEngine(assets: PlayerTestEnv.assets)
        XCTAssertFalse(e.start(script: "tidak-ada.bin", entry: 0))
        XCTAssertEqual(e.status, .stopped("script tidak ditemukan di arsip"))
        XCTAssertFalse(e.start(script: "System.bin", entry: 99_999))
        XCTAssertTrue(e.stopMessage.contains("99999"))
    }

    func testClickIsIgnoredUnlessWaitingAndStepRunsExactlyOneCall() {
        let e = PlayerEngine(assets: PlayerTestEnv.assets)
        e.click(); XCTAssertEqual(e.status, .ready); XCTAssertEqual(e.stats.calls, 0)
        e.start(script: RenderTests.tutorialName(), entry: 105)
        e.stepCall(); XCTAssertEqual(e.stats.calls, 1); XCTAssertEqual(e.status, .waitingClick)
        e.stepCall(); XCTAssertEqual(e.stats.calls, 2)
        e.stepCall(); XCTAssertEqual(e.stats.calls, 3)
    }

    /// Fungsi tak didukung: hasilnya "tak diketahui" kecuali ada nilai manual (debug); nilai manual dicatat.
    func testUnsupportedFunctionResultIsUnknownUnlessManual() {
        let e = PlayerEngine(assets: PlayerTestEnv.assets)
        let vm = ScriptInterpreter(script: PlayerTestEnv.assets.script(named: "System.bin")!.file)
        let f = (0..<0x200).first { PlayerFunctions.support($0) == .unsupported }!      // fungsi apa pun yang belum didukung (korpus tak lagi memakainya)
        XCTAssertEqual(PlayerFunctions.support(f), .unsupported)
        XCTAssertTrue(e.call(function: f, args: [0, 0], flags: [0, 0], interpreter: vm).unknown)
        e.debug.manualValues[f] = 5
        let r = e.call(function: f, args: [0, 0], flags: [0, 0], interpreter: vm)
        XCTAssertEqual([r.value, r.unknown ? 1 : 0], [5, 0])
        XCTAssertEqual(e.stats.manualValuesUsed[f], 1)
        XCTAssertEqual(e.stats.unknownReturns[f], 1)
    }

    func testChoiceLabelsAreCollectedPerSlotAndMenuWaits() {
        let e = PlayerEngine(assets: PlayerTestEnv.assets)
        e.start(script: RenderTests.tutorialName(), entry: 105); e.resume(); e.runAutoClicking()
        XCTAssertEqual(e.status, .waitingChoice)
        let m = e.choiceMenu!
        XCTAssertEqual(m.sortedSlots, [0, 1]); XCTAssertEqual(e.stats.approximated[0xa8], 2)
        XCTAssertFalse(m.cancelAllowed); XCTAssertEqual(m.defaultSlot, 0); XCTAssertEqual(m.timeLimitArg, 0)
        e.choose(7)                                   // slot tak ada: diabaikan
        XCTAssertEqual(e.status, .waitingChoice)
        e.choose(-1)                                  // batal tidak diizinkan: diabaikan
        XCTAssertEqual(e.status, .waitingChoice)
        e.choose(1)
        XCTAssertTrue(e.scene.choiceSlots.isEmpty || e.status == .waitingChoice)   // label dikosongkan sesudah pilihan
        XCTAssertEqual(e.stats.choicesMade, 1)
        XCTAssertTrue(e.log.contains { $0.function == -1 && $0.description.contains("A ← 1") })
    }

    func testCallEffectUsesFrameAndReturns() {
        let e = PlayerEngine(assets: PlayerTestEnv.assets)
        let name = PlayerTestEnv.assets.library.list().first { $0.lowercased().hasPrefix("act_a_op") }!
        e.start(script: name, entry: 81); e.resume(); e.runAutoClicking(maxClicks: 30)
        XCTAssertEqual(e.stats.maxFrameDepth, 1)
        let i = e.log.firstIndex { $0.function == 0x16d }!, j = e.log.firstIndex { $0.function == 0x16f }!
        XCTAssertLessThan(i, j)
        XCTAssertEqual(e.log[i].description.contains("Effect.bin"), true)
    }

    // MARK: render

    func testVariantNonZeroSpritesAreDrawnFromSpmGeometry() throws {
        let a = PlayerTestEnv.assets
        let e = PlayerEngine(assets: a)
        e.start(script: RenderTests.tutorialName(), entry: 105); e.resume(); e.click(); e.click()
        XCTAssertGreaterThan(e.stats.spritePartsDrawn, 0)
        XCTAssertEqual(e.stats.spritePartsSkipped, 0)
        func px(_ s: SceneState) throws -> Data {
            let img = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: .init(labels: false, message: false)))
            return try XCTUnwrap(img.dataProvider?.data as Data?)
        }
        // sprite variant ≠ 0 mengubah hasil (badan + bagian); versi fase 5 melewatinya.
        var without = e.scene
        for (k, s) in e.scene.sprites where s.variant != 0 { without.sprites[k] = nil }
        XCTAssertNotEqual(without.sprites.count, e.scene.sprites.count)
        XCTAssertNotEqual(try px(e.scene), try px(without))
    }

    /// Bagian kecil digambar di dalam kotak sel 0 (badan) menurut selisih `dest`: ujung kiri-atas bagian = sel 0 + (dest − dest sel 0).
    func testPartCellIsPlacedRelativeToBodyCell() throws {
        let a = PlayerTestEnv.assets
        let row = try XCTUnwrap(a.resolver.tables.stand.enumerated().first { $0.element.variant != 0 && a.spmDocument($0.element.spmFile) != nil })
        let doc = try XCTUnwrap(a.spmDocument(row.element.spmFile))
        let cells = doc.parts[Int(row.element.variant)].cells
        XCTAssertEqual(cells.count, 2)
        // Sprite polos: badan saja (variant 0 dari .spm yang sama) lawan badan + bagian: beda piksel hanya di dalam kotak bagian.
        func render(variant: Int) throws -> (Data, CGRect) {
            var scene = SceneState()
            scene.sprites[57] = SpriteState(layer: 57, spriteId: row.offset, png: nil, variant: variant, positionArg: 0, spm: row.element.spmFile)
            let img = try XCTUnwrap(SceneRenderer.composite(scene, assets: a, options: .init(labels: false, message: false)))
            return (try XCTUnwrap(img.dataProvider?.data as Data?), CGRect(x: 0, y: 0, width: img.width, height: img.height))
        }
        let (body, _) = try render(variant: 0)
        let (both, _) = try render(variant: Int(row.element.variant))
        XCTAssertNotEqual(body, both)
        let part = cells[1].dest
        let w = SceneRenderer.width, h = SceneRenderer.height
        // jangkar layer 57 = standpos[57] = (400, 600); bagian di jangkar + rect dest (tanpa skala)
        let left = 400 + Int(part.left), topY = 600 + Int(part.top)
        let right = left + part.width + 1, bottom = topY + part.height + 1
        for y in 0..<h { for x in 0..<w {
            let o = (y * w + x) * 4
            if body[o..<o + 4] != both[o..<o + 4] {
                XCTAssertTrue(x >= left - 1 && x <= right && y >= topY - 1 && y <= bottom, "piksel beda di luar kotak bagian: (\(x),\(y)) kotak \(left),\(topY)…\(right),\(bottom)")
                return
            }
        } }
    }
}

// MARK: fase 6 (D): latar ber-overlay 0xae

final class BackgroundOverlayTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    /// Baris visual.dat pertama yang punya overlay.
    private func overlayRow() throws -> (index: Int, entry: VisualEntry) {
        let t = PlayerTestEnv.assets.resolver.tables.visual
        let i = try XCTUnwrap(t.firstIndex { !$0.overlay.isEmpty })
        return (i, t[i])
    }

    func testOverlayOffsetsLieInsideTheBackgroundForEveryRow() throws {
        let a = PlayerTestEnv.assets
        var checked = 0
        for v in a.resolver.tables.visual where !v.overlay.isEmpty {
            let main = try XCTUnwrap(a.image(v.file)), ov = try XCTUnwrap(a.image(v.overlay))
            XCTAssertEqual(v.extra.count, 2)
            XCTAssertGreaterThanOrEqual(v.extra[0], 0); XCTAssertGreaterThanOrEqual(v.extra[1], 0)
            XCTAssertLessThanOrEqual(Int(v.extra[0]) + ov.width, main.width, v.overlay)
            XCTAssertLessThanOrEqual(Int(v.extra[1]) + ov.height, main.height, v.overlay)
            checked += 1
        }
        XCTAssertEqual(checked, 578)
    }

    func testEngineStoresOverlayAndMarksBackgroundSeenFlag() throws {
        let (i, v) = try overlayRow()
        let e = PlayerEngine(assets: PlayerTestEnv.assets)
        let r = e.call(function: 0xae, args: [Int32(i), 0, 100, 100, 100], flags: [0, 0, 0, 0, 0], interpreter: try dummyInterpreter())
        XCTAssertFalse(r.yield)
        let bg = try XCTUnwrap(e.scene.background)
        XCTAssertEqual(bg.file, v.file); XCTAssertEqual(bg.overlay, v.overlay)
        XCTAssertEqual(bg.overlayX, Int(v.extra[0])); XCTAssertEqual(bg.overlayY, Int(v.extra[1]))
        XCTAssertEqual(e.stats.overlaysDrawn, 1)
        XCTAssertEqual(e.stats.backgroundArgsIgnored, 0)
        XCTAssertEqual(e.flagTables[0x162]?[Int32(i)], 1)   // exe 0x4500d0: tabel flag 0x162[a0] ← 1
    }

    func testNonDefaultBackgroundArgsAreCountedNotApplied() throws {
        let e = PlayerEngine(assets: PlayerTestEnv.assets)
        _ = e.call(function: 0xae, args: [0, 0x20000, 100, 100, 100], flags: [0, 0, 0, 0, 0], interpreter: try dummyInterpreter())
        _ = e.call(function: 0xae, args: [0, 0, 30, 100, 100], flags: [0, 0, 0, 0, 0], interpreter: try dummyInterpreter())
        XCTAssertEqual(e.stats.backgroundArgsIgnored, 2)
    }

    func testRenderedOverlayChangesPixelsOnlyInsideItsRectangle() throws {
        let a = PlayerTestEnv.assets
        let (i, v) = try overlayRow()
        let ov = try XCTUnwrap(a.image(v.overlay)), main = try XCTUnwrap(a.image(v.file))
        func px(_ bg: BackgroundState) throws -> Data {
            var s = SceneState(); s.background = bg
            let img = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: .init(labels: false, message: false)))
            return try XCTUnwrap(img.dataProvider?.data as Data?)
        }
        let plain = try px(BackgroundState(index: i, file: v.file, overlay: ""))
        var with = BackgroundState(index: i, file: v.file, overlay: v.overlay); with.overlayX = Int(v.extra[0]); with.overlayY = Int(v.extra[1])
        let drawn = try px(with)
        XCTAssertNotEqual(plain, drawn)
        let w = SceneRenderer.width, h = SceneRenderer.height
        let sx = Double(w) / Double(main.width), sy = Double(h) / Double(main.height)
        let x0 = Int(Double(v.extra[0]) * sx) - 1, y0 = Int(Double(v.extra[1]) * sy) - 1
        let x1 = x0 + Int(Double(ov.width) * sx) + 3, y1 = y0 + Int(Double(ov.height) * sy) + 3
        for y in 0..<h { for x in 0..<w where plain[(y * w + x) * 4..<(y * w + x) * 4 + 4] != drawn[(y * w + x) * 4..<(y * w + x) * 4 + 4] {
            XCTAssertTrue(x >= x0 && x <= x1 && y >= y0 && y <= y1, "piksel beda di luar overlay (\(x),\(y))"); return
        } }
    }

    private func dummyInterpreter() throws -> ScriptInterpreter {
        let s = try XCTUnwrap(PlayerTestEnv.assets.script(named: "System.bin"))
        return ScriptInterpreter(script: s.file, code: s.code)
    }
}

// MARK: fase 6 (E): garis baris dan ikon di jendela pesan

final class MessageDecorationTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testDecorationAssetsExistInSystemPacWithExpectedSizes() throws {
        let a = PlayerTestEnv.assets
        for (n, w, h) in [("messageline.png", 586, 2), ("messageicon.png", 245, 40), ("messagebox.png", 410, 90), ("faceframe.png", 102, 102)] {
            let img = try XCTUnwrap(a.image(n), n)
            XCTAssertEqual(img.width, w, n); XCTAssertEqual(img.height, h, n)
            XCTAssertEqual(a.library.locate(n)?.archive.url.lastPathComponent, "System.pac")
        }
    }

    private func messageScene() -> SceneState {
        var s = SceneState()
        s.windowOpen = true
        s.message = MessageState(name: "", text: "satu\ndua", voice: nil, characterId: -1, spriteId: -1, face: nil, approximated: false)
        return s
    }

    private func px(_ s: SceneState, icon: Bool) throws -> [UInt8] {
        let img = try XCTUnwrap(SceneRenderer.composite(s, assets: PlayerTestEnv.assets, options: .init(labels: false, waitIcon: icon)))
        return [UInt8](try XCTUnwrap(img.dataProvider?.data as Data?))
    }

    func testWaitIconOnlyChangesPixelsInsideItsCell() throws {
        let with = try px(messageScene(), icon: true), without = try px(messageScene(), icon: false)
        XCTAssertNotEqual(with, without)
        let w = SceneRenderer.width, h = SceneRenderer.height
        let cx = Int(SceneRenderer.iconCenter.x), cy = Int(SceneRenderer.iconCenter.y), r = Int(SceneRenderer.iconCell / 2) + 1
        var changed = 0
        for y in 0..<h { for x in 0..<w where with[(y * w + x) * 4..<(y * w + x) * 4 + 4] != without[(y * w + x) * 4..<(y * w + x) * 4 + 4] {
            changed += 1
            XCTAssertTrue(abs(x - cx) <= r && abs(y - cy) <= r, "piksel beda di luar ikon (\(x),\(y))")
        } }
        XCTAssertGreaterThan(changed, 20)
    }

    func testLineCountFollowsTextLines() throws {
        var one = messageScene(); one.message!.text = "satu"
        var two = messageScene(); two.message!.text = "satu\ndua"
        // garis ke-2 ada hanya pada pesan 2 baris: bandingkan satu baris piksel di antara baris 2 (di bawah baris teks ke-2, di luar glif)
        let a = try px(one, icon: false), b = try px(two, icon: false)
        let y = Int(SceneRenderer.firstBaseline + SceneRenderer.lineOffset + SceneRenderer.lineHeight)
        let x = Int(SceneRenderer.lineX) + 400, w = SceneRenderer.width
        XCTAssertNotEqual(Array(a[(y * w + x) * 4..<(y * w + x) * 4 + 4]), Array(b[(y * w + x) * 4..<(y * w + x) * 4 + 4]))
    }
}

// MARK: fase 6 (B/C): layar judul digambar dari TitleMenu.spm

final class TitleScreenRenderTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testTitleButtonsAreDrawnFromSpmPartsInsideTheirRectangles() throws {
        let a = PlayerTestEnv.assets
        let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.boot()
        XCTAssertEqual(e.status, .waitingMenu)
        XCTAssertEqual(e.stats.animationsDrawn, 5)
        XCTAssertEqual(e.stats.animationsNotDrawn, 0)
        let ims = e.scene.images.values.sorted { $0.layer < $1.layer }
        XCTAssertEqual(ims.map(\.spmGroup), [0, 1, 2, 3, 5])
        XCTAssertEqual(ims.map { [$0.x, $0.y] }, [[294, 464], [294, 509], [510, 464], [510, 509], [400, 554]])
        let opts = SceneRenderer.Options(labels: false, message: false)
        let full = try XCTUnwrap(SceneRenderer.composite(e.scene, assets: a, options: opts))
        var noImages = e.scene; noImages.images = [:]
        let base = try XCTUnwrap(SceneRenderer.composite(noImages, assets: a, options: opts))
        _ = try? RenderTests.writePNG(full, name: "title-screen.png")
        let p = [UInt8](try XCTUnwrap(full.dataProvider?.data as Data?)), q = [UInt8](try XCTUnwrap(base.dataProvider?.data as Data?))
        // semua piksel yang berbeda harus jatuh di dalam gabungan kotak tombol (dengan margin 1 px)
        let rects = try ims.map { try XCTUnwrap(SceneRenderer.spmPartBounds(file: $0.file, group: $0.spmGroup, anchor: CGPoint(x: $0.x, y: $0.y), assets: a)) }
        var changed = 0
        for y in 0..<600 { for x in 0..<800 where p[(y * 800 + x) * 4..<(y * 800 + x) * 4 + 4] != q[(y * 800 + x) * 4..<(y * 800 + x) * 4 + 4] {
            changed += 1
            XCTAssertTrue(rects.contains { $0.insetBy(dx: -1, dy: -1).contains(CGPoint(x: x, y: y)) }, "piksel beda di luar tombol (\(x),\(y))")
        } }
        XCTAssertGreaterThan(changed, 1000)
        // tombol di dalam kanvas 800×600
        for r in rects { XCTAssertTrue(CGRect(x: 0, y: 0, width: 800, height: 600).contains(r), "\(r)") }
    }
}


// MARK: fase 7 (A): jangkar sprite dari standpos.dat

final class StandPosTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testStandPosTableIsThreeIdenticalCopiesWithCenterRowAt28() throws {
        let t = PlayerTestEnv.assets.resolver.tables.standPos
        XCTAssertEqual(t.count, 87)
        XCTAssertEqual(Array(t[0..<29]), Array(t[29..<58])); XCTAssertEqual(Array(t[0..<29]), Array(t[58..<87]))
        XCTAssertEqual(t[28], StandPosEntry(x: 400, y: 600, flag: 0)); XCTAssertEqual(t[57], t[28])
        XCTAssertTrue(t.allSatisfy { $0.y == 600 })
        XCTAssertEqual(t.indices.filter { t[$0].flag == 1 }, [0, 1, 29, 30, 58, 59])
    }

    func testPairsAreSymmetricAroundCenter() throws {
        let t = PlayerTestEnv.assets.resolver.tables.standPos
        for k in stride(from: 2, to: 28, by: 2) { XCTAssertEqual(t[k].x + t[k + 1].x, 800, "baris \(k)") }
        XCTAssertEqual(t[0].x + t[1].x, 800)
    }

    func testEngineStoresOffsetScaleAndDirectionPerOpcode() throws {
        let a = PlayerTestEnv.assets
        let e = PlayerEngine(assets: a, audio: RecordingAudio())
        let vm = try { () -> ScriptInterpreter in let s = try XCTUnwrap(a.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }()
        _ = e.call(function: 0x120, args: [57, 218, 4, 20, 0, 0, 100, 100, 100], flags: Array(repeating: 0, count: 9), interpreter: vm)
        var st = try XCTUnwrap(e.scene.sprites[57])
        XCTAssertEqual([st.offsetX, st.offsetY, st.scalePercent, st.entryDirection], [0, 0, 100, 4])
        _ = e.call(function: 0x121, args: [53, 218, -50, 20, 75, 2, 20, 0, 0, 100, 100, 100], flags: Array(repeating: 0, count: 12), interpreter: vm)
        st = try XCTUnwrap(e.scene.sprites[53])
        XCTAssertEqual([st.offsetX, st.offsetY, st.scalePercent, st.entryDirection], [-50, 20, 75, 2])
    }

    func testSpriteOnDifferentLayersLandsOnDifferentColumns() throws {
        let a = PlayerTestEnv.assets
        let spriteId = 218
        func columns(layer: Int) throws -> (Int, Int) {
            var scene = SceneState()
            let sp = try XCTUnwrap(a.resolver.sprite(spriteId))
            scene.sprites[layer] = SpriteState(layer: layer, spriteId: spriteId, png: sp.entry.spriteName + ".png", variant: Int(sp.entry.variant), positionArg: 0, spm: sp.entry.spmFile)
            let img = try XCTUnwrap(SceneRenderer.composite(scene, assets: a, options: .init(labels: false, message: false)))
            let d = [UInt8](try XCTUnwrap(img.dataProvider?.data as Data?))
            let empty = try XCTUnwrap(SceneRenderer.composite(SceneState(), assets: a, options: .init(labels: false, message: false)))
            let e0 = [UInt8](try XCTUnwrap(empty.dataProvider?.data as Data?))
            var minX = 800, maxX = -1
            for y in 0..<600 { for x in 0..<800 where d[(y * 800 + x) * 4..<(y * 800 + x) * 4 + 4] != e0[(y * 800 + x) * 4..<(y * 800 + x) * 4 + 4] { minX = min(minX, x); maxX = max(maxX, x) } }
            return (minX, maxX)
        }
        let center = try columns(layer: 57), left = try columns(layer: 53), right = try columns(layer: 54)
        XCTAssertLessThan(left.1 - left.0, 800)
        XCTAssertLessThan(left.0, center.0); XCTAssertGreaterThan(right.0, center.0)
        XCTAssertEqual((center.0 + center.1) / 2, 407, accuracy: 20)   // badan 537 px, rect (−261…276) → pusat = 400 + 7,5
    }
}

// MARK: fase 7 (B): fungsi tersisa

final class RemainingFunctionTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func vm() throws -> ScriptInterpreter { let s = try XCTUnwrap(PlayerTestEnv.assets.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }
    private func call(_ e: PlayerEngine, _ f: Int, _ a: [Int32] = []) throws { _ = e.call(function: f, args: a, flags: Array(repeating: 0, count: a.count), interpreter: try vm()) }

    func testClassificationOfStudiedFunctions() {
        XCTAssertEqual(PlayerFunctions.support(0x1), .verified)
        XCTAssertEqual(PlayerFunctions.support(0x18e), .approximated)
        XCTAssertEqual(PlayerFunctions.support(0x177), .verified)      // stopSEChannel (exe FUN_0044ac80), dulu diabaikan
        XCTAssertEqual(PlayerFunctions.support(0x17c), .verified)      // waitSE (exe FUN_0044adc0), dulu diabaikan
        for f in [0x6d, 0x91, 0x23, 0x2a, 0x2b, 0x21, 0x22, 0x81, 0x184] { XCTAssertEqual(PlayerFunctions.support(f), .noop, "0x\(String(f, radix: 16))") }
        for f in [0x54, 0x5b] { XCTAssertEqual(PlayerFunctions.support(f), .approximated, "0x\(String(f, radix: 16))") }   // fase 10 langkah 4
        for f in [0x131, 0x4f, 0xd7, 0xc3, 0xdc, 0xcf, 0xd0, 0xb2, 0xb7, 0xb0, 0xb5, 0x12e, 0x12b, 0x53, 0x55, 0x58, 0x13a, 0x140] { XCTAssertEqual(PlayerFunctions.support(f), .approximated, "0x\(String(f, radix: 16))") }   // fase 8
        XCTAssertEqual(PlayerFunctions.support(0x7e), .verified)
        for f in [0x6f, 0x73, 0x74, 0x142, 0x144] { XCTAssertEqual(PlayerFunctions.support(f), .verified, "keluarga tunggu aksi (dibaca di exe 22 Okt): 0x\(String(f, radix: 16))") }
        for f in [0x11, 0x12] { XCTAssertEqual(PlayerFunctions.support(f), .noop, "CControlBar: 0x\(String(f, radix: 16))") }
        // sengaja tetap belum didukung: UI (0x1a); objek animasi (0x176) didukung (dugaan) sejak audit korpus; 0x2c (simpan otomatis, dugaan) dan 0x2d (penanda titik simpan, tanpa efek) didukung sejak fase 10 langkah 2
        for f in [Int]() { XCTAssertEqual(PlayerFunctions.support(f), .unsupported, "0x\(String(f, radix: 16))") }
        XCTAssertEqual(PlayerFunctions.support(0x2c), .approximated); XCTAssertEqual(PlayerFunctions.support(0x2d), .noop); XCTAssertEqual(PlayerFunctions.support(0xe), .approximated)   // video: fase 10 langkah 3
    }

    func testResetSceneClearsSceneAndFramesButKeepsBGM() throws {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio())
        e.start(script: RenderTests.tutorialName(), entry: 105); e.resume(); e.click(); e.click()
        XCTAssertFalse(e.scene.sprites.isEmpty); XCTAssertNotNil(e.scene.background)
        let bgm = e.scene.bgm
        e.galleryPlayback = true
        try call(e, 0x1)
        XCTAssertTrue(e.scene.sprites.isEmpty); XCTAssertNil(e.scene.background); XCTAssertNil(e.scene.message); XCTAssertTrue(e.scene.images.isEmpty)
        XCTAssertEqual(e.scene.bgm, bgm); XCTAssertFalse(e.galleryPlayback); XCTAssertTrue(e.frames.isEmpty)
    }

    func testStopChannelAStopsBGM() throws {
        let audio = RecordingAudio()
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: audio)
        try call(e, 0x18e)
        XCTAssertEqual(audio.events, [.stopBGM])
        XCTAssertNil(e.scene.bgm)
    }

    func testNoopFunctionsLeaveTheSceneUntouched() throws {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio())
        e.start(script: RenderTests.tutorialName(), entry: 105); e.resume(); e.click(); e.click()
        let before = e.scene
        for (f, a) in [(0x84, [100, 3, -1]), (0x6d, [10, 73]), (0x177, [-1, 200, 0]), (0x91, [-1]), (0x23, []), (0x184, [50])] as [(Int, [Int32])] { try call(e, f, a) }
        XCTAssertEqual(e.scene, before)
        XCTAssertEqual(e.stats.unsupported.count, 0)
    }

    /// Korpus: sebelum fase 7 ada 77 id (4.793 panggilan) tak didukung; sesudahnya 11 id (29 panggilan) dari 145 id dan 224.099 panggilan.
    func testCorpusCoverage() throws {
        let a = PlayerTestEnv.assets
        var count: [Int: Int] = [:]
        for n in a.library.list() where n.lowercased().hasSuffix(".bin") {
            guard let f = try? ScriptFile(data: try a.library.read(n)) else { continue }
            for c in f.calls() { count[c.function, default: 0] += 1 }
        }
        XCTAssertEqual(count.count, 145); XCTAssertEqual(count.values.reduce(0, +), 224_099)
        let un = count.filter { PlayerFunctions.support($0.key) == .unsupported }
        XCTAssertEqual(un.count, 0)                                                    // `0x1a` didukung (tanggal permainan); tidak ada fungsi tak didukung lagi di korpus
        XCTAssertTrue(un.isEmpty)     // 0x3/0x4 = layar Muat/Konfigurasi (fase 10); 0x5–0x8 = layar pengganti (§23); 0x2c/0x2d didukung sejak fase 10
    }

    /// Tombol Start: 400 klik otomatis tanpa berhenti dan tanpa fungsi tak didukung; tombol lain hanya memicu layar sistem 0x3/0x4.
    func testTitleButtonsRunWithoutUnsupportedFunctionsExceptSystemScreens() {
        let a = PlayerTestEnv.assets
        let probe = PlayerEngine(assets: a, audio: RecordingAudio()); probe.boot()
        var unsupportedSeen = Set<Int>()
        for l in probe.scene.images.values.filter(\.isButton).map(\.layer).sorted() {
            let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.boot()
            e.chooseLayer(l); e.runAutoClicking(maxClicks: l == 14 ? 400 : 40)
            unsupportedSeen.formUnion(e.stats.unsupported.keys)
            if case .stopped(let m) = e.status { XCTFail("tombol \(l) berhenti: \(m)") }
            if l == 14 { XCTAssertGreaterThan(e.stats.calls, 2000); XCTAssertGreaterThanOrEqual(e.stats.messages, 400) }
        }
        XCTAssertTrue(unsupportedSeen.isEmpty, "0x3/0x4 menjadi layar sistem (§23); \(unsupportedSeen)")
    }
}

// MARK: fase 7 (C): gaya teks pesan

final class TextStyleTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func msgScene(_ text: String, name: String = "") -> SceneState {
        var s = SceneState(); s.windowOpen = true
        s.background = BackgroundState(index: 0, file: "white.bmp", overlay: "")          // latar terang: hanya tepi huruf yang gelap (dasar adegan kini hitam murni)
        s.message = MessageState(name: name, text: text, voice: nil, characterId: -1, spriteId: -1, face: nil, approximated: false)
        return s
    }
    private func pixels(_ s: SceneState) throws -> [UInt8] {
        let img = try XCTUnwrap(SceneRenderer.composite(s, assets: PlayerTestEnv.assets, options: .init(labels: false, waitIcon: false)))
        XCTAssertEqual([img.width, img.height], [800, 600])   // ukuran logis tetap, bukan ukuran layar
        return [UInt8](try XCTUnwrap(img.dataProvider?.data as Data?))
    }
    private func darkExtent(_ d: [UInt8], rows: ClosedRange<Int>) -> (minX: Int, maxX: Int)? {
        var lo = 800, hi = -1
        for y in rows { for x in 150..<780 {
            let o = (y * 800 + x) * 4
            if d[o] < 25 && d[o + 1] < 30 && d[o + 2] < 20 { lo = min(lo, x); hi = max(hi, x) }   // warna tepi (11,15,5)
        } }
        return hi >= 0 ? (lo, hi) : nil
    }

    func testHalfWidthAdvanceIsElevenPixels() throws {
        let f = PlayerTestEnv.assets.font(size: SceneRenderer.TextStyle.size)
        var g = CTFontGetGlyphWithName(f, "n" as CFString); var adv = CGSize.zero
        _ = CTFontGetAdvancesForGlyphs(f, .horizontal, &g, &adv, 1)
        XCTAssertEqual(adv.width, 13, accuracy: 0.01)                     // font game monospace: 0,5 em
        XCTAssertEqual(adv.width * SceneRenderer.TextStyle.xScale(for: f), 11, accuracy: 0.01)
    }

    func test48HalfWidthCharactersSpanAboutFiveHundredTwentyEightPixels() throws {
        let d = try pixels(msgScene(String(repeating: "m", count: 48)))
        let e = try XCTUnwrap(darkExtent(d, rows: 470...505))
        // 48 × 11 = 528 + tepi gelap ≈ 2 × 1,8; di tangkapan asli: 175…705 (531)
        XCTAssertEqual(Double(e.maxX - e.minX + 1), 531, accuracy: 8)
        XCTAssertEqual(Double(e.minX), 175, accuracy: 3)
    }

    func testLeadingSpacesOfALineAreNotDrawn() throws {
        XCTAssertEqual(try pixels(msgScene("satu\n dua")), try pixels(msgScene("satu\ndua")))
    }

    func testOutlineIsDarkAndFillIsLightWithAGradient() throws {
        let d = try pixels(msgScene("H"))
        var darkCount = 0, light = 0, topLum = 0.0, bottomLum = 0.0, tn = 0.0, bn = 0.0
        let top = Int(SceneRenderer.firstBaseline) - 19, bottom = Int(SceneRenderer.firstBaseline) - 2
        for y in (top - 4)...(Int(SceneRenderer.firstBaseline) + 3) { for x in 170..<200 {
            let o = (y * 800 + x) * 4, lum = 0.299 * Double(d[o]) + 0.587 * Double(d[o + 1]) + 0.114 * Double(d[o + 2])
            if d[o] < 25 && d[o + 1] < 30 { darkCount += 1 }
            if lum > 150 && d[o] > 140 && d[o + 2] > 125 { light += 1 }
            if y <= top + 4, lum > 200 { topLum += lum; tn += 1 }
            if y >= bottom - 3, d[o] > 120, abs(Int(d[o]) - Int(d[o + 2])) < 40, lum < 200, lum > 120 { bottomLum += lum; bn += 1 }
        } }
        XCTAssertGreaterThan(darkCount, 30); XCTAssertGreaterThan(light, 20)
        if tn > 0, bn > 0 { XCTAssertGreaterThan(topLum / tn, bottomLum / bn) }   // atas lebih terang daripada bawah
    }

    func testFacePortraitIsDrawnAtNativeSizeAndClippedByTheBottomEdge() throws {
        var s = msgScene("a"); s.message!.face = "F_S01_MOMO_0_04A_02_01_N.png"
        let withFace = try pixels(s); s.message!.face = nil
        let without = try pixels(s)
        XCTAssertNotEqual(withFace, without)
        // perbedaan hanya di dalam kotak wajah (−5, 382, 260×260) ∩ kanvas
        for y in 0..<600 { for x in 0..<800 where withFace[(y * 800 + x) * 4..<(y * 800 + x) * 4 + 4] != without[(y * 800 + x) * 4..<(y * 800 + x) * 4 + 4] {
            XCTAssertTrue(x <= 255 && y >= 382, "(\(x),\(y))"); return
        } }
    }
}
