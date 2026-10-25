import XCTest
import CoreGraphics
@testable import CintaiAkuReaderPlayer
@testable import CintaiAkuReader

final class FingerAndMouseButtonMappingTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testFingerCountMapsToButtons() {
        XCTAssertEqual(PointerButton.forFingerCount(1), .left)
        XCTAssertEqual(PointerButton.forFingerCount(2), .right)
        XCTAssertEqual(PointerButton.forFingerCount(3), .middle)
        XCTAssertEqual(PointerButton.forFingerCount(5), .middle)
    }
    func testButtonMaskMapsToButtons() {
        XCTAssertEqual(PointerButton.fromButtonMask(1), .left)
        XCTAssertEqual(PointerButton.fromButtonMask(2), .right)
        XCTAssertEqual(PointerButton.fromButtonMask(4), .middle)
        XCTAssertEqual(PointerButton.fromButtonMask(3), .right)          // utama+sekunder: kanan menang
        XCTAssertEqual(PointerButton.fromButtonMask(0), .left)
    }
}

final class TouchScrollTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testSwipingUpScrollsDownInSteps() {
        var s = TouchScroll(step: 28)
        XCTAssertEqual(s.add(dy: -10), []); XCTAssertFalse(s.didScroll)
        XCTAssertEqual(s.add(dy: -20), [1])                              // total −30 → satu langkah, sisa −2
        XCTAssertTrue(s.didScroll)
        XCTAssertEqual(s.add(dy: -60), [1, 1])                           // sisa −62 → dua langkah
    }
    func testSwipingDownScrollsUp() {
        var s = TouchScroll(step: 28)
        XCTAssertEqual(s.add(dy: 57), [-1, -1])
    }
    func testSmallJitterNeverScrolls() {
        var s = TouchScroll(step: 28)
        for _ in 0..<20 { XCTAssertEqual(s.add(dy: 1), []); XCTAssertEqual(s.add(dy: -1), []) }
        XCTAssertFalse(s.didScroll)
    }
}

final class HIDKeyMapTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testLettersMatchMacVirtualKeyCodes() {
        XCTAssertEqual(HIDKeyMap.macKeyCode(forHIDUsage: 0x04), 0)       // A
        XCTAssertEqual(HIDKeyMap.macKeyCode(forHIDUsage: 0x1D), 6)       // Z
        XCTAssertEqual(HIDKeyMap.macKeyCode(forHIDUsage: 0x1B), 7)       // X
        XCTAssertEqual(HIDKeyMap.macKeyCode(forHIDUsage: 0x06), 8)       // C
        XCTAssertEqual(HIDKeyMap.macKeyCode(forHIDUsage: 0x05), 11)      // B
    }
    func testEveryLetterIsDistinctAndNamedByInputMap() {
        let names = (0x04...0x1D).compactMap { HIDKeyMap.macKeyCode(forHIDUsage: $0) }.map { InputMap.name(code: $0) }
        XCTAssertEqual(names.joined(), "ABCDEFGHIJKLMNOPQRSTUVWXYZ")
    }
    func testDigitsFunctionKeysAndNavigation() {
        XCTAssertEqual((0x1E...0x27).compactMap { HIDKeyMap.macKeyCode(forHIDUsage: $0) }.map { InputMap.name(code: $0) }.joined(), "1234567890")
        XCTAssertEqual((0x3A...0x45).compactMap { HIDKeyMap.macKeyCode(forHIDUsage: $0) }.map { InputMap.name(code: $0) }.joined(separator: ","), "F1,F2,F3,F4,F5,F6,F7,F8,F9,F10,F11,F12")
        XCTAssertEqual(HIDKeyMap.macKeyCode(forHIDUsage: 0x28), 36); XCTAssertEqual(HIDKeyMap.macKeyCode(forHIDUsage: 0x29), 53)
        XCTAssertEqual(HIDKeyMap.macKeyCode(forHIDUsage: 0x2C), 49); XCTAssertEqual(HIDKeyMap.macKeyCode(forHIDUsage: 0x2B), 48)
        XCTAssertEqual([0x50, 0x4F, 0x51, 0x52].compactMap { HIDKeyMap.macKeyCode(forHIDUsage: $0) }, [123, 124, 125, 126])
    }
    func testUnknownAndModifierUsagesAreNil() {
        XCTAssertNil(HIDKeyMap.macKeyCode(forHIDUsage: 0xE0)); XCTAssertNil(HIDKeyMap.macKeyCode(forHIDUsage: 0x00)); XCTAssertNil(HIDKeyMap.macKeyCode(forHIDUsage: 0x100))
        XCTAssertTrue(HIDKeyMap.controlUsages.contains(0xE4)); XCTAssertTrue(HIDKeyMap.shiftUsages.contains(0xE1))
    }
    func testDefaultGameKeysAreReachableFromAHardwareKeyboard() {
        // A/B/C bawaan = Z, X, C dan pintasan F1…F7: semuanya punya kode HID
        let usages = Set((0x04...0x45).compactMap { HIDKeyMap.macKeyCode(forHIDUsage: $0) })
        for r in InputMap.keyRoles { XCTAssertTrue(usages.contains(r.code), "peran \(r.role) kode \(r.code)") }
    }
}

final class GameFolderLocatorTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func tmp() -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-loc-\(UUID().uuidString)"); try! FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u
    }
    private func fill(_ dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for n in GameFolderCheck.required { FileManager.default.createFile(atPath: dir.appendingPathComponent(n).path, contents: Data([0])) }
    }
    func testFindsGameDirectlyInDocuments() {
        let d = tmp(); fill(d)
        XCTAssertEqual(GameFolderLocator.find(inDocuments: d)?.standardizedFileURL, d.standardizedFileURL)
    }
    func testFindsGameInSubfolderCopiedWholeFromTheMac() {
        let d = tmp(); try? FileManager.default.createDirectory(at: d.appendingPathComponent("lain"), withIntermediateDirectories: true)
        let g = d.appendingPathComponent("Majikoi! Love Me Seriously!"); fill(g)
        XCTAssertEqual(GameFolderLocator.find(inDocuments: d)?.lastPathComponent, "Majikoi! Love Me Seriously!")
    }
    /// Majikoi S ditandai `Effect.pac`; peringatan "tidak ada" memakai daftar S (satu `Voice.pac`, tanpa font Motoya) dan game pertama tidak berubah.
    func testMajikoiSFolderIsRecognisedAndWarnsWithItsOwnList() {
        let one = tmp(); fill(one)
        XCTAssertFalse(GameFolderCheck(folder: one).isMajikoiS)
        XCTAssertTrue(GameFolderCheck(folder: one).missingRecommended.contains("Voice2.pac"))
        let s = tmp(); fill(s)
        for n in ["Effect.pac", "Bgm.pac", "Se.pac", "Thumbnail.pac", "Voice.pac"] { FileManager.default.createFile(atPath: s.appendingPathComponent(n).path, contents: Data([0])) }
        let c = GameFolderCheck(folder: s)
        XCTAssertTrue(c.canStart); XCTAssertTrue(c.isMajikoiS)
        XCTAssertEqual(c.missingRecommended, [], "S tidak memerlukan Voice2–4")
        XCTAssertFalse(c.message.contains("MotoyaLMaruM"), "font Motoya bukan bagian S")
    }
    func testIncompleteFolderIsNotChosen() {
        let d = tmp(); FileManager.default.createFile(atPath: d.appendingPathComponent("Script.pac").path, contents: Data([0]))
        XCTAssertNil(GameFolderLocator.find(inDocuments: d))
    }
    func testEmptyOrMissingDocumentsGivesNil() {
        XCTAssertNil(GameFolderLocator.find(inDocuments: tmp()))
        XCTAssertNil(GameFolderLocator.find(inDocuments: URL(fileURLWithPath: "/nonexistent-\(UUID().uuidString)")))
    }
    func testCandidatesListDocumentsFirstThenSubfoldersByName() {
        let d = tmp(); for n in ["b", "a", "10", "2"] { try! FileManager.default.createDirectory(at: d.appendingPathComponent(n), withIntermediateDirectories: true) }
        FileManager.default.createFile(atPath: d.appendingPathComponent("berkas.txt").path, contents: Data())
        let c = GameFolderLocator.candidates(in: d)
        XCTAssertEqual(c.first, d); XCTAssertEqual(c.dropFirst().map(\.lastPathComponent), ["2", "10", "a", "b"])
    }
}

@MainActor final class TouchRevealsToolbarTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func model() -> PlayerModel {
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-tt-\(UUID().uuidString)")
        m.frameSource = FixedFrames(1)
        let name = a.library.list().first { $0.lowercased().hasPrefix("act_t") }!
        m.engine.realtime = true; m.engine.start(script: name, entry: 105); m.engine.resume()
        for _ in 0..<3000 { if m.engine.status == .waitingClick, m.engine.scene.message?.isFullyShown == true { break }; m.tick() }
        return m
    }
    func testTouchInTheBottomBandOpensTheBarInsteadOfClicking() {
        let m = model()
        XCTAssertTrue(m.revealToolbarForTouch(CGPoint(x: 400, y: 590)))
        for _ in 0..<30 { m.tick() }
        XCTAssertEqual(m.toolbarSlide, 1)
    }
    func testTouchElsewhereIsNotConsumed() {
        let m = model()
        XCTAssertFalse(m.revealToolbarForTouch(CGPoint(x: 400, y: 300)))
        XCTAssertEqual(m.toolbarSlide, 0)
    }
    func testOnceTheBarIsOpenTouchesReachItsButtons() {
        let m = model()
        _ = m.revealToolbarForTouch(CGPoint(x: 400, y: 590)); for _ in 0..<30 { m.tick() }
        XCTAssertFalse(m.revealToolbarForTouch(CGPoint(x: 400, y: 590)))      // bar sudah terbuka → ketukan berikutnya diteruskan sebagai klik
    }
    func testNotRevealedWhileAutoIsOn() {
        let m = model(); m.autoMode = true
        XCTAssertFalse(m.revealToolbarForTouch(CGPoint(x: 400, y: 590)))      // bar mode yang menempati area itu harus bisa diketuk
    }
    func testNotRevealedWhenTheToolbarOptionIsOff() {
        let m = model(); m.settings.showToolbar = false
        XCTAssertFalse(m.revealToolbarForTouch(CGPoint(x: 400, y: 590)))
    }
}

@MainActor final class EdgeBarTouchTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func model() -> PlayerModel {
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-eb-\(UUID().uuidString)")
        m.frameSource = FixedFrames(1)
        let name = a.library.list().first { $0.lowercased().hasPrefix("act_t") }!
        m.engine.realtime = true; m.engine.start(script: name, entry: 105); m.engine.resume()
        for _ in 0..<3000 { if m.engine.status == .waitingClick, m.engine.scene.message?.isFullyShown == true { break }; m.tick() }
        return m
    }
    private func settle(_ m: PlayerModel) { for _ in 0..<40 { m.tick() } }

    func testLeftMarginTapOpensAndClosesTheControlBarWithoutPointer() {
        let m = model()
        XCTAssertTrue(m.toggleEdgeBar(.control)); settle(m)
        XCTAssertEqual(m.toolbarSlide, 1); XCTAssertTrue(m.toolbarLocked)
        XCTAssertTrue(m.toggleEdgeBar(.control)); settle(m)
        XCTAssertEqual(m.toolbarSlide, 0); XCTAssertFalse(m.toolbarLocked)
    }
    func testRightMarginTapOpensAndClosesTheQuicksaveBar() {
        let m = model()
        XCTAssertTrue(m.toggleEdgeBar(.quickSave)); settle(m)
        XCTAssertGreaterThan(m.saveBar.slide, 0.99); XCTAssertTrue(m.saveBar.locked)
        XCTAssertTrue(m.toggleEdgeBar(.quickSave)); settle(m)
        XCTAssertEqual(m.saveBar.slide, 0); XCTAssertFalse(m.saveBar.locked)
    }
    func testMarginTapsDoNothingWhenTheBarIsNotAllowed() {
        let m = model(); m.autoMode = true
        XCTAssertFalse(m.toggleEdgeBar(.control)); XCTAssertFalse(m.toolbarLocked)             // AUTO: bar kontrol tidak boleh (permintaan sebelumnya)
        m.settings.quicksaveEnabled = false
        XCTAssertFalse(m.toggleEdgeBar(.quickSave)); XCTAssertFalse(m.saveBar.locked)           // quicksave dimatikan di Config
    }
    func testMarginTapNeverClicksTheScene() {
        let m = model(); let before = m.engine.status
        _ = m.toggleEdgeBar(.control); _ = m.toggleEdgeBar(.quickSave); settle(m)
        XCTAssertEqual(m.engine.status, before)                                                // teks tidak maju
    }
    func testRightStripTouchRevealsTheQuicksaveBarOnlyWhenHidden() {
        let m = model()
        XCTAssertFalse(m.revealSaveBarForTouch(CGPoint(x: 400, y: 300)))
        XCTAssertTrue(m.revealSaveBarForTouch(CGPoint(x: 790, y: 300))); settle(m)
        XCTAssertGreaterThan(m.saveBar.slide, 0.99)
        XCTAssertFalse(m.revealSaveBarForTouch(CGPoint(x: 790, y: 300)))                        // bar terbuka → ketukan berikut diteruskan ke bar
    }
    func testPointerIsKeptAfterTouchOnlyAtTheBottomAndRightEdges() {
        XCTAssertTrue(PlayerModel.touchKeepsPointer(CGPoint(x: 100, y: 590)))
        XCTAssertTrue(PlayerModel.touchKeepsPointer(CGPoint(x: 795, y: 100)))
        XCTAssertFalse(PlayerModel.touchKeepsPointer(CGPoint(x: 400, y: 300)))
    }
}

final class SideMarginLayoutTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testLandscapeIPadAirHasBlackSidesAndFourByThreeScreenHasNone() {
        XCTAssertEqual(EdgeZoneLayout.sideMargin(width: 1180, height: 820), (1180 - 820 * 4 / 3) / 2, accuracy: 1e-9)    // iPad Air 11": ±43 pt tiap sisi
        XCTAssertEqual(EdgeZoneLayout.sideMargin(width: 1032, height: 774), 0, accuracy: 1e-9)                          // 4:3 (iPad Pro 13")
        XCTAssertEqual(EdgeZoneLayout.sideMargin(width: 820, height: 1180), 0)                                          // potret: bar di atas/bawah, tidak ada di sisi
    }
    func testTinyMarginsAreNotUsableAsTouchZones() {
        XCTAssertFalse(EdgeZoneLayout.isUsable(margin: 5)); XCTAssertTrue(EdgeZoneLayout.isUsable(margin: 12)); XCTAssertTrue(EdgeZoneLayout.isUsable(margin: 43))
    }
}

final class ScreenAwakeTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    override func tearDown() { ScreenAwake.keepAwake(false); super.tearDown() }
    func testKeepAwakeAppliesOnlyOnChange() {
        var calls: [Bool] = []
        let saved = ScreenAwake.apply; defer { ScreenAwake.apply = saved }
        ScreenAwake.keepAwake(false)                         // keadaan awal bersih
        ScreenAwake.apply = { calls.append($0) }
        ScreenAwake.keepAwake(true); ScreenAwake.keepAwake(true)
        XCTAssertEqual(calls, [true]); XCTAssertTrue(ScreenAwake.isKeepingAwake)
        ScreenAwake.keepAwake(false); ScreenAwake.keepAwake(false)
        XCTAssertEqual(calls, [true, false]); XCTAssertFalse(ScreenAwake.isKeepingAwake)
    }
}

/// Laporan pemain: "La-la-la" dan "Hello, everyone" berakhir dengan karakter aneh; di game asli itu ♪ dan ☆ (glyph Latin-1 dipakai ulang oleh font game).
final class AnsiSymbolGlyphTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testHalfwidthKatakanaMapsBackToTheSameByteInLatinOne() {
        XCTAssertEqual(ansiGlyph("ｲ"), "\u{B2}"); XCTAssertEqual(ansiGlyph("ｩ"), "\u{A9}")
        XCTAssertEqual(ansiGlyph("\u{FF61}"), "\u{A1}"); XCTAssertEqual(ansiGlyph("\u{FF9F}"), "\u{DF}")
        for c in ["a", "A", "♪", "★", "リ", "家", "?", "\u{FF60}", "\u{FFA0}"] { XCTAssertEqual(ansiGlyph(Character(c)), Character(c), c) }
    }
    func testMessageTextKeepsBigSymbolRunAndLength() {
        let p = parseMessageText("La-la-la@s4040ｲ@s2228 I'm l--")
        XCTAssertEqual(p.text, "La-la-la\u{B2} I'm l--")
        XCTAssertEqual(p.sizeRuns, [SizeRun(offset: 10, size: 40, cell: 40), SizeRun(offset: 11, size: 28, cell: 22)])
        XCTAssertEqual(parseMessageText("Hello, everyone@s4040ｩ").text, "Hello, everyone\u{A9}")
        XCTAssertEqual(parseMessageText("@vT00230004 Plain text, no symbols").text, "Plain text, no symbols")
    }
    func testGameFontDrawsTheseCodesAsMusicNoteAndStar() throws {
        let a = PlayerTestEnv.assets
        let font = a.font(size: 100)
        func bounds(_ ch: String) -> CGRect {
            var g = CGGlyph(0); let u = Array(ch.utf16)
            XCTAssertTrue(CTFontGetGlyphsForCharacters(font, u, &g, u.count), ch); XCTAssertNotEqual(g, 0, ch)
            return CTFontGetBoundingRectsForGlyphs(font, .horizontal, &g, nil, 1)
        }
        // bentuk sama dengan simbol aslinya (rasio tinggi:lebar identik), hanya versi setengah-lebar (±55% ukuran)
        let two = bounds("\u{B2}"), note = bounds("\u{266A}"), digitTwo = bounds("2")
        XCTAssertEqual(two.height / two.width, note.height / note.width, accuracy: 0.05)                       // ² di font ini = ♪
        XCTAssertEqual(two.height / note.height, 0.55, accuracy: 0.1)
        XCTAssertGreaterThan(two.height, digitTwo.height * 0.6)                                                // bukan pangkat dua biasa
        let copy = bounds("\u{A9}"), star = bounds("\u{2606}")
        XCTAssertEqual(copy.height / copy.width, star.height / star.width, accuracy: 0.05)                     // © di font ini = ☆
        XCTAssertEqual(copy.height / star.height, 0.55, accuracy: 0.1)
    }
    func testNoHalfwidthKatakanaRemainsInTheAnnotatedCorpusPattern() throws {
        // seluruh pesan korpus yang memakai pola `@s….X@s…` setelah diurai tidak lagi mengandung katakana setengah-lebar
        let a = PlayerTestEnv.assets
        var checked = 0
        for name in a.library.list() where name.lowercased().hasPrefix("act_") && name.lowercased().hasSuffix(".bin") {
            guard let f = try? ScriptFile(data: try a.library.read(name)) else { continue }
            for i in 0..<f.rawStrings.count {
                let s = f.string(i); guard s.contains("@s") else { continue }
                let t = parseMessageText(s).text
                XCTAssertFalse(t.unicodeScalars.contains { (0xFF61...0xFF9F).contains($0.value) }, "\(name): \(s.prefix(40))")
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 1000)
    }
}

/// Simpanan lama (dibuat sebelum perbaikan simbol) tidak boleh menampilkan ｲ/ｩ lagi di pesan yang sedang tampil maupun di backlog.
@MainActor final class OldSaveSymbolMigrationTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testLoadingASaveWithOldKatakanaTextRestoresTheSymbols() throws {
        let a = PlayerTestEnv.assets
        let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = true
        let name = a.library.list().first { $0.lowercased().hasPrefix("act_t") }!
        e.start(script: name, entry: 105); e.resume()
        for _ in 0..<3000 { if e.status == .waitingClick, e.scene.message?.isFullyShown == true { break }; e.advance() }
        var save = try XCTUnwrap(e.makeSave())
        save.backlog = [BacklogEntry(name: "Test", text: "La-la-laｲ I'm l--", voice: nil, key: "k1"), BacklogEntry(name: "Test", text: "Hi allｩ", voice: nil, key: "k2")]
        if var m = save.scene.message { m.text = "Hello, everyoneｩ"; save.scene.message = m }
        let f = PlayerEngine(assets: a, audio: NullAudio())
        XCTAssertTrue(f.load(save))
        XCTAssertEqual(f.backlog.map(\.text), ["La-la-la\u{B2} I'm l--", "Hi all\u{A9}"])
        XCTAssertEqual(f.scene.message?.text, "Hello, everyone\u{A9}")
    }
    func testWholeStringHelperLeavesOrdinaryTextAlone() {
        XCTAssertEqual(ansiGlyphs(in: "Plain text, 123! ♪ ★ リ"), "Plain text, 123! ♪ ★ リ")
        XCTAssertEqual(ansiGlyphs(in: "aｲbｩc"), "a\u{B2}b\u{A9}c")
    }
}
