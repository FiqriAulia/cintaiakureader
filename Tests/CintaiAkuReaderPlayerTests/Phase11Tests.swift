import XCTest
import CoreGraphics
import ImageIO
import AVFoundation
import CintaiAkuReader
@testable import CintaiAkuReaderPlayer

/// Fase 10 langkah 2: Muat/Simpan (bar kanan, menu penuh, dialog, penyimpanan slot). docs/script-format.md 26.
final class SaveStoreTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func tempDir() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-store-\(UUID().uuidString)") }

    private func sampleSave() throws -> PlayerEngine.SaveFile {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()); e.realtime = true
        let name = PlayerTestEnv.assets.library.list().first { $0.lowercased().hasPrefix("act_r") }!
        e.start(script: name, entry: 400); e.resume()
        for _ in 0..<3000 where e.status == .waitingEffect { e.advance(frames: 1) }
        return try XCTUnwrap(e.makeSave())
    }

    func testSlotRangeAndDateFormat() {
        XCTAssertTrue(SaveStore.isValid(1)); XCTAssertTrue(SaveStore.isValid(100)); XCTAssertTrue(SaveStore.isValid(110))
        XCTAssertFalse(SaveStore.isValid(0)); XCTAssertFalse(SaveStore.isValid(111))
        XCTAssertFalse(SaveStore.isAuto(100)); XCTAssertTrue(SaveStore.isAuto(101))
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let d = cal.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 4, minute: 5, second: 9))!
        XCTAssertEqual(SaveStore.dateText(d, calendar: cal), "2026/03/07 04:05:09")           // "%d/%02d/%02d %02d:%02d:%02d" (exe)
        XCTAssertEqual(SaveStore.thumbnailSize.width, PlayerTestEnv.assets.sysInt(38)); XCTAssertEqual(SaveStore.thumbnailSize.height, PlayerTestEnv.assets.sysInt(39))
    }

    func testWriteReadMetaThumbnailAndReload() throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let store = SaveStore(directory: dir), sv = try sampleSave()
        XCTAssertFalse(store.isOccupied(5))
        let img = try XCTUnwrap(PlayerTestEnv.assets.image("NoData.png"))
        let thumb = try XCTUnwrap(SaveStore.makeThumbnail(from: img))
        XCTAssertEqual(thumb.width, 133); XCTAssertEqual(thumb.height, 100)
        try store.write(5, save: sv, meta: SaveMeta(date: Date(timeIntervalSince1970: 1_700_000_000), title: "judul", comment: ""), thumbnail: thumb)
        XCTAssertTrue(store.isOccupied(5)); XCTAssertEqual(store.meta(5)?.title, "judul")
        XCTAssertEqual(try store.read(5).script, sv.script)
        // instans baru membaca dari disk (metadata dan thumbnail)
        let s2 = SaveStore(directory: dir)
        XCTAssertEqual(s2.occupiedSlots, [5]); XCTAssertEqual(s2.meta(5)?.date, Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertEqual(s2.thumbnail(5)?.width, 133)
        XCTAssertNil(s2.thumbnail(6))
    }

    func testLegacySaveWithoutMetaCountsAsOccupied() throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try JSONEncoder().encode(try sampleSave()).write(to: dir.appendingPathComponent("save_3.json"))     // nama lama fase 8
        let store = SaveStore(directory: dir)
        XCTAssertTrue(store.isOccupied(3)); XCTAssertEqual(store.meta(3)?.title, ""); XCTAssertNoThrow(try store.read(3))
    }

    func testDeleteMoveLockAndComment() throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let store = SaveStore(directory: dir), sv = try sampleSave()
        try store.write(1, save: sv, meta: SaveMeta(date: Date(), title: "a"), thumbnail: nil)
        try store.write(2, save: sv, meta: SaveMeta(date: Date(), title: "b"), thumbnail: nil)
        store.setComment(1, "nama"); store.setLocked(1, true)
        XCTAssertEqual(SaveStore(directory: dir).meta(1)?.comment, "nama"); XCTAssertEqual(SaveStore(directory: dir).meta(1)?.locked, true)
        XCTAssertTrue(store.move(from: 1, to: 2))                                 // menimpa tujuan; kunci dan komentar ikut
        XCTAssertFalse(store.isOccupied(1)); XCTAssertEqual(store.meta(2)?.comment, "nama"); XCTAssertEqual(store.meta(2)?.locked, true)
        XCTAssertFalse(store.move(from: 1, to: 3)); XCTAssertFalse(store.move(from: 2, to: 2)); XCTAssertFalse(store.move(from: 2, to: 111))
        store.delete(2); XCTAssertTrue(store.occupiedSlots.isEmpty)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasPrefix("save_") }.count, 0)
    }

    func testAutoSlotsUseSeparateFilesAndNewest() throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let store = SaveStore(directory: dir), sv = try sampleSave()
        try store.write(101, save: sv, meta: SaveMeta(date: Date(timeIntervalSince1970: 10)), thumbnail: nil)
        try store.write(7, save: sv, meta: SaveMeta(date: Date(timeIntervalSince1970: 5)), thumbnail: nil)
        try store.write(8, save: sv, meta: SaveMeta(date: Date(timeIntervalSince1970: 20)), thumbnail: nil)
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("auto_1.json").path))
        XCTAssertEqual(store.newestSlot(auto: false), 8); XCTAssertEqual(store.newestSlot(auto: true), 101)
        XCTAssertThrowsError(try store.write(0, save: sv, meta: SaveMeta(date: Date()), thumbnail: nil))
    }
}

final class SaveUILogicTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func tempStore(_ filled: [Int]) throws -> (SaveStore, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-ui-\(UUID().uuidString)")
        let store = SaveStore(directory: dir)
        let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.realtime = true
        let name = a.library.list().first { $0.lowercased().hasPrefix("act_r") }!
        e.start(script: name, entry: 400); e.resume()
        for _ in 0..<3000 where e.status == .waitingEffect { e.advance(frames: 1) }
        let sv = try XCTUnwrap(e.makeSave())
        for s in filled { try store.write(s, save: sv, meta: SaveMeta(date: Date(), title: "t\(s)"), thumbnail: nil) }
        return (store, dir)
    }

    func testListScrollTabsAndAutoView() {
        var l = SaveListState()
        XCTAssertEqual(l.slot(row: 0), 1); XCTAssertEqual(l.slot(row: 9), 10)
        l.scroll(by: -5); XCTAssertEqual(l.first, 1)
        l.scroll(by: 200); XCTAssertEqual(l.first, 91); XCTAssertEqual(l.slot(row: 9), 100)       // 100 slot, 10 terlihat
        for (tab, want) in [(0, 1), (1, 25), (2, 50), (3, 75)] { l.jump(tab: tab); XCTAssertEqual(l.first, want); XCTAssertFalse(l.autoView) }   // "Jump to save slot 1/25/50/75"
        l.jump(tab: 4); XCTAssertTrue(l.autoView); XCTAssertEqual(l.slot(row: 0), 101); XCTAssertEqual(l.slot(row: 9), 110)
        let before = l.first; l.scroll(by: 10); XCTAssertEqual(l.first, before)                     // daftar otomatis tidak bergulir
    }

    func testExpandAnimationTakesEightFrames() {
        var l = SaveListState(); l.hover = 3
        l.step(frames: 4); XCTAssertEqual(l.expand[3], 0.5, accuracy: 1e-9)
        l.step(frames: 4); XCTAssertEqual(l.expand[3], 1, accuracy: 1e-9)
        l.step(frames: 100); XCTAssertEqual(l.expand[3], 1)
        l.hover = nil; l.step(frames: 8); XCTAssertEqual(l.expand[3], 0, accuracy: 1e-9)
    }

    /// Bar kanan: tombol 14/25/26 di y 0/535/570 (button.dat) dan 10 baris di y = 35 + 50·i (button.dat 15…24) — angka dari data.
    func testBarLayoutMatchesButtonDat() {
        XCTAssertEqual(a.buttonRows[14].y, 0); XCTAssertEqual(a.buttonRows[25].y, 535); XCTAssertEqual(a.buttonRows[26].y, 570)
        for i in 0..<10 { XCTAssertEqual(a.buttonRows[15 + i].y, Int(SaveUI.rowY(i))); XCTAssertEqual(a.buttonRows[15 + i].x, 0) }
        var b = SaveBarState(); b.slide = 1
        XCTAssertEqual(b.x, 770)
        let w = SaveUI.barWidgets(b)
        XCTAssertEqual(w.filter { if case .slotRow = $0.id { return true } else { return false } }.count, 10)
        XCTAssertEqual(w.first { $0.id == .slotRow(0) }?.rect, CGRect(x: 770, y: 35, width: 30, height: 50))
        XCTAssertEqual(w.first { $0.id == .barLock }?.rect, CGRect(x: 770, y: 570, width: 30, height: 30))
        XCTAssertTrue(SaveBarState().isVisible == false); XCTAssertTrue(SaveUI.barWidgets(SaveBarState()).isEmpty)
        // klip asli: lencana TIDAK memuai; saat disorot muncul kartu thumbnail 145×109 di kiri bar, berpusat pada lencana (baris 1: 8…117 di klip)
        b.list.expand[2] = 1; XCTAssertEqual(SaveUI.barRowX(b, 2), 770); XCTAssertEqual(SaveUI.barRowX(b, 3), 770)
        let c0 = SaveUI.barCardRect(row: 0, barX: 770)
        XCTAssertEqual(c0.maxX, 770); XCTAssertEqual(c0.width, 145); XCTAssertEqual(c0.height, 109); XCTAssertEqual(c0.midY, 60, accuracy: 0.01)
        XCTAssertEqual(c0.minY, 5.5, accuracy: 3)                                                        // klip: 8
        XCTAssertLessThanOrEqual(SaveUI.barCardRect(row: 9, barX: 770).maxY, 600)                       // tidak keluar layar
        b.list.hover = 2; b.list.expand[2] = 1
        let hot = SaveUI.barHotRect(b), card = SaveUI.barCardRect(row: 2, barX: 770)
        XCTAssertTrue(hot.contains(CGPoint(x: card.midX, y: card.midY)))                                 // pointer di kartu menjaga bar terbuka
        XCTAssertEqual(SaveUI.barWidgets(b).filter { $0.id == .slotRow(2) }.count, 2)                   // kartu ikut area klik baris itu
    }

    func testMenuCardIsBelowRowRightAlignedAndFlipsNearTabBar() {
        let r0 = SaveUI.menuCardRect(row: 0)
        XCTAssertEqual(r0.minY, 35 + 50 + 3); XCTAssertEqual(r0.maxX, 770); XCTAssertEqual(r0.width, 145)       // klip: 627…770 × 88…195
        let r9 = SaveUI.menuCardRect(row: 9)
        XCTAssertLessThan(r9.maxY, SaveUI.rowY(9) + 1)                                                      // terlalu rendah → di atas baris
    }

    func testBarClickSemantics() throws {
        let (store, dir) = try tempStore([2]); defer { try? FileManager.default.removeItem(at: dir) }
        var b = SaveBarState(); b.slide = 1
        let w = SaveUI.barWidgets(b)
        let row0 = CGPoint(x: 785, y: 50), row1 = CGPoint(x: 785, y: 100)            // slot 1 (kosong), slot 2 (terisi)
        XCTAssertEqual(b.pointerDown(row0, button: .left, widgets: w, store: store), .save(1))
        XCTAssertEqual(b.pointerDown(row1, button: .left, widgets: w, store: store), .save(2))
        XCTAssertEqual(b.pointerDown(row1, button: .right, widgets: w, store: store), .load(2))
        XCTAssertEqual(b.pointerDown(row0, button: .right, widgets: w, store: store), .notice("Slot 1 kosong"))
        XCTAssertEqual(b.pointerDown(row1, button: .middle, widgets: w, store: store), .toggleLock(2))
        XCTAssertNil(b.pointerDown(row0, button: .middle, widgets: w, store: store))           // slot kosong tak bisa dikunci
        XCTAssertNil(b.pointerDown(CGPoint(x: 785, y: 585), button: .left, widgets: w, store: store)); XCTAssertTrue(b.locked)   // tombol kunci
        _ = b.pointerDown(CGPoint(x: 785, y: 585), button: .left, widgets: w, store: store); XCTAssertFalse(b.locked)
        _ = b.pointerDown(CGPoint(x: 785, y: 550), button: .left, widgets: w, store: store); XCTAssertEqual(b.list.first, 11)   // panah bawah = satu halaman
        _ = b.pointerDown(CGPoint(x: 785, y: 10), button: .left, widgets: w, store: store); XCTAssertEqual(b.list.first, 1)
    }

    func testMenuClickSemantics() throws {
        let (store, dir) = try tempStore([2, 3, 4]); defer { try? FileManager.default.removeItem(at: dir) }
        var m = SaveMenuState(mode: .save)
        let w = SaveUI.menuWidgets(m, assets: a)
        func row(_ i: Int) -> CGPoint { CGPoint(x: 300, y: SaveUI.rowY(i) + 25) }
        XCTAssertEqual(m.pointerDown(row(0), button: .left, widgets: w, store: store), .save(1))
        XCTAssertEqual(m.pointerDown(row(1), button: .middle, widgets: w, store: store), .toggleLock(2))
        XCTAssertEqual(m.pointerDown(row(1), button: .right, widgets: w, store: store), .close)
        var l = SaveMenuState(mode: .load)
        XCTAssertEqual(l.pointerDown(row(1), button: .left, widgets: w, store: store), .load(2))
        XCTAssertEqual(l.pointerDown(row(0), button: .left, widgets: w, store: store), .notice("Slot 1 kosong"))
        // hapus / ubah nama / pindah (tombol mode di bar tab)
        let modeRect = { (n: Int) -> CGPoint in let r = w.first { $0.id == .mode(n) }!.rect; return CGPoint(x: r.midX, y: r.midY) }
        _ = m.pointerDown(modeRect(1), button: .left, widgets: w, store: store); XCTAssertEqual(m.op, .delete)
        XCTAssertEqual(m.pointerDown(row(2), button: .left, widgets: w, store: store), .delete(3))
        XCTAssertNil(m.pointerDown(row(0), button: .left, widgets: w, store: store))                   // kosong: tak ada yang dihapus
        _ = m.pointerDown(modeRect(1), button: .left, widgets: w, store: store); XCTAssertEqual(m.op, .none)   // tombol yang sama mematikan mode
        _ = m.pointerDown(modeRect(2), button: .left, widgets: w, store: store)
        XCTAssertEqual(m.pointerDown(row(1), button: .left, widgets: w, store: store), .rename(2))
        _ = m.pointerDown(modeRect(0), button: .left, widgets: w, store: store); XCTAssertEqual(m.op, .move(source: nil))
        XCTAssertNil(m.pointerDown(row(0), button: .left, widgets: w, store: store))                   // sumber harus terisi
        XCTAssertNil(m.pointerDown(row(1), button: .left, widgets: w, store: store)); XCTAssertEqual(m.op, .move(source: 2))
        XCTAssertEqual(m.pointerDown(row(7), button: .left, widgets: w, store: store), .move(from: 2, to: 8)); XCTAssertEqual(m.op, .move(source: nil))
        // tab
        let tab2 = w.first { $0.id == .tab(2) }!.rect
        _ = m.pointerDown(CGPoint(x: tab2.midX, y: tab2.midY), button: .left, widgets: w, store: store); XCTAssertEqual(m.list.first, 50)
        XCTAssertEqual(m.op, .none)
    }

    func testMenuGeometryFromData() throws {
        // tab bar: y = 600 − 30 − 35 = 535 (CTabBar ctor); tombol relatif (button.dat 36…43)
        let m = SaveMenuState(mode: .load)
        let w = SaveUI.menuWidgets(m, assets: a)
        let t0 = try XCTUnwrap(w.first { $0.id == .tab(0) }?.rect), t4 = try XCTUnwrap(w.first { $0.id == .tab(4) }?.rect)
        XCTAssertEqual(t0, CGRect(x: 0, y: 535, width: 80, height: 30)); XCTAssertEqual(t4, CGRect(x: 320, y: 535, width: 80, height: 30))
        XCTAssertEqual(w.first { $0.id == .mode(0) }?.rect, CGRect(x: 530, y: 535, width: 78, height: 28))
        XCTAssertEqual(w.first { $0.id == .slotRow(9) }?.rect, CGRect(x: 0, y: 485, width: 770, height: 50))     // baris terakhir berakhir di y = 535 = awal bar tab
    }

    func testRenderersProduceFullCanvas() throws {
        let (store, dir) = try tempStore([1, 2]); defer { try? FileManager.default.removeItem(at: dir) }
        let img = try XCTUnwrap(SaveUI.renderMenu(SaveMenuState(mode: .save), store: store, newest: 2, scene: nil, assets: a))
        XCTAssertEqual(img.width, 800); XCTAssertEqual(img.height, 600)
        let g = try XCTUnwrap(GameUI.makeContext()); var b = SaveBarState(); b.slide = 1; b.list.hover = 0; b.list.expand[0] = 1
        SaveUI.drawBar(b, store: store, newest: 1, in: g, assets: a)
        XCTAssertNotNil(g.makeImage())
    }
}

/// Integrasi model: gerak penunjuk membuka bar, klik menyimpan (dengan konfirmasi), memuat kembali, menu penuh menjeda permainan.
@MainActor final class SaveModelTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func model() throws -> PlayerModel {
        let m = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-model-\(UUID().uuidString)")
        let e = m.engine; e.realtime = true
        let name = PlayerTestEnv.assets.library.list().first { $0.lowercased().hasPrefix("act_r") }!
        e.start(script: name, entry: 400); e.resume()
        for _ in 0..<3000 where e.status == .waitingEffect { e.advance(frames: 1) }
        XCTAssertEqual(e.status, .waitingClick)
        m.refresh()
        return m
    }
    private func ticks(_ m: PlayerModel, _ n: Int) { for _ in 0..<n { m.tick() } }

    func testBarOpensOnRightEdgeAndClosesAgain() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        XCTAssertFalse(m.saveBar.isVisible)
        m.pointerMoved(CGPoint(x: 400, y: 300)); ticks(m, 10); XCTAssertFalse(m.saveBar.isVisible)
        m.pointerMoved(CGPoint(x: 790, y: 300)); ticks(m, 4); XCTAssertEqual(m.saveBar.slide, 0.5, accuracy: 1e-9)
        ticks(m, 10); XCTAssertEqual(m.saveBar.slide, 1)                                    // 8 frame penuh
        m.pointerMoved(CGPoint(x: 100, y: 300)); ticks(m, 10); XCTAssertFalse(m.saveBar.isVisible)
        m.settings.quicksaveEnabled = false
        m.pointerMoved(CGPoint(x: 790, y: 300)); ticks(m, 10); XCTAssertFalse(m.saveBar.isVisible)          // opsi Config "Disable quicksave"
    }

    func testLockedBarStaysOpen() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        m.pointerMoved(CGPoint(x: 790, y: 300)); ticks(m, 10)
        XCTAssertTrue(m.pointerDown(CGPoint(x: 785, y: 585), button: .left))                // tombol kunci
        m.pointerMoved(CGPoint(x: 100, y: 300)); ticks(m, 10); XCTAssertTrue(m.saveBar.isVisible)
        XCTAssertTrue(m.pointerDown(CGPoint(x: 785, y: 585), button: .left))
        ticks(m, 10); XCTAssertTrue(m.saveBar.isVisible)                                    // penunjuk masih di tepi kanan
        m.pointerMoved(CGPoint(x: 100, y: 300)); ticks(m, 10); XCTAssertFalse(m.saveBar.isVisible)
    }

    func testBarClickSavesWithConfirmationAndLoadsBack() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        m.pointerMoved(CGPoint(x: 790, y: 300)); ticks(m, 10)
        let text = m.engine.scene.message?.displayText
        XCTAssertTrue(m.pointerDown(CGPoint(x: 785, y: 50), button: .left))                  // slot 1
        XCTAssertEqual(m.dialog?.kind, 3)                                                    // jenis "quicksave" (urutan K)
        XCTAssertFalse(m.store.isOccupied(1))                                                // belum disimpan sebelum "Ya"
        let yes = try XCTUnwrap(DialogUI.widgets(assets: m.engine.assets).first { $0.id == .dialogYes }).rect
        XCTAssertTrue(m.pointerDown(CGPoint(x: yes.midX, y: yes.midY), button: .left))
        XCTAssertNil(m.dialog); XCTAssertTrue(m.store.isOccupied(1)); XCTAssertEqual(m.newestSlot, 1)
        XCTAssertEqual(m.infoText, "Saved into slot 1")                                      // string exe
        XCTAssertNotNil(m.store.thumbnail(1))
        // maju, lalu muat dengan klik kanan
        for _ in 0..<6 where m.engine.scene.message?.displayText == text {
            m.engine.click(); for _ in 0..<2000 where m.engine.status == .waitingEffect { m.engine.advance(frames: 1) }
        }
        XCTAssertNotEqual(m.engine.scene.message?.displayText, text)
        m.pointerMoved(CGPoint(x: 790, y: 50))
        XCTAssertTrue(m.pointerDown(CGPoint(x: 785, y: 50), button: .right))
        XCTAssertEqual(m.dialog?.kind, 4)
        let yes2 = try XCTUnwrap(DialogUI.widgets(assets: m.engine.assets).first { $0.id == .dialogYes }).rect
        m.pointerDown(CGPoint(x: yes2.midX, y: yes2.midY), button: .left)
        XCTAssertEqual(m.engine.scene.message?.displayText, text); XCTAssertEqual(m.engine.status, .waitingClick)
    }

    func testDontAskNextTimeDisablesConfirmationForThatKind() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        m.pointerMoved(CGPoint(x: 790, y: 300)); ticks(m, 10)
        m.pointerDown(CGPoint(x: 785, y: 50), button: .left)
        let ws = DialogUI.widgets(assets: m.engine.assets)
        let chk = try XCTUnwrap(ws.first { $0.id == .dialogCheck }).rect, yes = try XCTUnwrap(ws.first { $0.id == .dialogYes }).rect
        m.pointerDown(CGPoint(x: chk.midX, y: chk.midY), button: .left); XCTAssertEqual(m.dialog?.dontAsk, true)
        m.pointerDown(CGPoint(x: yes.midX, y: yes.midY), button: .left)
        XCTAssertFalse(m.settings.confirm[2]); XCTAssertTrue(m.settings.confirm[0])
        m.pointerDown(CGPoint(x: 785, y: 100), button: .left)                                // tanpa dialog lagi
        XCTAssertNil(m.dialog); XCTAssertTrue(m.store.isOccupied(2))
        // tersimpan di config.json
        let m2 = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio()); m2.dataDirectory = m.dataDirectory
        XCTAssertFalse(m2.settings.confirm[2])
    }

    func testNoClickPassThroughAndNoAdvanceWhileMenuOpen() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        XCTAssertFalse(m.pointerDown(CGPoint(x: 400, y: 300), button: .left))                // klik biasa tidak dipakai UI → "maju"
        m.openMenu(.save); XCTAssertNotNil(m.menu)
        let calls = m.engine.stats.calls
        m.autoMode = true; ticks(m, 600); XCTAssertEqual(m.engine.stats.calls, calls)        // menu menjeda permainan
        m.escape(); XCTAssertNil(m.menu)
    }

    func testMenuSaveClosesMenuAndLockedSlotIsRefused() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        m.settings.confirm = [Bool](repeating: false, count: 10)
        m.openMenu(.save)
        XCTAssertTrue(m.pointerDown(CGPoint(x: 300, y: SaveUI.rowY(2) + 25), button: .left))
        XCTAssertNil(m.menu); XCTAssertTrue(m.store.isOccupied(3))                           // sesudah simpan kembali ke permainan
        m.store.setLocked(3, true)
        m.openMenu(.save); m.pointerDown(CGPoint(x: 300, y: SaveUI.rowY(2) + 25), button: .left)
        XCTAssertNotNil(m.menu); XCTAssertEqual(m.infoText, "Slot 3 is locked")
        m.pointerDown(CGPoint(x: 300, y: SaveUI.rowY(2) + 25), button: .middle); XCTAssertEqual(m.store.meta(3)?.locked, false)
    }

    /// `0x2c` (autosave): tertunda sampai pesan menunggu klik; riwayat 10 slot bergeser seperti `Func_2c_AutoSave`; `0x2d` tanpa efek.
    func testAutoSaveRotatesTenSlots() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        let e = m.engine
        XCTAssertEqual(PlayerFunctions.support(0x2c), .approximated); XCTAssertEqual(PlayerFunctions.support(0x2d), .noop)
        for n in 1...12 {
            e.pendingAutoSave = true
            e.status = .running; m.tick(); XCTAssertTrue(e.pendingAutoSave)                // belum di titik simpan
            e.status = .waitingClick; m.tick(); XCTAssertFalse(e.pendingAutoSave)
            XCTAssertEqual(m.infoText, "autosave completed.")                                // string exe
            XCTAssertEqual(m.store.occupiedSlots.filter { SaveStore.isAuto($0) }.count, min(n, 10))
            m.store.setComment(101, "n\(n)")
        }
        XCTAssertEqual(m.store.meta(101)?.comment, "n12"); XCTAssertEqual(m.store.meta(102)?.comment, "n11"); XCTAssertEqual(m.store.meta(110)?.comment, "n3")
        e.galleryPlayback = true; e.pendingAutoSave = false
        let vm = try { let s = try XCTUnwrap(PlayerTestEnv.assets.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }()
        _ = e.call(function: 0x2c, args: [], flags: [], interpreter: vm); XCTAssertFalse(e.pendingAutoSave)      // mode ulang/peristiwa: tidak simpan
        e.galleryPlayback = false
        _ = e.call(function: 0x2c, args: [], flags: [], interpreter: vm); XCTAssertTrue(e.pendingAutoSave)
    }

    func testTitleContinueShowsLoadMenuAndCloseResumesScript() throws {
        let m = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-model-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        m.engine.status = .waitingScreen(.load); m.refresh()
        XCTAssertEqual(m.menu?.mode, .load); XCTAssertNil(m.activeScreen)
        m.escape()
        XCTAssertNil(m.menu)
        if case .waitingScreen = m.engine.status { XCTFail("layar harus tertutup") }
    }
}

/// Ekspor tangkapan layar (env CINTAIAKUREADER_SCREENS=<folder>): tanpa isi cerita; teks adegan contoh.
@MainActor final class ScreenExportTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    static func png(_ img: CGImage?, _ url: URL) {
        guard let img, let d = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(d, img, nil); CGImageDestinationFinalize(d)
    }

    /// Model dengan adegan contoh (latar hitam, kotak pesan contoh) dan beberapa slot terisi (judul/tanggal contoh).
    static func sampleModel(filled: [Int] = [1, 2, 3, 5, 12], locked: [Int] = [3]) -> PlayerModel {
        let a = PlayerTestEnv.assets
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-shot-\(UUID().uuidString)")
        let e = m.engine; e.scene = SceneState()
        e.scene.background = BackgroundState(index: 715, file: "black.bmp", overlay: "")
        e.scene.windowOpen = true
        e.scene.message = MessageState(name: "Nama", text: "Contoh teks pesan.\n Baris kedua contoh.", voice: nil, characterId: 0, spriteId: -1, face: nil, approximated: false)
        e.status = .waitingClick
        m.showToolbar = false; m.refresh()
        let real = PlayerEngine(assets: a, audio: RecordingAudio()); real.realtime = true
        let rn = a.library.list().first { $0.lowercased().hasPrefix("act_r") }!
        real.start(script: rn, entry: 400); real.resume()
        for _ in 0..<3000 where real.status == .waitingEffect { real.advance(frames: 1) }
        let savedFile = real.makeSave()                 // isi simpanan nyata hanya untuk berkas; yang tampil di layar = metadata contoh
        for (i, s) in filled.enumerated() {
            if let sv = savedFile {
                let thumb = a.image("NoData.png").flatMap { SaveStore.makeThumbnail(from: $0) }
                try? m.store.write(s, save: sv, meta: SaveMeta(date: Date(timeIntervalSince1970: 1_700_000_000 + Double(i) * 86_400 + 3_661), title: "Nama: Contoh teks pesan \(s)", comment: s == 2 ? "Nama simpanan contoh" : "", locked: locked.contains(s)), thumbnail: thumb)
            }
        }
        m.newestSlot = filled.last
        return m
    }

    func testExportSaveScreens() throws {
        guard let dirPath = ProcessInfo.processInfo.environment["CINTAIAKUREADER_SCREENS"] else { return }
        let dir = URL(fileURLWithPath: dirPath); try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { }
        // bar kanan: tertutup-sebagian (strip), baris 1 meluncur + gelembung
        var m = Self.sampleModel()
        m.pointerMoved(CGPoint(x: 790, y: 300)); for _ in 0..<10 { m.tick() }
        m.refresh(); Self.png(m.frame, dir.appendingPathComponent("06-bar-simpan-kanan.png"))
        m.pointerMoved(CGPoint(x: 785, y: 110)); for _ in 0..<12 { m.tick() }
        m.refresh(); Self.png(m.frame, dir.appendingPathComponent("07-bar-simpan-sorot.png"))
        m.pointerMoved(CGPoint(x: 785, y: 60)); for _ in 0..<12 { m.tick() }
        m.refresh(); Self.png(m.frame, dir.appendingPathComponent("08-bar-simpan-sorot-kosong.png"))
        // dialog konfirmasi
        m.pointerDown(CGPoint(x: 700, y: 60), button: .left)      // di kartu thumbnail (area klik baris)
        Self.png(m.frame, dir.appendingPathComponent("09-dialog-konfirmasi.png"))
        // menu penuh
        m = Self.sampleModel(); m.openMenu(.save); m.pointerMoved(CGPoint(x: 300, y: 125)); m.refresh()
        Self.png(m.frame, dir.appendingPathComponent("10-menu-simpan.png"))
        m = Self.sampleModel(); m.openMenu(.load); m.pointerMoved(CGPoint(x: 300, y: SaveUI.rowY(3) + 20)); m.refresh()
        Self.png(m.frame, dir.appendingPathComponent("11-menu-muat.png"))
        // tooltip tombol bar sistem + label info (klip asli: "Return to the Title Screen" di atas TITLE; "Loaded from slot 1" kiri-bawah)
        m = Self.sampleModel(); m.openMenu(.load); m.showInfo("Loaded from slot 1")
        if let w = SystemBarUI.widgets(assets: m.engine.assets).first { m.pointerMoved(CGPoint(x: w.rect.midX, y: w.rect.midY)); m.refresh() }
        Self.png(m.frame, dir.appendingPathComponent("21-tooltip-bar-info.png"))
        // Konfigurasi: empat tab (+ gulir, + bantuan tombol)
        m = Self.sampleModel(); m.openConfig()
        m.pointerMoved(CGPoint(x: 360, y: 100)); m.refresh()
        Self.png(m.frame, dir.appendingPathComponent("12-config-sistem.png"))
        let offs = ConfigLayout.offsets(m.engine.assets)       // gulungan kontinu: tiap bagian = awal gambar menu
        m.config?.tab = 1; m.config?.scroll = offs[1]; m.pointerMoved(CGPoint(x: 400, y: 98)); m.refresh()
        Self.png(m.frame, dir.appendingPathComponent("13-config-pesan.png"))
        m.config?.scroll = offs[1] + 470; m.pointerMoved(CGPoint(x: 183, y: 700 - 470 + 35)); m.refresh()
        Self.png(m.frame, dir.appendingPathComponent("14-config-pesan-warna.png"))
        m.config?.tab = 2; m.config?.scroll = offs[2]; m.pointerMoved(CGPoint(x: 100, y: 280 + 35)); m.refresh()
        Self.png(m.frame, dir.appendingPathComponent("15-config-suara.png"))
        m.config?.tab = 3; m.config?.scroll = offs[3]; m.pointerMoved(CGPoint(x: 400, y: 100 + 35)); m.refresh()
        Self.png(m.frame, dir.appendingPathComponent("16-config-tombol.png"))
        // Galeri: berkas docs/ hanya memuat keadaan terkunci (tanpa gambar cerita) + tiga lagu terbuka; keadaan terbuka penuh hanya ke CINTAIAKUREADER_SCREENS_PRIVATE (untuk pemeriksaan tata letak)
        func gallery(_ mode: Int, flags: FlagTables, name: String, in folder: URL, hover: CGPoint? = nil, page: Int = 0) {
            let g = Self.sampleModel(filled: []); g.engine.setFlagTables(flags)
            g.engine.status = .waitingScreen(.gallery(mode)); g.refresh()
            g.gallery?.currentPage = page
            if let h = hover { g.pointerMoved(h) } else { g.refresh() }
            Self.png(g.frame, folder.appendingPathComponent(name))
        }
        let music: FlagTables = [0x164: [0: 1, 1: 1, 2: 1]]
        gallery(5, flags: [:], name: "17-galeri-cg-terkunci.png", in: dir)
        gallery(6, flags: music, name: "18-galeri-musik.png", in: dir, hover: CGPoint(x: 100, y: 80))
        gallery(7, flags: [:], name: "19-galeri-adegan-terkunci.png", in: dir)
        gallery(8, flags: [:], name: "20-galeri-peristiwa-terkunci.png", in: dir)
        if let pv = ProcessInfo.processInfo.environment["CINTAIAKUREADER_SCREENS_PRIVATE"] {
            let pdir = URL(fileURLWithPath: pv); try FileManager.default.createDirectory(at: pdir, withIntermediateDirectories: true)
            let d = GalleryData(assets: PlayerTestEnv.assets)
            let all: FlagTables = [0x162: Dictionary(uniqueKeysWithValues: (0..<961).map { (Int32($0), Int32(1)) }), 0x164: Dictionary(uniqueKeysWithValues: (0..<80).map { (Int32($0), Int32(1)) }),
                                   0x168: Dictionary(uniqueKeysWithValues: (0..<156).map { (Int32($0), Int32(1)) })]
            _ = d
            gallery(5, flags: all, name: "cg.png", in: pdir, hover: CGPoint(x: 160, y: 120)); gallery(6, flags: all, name: "music.png", in: pdir, hover: CGPoint(x: 100, y: 80))
            gallery(7, flags: all, name: "replay.png", in: pdir, hover: CGPoint(x: 160, y: 120)); gallery(8, flags: all, name: "event.png", in: pdir, hover: CGPoint(x: 100, y: 80))
            let g = Self.sampleModel(filled: []); g.engine.setFlagTables(all); g.engine.status = .waitingScreen(.gallery(5)); g.refresh()
            g.pointerDown(CGPoint(x: 160, y: 120), button: .left); g.pointerMoved(CGPoint(x: 300, y: 580)); Self.png(g.frame, pdir.appendingPathComponent("viewer.png"))
        }
    }
}

/// Layar Konfigurasi: klasifikasi kontrol dari `button.dat`, nilai awal, penyuntingan, dan integrasi model.
final class ConfigLogicTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private lazy var controls = ConfigLayout.controls(a)
    private func ctl(_ id: Int) -> ConfigControl? { controls.first { $0.id == id } }

    func testTabsAndControlClassificationFromButtonDat() throws {
        XCTAssertEqual(ConfigLayout.tab(of: 70), 0); XCTAssertEqual(ConfigLayout.tab(of: 150), 1); XCTAssertEqual(ConfigLayout.tab(of: 210), 1)
        XCTAssertEqual(ConfigLayout.tab(of: 160), 2); XCTAssertEqual(ConfigLayout.tab(of: 270), 2); XCTAssertEqual(ConfigLayout.tab(of: 180), 3); XCTAssertNil(ConfigLayout.tab(of: 50))
        XCTAssertEqual(ctl(92)?.kind, .slider(length: 354, max: 32)); XCTAssertEqual(ctl(200)?.kind, .slider(length: 114, max: 16))
        XCTAssertEqual(ctl(84)?.kind, .check); XCTAssertEqual(ctl(250)?.kind, .check)
        XCTAssertEqual(ctl(74)?.kind, .radio); XCTAssertEqual(ctl(176)?.kind, .radio)
        XCTAssertEqual(ctl(129)?.kind, .sampleToggle); XCTAssertEqual(ctl(161)?.kind, .keyField); XCTAssertEqual(ctl(135)?.kind, .button); XCTAssertEqual(ctl(203)?.kind, .button)
        XCTAssertNil(ctl(76)); XCTAssertNil(ctl(86))                                         // baris kosong (motion −1, tanpa kolom 5)
        // jumlah per jenis (angka dari data)
        func count(_ f: (ConfigControl.Kind) -> Bool) -> Int { controls.filter { f($0.kind) }.count }
        XCTAssertEqual(count { if case .slider = $0 { return true } else { return false } }, 13 + 33)         // 13 penggeser tab sistem/pesan/suara + 11 kelompok × 3 warna
        XCTAssertEqual(count { $0 == .radio }, 36 + 17 + 24)                                       // sistem 68–75, 78–83, 96–107, 110–119; pesan 121/122, 125/126, 137–149; tombol 176–199
        XCTAssertEqual(controls.filter { $0.tab == 2 && $0.kind == .check }.count, 3 + 29)       // 158, 159, 160 + 29 suara karakter
    }

    func testRadioGroupsAreRowsOnTheSameLine() throws {
        XCTAssertEqual(ctl(68)?.group, 68); XCTAssertEqual(ctl(69)?.group, 68); XCTAssertEqual(ctl(70)?.group, 68)
        XCTAssertEqual(ctl(137)?.group, 137); XCTAssertEqual(ctl(138)?.group, 137); XCTAssertEqual(ctl(140)?.group, 137); XCTAssertEqual(ctl(139)?.group, 137)
        XCTAssertEqual(ctl(74)?.group, 74); XCTAssertEqual(ctl(75)?.group, 74); XCTAssertEqual(ctl(78)?.group, 78)
        XCTAssertEqual(ConfigUI.radioIDs(ctl(176)!, in: controls), [176, 177, 178, 179])
        XCTAssertEqual(ConfigUI.radioIDs(ctl(96)!, in: controls), [96, 97])
    }

    func testDefaultsMatchExeInitFunction() {
        let s = PlayerSettings()
        for id in [92, 93, 94, 95, 120, 130, 152, 153, 154, 155, 156] { XCTAssertEqual(ConfigStore.slider(s, id, assets: a), 16, "penggeser \(id) bawaan 16 (FUN_00407fd0)") }
        XCTAssertEqual(ConfigStore.slider(s, 133, assets: a), 8)                                   // kecepatan skip: 0…8, bawaan 8 (`DAT_00632984`; koreksi dari 16)
        XCTAssertEqual(ConfigStore.slider(s, 150, assets: a), 32)                                  // keburaman jendela bawaan 0x20
        XCTAssertEqual(ConfigStore.radioIndex(s, group: 74, ids: [74, 75]), 0)                    // quicksave menyala (system.dat kolom 15 = 1)
        for g in [96, 98, 100, 102, 104, 106, 110, 112, 114, 116] { XCTAssertEqual(ConfigStore.radioIndex(s, group: g, ids: [g, g + 1]), 0, "konfirmasi \(g) menyala") }
        // warna awal dari FontColor.dat: kelompok 0 = (10, 14, 16), kelompok 1 = (14, 12, 11)
        XCTAssertEqual([200, 201, 202].map { ConfigStore.slider(s, $0, assets: a) }, [10, 14, 16])
        XCTAssertEqual([204, 205, 206].map { ConfigStore.slider(s, $0, assets: a) }, [14, 12, 11])
        XCTAssertTrue(ConfigStore.check(s, 244)); XCTAssertTrue(ConfigStore.check(s, 272))      // suara karakter menyala
        XCTAssertFalse(ConfigStore.check(s, 84))
    }

    func testSetGetClampResetAndCodableCompatibility() throws {
        var s = PlayerSettings(); s.showToolbar = false
        ConfigStore.setSlider(&s, 120, 99, max: 32); XCTAssertEqual(s.textSpeed, 32)
        ConfigStore.setSlider(&s, 200, 99, max: 16); XCTAssertEqual(ConfigStore.slider(s, 200, assets: a), 16)
        ConfigStore.setSlider(&s, 201, -3, max: 16); XCTAssertEqual(ConfigStore.slider(s, 201, assets: a), 0)
        ConfigStore.setCheck(&s, 127, true); XCTAssertTrue(s.instantReadText)
        ConfigStore.setCheck(&s, 250, false); XCTAssertEqual(s.options["250"], 0); XCTAssertFalse(ConfigStore.check(s, 250))
        ConfigStore.selectRadio(&s, group: 74, ids: [74, 75], index: 1); XCTAssertFalse(s.quicksaveEnabled)
        ConfigStore.selectRadio(&s, group: 100, ids: [100, 101], index: 1); XCTAssertFalse(s.confirm[2]); XCTAssertTrue(s.confirm[0])
        ConfigStore.selectRadio(&s, group: 176, ids: [176, 177, 178, 179], index: 2); XCTAssertEqual(ConfigStore.radioIndex(s, group: 176, ids: [176, 177, 178, 179]), 2)
        let back = try JSONDecoder().decode(PlayerSettings.self, from: JSONEncoder().encode(s)); XCTAssertEqual(back, s)
        // config.json lama (fase 10 awal) tetap terbaca
        let old = try JSONDecoder().decode(PlayerSettings.self, from: Data(#"{"textSpeed":9,"showToolbar":false}"#.utf8))
        XCTAssertEqual(old.textSpeed, 9); XCTAssertEqual(old.menuSpeed, 16); XCTAssertTrue(old.messageLines); XCTAssertEqual(old.confirm.count, 10)
        ConfigStore.reset(&s); XCTAssertEqual(s.textSpeed, 16); XCTAssertTrue(s.quicksaveEnabled); XCTAssertFalse(s.showToolbar); XCTAssertTrue(s.options.isEmpty)
    }

    func testScrollIsOneContinuousScrollOfStackedMenuImages() {
        // ConfigMenu01…04 = 690 / 970 / 427 / 607 px, bertumpuk tanpa celah (klip asli: satu gulungan)
        XCTAssertEqual(ConfigLayout.offsets(a), [0, 690, 1660, 2087]); XCTAssertEqual(ConfigLayout.totalHeight(a), 2694)
        XCTAssertEqual(ConfigLayout.maxScroll(assets: a), 2694 - 500)
        XCTAssertEqual(ConfigLayout.activeTab(scroll: 0, assets: a), 0); XCTAssertEqual(ConfigLayout.activeTab(scroll: 640, assets: a), 1)       // ±60 px sebelum judul bagian
        XCTAssertEqual(ConfigLayout.activeTab(scroll: 1700, assets: a), 2); XCTAssertEqual(ConfigLayout.activeTab(scroll: 2194, assets: a), 3)
    }

    func testPointerEditingSliderRadioCheckAndTabs() throws {
        var s = PlayerSettings(); var c = ConfigScreenState()
        func p(_ id: Int, dx: Double = 0, dy: Double = 0) -> CGPoint { let k = ctl(id)!; return CGPoint(x: k.x + dx, y: ConfigUI.screenY(k.y, scroll: c.scroll) + dy) }
        // penggeser "Screen" (92): klik di tengah lintasan → 16; ujung kanan → 32; seret ke kiri → 0
        _ = c.pointerDown(p(92, dx: 354 / 2), button: .left, settings: &s, controls: controls, assets: a); XCTAssertEqual(s.transitionSpeed, 16)
        XCTAssertEqual(c.drag, 92)
        c.pointerMoved(CGPoint(x: 258 + 354, y: p(92).y), settings: &s, controls: controls, assets: a); XCTAssertEqual(s.transitionSpeed, 32)
        c.pointerMoved(CGPoint(x: 0, y: 400), settings: &s, controls: controls, assets: a); XCTAssertEqual(s.transitionSpeed, 0)
        c.pointerUp(); XCTAssertNil(c.drag)
        // radio quicksave "disable" (75)
        _ = c.pointerDown(p(75), button: .left, settings: &s, controls: controls, assets: a); XCTAssertFalse(s.quicksaveEnabled)
        _ = c.pointerDown(p(74), button: .left, settings: &s, controls: controls, assets: a); XCTAssertTrue(s.quicksaveEnabled)
        // kotak centang "Keep game running…" (84)
        XCTAssertFalse(ConfigStore.check(s, 84)); _ = c.pointerDown(p(84), button: .left, settings: &s, controls: controls, assets: a); XCTAssertTrue(ConfigStore.check(s, 84))
        // tab pesan → gulir kembali ke 0; roda menggulir dan terbatas
        let tabs = ConfigUI.chromeWidgets(assets: a)
        let msg = tabs.first { $0.id == .configTab(1) }!.rect
        _ = c.pointerDown(CGPoint(x: msg.midX, y: msg.midY), button: .left, settings: &s, controls: controls, assets: a); XCTAssertEqual(c.tab, 1)
        XCTAssertEqual(c.scroll, 690)                                                                       // tombol bagian = lompat ke judul bagian
        c.scroll(1, assets: a); XCTAssertEqual(c.scroll, 730); c.scroll(-1, assets: a); c.scroll(-1, assets: a); XCTAssertEqual(c.scroll, 650); XCTAssertEqual(c.tab, 1)
        for _ in 0..<200 { c.scroll(1, assets: a) }; XCTAssertEqual(c.scroll, 2194); XCTAssertEqual(c.tab, 3)         // roda terbatas; tab aktif mengikuti gulir
        for _ in 0..<200 { c.scroll(-1, assets: a) }; XCTAssertEqual(c.scroll, 0); XCTAssertEqual(c.tab, 0)
        XCTAssertEqual(c.pointerDown(CGPoint(x: 400, y: 300), button: .right, settings: &s, controls: controls, assets: a), .close)
        let def = tabs.first { $0.id == .configDefault }!.rect
        XCTAssertEqual(c.pointerDown(CGPoint(x: def.midX, y: def.midY), button: .left, settings: &s, controls: controls, assets: a), .requestReset)
    }

    func testControlsOutsideViewportAreNotClickableAndColorResetButton() {
        var s = PlayerSettings(); var c = ConfigScreenState(tab: 1); c.scroll = 690
        // baris warna (y 700+ pada gambar menu 2) di luar area gulir 35…535 pada awal bagian
        XCTAssertNil(ConfigUI.controlWidgets(c, controls: controls, assets: a).first { $0.id == .slider(200) })
        c.scroll = 690 + 470
        let w = ConfigUI.controlWidgets(c, controls: controls, assets: a)
        XCTAssertNotNil(w.first { $0.id == .slider(200) }); XCTAssertNil(w.first { $0.id == .slider(92) })
        ConfigStore.setSlider(&s, 200, 3, max: 16); ConfigStore.setSlider(&s, 202, 4, max: 16)
        let btn = w.first { $0.id == .option(203) }!.rect
        _ = c.pointerDown(CGPoint(x: btn.midX, y: btn.midY), button: .left, settings: &s, controls: controls, assets: a)
        XCTAssertEqual([200, 201, 202].map { ConfigStore.slider(s, $0, assets: a) }, [10, 14, 16])           // kembali ke FontColor.dat
    }
}

@MainActor final class ConfigModelTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func model() throws -> PlayerModel {
        let m = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-cfg-\(UUID().uuidString)")
        let e = m.engine; e.realtime = true
        let name = PlayerTestEnv.assets.library.list().first { $0.lowercased().hasPrefix("act_r") }!
        e.start(script: name, entry: 400); e.resume()
        for _ in 0..<3000 where e.status == .waitingEffect { e.advance(frames: 1) }
        m.refresh(); return m
    }
    private func at(_ m: PlayerModel, _ id: Int) -> CGPoint { let c = m.configControls.first { $0.id == id }!; return CGPoint(x: c.x, y: ConfigUI.screenY(c.y, scroll: m.config!.scroll - ConfigLayout.offsets(m.engine.assets)[c.tab])) }

    func testConfigEditsApplyToEnginePersistAndDrive() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        m.toolbarButton(13); XCTAssertNotNil(m.config); XCTAssertNil(m.menu)
        m.pointerDown(at(m, 75), button: .left); XCTAssertFalse(m.settings.quicksaveEnabled)      // quicksave mati → bar tidak muncul
        let msgTab = ConfigUI.chromeWidgets(assets: m.engine.assets).first { $0.id == .configTab(1) }!.rect
        m.pointerDown(CGPoint(x: msgTab.midX, y: msgTab.midY), button: .left); XCTAssertEqual(m.config?.tab, 1)
        m.pointerDown(CGPoint(x: 258 + 354 * 0.25, y: at(m, 120).y), button: .left)              // kecepatan pesan → 8
        XCTAssertEqual(m.settings.textSpeed, 8); XCTAssertEqual(m.engine.textSpeed, 8)
        m.pointerUp()
        m.escape(); XCTAssertNil(m.config)
        m.pointerMoved(CGPoint(x: 790, y: 300)); for _ in 0..<12 { m.tick() }; XCTAssertFalse(m.saveBar.isVisible)
        let m2 = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio()); m2.dataDirectory = m.dataDirectory
        XCTAssertEqual(m2.settings.textSpeed, 8); XCTAssertFalse(m2.settings.quicksaveEnabled); XCTAssertEqual(m2.engine.textSpeed, 8)
    }

    func testDefaultButtonAsksThenResets() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        m.settings.textSpeed = 3; m.settings.options["84"] = 1
        m.toolbarButton(13)
        let def = ConfigUI.chromeWidgets(assets: m.engine.assets).first { $0.id == .configDefault }!.rect
        m.pointerDown(CGPoint(x: def.midX, y: def.midY), button: .left)
        XCTAssertEqual(m.dialog?.kind, 11); XCTAssertEqual(m.dialog?.imageName, "CheckWindow10.png")   // "Okay?"
        let no = DialogUI.widgets(assets: m.engine.assets).first { $0.id == .dialogNo }!.rect
        m.pointerDown(CGPoint(x: no.midX, y: no.midY), button: .left); XCTAssertEqual(m.settings.textSpeed, 3)
        m.pointerDown(CGPoint(x: def.midX, y: def.midY), button: .left)
        let yes = DialogUI.widgets(assets: m.engine.assets).first { $0.id == .dialogYes }!.rect
        m.pointerDown(CGPoint(x: yes.midX, y: yes.midY), button: .left)
        XCTAssertEqual(m.settings.textSpeed, 16); XCTAssertTrue(m.settings.options.isEmpty); XCTAssertNil(m.dialog)
    }

    func testConfirmRadioControlsDialogs() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        m.settings.confirm[0] = false                                                              // opsi 97 "do not confirm saving"
        m.openMenu(.save); m.pointerDown(CGPoint(x: 300, y: SaveUI.rowY(0) + 25), button: .left)
        XCTAssertNil(m.dialog); XCTAssertTrue(m.store.isOccupied(1))
        m.settings.confirm[1] = true
        m.openMenu(.load); m.pointerDown(CGPoint(x: 300, y: SaveUI.rowY(0) + 25), button: .left)
        XCTAssertEqual(m.dialog?.kind, 2); XCTAssertEqual(m.dialog?.imageName, "CheckWindow02.png")
    }

    func testVoiceToggleMutesCharacterSlotAndInfoMessagesOption() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        let chars = m.engine.assets.resolver.tables.characters
        let mom = try XCTUnwrap(chars.firstIndex { $0.name == "Momoyo" })
        XCTAssertFalse(m.engine.voiceIsMuted(characterId: mom))
        m.settings.options["244"] = 0                                                              // "Turn Momoyo's voice on or off" → mati
        XCTAssertTrue(m.engine.voiceMutedSlots.contains(0)); XCTAssertTrue(m.engine.voiceIsMuted(characterId: mom))
        XCTAssertFalse(m.engine.voiceIsMuted(characterId: try XCTUnwrap(chars.firstIndex { $0.name == "Kazuko" })))
        XCTAssertFalse(m.engine.voiceIsMuted(characterId: try XCTUnwrap(chars.firstIndex { $0.name == "Yamato" })))   // slot −1: tanpa pengalih
        m.settings.infoMessages = false; m.showInfo("x"); XCTAssertNil(m.infoText)
        m.settings.infoMessages = true; m.showInfo("x"); XCTAssertEqual(m.infoText, "x")
    }

    func testInstantReadTextAndDisableAfterChoiceOptions() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        m.settings.instantReadText = true; XCTAssertTrue(m.engine.instantReadText)
        m.settings.disableAutoAfterChoice = true; m.settings.disableSkipAfterChoice = true
        m.autoMode = true
        m.engine.status = .waitingChoice; m.engine.choiceMenu = ChoiceMenu(slots: [0: "A"], cancelAllowed: false, defaultSlot: 0, timeLimitArg: 0)
        m.choose(0); XCTAssertFalse(m.autoMode)
    }

    func testMenuSpeedControlsBarAnimationLength() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        XCTAssertEqual(m.menuAnimFrames, 8)                                                        // (32 − 16)·8/16
        m.settings.menuSpeed = 0; XCTAssertEqual(m.menuAnimFrames, 16)
        m.settings.menuSpeed = 32; XCTAssertEqual(m.menuAnimFrames, 1)
    }

    func testTitleConfigShowsConfigScreenAndCloseResumes() throws {
        let m = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-cfg-\(UUID().uuidString)")
        m.engine.status = .waitingScreen(.config); m.refresh()
        XCTAssertNotNil(m.config); XCTAssertNil(m.activeScreen)
        m.escape(); XCTAssertNil(m.config)
        if case .waitingScreen = m.engine.status { XCTFail("layar harus tertutup") }
    }

    func testCloseWindowButtonHidesMessageUntilNextClick() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        m.toolbarButton(4); XCTAssertTrue(m.messageHidden)
        XCTAssertTrue(m.pointerDown(CGPoint(x: 400, y: 300), button: .left)); XCTAssertFalse(m.messageHidden)    // klik hanya menampilkan lagi, tidak maju
        XCTAssertFalse(m.pointerDown(CGPoint(x: 400, y: 300), button: .left))
        m.toolbarButton(4); m.escape(); XCTAssertFalse(m.messageHidden)
    }
}

/// Galeri: data, aturan buka-kunci, tata letak, interaksi, dan pemutaran adegan/peristiwa/BGM.
final class GalleryLogicTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private lazy var data = GalleryData(assets: a)

    func testTableSizesFromData() {
        XCTAssertEqual(data.cg.count, 90); XCTAssertEqual(data.music.count, 57); XCTAssertEqual(data.replay.count, 20); XCTAssertEqual(data.event.count, 156)
        XCTAssertEqual(data.cg[0], [0, 1, 3]); XCTAssertEqual(data.cg[2].count, 19)                    // baris cgmode.dat tanpa −1
        XCTAssertEqual(data.replay[0], 102); XCTAssertEqual(data.replay[19], 669)                       // scene.dat kolom 0 lewat replaymode.dat
        XCTAssertEqual(data.music.prefix(3), [0, 1, 2]); XCTAssertEqual(data.event[155], 155)
        XCTAssertFalse(a.has("CharaMode.dat"))                                                          // mode karakter tidak ada di edisi ini
        XCTAssertEqual(GalleryMode.allCases.map(\.rawValue), [5, 6, 7, 8])
    }

    func testUnlockRulesFromFlagTables() {
        var f: FlagTables = [:]
        for m in GalleryMode.allCases { XCTAssertEqual(GalleryUnlock.unlockedCount(m, data, f), 0) }
        f[0x162] = [1: 1, 24: 1, 102: 1]        // latar dilihat: CG baris 0 (varian 1), CG baris 3 (24), penanda adegan 0
        f[0x164] = [2: 1]; f[0x168] = [0: 1, 155: 1]
        XCTAssertEqual(GalleryUnlock.cgVariants(data.cg[0], f), [1]); XCTAssertTrue(GalleryUnlock.unlocked(.cg, 3, data, f)); XCTAssertFalse(GalleryUnlock.unlocked(.cg, 1, data, f))
        XCTAssertEqual(GalleryUnlock.unlockedCount(.cg, data, f), data.cg.filter { !$0.filter { [1, 24, 102].contains($0) }.isEmpty }.count)   // indeks 102 juga bagian dari satu baris CG
        XCTAssertEqual(data.cg.filter { $0.contains(102) }.count, 1)
        XCTAssertTrue(GalleryUnlock.unlocked(.music, 2, data, f)); XCTAssertEqual(GalleryUnlock.unlockedCount(.music, data, f), 1)
        XCTAssertTrue(GalleryUnlock.unlocked(.replay, 0, data, f)); XCTAssertEqual(GalleryUnlock.unlockedCount(.replay, data, f), 1)
        XCTAssertEqual(GalleryUnlock.unlockedCount(.event, data, f), 2)
        f[0x162]?[1] = 0; XCTAssertFalse(GalleryUnlock.unlocked(.cg, 0, data, f))                      // nilai 0 = belum
    }

    func testLayoutFitsViewAndDoesNotOverlap() {
        for m in GalleryMode.allCases {
            var rects: [CGRect] = []
            for k in 0..<GalleryUI.perPage(m) {
                let r = GalleryUI.cell(m, local: k)
                XCTAssertGreaterThanOrEqual(r.minX, 0); XCTAssertLessThanOrEqual(r.maxX, 770, "\(m) \(k)")
                XCTAssertGreaterThanOrEqual(r.minY, 35); XCTAssertLessThanOrEqual(r.maxY, 535, "\(m) \(k)")
                for o in rects { XCTAssertFalse(r.insetBy(dx: 1, dy: 1).intersects(o), "\(m) \(k)") }
                rects.append(r)
            }
        }
        XCTAssertEqual(GalleryUI.pages(.cg, data), 5); XCTAssertEqual(GalleryUI.pages(.music, data), 3); XCTAssertEqual(GalleryUI.pages(.replay, data), 1); XCTAssertEqual(GalleryUI.pages(.event, data), 6)
        XCTAssertEqual(a.image("CGThumbnailFrame.png")?.width, 148); XCTAssertEqual(a.image("CGThumbnailFrame.png")?.height, 112)
        XCTAssertEqual(a.image("BGMThumbnail.png")?.width, 360); XCTAssertEqual(a.image("BGMThumbnail.png")?.height, 35)
    }

    func testThumbnailsResolveForUnlockedEntries() throws {
        let t = try XCTUnwrap(GalleryUI.thumbnail(visual: 0, assets: a))
        XCTAssertEqual(t.width, 144); XCTAssertEqual(t.height, 108)
        XCTAssertNotNil(GalleryUI.thumbnail(visual: data.replay[0], assets: a))
        XCTAssertFalse(GalleryUI.bgmTitle(0, assets: a).isEmpty); XCTAssertFalse(GalleryUI.eventTitle(0, assets: a).isEmpty)
    }

    func testFlagsAndModeBarFromFunctionArgument() {
        let s = GalleryState(mode: .cg, flags: -1); XCTAssertTrue(s.enabled.allSatisfy { $0 })
        let t = GalleryState(mode: .music, flags: 0b00101); XCTAssertEqual(t.enabled, [true, false, true, false, false])
    }

    func testInteractionPagesModesViewerAndActions() throws {
        var f: FlagTables = [0x162: [0: 1, 1: 1, 3: 1, 24: 1, 102: 1], 0x164: [0: 1, 1: 1, 5: 1], 0x168: [7: 1]]
        var s = GalleryState(mode: .cg)
        func click(_ r: CGRect, _ b: PointerButton = .left) -> GalleryAction? { s.pointerDown(CGPoint(x: r.midX, y: r.midY), button: b, data: self.data, flags: f, assets: self.a) }
        let w = { GalleryUI.widgets(s, data: self.data, assets: self.a) }
        // halaman
        XCTAssertNil(click(w().first { $0.id == .scrollDown }!.rect)); XCTAssertEqual(s.currentPage, 1)
        for _ in 0..<10 { _ = click(w().first { $0.id == .scrollDown }!.rect) }; XCTAssertEqual(s.currentPage, 4)
        _ = click(w().first { $0.id == .scrollUp }!.rect); XCTAssertEqual(s.currentPage, 3); s.currentPage = 0
        // CG terkunci / terbuka → viewer dengan varian terbuka saja
        XCTAssertEqual(click(w().first { $0.id == .item(1) }!.rect), .notice("Locked"))
        XCTAssertEqual(click(w().first { $0.id == .item(0) }!.rect), .showCG(0))
        XCTAssertEqual(s.viewer, GalleryState.Viewer(row: 0, pos: 0, variants: [0, 1, 3]))
        XCTAssertNil(click(w().first { $0.id == .bar(58) }!.rect)); XCTAssertEqual(s.viewer?.pos, 1)       // berikutnya = varian berikut
        _ = click(w().first { $0.id == .bar(58) }!.rect); _ = click(w().first { $0.id == .bar(58) }!.rect)
        XCTAssertEqual(s.viewer?.row, 3); XCTAssertEqual(s.viewer?.variants, [24])                           // lompat ke CG terbuka berikutnya
        _ = click(w().first { $0.id == .bar(57) }!.rect); XCTAssertEqual(s.viewer?.row, 0); XCTAssertEqual(s.viewer?.pos, 2)  // mundur ke varian terakhir
        _ = click(CGRect(x: 400, y: 300, width: 1, height: 1), .right); XCTAssertNil(s.viewer)              // klik kanan menutup viewer
        s.barLocked = false; _ = click(CGRect(x: 400, y: 300, width: 1, height: 1), .right)                 // lagi: keluar galeri
        // pindah mode lewat bar
        XCTAssertEqual(click(CGRect(x: 400, y: 300, width: 1, height: 1), .right), .close)
        _ = click(w().first { $0.id == .modeTab(1) }!.rect); XCTAssertEqual(s.mode, .music)
        // musik: klik trek terbuka, berikut/sebelumnya melewati yang terkunci, berhenti, kembali
        XCTAssertEqual(click(w().first { $0.id == .item(0) }!.rect), .playBGM(0)); XCTAssertEqual(s.playing, 0)
        XCTAssertEqual(click(w().first { $0.id == .bar(52) }!.rect), .playBGM(1))
        XCTAssertEqual(click(w().first { $0.id == .bar(52) }!.rect), .playBGM(5))                           // 2, 3, 4 terkunci
        XCTAssertEqual(click(w().first { $0.id == .bar(50) }!.rect), .playBGM(1))
        XCTAssertEqual(click(w().first { $0.id == .bar(51) }!.rect), .playBGM(1))
        XCTAssertEqual(click(w().first { $0.id == .bar(53) }!.rect), .stopBGM); XCTAssertNil(s.playing)
        XCTAssertEqual(click(w().first { $0.id == .item(4) }!.rect), .notice("Locked"))
        XCTAssertEqual(click(w().first { $0.id == .bar(54) }!.rect), .close)
        // adegan dan peristiwa
        _ = click(w().first { $0.id == .modeTab(2) }!.rect); XCTAssertEqual(s.mode, .replay)
        XCTAssertEqual(click(w().first { $0.id == .item(0) }!.rect), .playReplay(0))
        f[0x168] = [7: 1]; _ = click(w().first { $0.id == .modeTab(3) }!.rect); XCTAssertEqual(s.mode, .event)
        XCTAssertEqual(click(w().first { $0.id == .item(7) }!.rect), .playEvent(7))
        s.enabled[0] = false; XCTAssertNil(w().first { $0.id == .modeTab(0) })                              // bendera a0 mematikan tombol bar
    }

    func testRendersEveryModeAndViewer() throws {
        let g = try XCTUnwrap(GameUI.makeContext()); let f: FlagTables = [0x162: [0: 1, 102: 1], 0x164: [0: 1], 0x168: [0: 1]]
        for m in GalleryMode.allCases {
            var s = GalleryState(mode: m); s.hover = 0
            GalleryUI.draw(s, data: data, flags: f, assets: a, scene: nil, in: g, viewer: nil)
        }
        XCTAssertNotNil(g.makeImage())
    }
}

@MainActor final class GalleryModelTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func model() -> PlayerModel {
        let m = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-gal-\(UUID().uuidString)")
        return m
    }
    private func at(_ id: UIWidgetID, _ m: PlayerModel) -> CGPoint {
        let r = GalleryUI.widgets(m.gallery!, data: m.galleryData, assets: m.engine.assets).first { $0.id == id }!.rect
        return CGPoint(x: r.midX, y: r.midY)
    }

    func testFlagsPersistGloballyAndSurviveSaveLoad() throws {
        let m = model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        let vm: ScriptInterpreter = try { let s = try XCTUnwrap(PlayerTestEnv.assets.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }()
        _ = m.engine.call(function: 0xae, args: [5, 0, 100, 100, 100], flags: [0, 0, 0, 0, 0], interpreter: vm)       // latar 5 dilihat → 0x162[5]
        _ = m.engine.call(function: 0x168, args: [3, 1, 1], flags: [0, 0, 0], interpreter: vm)                       // event 3 dilihat
        XCTAssertEqual(m.engine.flagTables[0x162]?[5], 1)
        let m2 = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio()); m2.dataDirectory = m.dataDirectory
        XCTAssertEqual(m2.engine.flagTables[0x162]?[5], 1); XCTAssertEqual(m2.engine.flagTables[0x168]?[3], 1)      // `flags.json`
        m2.engine.reset(); XCTAssertEqual(m2.engine.flagTables[0x168]?[3], 1)                                          // reset/boot tidak menghapus flag global
    }

    func testGalleryScreenOpensFromSystemFunctionAndClosesResuming() throws {
        let m = model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        m.engine.status = .waitingScreen(.gallery(6)); m.refresh()
        XCTAssertEqual(m.gallery?.mode, .music); XCTAssertNil(m.activeScreen)
        m.pointerMoved(CGPoint(x: 100, y: 100))
        m.escape(); XCTAssertNil(m.gallery)
        if case .waitingScreen = m.engine.status { XCTFail("layar harus tertutup") }
    }

    func testMusicModePlaysThroughEngineAndStops() throws {
        let m = model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        let rec = RecordingAudio(); m.engine.audio = rec
        m.engine.setFlagTables([0x164: [0: 1]])
        m.engine.status = .waitingScreen(.gallery(6)); m.refresh()
        m.pointerDown(at(.item(0), m), button: .left)
        XCTAssertTrue(rec.events.contains { if case .bgm(let n) = $0 { return n.hasPrefix("BGM01") } else { return false } })
        XCTAssertEqual(m.gallery?.playing, 0); XCTAssertNil(m.engine.scene.bgm)                    // tidak menyentuh adegan
        m.pointerDown(at(.bar(53), m), button: .left); XCTAssertNil(m.gallery?.playing)
    }

    func testEventModePlaysEventAndReturnsToMenuScript() throws {
        let m = model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        m.engine.setFlagTables([0x168: [0: 1]])
        m.engine.status = .waitingScreen(.gallery(8)); m.refresh()
        m.pointerDown(at(.item(0), m), button: .left)
        XCTAssertNil(m.gallery); XCTAssertEqual(m.engine.eventIndex, 0); XCTAssertTrue(m.engine.galleryPlayback)
        for _ in 0..<4000 where m.engine.status == .waitingEffect { m.engine.advance(frames: 1) }
        XCTAssertEqual(m.engine.status, .waitingClick); XCTAssertEqual(m.engine.currentScriptName.lowercased().hasPrefix("act_b"), true)
        let vm: ScriptInterpreter = try { let s = try XCTUnwrap(PlayerTestEnv.assets.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }()
        XCTAssertEqual(m.engine.call(function: 0x34, args: [], flags: [], interpreter: vm).value, 1)      // `0x34()` = sedang memutar dari mode event
        XCTAssertEqual(m.engine.call(function: 0x33, args: [], flags: [], interpreter: vm).value, 0)
    }

    func testReplayModeStartsReplayEntry() throws {
        let m = model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        m.engine.setFlagTables([0x162: [102: 1]])
        m.engine.status = .waitingScreen(.gallery(7)); m.refresh()
        m.pointerDown(at(.item(0), m), button: .left)
        XCTAssertEqual(m.engine.replayIndex, 0); XCTAssertTrue(m.engine.galleryPlayback)
        for _ in 0..<4000 where m.engine.status == .waitingEffect { m.engine.advance(frames: 1) }
        XCTAssertEqual(m.engine.status, .waitingClick); XCTAssertEqual(m.engine.currentScriptName.lowercased(), "replayseen.bin")
        let vm: ScriptInterpreter = try { let s = try XCTUnwrap(PlayerTestEnv.assets.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }()
        XCTAssertEqual(m.engine.call(function: 0x33, args: [], flags: [], interpreter: vm).value, 1)
    }

    func testCGViewerRendersFullScreenImageAndLockedItemsDoNothing() throws {
        let m = model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        m.engine.setFlagTables([0x162: [0: 1]])
        m.engine.status = .waitingScreen(.gallery(5)); m.refresh()
        XCTAssertFalse(m.pointerDown(CGPoint(x: -5, y: -5), button: .left) == false)                                  // galeri memakai semua klik
        m.pointerDown(at(.item(1), m), button: .left); XCTAssertNil(m.gallery?.viewer)                                // terkunci
        m.pointerDown(at(.item(0), m), button: .left); XCTAssertNotNil(m.gallery?.viewer)
        let img = try XCTUnwrap(m.viewerImage(m.gallery!)); XCTAssertEqual(img.width, 800); XCTAssertEqual(img.height, 600)
        m.escape(); XCTAssertNil(m.gallery?.viewer); XCTAssertNotNil(m.gallery)
    }
}

/// Video `0xe` (fase 10 langkah 3): formula volume exe, menunggu/lanjut, lewati, dan pemutaran AVFoundation nyata.
final class MovieTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func opScript() throws -> (ScriptInterpreter, Int32) {
        let s = try XCTUnwrap(a.script(named: "ACT_A_OP.bin"))
        let call = try XCTUnwrap(s.file.calls().first { $0.function == 0xe })
        return (ScriptInterpreter(script: s.file, code: s.code), Int32(truncatingIfNeeded: call.args[0].value))
    }

    func testVolumeFormulaFromCMovieCtor() {
        XCTAssertEqual(MovieMix.gain(bgmVolume: 16, masterVolume: 16, a1: 100), 0.25)                // ((16·100)/32 · 16)/32 = 25
        XCTAssertEqual(MovieMix.gain(bgmVolume: 32, masterVolume: 32, a1: 100), 1)
        XCTAssertEqual(MovieMix.gain(bgmVolume: 0, masterVolume: 32, a1: 100), 0)
        XCTAssertEqual(MovieMix.gain(bgmVolume: 32, masterVolume: 32, a1: 500), 1)                   // dibatasi
    }

    func testAllSevenFilesAreMpeg1At800x600() throws {
        for n in ["Opening"] + (1...6).map({ String(format: "Ending_%02d", $0) }) {
            let h = try FileHandle(forReadingFrom: a.folder.appendingPathComponent("Movie/\(n).mpg"))
            defer { try? h.close() }
            let p = try XCTUnwrap(MovieProbe(prefix: try XCTUnwrap(try h.read(upToCount: 4_000_000))))
            XCTAssertEqual(p.container, .mpeg1SystemStream); XCTAssertEqual(p.width, 800); XCTAssertEqual(p.height, 600); XCTAssertEqual(p.frameRateCode, 5)
            XCTAssertEqual(p.streamIds, [0xc0, 0xe0])
        }
    }

    func testPlayMovieWaitsThenFinishResumes() throws {
        let rec = RecordingMovie()
        let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.realtime = true; e.movie = rec
        let (vm, name) = try opScript()
        _ = e.call(function: 0xe, args: [name, 100, 0], flags: [1, 0, 0], interpreter: vm)
        XCTAssertEqual(e.pendingForTest, .waitMovie("Opening.mpg"))
        XCTAssertEqual(rec.plays.count, 1); XCTAssertEqual(rec.plays[0].url.lastPathComponent, "Opening.mpg"); XCTAssertTrue(FileManager.default.fileExists(atPath: rec.plays[0].url.path))
        XCTAssertEqual(rec.plays[0].gain, 0.25)
        e.bgmVolume = 32; e.masterVolume = 32
        _ = e.call(function: 0xe, args: [name, 50, 0], flags: [1, 0, 0], interpreter: vm); XCTAssertEqual(rec.plays[1].gain, 0.5)
    }

    func testWithoutPlayerMovieIsSkippedAsBefore() throws {
        let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.realtime = true
        let (vm, name) = try opScript()
        _ = e.call(function: 0xe, args: [name, 100, 0], flags: [1, 0, 0], interpreter: vm)
        XCTAssertNil(e.pendingForTest)
    }

    @MainActor func testModelWaitsForMovieSkipsOnClickAndFinishesWhenDone() throws {
        let rec = RecordingMovie()
        let m = PlayerModel(assets: a, audio: NullAudio(), movie: rec)
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-mov-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        let (vm, name) = try opScript()
        _ = m.engine.call(function: 0xe, args: [name, 100, 0], flags: [1, 0, 0], interpreter: vm)
        m.engine.status = .waitingMovie("Opening.mpg")                                                    // resumeCore melakukan ini pada CALL sungguhan
        guard case .waitingMovie(let n) = m.engine.status else { return XCTFail("tidak sampai video: \(m.engine.status)") }
        XCTAssertEqual(n, "Opening.mpg"); XCTAssertTrue(m.screenOpen)
        rec.frame = a.image("NoData.png"); m.refresh(); XCTAssertNotNil(m.frame)
        XCTAssertTrue(m.pointerDown(CGPoint(x: 400, y: 300), button: .left))                            // klik melewati
        XCTAssertEqual(rec.stops, 1)
        if case .waitingMovie = m.engine.status { XCTFail("harus lanjut") }
    }

    /// Pemutaran nyata (AVFoundation, volume 0): bingkai pertama 800×600 tiba dalam beberapa detik.
    func testAVMoviePlayerDecodesRealFrame() throws {
        let p = AVMoviePlayer()
        p.play(url: a.folder.appendingPathComponent("Movie/Opening.mpg"), gain: 0)
        defer { p.stop() }
        var img: CGImage?
        let deadline = Date().addingTimeInterval(15)
        while img == nil, Date() < deadline { img = p.currentFrame; if img == nil { RunLoop.current.run(until: Date().addingTimeInterval(0.05)) } }
        let f = try XCTUnwrap(img, "tidak ada bingkai dalam 15 detik")
        XCTAssertEqual(f.width, 800); XCTAssertEqual(f.height, 600)
        XCTAssertFalse(p.isFinished)
        p.stop(); XCTAssertTrue(p.isFinished)
    }
}

extension PlayerEngine { var pendingForTest: Pending? { pending } }

/// Fase 10 langkah 4: transisi gelombang (CWaveFade), getar/zoom layer gambar, nama BGM.
final class RemainingEffectTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func vm() throws -> ScriptInterpreter { let s = try XCTUnwrap(a.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }
    private func engine() -> PlayerEngine { let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.realtime = true; return e }
    @discardableResult private func call(_ e: PlayerEngine, _ f: Int, _ args: [Int32]) throws -> ScriptHostResult {
        e.call(function: f, args: args, flags: Array(repeating: 0, count: args.count), interpreter: try vm())
    }

    func testWaveStyleMappingAndAmplitude() {
        XCTAssertEqual(TransitionStyle.style(for: 0xeb, args: [100, 5, 5, 0]), .wave(amp: 5, freq: 5))
        XCTAssertEqual(TransitionStyle.style(for: 0xec, args: [100, 10, 9, 0]), .wave(amp: 9, freq: 9))          // dibatasi 0…9
        XCTAssertEqual(TransitionStyle.style(for: 0xc0, args: [100, 5, 5]), .fade)
        XCTAssertEqual(SceneRenderer.waveAmplitude(amp: 5, cover: 1), 16)                                           // ≈16 px pada amp 5 (tabel × (256 − t) >> 4)
        XCTAssertEqual(SceneRenderer.waveAmplitude(amp: 6, cover: 1), 32)
        XCTAssertEqual(SceneRenderer.waveAmplitude(amp: 5, cover: 0.5), 8); XCTAssertEqual(SceneRenderer.waveAmplitude(amp: 5, cover: 0), 0)
        XCTAssertEqual(PlayerFunctions.support(0xeb), .approximated)
    }

    func testWaveDistortIsRadialRingsFromScreenCenter() throws {
        let g = try XCTUnwrap(GameUI.makeContext())
        let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [CGColor(red: 1, green: 0, blue: 0, alpha: 1), CGColor(red: 0, green: 0, blue: 1, alpha: 1)] as CFArray, locations: [0, 1])!
        g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 800, y: 0), options: [])
        g.setFillColor(CGColor(gray: 1, alpha: 1)); g.fill(CGRect(x: 300, y: 200, width: 200, height: 200))
        let img = try XCTUnwrap(g.makeImage())
        XCTAssertTrue(SceneRenderer.waveDistort(img, factor: 0, amp: 5, freq: 5, t: 0) === img)                      // faktor 0 = tanpa distorsi
        let d = try XCTUnwrap(SceneRenderer.waveDistort(img, factor: 256, amp: 5, freq: 5, t: 0))
        XCTAssertEqual(d.width, 800); XCTAssertEqual(d.height, 600)
        func px(_ i: CGImage) -> [UInt8] { var b = [UInt8](repeating: 0, count: 800 * 600 * 4); let c = CGContext(data: &b, width: 800, height: 600, bitsPerComponent: 8, bytesPerRow: 3200, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!; c.draw(i, in: CGRect(x: 0, y: 0, width: 800, height: 600)); return b }
        let a = px(img), b = px(d)
        XCTAssertNotEqual(a, b)
        // pusat layar (r = 0): sin(0) = 0 → tidak bergeser; pergeseran maksimum ≤ amplitudo 16 px: piksel di (400, 300 ± 5) tetap sama
        let center = (300 * 800 + 400) * 4
        XCTAssertEqual(Array(a[center..<center + 4]), Array(b[center..<center + 4]))
        // distorsi mengecil bersama faktor: separuh faktor → lebih sedikit piksel berubah
        let h = px(try XCTUnwrap(SceneRenderer.waveDistort(img, factor: 40, amp: 5, freq: 5, t: 0)))
        func changed(_ x: [UInt8]) -> Int { var n = 0; for k in 0..<(800 * 600) { if x[k * 4] != a[k * 4] || x[k * 4 + 2] != a[k * 4 + 2] { n += 1 } }; return n }
        XCTAssertGreaterThan(changed(b), changed(h)); XCTAssertGreaterThan(changed(h), 0)
        // amplitudo (amp) dan jalur cincin (t) berpengaruh; panjang gelombang dari freq
        XCTAssertNotEqual(b, px(try XCTUnwrap(SceneRenderer.waveDistort(img, factor: 256, amp: 5, freq: 5, t: 45))))   // t = 45 px = setengah panjang gelombang (90 px)
        XCTAssertNotEqual(b, px(try XCTUnwrap(SceneRenderer.waveDistort(img, factor: 256, amp: 7, freq: 5, t: 0))))
    }

    func testCompositeUsesWaveStyleAndDiffersFromPlainFade() throws {
        var sc = SceneState(); sc.background = BackgroundState(index: 0, file: "HG010000.bmp", overlay: "")
        sc.overlayAlpha = 0.9; sc.hidden = true                                             // di dalam ±41% pertama tempat gelombang masih hidup
        sc.transitionStyle = .fade
        let plain = try XCTUnwrap(SceneRenderer.composite(sc, assets: a, options: .init(labels: false, message: false, waitIcon: false)))
        sc.transitionStyle = .wave(amp: 5, freq: 5)
        let wave = try XCTUnwrap(SceneRenderer.composite(sc, assets: a, options: .init(labels: false, message: false, waitIcon: false)))
        XCTAssertEqual(wave.width, 800)
        XCTAssertNotEqual(plain.dataProvider?.data as Data?, wave.dataProvider?.data as Data?)
    }

    func testImageLayerShakeAndScreenShake() throws {
        let e = engine(); e.scene.images[100] = ImageState(layer: 100, file: "x.bmp", x: 0, y: 0)
        // (waktu, layer, bendera, amplitudo, periode, antrean, tunggu)
        try call(e, 0x5b, [100, 100, 1, 8, 1, 0, 0])
        XCTAssertNotNil(e.shakes[10_100]); XCTAssertNil(e.shakes[20_000])
        e.advance(frames: 5)
        XCTAssertTrue(abs(e.scene.images[100]!.shakeDX) + abs(e.scene.images[100]!.shakeDY) > 0)
        e.advance(frames: 100)
        XCTAssertNil(e.shakes[10_100]); XCTAssertEqual(e.scene.images[100]?.shakeDX, 0); XCTAssertEqual(e.scene.images[100]?.shakeDY, 0)   // meluruh sampai nol
        try call(e, 0x5b, [60, 77, 1, 8, 1, 0, 0])                                                               // layer tak ada → seluruh adegan
        XCTAssertNotNil(e.shakes[20_000]); e.advance(frames: 3); XCTAssertTrue(abs(e.scene.screenShakeX) + abs(e.scene.screenShakeY) > 0)
        try call(e, 0x5b, [0, 77, 0, 0, 0, 0, 0]); XCTAssertNil(e.shakes[20_000]); XCTAssertEqual(e.scene.screenShakeX, 0)   // waktu 0 = berhenti
    }

    func testImageLayerShakeWaitFlagWaitsUntilDecayed() throws {
        let e = engine(); e.scene.images[100] = ImageState(layer: 100, file: "x.bmp", x: 0, y: 0)
        let r = try call(e, 0x5b, [100, 100, 1, 8, 1, 0, 1])
        XCTAssertTrue(r.yield); XCTAssertTrue(e.hasActiveEffects)
    }

    func testImageZoom0x54SetsBaseThenTweensToTarget() throws {
        let e = engine(); e.scene.images[100] = ImageState(layer: 100, file: "x.bmp", x: 0, y: 0)
        try call(e, 0x54, [100, 100, 100, 100, 125, 110, 0])                                                      // 100 → 125 % (x) / 110 % (y) dalam 60 frame
        XCTAssertEqual(e.scene.images[100]?.scaleX, 1)
        e.advance(frames: 30); XCTAssertEqual(e.scene.images[100]?.scaleX ?? 0, 1.125, accuracy: 0.01); XCTAssertEqual(e.scene.images[100]?.scaleY ?? 0, 1.05, accuracy: 0.01)
        e.advance(frames: 40); XCTAssertEqual(e.scene.images[100]?.scaleX ?? 0, 1.25, accuracy: 1e-9); XCTAssertEqual(e.scene.images[100]?.scaleY ?? 0, 1.1, accuracy: 1e-9)
        try call(e, 0x54, [55, 100, 100, 100, 125, 125, 0]); XCTAssertNil(e.scene.images[55])                    // layer tak ada: tanpa efek
        XCTAssertEqual(PlayerFunctions.support(0x54), .approximated); XCTAssertEqual(PlayerFunctions.support(0x5b), .approximated)
    }

    func testBGMNameImagesExistForAllMusicEntries() {
        XCTAssertEqual(a.spmDocument("BGMName.spm")?.parts.count, 57); XCTAssertEqual(a.spmDocument("PlayBGMName.spm")?.parts.count, 57)
        XCTAssertEqual(GalleryData(assets: a).music.count, 57)
    }

    @MainActor func testBGMNamePopupFollowsOptionAndFades() throws {
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-bgm-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        let vm = try self.vm()
        m.tick(); XCTAssertNil(m.bgmPopup)
        _ = m.engine.call(function: 0x180, args: [2, 100, 100, 0, 0, 100, 0], flags: [0, 0, 0, 0, 0, 0, 0], interpreter: vm)
        m.tick(); XCTAssertNil(m.bgmPopup)                                                                        // opsi mati (bawaan)
        m.settings.bgmNames = true
        _ = m.engine.call(function: 0x182, args: [0, 0], flags: [0, 0], interpreter: vm); m.tick()
        _ = m.engine.call(function: 0x180, args: [3, 100, 100, 0, 0, 100, 0], flags: [0, 0, 0, 0, 0, 0, 0], interpreter: vm)
        m.tick(); XCTAssertEqual(m.bgmPopup?.index, 3)
        for _ in 0..<400 { m.tick() }; XCTAssertNil(m.bgmPopup)                                                   // hilang sesudah 300 frame
    }
}

/// Daftar dukungan fungsi seluruh korpus (env CINTAIAKUREADER_SUPPORT=<berkas keluaran>).
final class SupportListTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testWriteSupportList() throws {
        guard let out = ProcessInfo.processInfo.environment["CINTAIAKUREADER_SUPPORT"] else { return }
        let a = PlayerTestEnv.assets
        var count: [Int: Int] = [:]
        for n in a.library.list() where n.lowercased().hasSuffix(".bin") {
            guard let f = try? ScriptFile(data: try a.library.read(n)) else { continue }
            for c in f.calls() { count[c.function, default: 0] += 1 }
        }
        var lines: [String] = []
        for (f, n) in count.sorted(by: { $0.key < $1.key }) {
            lines.append("0x\(String(f, radix: 16))\t\(n)\t\(PlayerFunctions.support(f))\t\(PlayerFunctions.name(f))")
        }
        try lines.joined(separator: "\n").write(toFile: out, atomically: true, encoding: .utf8)
    }
}

/// Bar sistem sebagai jalan keluar terlihat dari menu/Config/galeri; Config tersimpan.
@MainActor final class SystemBarTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func model() throws -> PlayerModel {
        let m = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-sb-\(UUID().uuidString)")
        let e = m.engine; e.realtime = true
        let name = PlayerTestEnv.assets.library.list().first { $0.lowercased().hasPrefix("act_r") }!
        e.start(script: name, entry: 400); e.resume()
        for _ in 0..<3000 where e.status == .waitingEffect { e.advance(frames: 1) }
        m.refresh(); return m
    }
    private func click(_ m: PlayerModel, _ id: Int, _ b: PointerButton = .left) {
        let r = SystemBarUI.widgets(assets: m.engine.assets).first { $0.id == .bar(id) }!.rect
        m.pointerDown(CGPoint(x: r.midX, y: r.midY), button: b)
    }

    func testGeometryFromData() {
        let w = SystemBarUI.widgets(assets: PlayerTestEnv.assets)
        XCTAssertEqual(w.count, 3)
        XCTAssertEqual(w.map(\.rect.width), [80, 80, 80]); XCTAssertEqual(w.map(\.rect.minX), [505 + 25, 505 + 105, 505 + 185])   // button.dat 27…29; bar rata kanan: x = system.dat[190] = 505
        XCTAssertLessThanOrEqual(w.last!.rect.maxX, 800); XCTAssertGreaterThanOrEqual(w[0].rect.minY, 565)                       // di bawah bar tab (535…565)
    }

    func testCloseButtonLeavesConfigMenuAndGalleryAndConfigIsSaved() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        m.toolbarButton(13); XCTAssertNotNil(m.config)
        m.settings.textSpeed = 5                                                                                  // diubah di layar Config
        click(m, 29); XCTAssertNil(m.config); XCTAssertEqual(m.infoText, "Settings saved")
        let m2 = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio()); m2.dataDirectory = m.dataDirectory
        XCTAssertEqual(m2.settings.textSpeed, 5)                                                                  // tersimpan di config.json
        m.openMenu(.load); click(m, 29); XCTAssertNil(m.menu)
        m.engine.status = .waitingScreen(.gallery(6)); m.refresh(); XCTAssertNotNil(m.gallery); click(m, 29); XCTAssertNil(m.gallery)
        if case .waitingScreen = m.engine.status { XCTFail("layar harus tertutup") }
    }

    func testReturnToTitleAndQuitAskConfirmationFirst() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        m.toolbarButton(13)
        click(m, 27); XCTAssertEqual(m.dialog?.kind, 9); XCTAssertEqual(m.dialog?.imageName, "CheckWindow08.png")      // "Return to title?"
        let no = DialogUI.widgets(assets: m.engine.assets).first { $0.id == .dialogNo }!.rect
        m.pointerDown(CGPoint(x: no.midX, y: no.midY), button: .left); XCTAssertNil(m.dialog); XCTAssertNotNil(m.config)
        click(m, 27)
        let yes = DialogUI.widgets(assets: m.engine.assets).first { $0.id == .dialogYes }!.rect
        m.pointerDown(CGPoint(x: yes.midX, y: yes.midY), button: .left)
        XCTAssertNil(m.config); XCTAssertEqual(m.engine.currentScriptName.lowercased(), m.engine.assets.bootSlots[1].name.lowercased())
        m.toolbarButton(13)                                                                                       // judul mungkin belum bisa membuka Config; buka manual
        m.config = ConfigScreenState(); m.refresh()
        click(m, 28); XCTAssertEqual(m.dialog?.kind, 10); XCTAssertEqual(m.dialog?.imageName, "CheckWindow10.png")
    }

    func testRightClickAndEscapeStillClose() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        m.toolbarButton(13); m.pointerDown(CGPoint(x: 400, y: 300), button: .right); XCTAssertNil(m.config)
        m.toolbarButton(13); m.escape(); XCTAssertNil(m.config)
    }
}

final class TitleAfterTutorialTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func titleEngine() -> PlayerEngine {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()); e.realtime = true
        e.boot()
        for _ in 0..<2000 where e.status != .waitingMenu { if e.status == .waitingEffect { e.skipEffects() } else if e.status == .waitingClick { e.click() } else { break } }
        return e
    }
    func testTitleReturnsWithBackgroundAfterTutorialNaturalTiming() throws {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()); e.realtime = true
        if let fp = ProcessInfo.processInfo.environment["CINTAIAKUREADER_FLAGS"] { e.setFlagTables(try JSONDecoder().decode(FlagTables.self, from: Data(contentsOf: URL(fileURLWithPath: fp)))) }
        e.boot()
        for _ in 0..<2000 where e.status != .waitingMenu { if e.status == .waitingEffect { e.skipEffects() } else if e.status == .waitingClick { e.click() } else { break } }
        XCTAssertEqual(e.status, .waitingMenu)
        let before = (e.scene.background?.file ?? "-", e.scene.images.count, e.scene.hidden, e.scene.overlayAlpha)
        e.chooseLayer(16)
        var n = 0, lastIdx = -1
        while n < 60, e.status == .waitingClick { e.click(); n += 1 }
        e.choose(0)
        n = 0
        while n < 20000, [.waitingClick, .waitingEffect, .waitingChoice].contains(e.status) {
            if e.status == .waitingChoice { e.choose(1) } else if e.status == .waitingClick { if e.scene.message?.isFullyShown ?? true { e.click() } else { e.advance(frames: 1) } } else { e.advance(frames: 1) }
            n += 1
            if let l = e.log.last, [0xbb, 0xbc, 0xaf, 0xae].contains(l.function), l.index != lastIdx { lastIdx = l.index; print("CALL 0x\(String(l.function, radix: 16)) tw=\(e.tweens.map { "\($0.target)->\($0.to)@\($0.start)+\($0.duration)" }) overlay=\(e.scene.overlayAlpha) hidden=\(e.scene.hidden) tweens=\(e.tweens.count) pf=\(e.pendingFrom != nil) status=\(e.status) frame=\(e.frameCount)") }
        }
        print("TWEENS at menu:", e.tweens.map { "\($0.target)->\($0.to) s\($0.start) d\($0.duration)" }, "frame", e.frameCount)
        e.advance(frames: 200)
        let after = (e.scene.background?.file ?? "-", e.scene.images.count, e.scene.hidden, e.scene.overlayAlpha)
        print("TITLE before:", before, "after:", after, "status:", e.status, "bg:", String(describing: e.scene.background), "cross:", e.scene.crossAlpha, "style:", e.scene.transitionStyle)
        let calls = e.log.suffix(90).map { "0x\(String($0.function, radix: 16))\($0.args.prefix(3))" }
        print("TAIL:", calls.joined(separator: " "))
        XCTAssertEqual(e.status, .waitingMenu)
        // regresi "setelah tutorial layar hitam": keluar-hitam tanpa tunggu (0xbb) tidak boleh menimpa masuk (0xbc) sesudahnya
        XCTAssertEqual(e.scene.overlayAlpha, 0); XCTAssertFalse(e.scene.hidden); XCTAssertEqual(e.scene.background?.file, "TITLE_BG.bmp"); XCTAssertTrue(e.tweens.isEmpty)
    }
}




/// Bar kontrol bawah seperti bar simpan: muncul saat hover di dasar layar, tombol 3 menahannya (permintaan pengguna).
@MainActor final class ToolbarHoverTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func model() throws -> PlayerModel {
        let m = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-tb-\(UUID().uuidString)")
        let e = m.engine; e.realtime = true
        let name = PlayerTestEnv.assets.library.list().first { $0.lowercased().hasPrefix("act_r") }!
        e.start(script: name, entry: 400); e.resume()
        for _ in 0..<3000 where e.status == .waitingEffect { e.advance(frames: 1) }
        m.refresh(); return m
    }
    private func ticks(_ m: PlayerModel, _ n: Int) { for _ in 0..<n { m.tick() } }

    func testHiddenUntilHoverAtBottomThenLockKeepsIt() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        ticks(m, 20); XCTAssertEqual(m.toolbarSlide, 0)                                           // bawaan tersembunyi
        m.pointerMoved(CGPoint(x: 400, y: 300)); ticks(m, 20); XCTAssertEqual(m.toolbarSlide, 0)
        m.pointerMoved(CGPoint(x: 400, y: 590)); ticks(m, 4); XCTAssertEqual(m.toolbarSlide, 0.5, accuracy: 1e-9)   // 8 frame
        ticks(m, 10); XCTAssertEqual(m.toolbarSlide, 1)
        m.pointerMoved(CGPoint(x: 400, y: 300)); ticks(m, 20); XCTAssertEqual(m.toolbarSlide, 0)  // pointer pergi → turun lagi
        // tombol 3 menahan
        m.pointerMoved(CGPoint(x: 400, y: 590)); ticks(m, 12)
        let r = SceneRenderer.toolbarButtonRects(assets: m.engine.assets).first { $0.id == 3 }!.rect
        XCTAssertTrue(m.pointerDown(CGPoint(x: r.midX, y: r.midY), button: .left)); XCTAssertTrue(m.toolbarLocked)
        m.pointerMoved(CGPoint(x: 400, y: 300)); ticks(m, 20); XCTAssertEqual(m.toolbarSlide, 1)
        XCTAssertFalse(m.pointerDown(CGPoint(x: 300, y: 300), button: .left))                      // klik di tengah = maju
        m.pointerMoved(CGPoint(x: r.midX, y: r.midY)); XCTAssertTrue(m.pointerDown(CGPoint(x: r.midX, y: r.midY), button: .left)); XCTAssertFalse(m.toolbarLocked)
        m.pointerMoved(CGPoint(x: 400, y: 300)); ticks(m, 20); XCTAssertEqual(m.toolbarSlide, 0)
    }

    func testButtonsWorkOnlyWhileVisibleAndSettingDisablesBar() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        let bl = SceneRenderer.toolbarButtonRects(assets: m.engine.assets).first { $0.id == 7 }!.rect                  // backlog
        XCTAssertFalse(m.pointerDown(CGPoint(x: bl.midX, y: bl.midY), button: .left)); XCTAssertFalse(m.showBacklog)  // tersembunyi: bukan tombol
        m.pointerMoved(CGPoint(x: bl.midX, y: bl.midY)); ticks(m, 12)
        XCTAssertTrue(m.pointerDown(CGPoint(x: bl.midX, y: bl.midY), button: .left)); XCTAssertTrue(m.showBacklog)
        m.showBacklog = false
        m.settings.showToolbar = false; ticks(m, 12); XCTAssertEqual(m.toolbarSlide, 0)
        m.pointerMoved(CGPoint(x: 400, y: 590)); ticks(m, 12); XCTAssertEqual(m.toolbarSlide, 0)
    }

    func testRenderedBarMovesWithSlideAndShowsLockState() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        let a = PlayerTestEnv.assets
        let hidden = try XCTUnwrap(SceneRenderer.composite(m.engine.scene, assets: a, options: .init(toolbar: false)))
        let shown = try XCTUnwrap(SceneRenderer.composite(m.engine.scene, assets: a, options: .init(toolbar: true)))
        let half = try XCTUnwrap(SceneRenderer.composite(m.engine.scene, assets: a, options: .init(toolbar: true, toolbarOffset: 15)))
        let locked = try XCTUnwrap(SceneRenderer.composite(m.engine.scene, assets: a, options: .init(toolbar: true, toolbarLocked: true)))
        func d(_ i: CGImage) -> Data? { i.dataProvider?.data as Data? }
        XCTAssertNotEqual(d(hidden), d(shown)); XCTAssertNotEqual(d(shown), d(half)); XCTAssertNotEqual(d(shown), d(locked))
    }
}

/// Perbaikan laporan: EXIT dari Config menutup layar dan mengakhiri aplikasi; skip menyelesaikan efek yang sedang berjalan.
@MainActor final class QuitAndSkipFixTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testQuitFromConfigClosesScreenAndNotifiesOnQuit() throws {
        let m = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-q-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        let e = m.engine; e.realtime = true
        let name = PlayerTestEnv.assets.library.list().first { $0.lowercased().hasPrefix("act_r") }!
        e.start(script: name, entry: 400); e.resume()
        for _ in 0..<3000 where e.status == .waitingEffect { e.advance(frames: 1) }
        var quit = 0; m.onQuit = { quit += 1 }
        m.settings.confirm[9] = false                                                                 // tanpa konfirmasi: langsung
        m.toolbarButton(13); XCTAssertNotNil(m.config)
        let r = SystemBarUI.widgets(assets: e.assets).first { $0.id == .bar(28) }!.rect
        m.pointerDown(CGPoint(x: r.midX, y: r.midY), button: .left)
        XCTAssertNil(m.config); XCTAssertTrue(e.exitScriptRunning)                                    // layar Config tertutup, jalur keluar berjalan
        for _ in 0..<20000 {                                                                            // klik habis jalur keluar sampai `.quit`
            if e.status == .waitingClick { e.click() } else if e.status == .waitingEffect { e.skipEffects() } else if e.status == .waitingChoice { e.choose(0) } else { break }
        }
        m.tick(); XCTAssertEqual(e.status, .quit); XCTAssertEqual(quit, 1)
        m.tick(); XCTAssertEqual(quit, 1)                                                              // sekali saja
    }

    func testSkipFinishesRunningSpriteFadeInsteadOfLeavingItTransparent() throws {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()); e.realtime = true
        e.scene.sprites[57] = SpriteState(layer: 57, spriteId: 1, png: nil, variant: 0, positionArg: 0, spm: nil)
        e.scene.sprites[57]?.alpha = 0.2
        e.startTween(.spriteAlpha(57), to: 1, frames: 12)
        e.status = .waitingClick
        e.skipMode = true; e.advance(frames: 1)
        XCTAssertEqual(e.scene.sprites[57]?.alpha, 1); XCTAssertTrue(e.tweens.isEmpty)
    }
}

/// Urutan gambar (`FUN_0047fbc0` vs `CStand_ctor`): prioritas sprite ≤ 100.988; gambar berflag nilai 1 = 101.002 + layer → DI ATAS sprite; flag tanpa bit kelas (0, 4, 0x400) di bawah. (Koreksi 10 Okt: dulu flag 1 dianggap di bawah.)
final class ImageSpriteZOrderTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func scene(imageFlags: Int) -> SceneState {
        var sc = SceneState(); sc.background = BackgroundState(index: 715, file: "black.bmp", overlay: "")
        var im = ImageState(layer: 102, file: "#BG003.bmp", x: 0, y: 0, flags: imageFlags); im.alpha = 1
        sc.images[102] = im
        var sp = SpriteState(layer: 57, spriteId: 7755, png: a.resolver.sprite(7755)?.entry.spriteName.appending(".png"), variant: 0, positionArg: 0, spm: nil)
        sp.alpha = 1
        sc.sprites[57] = sp
        return sc
    }
    func testPriorityRule() {
        for f in [0, 4, 0x400] { XCTAssertFalse(SceneRenderer.imageIsAboveSprites(ImageState(layer: 1, file: "x", x: 0, y: 0, flags: f)), "a4=\(f)") }
        for f in [1, 2, 5, 0x40, 0x80, 0x41, 0x82] { XCTAssertTrue(SceneRenderer.imageIsAboveSprites(ImageState(layer: 1, file: "x", x: 0, y: 0, flags: f)), "a4=\(f)") }
        var anim = ImageState(layer: 1, file: "x.spm", x: 0, y: 0, isAnimation: true); anim.alpha = 1
        XCTAssertTrue(SceneRenderer.imageIsAboveSprites(anim))                                                       // tombol menu judul tetap di atas
    }
    /// Kartu sisipan berflag 1 menutupi sprite (adegan "De Niro": kartu `CI000026.bmp` di depan sprite berdiri), flag 0 tetap di belakang.
    func testFlagOneCardIsDrawnInFrontOfSprite() throws {
        let opt = SceneRenderer.Options(labels: false, message: false, waitIcon: false)
        let behind = try XCTUnwrap(SceneRenderer.composite(scene(imageFlags: 0), assets: a, options: opt))
        let front = try XCTUnwrap(SceneRenderer.composite(scene(imageFlags: 1), assets: a, options: opt))
        let above = try XCTUnwrap(SceneRenderer.composite(scene(imageFlags: 0x40), assets: a, options: opt))
        func d(_ i: CGImage) -> Data? { i.dataProvider?.data as Data? }
        XCTAssertNotEqual(d(behind), d(front), "flag 1 ≠ flag 0 (di atas vs di bawah sprite)")
        XCTAssertEqual(d(front), d(above), "flag 1 dan 0x40 sama-sama di atas sprite (hanya jendela pesan/lapisan lain yang berbeda)")
    }
    func testSpriteStaysOpaqueOverFullScreenImageWithClassZero() throws {
        let opt = SceneRenderer.Options(labels: false, message: false, waitIcon: false)
        let low = try XCTUnwrap(SceneRenderer.composite(scene(imageFlags: 0), assets: a, options: opt))
        let high = try XCTUnwrap(SceneRenderer.composite(scene(imageFlags: 0x40), assets: a, options: opt))
        func d(_ i: CGImage) -> Data? { i.dataProvider?.data as Data? }
        XCTAssertNotEqual(d(low), d(high))
        // di tengah-bawah (tempat badan sprite) gambar penuh layar tidak boleh menutupi sprite: piksel kelas 0 ≠ piksel kelas 0x40 (di atas)
        func px(_ i: CGImage, _ x: Int, _ y: Int) -> [UInt8] { var b = [UInt8](repeating: 0, count: 4); let c = CGContext(data: &b, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!; c.draw(i, in: CGRect(x: -x, y: -(599 - y), width: 800, height: 600)); return b }
        XCTAssertNotEqual(px(low, 400, 400), px(high, 400, 400))
    }
}

/// Hasil analisis klip (docs/analisis-klip.md §4): `0x4f` selalu berwaktu (a4 = antre) dan gambar `0x44` tanpa `0x64` terlihat penuh.
final class ImageMotionTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func vm() throws -> ScriptInterpreter { let s = try XCTUnwrap(a.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }
    @discardableResult private func call(_ e: PlayerEngine, _ f: Int, _ args: [Int32]) throws -> ScriptHostResult {
        e.call(function: f, args: args, flags: Array(repeating: 0, count: args.count), interpreter: try vm())
    }
    /// Rute Start (AUTO, jam game) sampai CALL ke-n selesai dieksekusi.
    private func route(to n: Int) -> PlayerEngine {
        let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.realtime = true
        e.boot()
        for _ in 0..<3000 where e.status != .waitingMenu { if e.status == .waitingEffect { e.skipEffects() } else if e.status == .waitingClick { e.click() } else { break } }
        e.chooseLayer(14); e.autoMode = true; e.stopAfterCall = n
        var f = 0
        while f < 200_000, e.stats.calls < n, ![.ended, .quit].contains(e.status) { if e.status == .waitingChoice, let m = e.choiceMenu { e.choose(m.sortedSlots[0]) }; e.advance(frames: 1); f += 1 }
        return e
    }
    private func image(_ alpha: Double, implicit: Bool, at l: Int = 100) -> ImageState {
        var im = ImageState(layer: l, file: "x.bmp", x: 0, y: 0, flags: 1); im.alpha = alpha; im.alphaImplicit = implicit; return im
    }

    func testImageMoveIsAlwaysTimedAndQueueFlagOnlyOrders() throws {
        let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.realtime = true
        e.scene.images[100] = image(1, implicit: false)
        try call(e, 0x4f, [100, 100, -600, -300, 0, 0])             // a4 = 0, a1 = 100 → 60 frame (dulu: seketika)
        XCTAssertEqual(e.scene.images[100]?.x, 0)
        e.advance(frames: 30)
        let mid = try XCTUnwrap(e.scene.images[100]).x
        XCTAssertTrue(mid < 0 && mid > -600, "x di tengah gerak: \(mid)")
        e.advance(frames: 40)
        XCTAssertEqual(e.scene.images[100]?.x, -600); XCTAssertEqual(e.scene.images[100]?.y, -300)
        // a4 ≠ 0: antre sesudah gerak yang sedang berjalan
        try call(e, 0x4f, [100, 60, 0, 0, 0, 0]); e.advance(frames: 10)
        try call(e, 0x4f, [100, 60, 100, 100, 1, 0])
        let before = try XCTUnwrap(e.scene.images[100]).x
        e.advance(frames: 20)                                       // gerak pertama (36 frame) belum selesai → yang kedua belum mulai
        XCTAssertTrue(try XCTUnwrap(e.scene.images[100]).x <= 0 && before <= 0)
        e.advance(frames: 200)
        XCTAssertEqual(e.scene.images[100]?.x, 100)
    }

    func testSetPivotZeroScalesFromTopLeftAndDefaultFromCenter() throws {
        let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.realtime = false
        var im = image(1, implicit: false); im.file = "YUKI01.bmp"; e.scene.images[100] = im           // 1600×1200
        XCTAssertNil(e.scene.images[100]?.pivotX)
        try call(e, 0x82, [100, 0, 0])
        XCTAssertEqual(e.scene.images[100]?.pivotX, 0); XCTAssertEqual(e.scene.images[100]?.pivotY, 0)
        try call(e, 0x82, [100, -999999, -999999])
        XCTAssertNil(e.scene.images[100]?.pivotX); XCTAssertNil(e.scene.images[100]?.pivotY)
        try call(e, 0x82, [100, 0, 0]); try call(e, 0x53, [100, 100, 50, 50, 0, 0])
        func shot(_ pivotZero: Bool) throws -> CGImage {
            var s = SceneState(); s.background = BackgroundState(index: 715, file: "black.bmp", overlay: "")
            var m = e.scene.images[100]!; m.scaleX = 0.5; m.scaleY = 0.5; m.x = 0; m.y = 0; m.alpha = 1
            if !pivotZero { m.pivotX = nil; m.pivotY = nil }
            s.images[100] = m
            return try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: .init(labels: false, message: false, waitIcon: false)))
        }
        func lum(_ img: CGImage, _ x: Int, _ y: Int) -> Int {
            var b = [UInt8](repeating: 0, count: 4)
            let c = CGContext(data: &b, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.draw(img, in: CGRect(x: -x, y: -(599 - y), width: 800, height: 600)); return Int(b[0]) + Int(b[1]) + Int(b[2])
        }
        let top = try shot(true), center = try shot(false)
        XCTAssertGreaterThan(lum(top, 10, 10), 30); XCTAssertGreaterThan(lum(top, 790, 590), 30)          // 1600×0.5 = 800: memenuhi layar dari sudut kiri-atas
        XCTAssertLessThan(lum(center, 10, 10), 5)                                                          // pivot tengah: gambar bergeser, sudut kiri-atas kosong
    }

    func testPivotIsCodable() throws {
        var im = image(1, implicit: false); im.pivotX = 0; im.pivotY = 12
        let d = try JSONEncoder().encode(im); let r = try JSONDecoder().decode(ImageState.self, from: d)
        XCTAssertEqual(r.pivotX, 0); XCTAssertEqual(r.pivotY, 12)
        let old = try JSONDecoder().decode(ImageState.self, from: Data(#"{"layer":1,"file":"x","x":0,"y":0}"#.utf8)); XCTAssertNil(old.pivotX)
    }

    func testImageMoveWithoutRealtimeJumpsToEnd() throws {
        let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.realtime = false
        e.scene.images[100] = image(1, implicit: false)
        try call(e, 0x4f, [100, 100, -600, -300, 0, 0])
        XCTAssertEqual(e.scene.images[100]?.x, -600)
    }

    func testFirstRaisingFadeStartsFromZeroButFadeOutKeepsVisible() throws {
        let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.realtime = true
        e.scene.images[100] = image(1, implicit: true)
        try call(e, 0x64, [100, 50, 3, 100, 0, 0])                   // fade-in: mulai dari 0
        XCTAssertEqual(try XCTUnwrap(e.scene.images[100]).alpha, 0, accuracy: 1e-9)
        XCTAssertEqual(e.scene.images[100]?.alphaImplicit, false)
        e.advance(frames: 60); XCTAssertEqual(try XCTUnwrap(e.scene.images[100]).alpha, 1, accuracy: 1e-9)
        e.scene.images[101] = image(1, implicit: true, at: 101)
        try call(e, 0x64, [101, 50, 3, 0, 0, 0])                     // fade-out gambar yang tak pernah di-fade-in: tetap mulai dari 1
        XCTAssertEqual(try XCTUnwrap(e.scene.images[101]).alpha, 1, accuracy: 1e-9)
        e.advance(frames: 15); let mid = try XCTUnwrap(e.scene.images[101]).alpha
        XCTAssertTrue(mid > 0 && mid < 1, "alfa di tengah fade-out: \(mid)")
    }

    func testShowImageWithoutFadeIsVisibleAndFadeInStillStartsAtZeroOnRoute() throws {
        // CALL 315–316: `0x44` lalu `0x64 [100,50,3,100]` → fade-in dari 0
        let e1 = route(to: 315)
        XCTAssertNotNil(e1.scene.images[100]); XCTAssertEqual(try XCTUnwrap(e1.scene.images[100]).alpha, 1, accuracy: 1e-9)
        let e2 = route(to: 316)
        XCTAssertLessThan(try XCTUnwrap(e2.scene.images[100]).alpha, 0.2)
        // CALL 850: `0x44` tanpa `0x64` → terlihat penuh, lalu digeser berwaktu (CALL 858)
        let e3 = route(to: 850)
        XCTAssertEqual(e3.scene.images[100]?.file, "YUKI01.bmp"); XCTAssertEqual(try XCTUnwrap(e3.scene.images[100]).alpha, 1, accuracy: 1e-9)
        let x0 = try XCTUnwrap(e3.scene.images[100]).x
        let e4 = route(to: 858)
        e4.advance(frames: 20)
        let x1 = try XCTUnwrap(e4.scene.images[100]).x
        XCTAssertNotEqual(x0, x1)                                    // sudah bergerak, belum sampai tujuan (−800 pada 60 frame)
        XCTAssertGreaterThan(x1, -800)
    }
}

/// Nama PNG sel `.spm` memakai CP932 (seperti nama berkas di `.pac`): animasi efek dengan nama Jepang (mis. retakan kaca `EF_08_A.spm`) sebelumnya tidak ditemukan (analisis klip, H).
final class SpmNameTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    func testDecodeNameCP932AndFallback() {
        XCTAssertEqual(SpmDocument.decodeName(Array("EF_07b_01.png".utf8)), "EF_07b_01.png")
        XCTAssertEqual(SpmDocument.decodeName([0x8A, 0x84, 0x82, 0xEA] + Array("01.png".utf8)), "割れ01.png")      // 割れ = "retak"
    }
    func testCrackAnimationCellsResolveAndDraw() throws {
        let doc = try XCTUnwrap(a.spmDocument("EF_08_A.spm"))
        XCTAssertEqual(doc.parts.count, 30)
        for p in doc.parts { let c = try XCTUnwrap(p.cells.first); let n = try XCTUnwrap(doc.pngName(c)); XCTAssertTrue(n.hasPrefix("鋭割01_000"), n); XCTAssertTrue(a.has(n), n); XCTAssertNotNil(a.image(n)) }
    }
    func testAllSystemSpmCellsResolve() {
        var total = 0, missing: [String] = []
        for n in a.library.list() where n.lowercased().hasSuffix(".spm") {
            guard let doc = a.spmDocument(n) else { continue }
            for p in doc.parts { for c in p.cells { total += 1; if let nm = doc.pngName(c), !a.has(nm) { missing.append("\(n):\(nm)") } } }
        }
        XCTAssertGreaterThan(total, 1000)
        print("SPM cells \(total), missing \(missing.count) \(missing.prefix(5))")
        XCTAssertLessThan(Double(missing.count) / Double(total), 0.02, "\(missing.prefix(10))")
    }
}

/// Hasil analisis klip (docs/analisis-klip.md §6): kelas transisi tanpa adegan lama (aturan, tirai, gulir, mosaik, gelombang) menutup lalu membuka adegan baru; silang tetap memakai adegan lama; mosaik; gulir-silang.
final class TransitionClassTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func vm() throws -> ScriptInterpreter { let s = try XCTUnwrap(a.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }
    @discardableResult private func call(_ e: PlayerEngine, _ f: Int, _ args: [Int32]) throws -> ScriptHostResult {
        e.call(function: f, args: args, flags: Array(repeating: 0, count: args.count), interpreter: try vm())
    }
    private func engine() -> PlayerEngine {
        let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.realtime = true
        e.scene.background = BackgroundState(index: 1, file: "HG010003.bmp", overlay: "")
        var old = SceneState(); old.background = BackgroundState(index: 2, file: "HG010002.bmp", overlay: "")
        e.pendingFrom = old
        return e
    }
    private func lum(_ img: CGImage, _ x: Int, _ y: Int) -> Int {
        var b = [UInt8](repeating: 0, count: 4)
        let c = CGContext(data: &b, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.draw(img, in: CGRect(x: -x, y: -(599 - y), width: 800, height: 600)); return Int(b[0]) + Int(b[1]) + Int(b[2])
    }

    func testStyleMapping() {
        XCTAssertEqual(TransitionStyle.style(for: 0xcf, args: [100, 0]), .mosaic(mode: 0))
        XCTAssertEqual(TransitionStyle.style(for: 0xd0, args: [100, 0]), .mosaic(mode: 2))
        XCTAssertEqual(TransitionStyle.style(for: 0xdc, args: [50, 1, 5, 0]), .scrollCross(enter: 1, exit: 5))
        XCTAssertEqual(TransitionStyle.style(for: 0xdc, args: [50, 0, 5, 0]), .fade)
        for id in [0xd6, 0xd7, 0xd8, 0xd9, 0xda, 0xdb, 0xdd, 0xde] { XCTAssertEqual(TransitionStyle.style(for: id, args: [50, 3, 0]), .scroll(3), "0x\(String(id, radix: 16))") }
        XCTAssertTrue(TransitionStyle.fade.usesOldScene); XCTAssertTrue(TransitionStyle.scrollCross(enter: 1, exit: 5).usesOldScene)
        for st in [TransitionStyle.curtain, .rule(2), .scroll(1), .mosaic(mode: 0), .wave(amp: 5, freq: 5)] { XCTAssertFalse(st.usesOldScene, "\(st)") }
    }

    func testEnterWithoutOldSceneStartsCoveredAndOpens() throws {
        for id in [0xe0, 0xe2, 0xd6, 0xcf, 0xeb] {
            let e = engine()
            try call(e, id, [60, id == 0xe2 ? 3 : (id == 0xd6 ? 5 : 0), id == 0xeb ? 5 : 0, 1])
            XCTAssertNil(e.scene.crossFrom, "0x\(String(id, radix: 16))"); XCTAssertNil(e.pendingFrom)
            XCTAssertEqual(e.scene.overlayAlpha, 1, accuracy: 1e-9); XCTAssertFalse(e.scene.hiddenWhite); XCTAssertFalse(e.scene.hidden)
            e.advance(frames: 20); let mid = e.scene.overlayAlpha
            XCTAssertTrue(mid > 0 && mid < 1, "0x\(String(id, radix: 16)) mid \(mid)")
            e.advance(frames: 60); XCTAssertEqual(e.scene.overlayAlpha, 0, accuracy: 1e-9)
        }
        let w = engine(); try call(w, 0xe4, [60, 1, 1, 0])
        XCTAssertTrue(w.scene.hiddenWhite); XCTAssertEqual(w.scene.overlayAlpha, 1, accuracy: 1e-9)
    }

    func testCrossClassesStillUseOldScene() throws {
        for id in [0xc0, 0xdc] {
            let e = engine(); try call(e, id, id == 0xdc ? [60, 1, 5, 1] : [60, 0, 0, 1])
            XCTAssertNotNil(e.scene.crossFrom, "0x\(String(id, radix: 16))"); XCTAssertEqual(e.scene.crossAlpha, 1, accuracy: 1e-9); XCTAssertEqual(e.scene.overlayAlpha, 0)
        }
    }

    func testEnterWithoutRealtimeEndsOpen() throws {
        let e = engine(); e.realtime = false
        try call(e, 0xe0, [60, 0]); XCTAssertEqual(e.scene.overlayAlpha, 0); XCTAssertNil(e.scene.crossFrom)
    }

    func testCurtainEnterRendersLeftOpenRightBlack() throws {
        var s = SceneState(); s.background = BackgroundState(index: 1, file: "HG010003.bmp", overlay: "")
        let opt = SceneRenderer.Options(labels: false, message: false, waitIcon: false)
        let base = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: opt))
        s.transitionStyle = .curtain; s.overlayAlpha = 0.5
        let img = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: opt))
        XCTAssertEqual(lum(img, 20, 300), lum(base, 20, 300))                   // kiri sudah terbuka
        XCTAssertEqual(lum(img, 780, 300), 0)                                   // kanan masih hitam
    }

    func testPixelateMakesBlocksAndIdentityAtOne() throws {
        let img = try XCTUnwrap(SceneRenderer.worldImage({ var s = SceneState(); s.background = BackgroundState(index: 1, file: "HG010003.bmp", overlay: ""); return s }(), assets: a, options: .init(labels: false, message: false, waitIcon: false)))
        let same = try XCTUnwrap(SceneRenderer.pixelate(img, block: 1))
        XCTAssertTrue(same === img)
        let m = try XCTUnwrap(SceneRenderer.pixelate(img, block: 40))
        XCTAssertEqual(m.width, 800); XCTAssertEqual(m.height, 600)
        XCTAssertEqual(lum(m, 3, 3), lum(m, 15, 15))                           // satu blok (±40 px) seragam
        XCTAssertEqual(lum(m, 403, 303), lum(m, 410, 310))
    }

    func testMosaicOutDarkensAndPixelates() throws {
        var s = SceneState(); s.background = BackgroundState(index: 1, file: "HG010003.bmp", overlay: "")
        let opt = SceneRenderer.Options(labels: false, message: false, waitIcon: false)
        let base = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: opt))
        s.transitionStyle = .mosaic(mode: 2); s.hidden = true; s.overlayAlpha = 0.5
        let img = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: opt))
        var tb = 0, tm = 0
        for x in stride(from: 10, to: 800, by: 70) { for y in stride(from: 10, to: 600, by: 70) { tb += lum(base, x, y); tm += lum(img, x, y) } }
        XCTAssertLessThan(Double(tm), Double(tb) * 0.7)                          // menggelap ±50 %
        XCTAssertEqual(lum(img, 3, 3), lum(img, 20, 20))                        // blok 33 px seragam
    }

    func testScrollCrossRendersBothScenesAndBlackBase() throws {
        var s = SceneState(); s.background = BackgroundState(index: 1, file: "HG010003.bmp", overlay: "")
        var old = SceneState(); old.background = BackgroundState(index: 2, file: "HG010002.bmp", overlay: "")
        s.transitionStyle = .scrollCross(enter: 1, exit: 5); s.crossFrom = SceneSnapshot(old); s.crossAlpha = 0.5
        let img = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: .init(labels: false, message: false, waitIcon: false)))
        XCTAssertGreaterThan(lum(img, 100, 300), 0)                             // adegan lama (bergeser ke kiri) masih ada di kiri
        XCTAssertGreaterThan(lum(img, 700, 300), 0)                             // adegan baru masuk dari kanan
        s.crossAlpha = 0.999
        let start = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: .init(labels: false, message: false, waitIcon: false)))
        s.crossAlpha = 0.001
        let end = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: .init(labels: false, message: false, waitIcon: false)))
        XCTAssertNotEqual(lum(start, 400, 300), lum(end, 400, 300))
    }
}

/// AUTO menunggu suara selesai (game desktop asli; analisis klip §3): durasi Ogg dari berkas dan penundaan klik otomatis.
final class AutoVoiceWaitTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    func testOggDurationMatchesPlayerAndRejectsGarbage() throws {
        for name in ["00250001.ogg", "00010002.ogg", "00400003.ogg"] {
            let d = try XCTUnwrap(a.data(name)); let sec = try XCTUnwrap(OggDuration.seconds(d))
            let ref = try AVAudioPlayer(data: d).duration
            XCTAssertEqual(sec, ref, accuracy: 0.05, name)
        }
        XCTAssertNil(OggDuration.seconds(Data([1, 2, 3])))
        XCTAssertNil(OggDuration.seconds(Data(repeating: 0, count: 200)))
        var cut = try XCTUnwrap(a.data("00250001.ogg")); cut.removeSubrange(40..<cut.count)
        XCTAssertNil(OggDuration.seconds(cut))
    }
    /// Pesan CALL 305 (suara 3,95 dtk): tanpa tunggu AUTO maju lebih cepat dari suara; dengan tunggu tidak.
    private func dwell(waits: Bool) -> Int {
        let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.realtime = true; e.autoWaitsForVoice = waits
        e.boot()
        for _ in 0..<3000 where e.status != .waitingMenu { if e.status == .waitingEffect { e.skipEffects() } else if e.status == .waitingClick { e.click() } else { break } }
        e.chooseLayer(14); e.autoMode = true
        var f = 0
        while f < 200_000, e.scene.message?.voice != "00250001", ![.ended, .quit].contains(e.status) { if e.status == .waitingChoice, let m = e.choiceMenu { e.choose(m.sortedSlots[0]) }; e.advance(frames: 1); f += 1 }
        let start = e.frameCount, msgs = e.stats.messages
        while f < 400_000, e.stats.messages == msgs { e.advance(frames: 1); f += 1 }
        return e.frameCount - start
    }
    func testAutoWaitsForVoiceEnd() throws {
        let short = dwell(waits: false), long = dwell(waits: true)
        XCTAssertGreaterThanOrEqual(long, short)
        XCTAssertGreaterThan(long, short, "pesan bersuara pertama harus lebih lama bila menunggu suara (\(short) vs \(long))")
    }
    func testVoiceFramesUsesDurationAndZeroForUnknown() {
        let e = PlayerEngine(assets: a, audio: RecordingAudio())
        let f = e.voiceFrames("00250001.ogg")
        XCTAssertTrue((230...245).contains(f), "\(f)")                   // 3,95 dtk ≈ 237 frame
        XCTAssertEqual(e.voiceFrames("tidak-ada.ogg"), 0)
    }
}

/// Backlog di kanvas (klip asli; docs/sistem-ui-asli.md §5): tata letak blok, gulir, kursor, putar ulang suara, penutupan, jeda permainan.
@MainActor final class BacklogScreenTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func entries(_ n: Int) -> [BacklogEntry] {
        (1...n).map { BacklogEntry(name: $0 % 3 == 0 ? "" : "Nama", text: "Baris \($0).", voice: $0 % 2 == 0 ? "v\($0)" : nil, key: "k\($0)") }
    }
    private func model(_ n: Int = 12) -> PlayerModel {
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-bl-\(UUID().uuidString)")
        m.engine.backlog = entries(n); return m
    }

    func testBlockHeightsFollowNameAndLineCount() {
        let es = [BacklogEntry(name: "X", text: "satu\ndua", voice: nil, key: "a"), BacklogEntry(name: "", text: "satu", voice: nil, key: "b")]
        let bl = BacklogUI.layout(es, assets: a)
        XCTAssertEqual(bl[0].h, 7 + 30 + 2 * 38 + 9); XCTAssertEqual(bl[1].h, 7 + 38 + 9); XCTAssertEqual(bl[1].y, bl[0].h)
        // baris panjang dibungkus
        let long = BacklogEntry(name: "", text: String(repeating: "kata ", count: 40), voice: nil, key: "c")
        XCTAssertGreaterThan(BacklogUI.layout([long], assets: a)[0].lines.count, 2)
    }

    func testOpensAtBottomAndScrollIsClamped() {
        let es = entries(30), mx = BacklogUI.maxScroll(BacklogUI.layout(es, assets: a))
        XCTAssertGreaterThan(mx, 0)
        var s = BacklogScreenState.opened(entries: es, assets: a); XCTAssertEqual(s.scroll, mx)
        s.scroll(by: 100_000, entries: es, assets: a); XCTAssertEqual(s.scroll, mx)
        s.scroll(by: -100_000, entries: es, assets: a); XCTAssertEqual(s.scroll, 0)
        XCTAssertEqual(BacklogScreenState.opened(entries: entries(1), assets: a).scroll, 0)             // isi pendek: tanpa gulir
    }

    func testHoverClickVoiceAndClose() {
        let es = entries(4)                                                                               // blok 2 dan 4 bersuara
        var s = BacklogScreenState(); let bl = BacklogUI.layout(es, assets: a)
        let r1 = BacklogUI.rect(bl[1], scroll: 0)
        s.pointerMoved(CGPoint(x: 300, y: r1.midY), entries: es, assets: a); XCTAssertEqual(s.hover, 1)
        s.pointerMoved(CGPoint(x: 785, y: r1.midY), entries: es, assets: a); XCTAssertNil(s.hover)           // bar kanan bukan blok
        XCTAssertEqual(s.pointerDown(CGPoint(x: 300, y: r1.midY), button: .left, entries: es, assets: a), .playVoice("v2"))
        XCTAssertNil(s.pointerDown(CGPoint(x: 300, y: BacklogUI.rect(bl[0], scroll: 0).midY), button: .left, entries: es, assets: a))   // tanpa suara
        XCTAssertEqual(s.pointerDown(CGPoint(x: 300, y: 100), button: .right, entries: es, assets: a), .close)
        let big = entries(40); var t = BacklogScreenState.opened(entries: big, assets: a); let before = t.scroll
        _ = t.pointerDown(CGPoint(x: 785, y: 10), button: .left, entries: big, assets: a); XCTAssertEqual(t.scroll, before - 160, accuracy: 0.01)    // panah atas
    }

    func testModelOpenCloseEscapePausesGameAndPlaysVoice() throws {
        let m = model()
        XCTAssertFalse(m.showBacklog)
        m.toolbarButton(7); XCTAssertTrue(m.showBacklog); XCTAssertTrue(m.screenOpen)
        let frame0 = m.engine.frameCount
        m.frameSource = FixedFrames(5); m.tick(); XCTAssertEqual(m.engine.frameCount, frame0)        // permainan dijeda
        m.escape(); XCTAssertFalse(m.showBacklog)
        m.openBacklog(); XCTAssertTrue(m.pointerDown(CGPoint(x: 300, y: 100), button: .right)); XCTAssertFalse(m.showBacklog)
        // klik blok bersuara memutar ulang suara
        let rec = RecordingAudio(); m.engine.audio = rec
        m.openBacklog()
        let bl = BacklogUI.layout(m.engine.backlog, assets: a)
        let idx = try XCTUnwrap(bl.firstIndex { $0.voice != nil })
        let y = BacklogUI.rect(bl[idx], scroll: m.backlog!.scroll).midY
        if y > 0, y < 600 { _ = m.pointerDown(CGPoint(x: 300, y: y), button: .left); XCTAssertTrue(rec.events.contains { if case .voice = $0 { return true } else { return false } }) }
        XCTAssertNotNil(m.frame)
    }
}

/// Tag teks pesan dari klip asli: `@sAABB` (tinggi font BB), `@k` (lanjut tanpa klik; `0x15a` disambung), teks "BEGIN!!!" dan "MONDAY" yang dulu hilang (token huruf ikut ditelan).
final class MessageTagTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    func testSizeTagTakesExactlyFourDigitsAndKeepsFollowingText() {
        let p = parseMessageText("@s4455BEGIN!!!")
        XCTAssertEqual(p.text, "BEGIN!!!"); XCTAssertEqual(p.sizeRuns, [SizeRun(offset: 0, size: 55, cell: 44)])
        let q = parseMessageText("@s4455Monday.")                                    // dulu "Monday." ikut ditelan sebagai token
        XCTAssertEqual(q.text, "Monday.")
        let d = parseMessageText("@s30331!")                                          // @s3033 + "1!"
        XCTAssertEqual(d.text, "1!"); XCTAssertEqual(d.sizeRuns.first?.size, 33)
        let m = parseMessageText("La-la-la@s4040ｲ@s2228 I'm l--")           // byte 0xB2 = ♪ di font game (docs §53), bukan katakana ｲ
        XCTAssertEqual(m.text, "La-la-la\u{B2} I'm l--"); XCTAssertEqual(m.sizeRuns, [SizeRun(offset: 10, size: 40, cell: 40), SizeRun(offset: 11, size: 28, cell: 22)])
        XCTAssertEqual(parseMessageText("@s1826(She nodded").sizeRuns, [SizeRun(offset: 0, size: 26, cell: 18)])      // bawaan 26 = TextStyle.size
    }
    func testOtherTagsDigitsKeepAndSpriteToken() {
        let i = parseMessageText("⏎ @i20@s1826(She")
        XCTAssertEqual(i.text, "⏎ (She")
        let k = parseMessageText("Hm? @w0500@k"); XCTAssertTrue(k.keep); XCTAssertEqual(k.text, "Hm? ")
        XCTAssertFalse(parseMessageText("Halo").keep)
        let h = parseMessageText("@hS25_TETSU_0_00A_05_00_N @n@n @s4455BEGIN!!!")
        XCTAssertEqual(h.text, " \n\n BEGIN!!!"); XCTAssertEqual(h.sizeRuns, [SizeRun(offset: 4, size: 55, cell: 44)])
        XCTAssertEqual(parseMessageText("@vB0001 @a I love").voice, "B0001")
    }
    func testDisplaySizeRunsMapPastDroppedLeadingSpaces() {
        var m = MessageState(name: "", text: " \n\n BEGIN!!!", voice: nil, characterId: 0, spriteId: -1, face: nil, approximated: false)
        m.sizeRuns = [SizeRun(offset: 4, size: 55, cell: 44)]
        XCTAssertEqual(m.displayText, "\n\nBEGIN!!!"); XCTAssertEqual(m.displaySizeRuns, [SizeRun(offset: 2, size: 55, cell: 44)])
        m.sizeRuns = [SizeRun(offset: 0, size: 26, cell: 18)]; XCTAssertEqual(m.displaySizeRuns, [SizeRun(offset: 0, size: 26, cell: 18)])
    }
    func testMessageStateCodableKeepsOldSaves() throws {
        var m = MessageState(name: "A", text: "x", voice: nil, characterId: 1, spriteId: 2, face: nil, approximated: false)
        m.sizeRuns = [SizeRun(offset: 0, size: 40)]; m.keep = true
        let back = try JSONDecoder().decode(MessageState.self, from: JSONEncoder().encode(m)); XCTAssertEqual(back, m)
        let old = try JSONDecoder().decode(MessageState.self, from: Data(#"{"name":"A","text":"x","characterId":1,"spriteId":2,"approximated":false}"#.utf8))
        XCTAssertTrue(old.sizeRuns.isEmpty); XCTAssertFalse(old.keep); XCTAssertEqual(old.shown, Int.max)
    }
    func testBigTextRendersTallerThanNormal() throws {
        func shot(_ t: String) throws -> CGImage {
            let p = parseMessageText(t)
            var s = SceneState(); s.background = BackgroundState(index: 715, file: "black.bmp", overlay: ""); s.windowOpen = true
            var m = MessageState(name: "", text: p.text, voice: nil, characterId: 0, spriteId: -1, face: nil, approximated: false); m.sizeRuns = p.sizeRuns; s.message = m
            return try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: .init(labels: false, waitIcon: false, toolbar: false)))
        }
        func inkRows(_ img: CGImage) -> Int {                                         // jumlah baris piksel terang di area teks (x 170…420, y 440…600)
            let w = img.width, h = img.height
            var buf = [UInt8](repeating: 0, count: w * h * 4)
            let c = CGContext(data: &buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
            var rows = 0
            for y in 440..<590 { var bright = false; for x in 170..<420 { let o = (y * w + x) * 4; if Int(buf[o]) + Int(buf[o + 1]) + Int(buf[o + 2]) > 600 { bright = true; break } }; if bright { rows += 1 } }
            return rows
        }
        XCTAssertGreaterThan(inkRows(try shot("@s4455BEGIN")), inkRows(try shot("@s1826BEGIN")) + 8)      // 55 vs 26 px: jauh lebih tinggi
    }
    func testPoseTagParsesTokenAndSwapsSpriteAndFace() throws {
        XCTAssertEqual(parseMessageText("@hS01_MOMO_0_01A_02_00_L ...sample").faceToken, "S01_MOMO_0_01A_02_00_L")
        XCTAssertEqual(parseMessageText("@HS17_KYOJI_0_00A_02_00_N Mo").faceToken, "S17_KYOJI_0_00A_02_00_N")
        XCTAssertNil(parseMessageText("Halo @n").faceToken)
        let e = PlayerEngine(assets: a, audio: RecordingAudio())
        let tables = a.resolver.tables
        let a0 = try XCTUnwrap(tables.stand.firstIndex { $0.spriteName == "S01_MOMO_0_00A_00_00_N" })
        let b0 = try XCTUnwrap(tables.stand.firstIndex { $0.spriteName == "S01_MOMO_0_00A_02_00_N" })
        let other = try XCTUnwrap(tables.stand.firstIndex { $0.spriteName.hasPrefix("S02_KAZU_0_00A_00_00_N") })
        let ent = tables.stand[a0]
        e.scene.sprites[57] = SpriteState(layer: 57, spriteId: a0, png: ent.spriteName + ".png", variant: Int(ent.variant), positionArg: 0, spm: ent.spmFile)
        let ko = tables.stand[other]
        e.scene.sprites[30] = SpriteState(layer: 30, spriteId: other, png: ko.spriteName + ".png", variant: Int(ko.variant), positionArg: 0, spm: ko.spmFile)
        let face = e.applyPoseTag("S01_MOMO_0_00A_02_00_N")
        XCTAssertEqual(e.scene.sprites[57]?.spriteId, b0)                                        // Momoyo berganti pose
        XCTAssertEqual(e.scene.sprites[30]?.spriteId, other)                                     // karakter lain tak tersentuh
        XCTAssertEqual(face, tables.stand[b0].faceFile)
        XCTAssertNil(e.applyPoseTag("tidak_ada_sprite"))
        // `@H` (huruf besar) hanya wajah; sprite tidak berganti
        e.scene.sprites[57]?.spriteId = a0
        XCTAssertEqual(e.applyPoseTag("S01_MOMO_0_00A_02_00_N", spritesToo: false), tables.stand[b0].faceFile); XCTAssertEqual(e.scene.sprites[57]?.spriteId, a0)
        XCTAssertTrue(parseMessageText("@HS17_KYOJI_0_00A_02_00_N Mo").faceOnly); XCTAssertFalse(parseMessageText("@hS17_KYOJI_0_00A_02_00_N Mo").faceOnly)
        // hanya deret kostum yang sama (`stand.dat` kolom 0): kostum lain milik karakter yang sama tak tersentuh
        let otherCostume = try XCTUnwrap(tables.stand.firstIndex { $0.spriteName.hasPrefix("S01_MOMO") && $0.group != ent.group })
        let oc = tables.stand[otherCostume]
        e.scene.sprites[40] = SpriteState(layer: 40, spriteId: otherCostume, png: oc.spriteName + ".png", variant: Int(oc.variant), positionArg: 0, spm: oc.spmFile)
        _ = e.applyPoseTag("S01_MOMO_0_00A_02_00_N")
        XCTAssertEqual(e.scene.sprites[40]?.spriteId, otherCostume)
    }
    func testBeginMessageGetsShoutingFaceFromTag() throws {
        let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.realtime = true; e.autoWaitsForVoice = false
        e.boot()
        for _ in 0..<3000 where e.status != .waitingMenu { if e.status == .waitingEffect { e.skipEffects() } else if e.status == .waitingClick { e.click() } else { break } }
        e.chooseLayer(14); e.autoMode = true
        var f = 0
        while f < 300_000, ![.ended, .quit].contains(e.status) { if e.status == .waitingChoice, let m = e.choiceMenu { e.choose(m.sortedSlots[0]) }; e.advance(frames: 1); f += 1
            if let m = e.scene.message, m.text.contains("BEGIN") { break } }
        XCTAssertEqual(e.scene.message?.face, "F_S25_TETSU_0_00A_05_00_N.png")
    }
    func testKeepMessageAppendsTextOnlyOnRoute() throws {
        // CALL 405 "Stand tall…@k" → 413 `0x15a` ("…BEGIN!!!") disambung ke jendela yang sama, tanpa klik di antaranya
        let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.realtime = true; e.autoWaitsForVoice = false
        e.boot()
        for _ in 0..<3000 where e.status != .waitingMenu { if e.status == .waitingEffect { e.skipEffects() } else if e.status == .waitingClick { e.click() } else { break } }
        e.chooseLayer(14); e.autoMode = true
        var f = 0
        while f < 300_000, e.stats.calls < 414, ![.ended, .quit].contains(e.status) { if e.status == .waitingChoice, let m = e.choiceMenu { e.choose(m.sortedSlots[0]) }; e.advance(frames: 1); f += 1
            if let m = e.scene.message, m.text.contains("BEGIN") { break } }
        let m = try XCTUnwrap(e.scene.message)
        XCTAssertTrue(m.text.contains("Stand tall"), m.text); XCTAssertTrue(m.text.contains("BEGIN!!!"), m.text)
        XCTAssertTrue(m.sizeRuns.contains { $0.size == 55 })
    }
}

/// `CTurnFade` (0xe7…0xea) diputar seperti kartu; `0xf5` = filter layar tanpa transisi terlihat (klip asli CALL 386).
final class TurnFadeAndFilterTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func vm() throws -> ScriptInterpreter { let s = try XCTUnwrap(a.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }
    private func lum(_ img: CGImage, _ x: Int, _ y: Int) -> Int {
        var b = [UInt8](repeating: 0, count: 4)
        let c = CGContext(data: &b, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.draw(img, in: CGRect(x: -x, y: -(599 - y), width: 800, height: 600)); return Int(b[0]) + Int(b[1]) + Int(b[2])
    }
    func testStyleMappingAxisByParity() {
        XCTAssertEqual(TransitionStyle.style(for: 0xe7, args: [50, 0, 0]), .turn(axis: 0))
        XCTAssertEqual(TransitionStyle.style(for: 0xe8, args: [20, 2, 0]), .turn(axis: 0))
        XCTAssertEqual(TransitionStyle.style(for: 0xe9, args: [20, 1, 0]), .turn(axis: 1))
        XCTAssertEqual(TransitionStyle.style(for: 0xea, args: [20, 3, 0]), .turn(axis: 1))
        XCTAssertFalse(TransitionStyle.turn(axis: 0).usesOldScene)
        XCTAssertTrue(TransitionTable.enterFromWhite.contains(0xe9))
    }
    func testTurnRendersSqueezedSceneWithBlackSides() throws {
        var s = SceneState(); s.background = BackgroundState(index: 1, file: "HG010003.bmp", overlay: "")
        let opt = SceneRenderer.Options(labels: false, message: false, waitIcon: false)
        let base = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: opt))
        s.transitionStyle = .turn(axis: 0); s.overlayAlpha = 0.5
        let h = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: opt))
        XCTAssertEqual(lum(h, 10, 300), 0)                                              // sisi kiri kosong (cos 45° → lebar 71 %: tepi ±116 px)
        XCTAssertGreaterThan(lum(h, 400, 300), 0); XCTAssertLessThan(lum(h, 400, 300), lum(base, 400, 300))   // tengah masih ada, menggelap
        s.transitionStyle = .turn(axis: 1)
        let v = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: opt))
        XCTAssertEqual(lum(v, 400, 10), 0); XCTAssertGreaterThan(lum(v, 10, 300), 0)    // sumbu datar: atas kosong, samping tetap
    }
    func testTurnEnterStartsCoveredAndOpensAndF5IsNoVisibleTransition() throws {
        let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.realtime = true
        e.scene.background = BackgroundState(index: 1, file: "HG010003.bmp", overlay: "")
        var old = SceneState(); old.background = BackgroundState(index: 2, file: "HG010002.bmp", overlay: ""); e.pendingFrom = old
        _ = e.call(function: 0xf5, args: [50, 1, 8, 1, 0], flags: [0, 0, 0, 0, 0], interpreter: try vm())
        XCTAssertNil(e.scene.crossFrom); XCTAssertEqual(e.scene.overlayAlpha, 0); XCTAssertNotNil(e.pendingFrom)     // 0xf5: tidak ada transisi; adegan lama tetap menunggu transisi berikutnya
        _ = e.call(function: 0xe7, args: [60, 0, 0], flags: [0, 0, 0], interpreter: try vm())
        XCTAssertEqual(e.scene.overlayAlpha, 1, accuracy: 1e-9); XCTAssertNil(e.scene.crossFrom)
        e.advance(frames: 100); XCTAssertEqual(e.scene.overlayAlpha, 0, accuracy: 1e-9)
    }
}

/// Laporan "suara voice actor belum masuk / suara awal tidak ada": `AVAudioPlayer(data:)` menolak OGG pendek di macOS → dekode sendiri (`OggPlayback`).
final class OggPlaybackTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    func testShortVoiceSeAndSystemVoiceBecomePlayable() throws {
        for n in ["00250001.ogg", "SE013.ogg", "SystemVoice1102.ogg", "SystemVoice0201.ogg", "BGM99.ogg"] {
            let d = try XCTUnwrap(a.data(n), n)
            let p = try XCTUnwrap(OggPlayback.player(from: d), "tidak bisa diputar: \(n)")
            XCTAssertGreaterThan(p.duration, 0.5, n)
            if let ref = OggDuration.seconds(d) { XCTAssertEqual(p.duration, ref, accuracy: 0.05, n) }
        }
    }
    func testWavConversionHeaderAndGarbage() throws {
        let w = try XCTUnwrap(OggPlayback.wav(fromOgg: try XCTUnwrap(a.data("SystemVoice1102.ogg"))))
        XCTAssertEqual(String(decoding: w.prefix(4), as: UTF8.self), "RIFF"); XCTAssertEqual(String(decoding: w[8..<12], as: UTF8.self), "WAVE")
        XCTAssertGreaterThan(w.count, 200_000)
        XCTAssertNil(OggPlayback.wav(fromOgg: Data([1, 2, 3, 4, 5])))
        XCTAssertNil(OggPlayback.player(from: Data(repeating: 7, count: 500)))
    }
    func testAVAudioOutputPlaysVoiceWithoutFailures() throws {
        let out = AVAudioOutput()
        out.setSilenced(true)                                                                   // tes tidak boleh bersuara di Mac pemakai
        out.playVoice(name: "00250001.ogg") { [a] in a.data("00250001.ogg") }
        out.playSE(name: "SystemVoice1102.ogg", volume: 0.5) { [a] in a.data("SystemVoice1102.ogg") }
        XCTAssertTrue(out.failures.isEmpty, "\(out.failures)")
        out.stopVoice()
    }
}

/// Warna teks per pembicara (`char.dat` kolom pertama → `FontColor.dat`), laporan "warna tulisan harusnya beda-beda seperti referensi".
final class MessageColorTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    func testSpeakerGroupMapping() {
        let e = PlayerEngine(assets: a, audio: RecordingAudio())
        let chars = a.resolver.tables.characters
        func id(_ n: String) -> Int { chars.firstIndex { $0.name == n } ?? -1 }
        XCTAssertEqual(e.fontColorGroup(characterId: id("Yamato")), 0); XCTAssertEqual(e.fontColorGroup(characterId: id("Momoyo")), 1)
        XCTAssertEqual(e.fontColorGroup(characterId: id("Yukie")), 4); XCTAssertEqual(e.fontColorGroup(characterId: id("Tesshin")), 9)
        XCTAssertEqual(e.fontColorGroup(characterId: 476), 10); XCTAssertEqual(e.fontColorGroup(characterId: -1), -1)
    }
    func testTintFromFontColorTableAndOtherIsDefault() throws {
        let opt = SceneRenderer.Options()
        let momoyo = try XCTUnwrap(SceneRenderer.messageTint(group: 1, options: opt, assets: a))
        let top = momoyo.0.0.components ?? []
        XCTAssertGreaterThan(top[0], top[2])                                          // Momoyo (14,12,11): kemerahan/krem, merah > biru
        let yukie = try XCTUnwrap(SceneRenderer.messageTint(group: 4, options: opt, assets: a)); XCTAssertGreaterThan((yukie.0.0.components ?? [0, 0, 0])[1], (yukie.0.0.components ?? [0, 0, 0])[0])   // hijau dominan
        XCTAssertNil(SceneRenderer.messageTint(group: 10, options: opt, assets: a))   // "Other" 16,16,16 = gaya bawaan
        XCTAssertNil(SceneRenderer.messageTint(group: -1, options: opt, assets: a))
        var o2 = opt; o2.fontColors[1] = [16, 16, 16]
        XCTAssertNil(SceneRenderer.messageTint(group: 1, options: o2, assets: a))     // diubah Config jadi putih → bawaan
    }
    func testColoredTextRendersDifferentlyPerSpeaker() throws {
        func shot(_ g: Int) throws -> [UInt8] {
            var s = SceneState(); s.background = BackgroundState(index: 715, file: "black.bmp", overlay: ""); s.windowOpen = true
            var m = MessageState(name: "", text: "Hello there", voice: nil, characterId: 0, spriteId: -1, face: nil, approximated: false); m.colorGroup = g; s.message = m
            let img = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: .init(labels: false, waitIcon: false, toolbar: false)))
            return [UInt8](try XCTUnwrap(img.dataProvider?.data as Data?))
        }
        XCTAssertNotEqual(try shot(1), try shot(4)); XCTAssertNotEqual(try shot(4), try shot(10))
    }
    func testMessageStateCarriesColorGroupAndOldSavesDefault() throws {
        var m = MessageState(name: "A", text: "x", voice: nil, characterId: 1, spriteId: 2, face: nil, approximated: false); m.colorGroup = 4
        XCTAssertEqual(try JSONDecoder().decode(MessageState.self, from: JSONEncoder().encode(m)).colorGroup, 4)
        XCTAssertEqual(try JSONDecoder().decode(MessageState.self, from: Data(#"{"name":"A","text":"x","characterId":1,"spriteId":2,"approximated":false}"#.utf8)).colorGroup, -1)
    }
}

/// Garis baris pesan muncul bersama teksnya; nama pembicara berwarna kelompoknya.
final class MessageLineAndNameTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func shot(shown: Int, group: Int = -1, name: String = "") throws -> [UInt8] {
        var s = SceneState(); s.background = BackgroundState(index: 715, file: "black.bmp", overlay: ""); s.windowOpen = true
        var m = MessageState(name: name, text: "Baris satu.\nBaris dua.\nBaris tiga.", voice: nil, characterId: 0, spriteId: -1, face: nil, approximated: false)
        m.shown = shown; m.colorGroup = group; s.message = m
        let img = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: .init(labels: false, waitIcon: false, toolbar: false)))
        let w = img.width, h = img.height
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        let c = CGContext(data: &buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h)); return buf
    }
    /// Garis baris i ada bila pita sekitar y garis (kolom 600…750, tanpa teks) berbeda dari render yang sama tanpa garis (`lines: false`).
    private func hasRule(shown: Int, line i: Int) throws -> Bool {
        func buf(_ lines: Bool) throws -> [UInt8] {
            var s = SceneState(); s.background = BackgroundState(index: 715, file: "black.bmp", overlay: ""); s.windowOpen = true
            var m = MessageState(name: "", text: "Baris satu.\nBaris dua.\nBaris tiga.", voice: nil, characterId: 0, spriteId: -1, face: nil, approximated: false); m.shown = shown; s.message = m
            let img = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: .init(labels: false, waitIcon: false, toolbar: false, lines: lines)))
            let w = img.width, h = img.height
            var b = [UInt8](repeating: 0, count: w * h * 4)
            let c = CGContext(data: &b, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h)); return b
        }
        let with = try buf(true), without = try buf(false)
        let y0 = Int(SceneRenderer.firstBaseline + SceneRenderer.lineOffset) + i * 38
        for y in (y0 - 1)...(y0 + 4) { for x in 600..<750 { let o = (y * 800 + x) * 4; if with[o + 1] != without[o + 1] { return true } } }
        return false
    }
    func testRulesAppearAsTypewriterReachesEachLine() throws {
        XCTAssertTrue(try hasRule(shown: 0, line: 0)); XCTAssertFalse(try hasRule(shown: 0, line: 1)); XCTAssertFalse(try hasRule(shown: 0, line: 2))
        XCTAssertTrue(try hasRule(shown: 5, line: 0)); XCTAssertFalse(try hasRule(shown: 5, line: 1))
        XCTAssertTrue(try hasRule(shown: 14, line: 1)); XCTAssertFalse(try hasRule(shown: 14, line: 2))
        for k in 0..<3 { XCTAssertTrue(try hasRule(shown: Int.max, line: k), "baris \(k)") }
    }
    func testNameUsesSpeakerColor() throws {
        func nameInk(_ b: [UInt8]) -> (Int, Int, Int) {                       // piksel terang di area nama (x 160…300, y 430…465)
            var r = 0, g = 0, bl = 0, n = 0
            for y in 430..<465 { for x in 160..<300 { let o = (y * 800 + x) * 4; if Int(b[o]) + Int(b[o + 1]) + Int(b[o + 2]) > 450 { r += Int(b[o]); g += Int(b[o + 1]); bl += Int(b[o + 2]); n += 1 } } }
            return n == 0 ? (0, 0, 0) : (r / n, g / n, bl / n)
        }
        let yukie = nameInk(try shot(shown: Int.max, group: 4, name: "Yukie")), plain = nameInk(try shot(shown: Int.max, group: -1, name: "Yukie"))
        XCTAssertGreaterThan(yukie.1, yukie.0)                                 // hijau dominan
        XCTAssertNotEqual(yukie.0, plain.0)
    }
}

/// Klip asli CALL 641–644: gambar berkas ikut tertutup penutup; jendela "simple" tidak menampilkan nama pembicara.
final class HiddenSceneAndSimpleNameTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func buf(_ s: SceneState) throws -> [UInt8] {
        let img = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: .init(labels: false, waitIcon: false, toolbar: false)))
        let w = img.width, h = img.height
        var b = [UInt8](repeating: 0, count: w * h * 4)
        let c = CGContext(data: &b, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h)); return b
    }
    func testImageLayerBeforeHideIsCoveredLikeBackground() throws {
        var s = SceneState(); s.background = BackgroundState(index: 715, file: "black.bmp", overlay: "")
        var im = ImageState(layer: 50, file: "#BG001.bmp", x: 0, y: 0, flags: 0); im.alpha = 1; s.images[50] = im
        let visible = try buf(s)
        s.hidden = true; s.overlayAlpha = 1
        let hidden = try buf(s)
        XCTAssertTrue(stride(from: 0, to: visible.count, by: 4 * 37).contains { visible[$0] > 20 })        // sebelum tertutup gambar tampak
        XCTAssertFalse(stride(from: 0, to: hidden.count, by: 4 * 37).contains { hidden[$0] > 0 || hidden[$0 + 1] > 0 || hidden[$0 + 2] > 0 })   // sesudah: hitam penuh
    }
    func testSimpleWindowHidesSpeakerNameNormalWindowShowsIt() throws {
        func inkAtName(style: Int) throws -> Int {
            var s = SceneState(); s.background = BackgroundState(index: 715, file: "black.bmp", overlay: ""); s.windowOpen = true; s.windowStyle = style
            s.message = MessageState(name: "Tesshin", text: "Halo", voice: nil, characterId: 25, spriteId: -1, face: nil, approximated: false)
            let b = try buf(s); var n = 0
            for y in 430..<465 { for x in 160..<300 { let o = (y * 800 + x) * 4; if Int(b[o]) + Int(b[o + 1]) + Int(b[o + 2]) > 500 { n += 1 } } }
            return n
        }
        XCTAssertGreaterThan(try inkAtName(style: 0), 20); XCTAssertEqual(try inkAtName(style: 1), 0)
    }
}

/// `0x157` kedua saat jendela terbuka diabaikan (exe `FUN_0043ad90`); garis di atas teks besar tidak digambar (klip asli: BEGIN!!!, Monday.).
final class WindowBeginAndBigTextRuleTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func vm() throws -> ScriptInterpreter { let s = try XCTUnwrap(a.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }
    func testSecondBeginWhileOpenKeepsFirstStyleAndEndResets() throws {
        let e = PlayerEngine(assets: a, audio: RecordingAudio())
        _ = e.call(function: 0x157, args: [0, 0], flags: [0, 0], interpreter: try vm()); XCTAssertEqual(e.scene.windowStyle, 0)
        _ = e.call(function: 0x157, args: [1, 0], flags: [0, 0], interpreter: try vm()); XCTAssertEqual(e.scene.windowStyle, 0)       // diabaikan
        _ = e.call(function: 0x158, args: [0], flags: [0], interpreter: try vm()); XCTAssertFalse(e.scene.windowOpen)
        _ = e.call(function: 0x157, args: [1, 0], flags: [0, 0], interpreter: try vm()); XCTAssertEqual(e.scene.windowStyle, 1)
    }
    private func ruleRows(_ text: String) throws -> [Bool] {
        func buf(_ lines: Bool) throws -> [UInt8] {
            let p = parseMessageText(text)
            var s = SceneState(); s.background = BackgroundState(index: 715, file: "black.bmp", overlay: ""); s.windowOpen = true
            var m = MessageState(name: "", text: p.text, voice: nil, characterId: 0, spriteId: -1, face: nil, approximated: false); m.sizeRuns = p.sizeRuns; s.message = m
            let img = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: .init(labels: false, waitIcon: false, toolbar: false, lines: lines)))
            let w = img.width, h = img.height
            var b = [UInt8](repeating: 0, count: w * h * 4)
            let c = CGContext(data: &b, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h)); return b
        }
        let with = try buf(true), without = try buf(false)
        var out: [Bool] = []
        for i in 0..<3 {
            let y0 = Int(SceneRenderer.firstBaseline + SceneRenderer.lineOffset) + i * 38
            var found = false
            for y in (y0 - 1)...(y0 + 4) where !found { for x in 600..<750 where !found { let o = (y * 800 + x) * 4 + 1; if with[o] != without[o] { found = true } } }
            out.append(found)
        }
        return out
    }
    func testBlankRowAboveBigTextHasNoRule() throws {
        XCTAssertEqual(try ruleRows(" \n @s4455Monday."), [false, true, false])                       // hanya garis di bawah teks besar
        XCTAssertEqual(try ruleRows("Stand tall\n\n @s4455BEGIN!!!"), [true, false, true])             // baris kosong di tengah tanpa garis
        XCTAssertEqual(try ruleRows("satu\ndua\ntiga"), [true, true, true])                            // teks biasa: semua garis
    }
}

/// `0xf5` = getar seluruh layar (klip asli "BEGIN!!!") dan fade-in per huruf pada mesin ketik (`CChar::update` state 3).
final class ScreenShakeAndLetterFadeTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func vm() throws -> ScriptInterpreter { let s = try XCTUnwrap(a.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }

    func testF5ShakesWholeSceneThenSettles() throws {
        let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.realtime = true
        e.scene.background = BackgroundState(index: 1, file: "HG010003.bmp", overlay: "")
        _ = e.call(function: 0xf5, args: [50, 1, 8, 1, 0], flags: [0, 0, 0, 0, 0], interpreter: try vm())
        XCTAssertNotNil(e.shakes[PlayerEngine.screenShakeKey])
        var maxOff = 0.0, moved = 0
        for _ in 0..<30 { e.advance(frames: 1); let o = hypot(e.scene.screenShakeX, e.scene.screenShakeY); maxOff = max(maxOff, o); if o > 0.5 { moved += 1 } }
        XCTAssertGreaterThan(maxOff, 1); XCTAssertLessThanOrEqual(maxOff, 8.0001); XCTAssertGreaterThan(moved, 5)
        e.advance(frames: 10)
        XCTAssertEqual(e.scene.screenShakeX, 0); XCTAssertEqual(e.scene.screenShakeY, 0); XCTAssertNil(e.shakes[PlayerEngine.screenShakeKey])
        // tanpa realtime (skip/headless): tidak ada getar tersisa
        let h = PlayerEngine(assets: a, audio: RecordingAudio()); h.realtime = false
        _ = h.call(function: 0xf5, args: [50, 1, 8, 1, 0], flags: [0, 0, 0, 0, 0], interpreter: try vm()); XCTAssertNil(h.shakes[PlayerEngine.screenShakeKey])
    }

    func testLettersFadeInOverSixFramesAfterAppearing() throws {
        let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.realtime = true
        e.scene.windowOpen = true
        e.scene.message = MessageState(name: "", text: "ABCDEFGH", voice: nil, characterId: 0, spriteId: -1, face: nil, approximated: false)
        e.scene.message?.shown = 3; e.status = .waitingClick
        e.tickControls()
        var ages = try XCTUnwrap(e.scene.message).ages
        XCTAssertEqual(Array(ages.prefix(3)), [1, 1, 1]); XCTAssertEqual(Array(ages.suffix(5)), [0, 0, 0, 0, 0])      // huruf baru: umur 1; belum tampil: 0
        for _ in 0..<8 { e.tickControls() }
        ages = try XCTUnwrap(e.scene.message).ages
        XCTAssertEqual(Array(ages.prefix(3)), [6, 6, 6])                                                            // penuh sesudah 6 frame (tidak melebihi)
        e.scene.message?.shown = Int.max; e.tickControls(); XCTAssertEqual(e.scene.message?.shown, Int.max)
    }

    /// Laporan "semua teks kedip-kedip setelah semua teks ter-reveal": sesudah penuh dan umur dibersihkan, umur tidak boleh dihidupkan lagi.
    func testNoFlickerAfterFullyRevealed() throws {
        let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.realtime = true
        e.scene.windowOpen = true
        e.scene.message = MessageState(name: "", text: "ABC", voice: nil, characterId: 0, spriteId: -1, face: nil, approximated: false)
        e.scene.message?.shown = 3; e.status = .waitingClick
        for _ in 0..<12 { e.tickControls() }
        XCTAssertTrue(try XCTUnwrap(e.scene.message).ages.isEmpty)                    // fade selesai → dibersihkan
        for _ in 0..<60 { e.tickControls(); XCTAssertTrue(try XCTUnwrap(e.scene.message).ages.isEmpty, "ages hidup lagi (kedip)") }
    }

    /// Getar layar menggeser seluruh adegan termasuk jendela pesan (laporan: "semua bergetar").
    func testScreenShakeMovesMessageWindowToo() throws {
        var m = MessageState(name: "", text: "Halo dunia", voice: nil, characterId: 0, spriteId: -1, face: nil, approximated: false)
        func shot(_ dx: Double) throws -> [UInt8] {
            var s = SceneState(); s.background = BackgroundState(index: 715, file: "black.bmp", overlay: ""); s.windowOpen = true; s.message = m; s.screenShakeX = dx
            let img = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: .init(labels: false, waitIcon: false, toolbar: false)))
            var b = [UInt8](repeating: 0, count: 800 * 600 * 4)
            let c = CGContext(data: &b, width: 800, height: 600, bitsPerComponent: 8, bytesPerRow: 3200, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.draw(img, in: CGRect(x: 0, y: 0, width: 800, height: 600)); return b
        }
        m.shown = Int.max
        let still = try shot(0), moved = try shot(6)
        XCTAssertNotEqual(still, moved)
        // piksel jendela di (300, 500) pada gambar tergeser = piksel (294, 500) pada gambar diam
        let o1 = (500 * 800 + 300) * 4, o2 = (500 * 800 + 294) * 4
        XCTAssertEqual(Array(moved[o1..<o1 + 3]), Array(still[o2..<o2 + 3]))
    }

    private func pixels(_ m: MessageState) throws -> [UInt8] {
        var s = SceneState(); s.background = BackgroundState(index: 715, file: "black.bmp", overlay: ""); s.windowOpen = true; s.message = m
        let img = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: .init(labels: false, waitIcon: false, toolbar: false, lines: false)))
        var b = [UInt8](repeating: 0, count: 800 * 600 * 4)
        let c = CGContext(data: &b, width: 800, height: 600, bitsPerComponent: 8, bytesPerRow: 3200, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.draw(img, in: CGRect(x: 0, y: 0, width: 800, height: 600)); return b
    }
    private func ink(_ b: [UInt8]) -> Int {
        var n = 0
        for y in 470..<505 { for x in 170..<420 { let o = (y * 800 + x) * 4; n += Int(b[o]) + Int(b[o + 1]) + Int(b[o + 2]) } }
        return n
    }
    func testRendererDimsFreshLettersProportionallyToAge() throws {
        func msg(_ age: UInt8) -> MessageState {
            var m = MessageState(name: "", text: "MMMMMM", voice: nil, characterId: 0, spriteId: -1, face: nil, approximated: false)
            m.shown = 6; m.ages = [UInt8](repeating: age, count: 6); return m
        }
        let none = ink(try pixels(msg(0))), a1 = ink(try pixels(msg(1))), a3 = ink(try pixels(msg(3))), full = ink(try pixels(msg(6)))
        var plain = msg(6); plain.ages = []; plain.shown = Int.max
        XCTAssertEqual(full, ink(try pixels(plain)))                                  // umur penuh = tanpa fade
        XCTAssertLessThan(none, a1); XCTAssertLessThan(a1, a3); XCTAssertLessThan(a3, full)
    }
}

/// `0xf1…0xf4` bukan transisi; `0xf2` memutihkan latar (mode gambar 0x20) menuju persen dalam waktu tertentu.
final class BackgroundWhitenTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func vm() throws -> ScriptInterpreter { let s = try XCTUnwrap(a.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code) }
    private func engine() -> PlayerEngine {
        let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.realtime = true
        e.scene.background = BackgroundState(index: 1, file: "HG010003.bmp", overlay: ""); return e
    }
    func testF1ToF5AreNotTransitions() {
        for id in 0xf1...0xf5 { XCTAssertNil(TransitionTable.table[id], "0x\(String(id, radix: 16))"); XCTAssertEqual(PlayerFunctions.support(id), .approximated) }
        XCTAssertNotNil(TransitionTable.table[0xef]); XCTAssertNotNil(TransitionTable.table[0xba])
    }
    func testF2TweensWhitenTowardPercentAndBackToZero() throws {
        let e = engine()
        e.pendingFrom = SceneState()
        _ = e.call(function: 0xf2, args: [100, 60, 0], flags: [0, 0, 0], interpreter: try vm())       // 100 → 60 frame, 60 %
        XCTAssertNil(e.scene.crossFrom); XCTAssertNotNil(e.pendingFrom); XCTAssertEqual(e.scene.overlayAlpha, 0)   // bukan transisi
        e.advance(frames: 30); let mid = try XCTUnwrap(e.scene.background).whiten
        XCTAssertTrue(mid > 0.1 && mid < 0.6, "\(mid)")
        e.advance(frames: 40); XCTAssertEqual(try XCTUnwrap(e.scene.background).whiten, 0.6, accuracy: 1e-9)
        _ = e.call(function: 0xf2, args: [0, 0, 0], flags: [0, 0, 0], interpreter: try vm())           // waktu 0, persen 0 → langsung normal
        XCTAssertEqual(try XCTUnwrap(e.scene.background).whiten, 0, accuracy: 1e-9)
        // a2 ≠ 0 menunggu sampai selesai
        let w = engine()
        _ = w.call(function: 0xf2, args: [50, 100, 1], flags: [0, 0, 0], interpreter: try vm())
        let chk = try XCTUnwrap(w.waitCheck); XCTAssertFalse(chk())                                       // penantian aktif selama tween berjalan
        w.advance(frames: 40); XCTAssertEqual(try XCTUnwrap(w.scene.background).whiten, 1, accuracy: 1e-9); XCTAssertTrue(chk())
        // tanpa realtime: langsung ke nilai akhir
        let h = engine(); h.realtime = false
        _ = h.call(function: 0xf2, args: [100, 100, 0], flags: [0, 0, 0], interpreter: try vm()); XCTAssertEqual(try XCTUnwrap(h.scene.background).whiten, 1, accuracy: 1e-9)
    }
    func testWhitenRendersBrighterAndNewBackgroundResets() throws {
        func lum(_ w: Double) throws -> Int {
            var s = SceneState(); s.background = BackgroundState(index: 1, file: "HG010003.bmp", overlay: ""); s.background?.whiten = w
            let img = try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: .init(labels: false, message: false, waitIcon: false, toolbar: false)))
            var b = [UInt8](repeating: 0, count: 4)
            let c = CGContext(data: &b, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.draw(img, in: CGRect(x: -300, y: -(599 - 200), width: 800, height: 600)); return Int(b[0]) + Int(b[1]) + Int(b[2])
        }
        let l0 = try lum(0), l5 = try lum(0.5), l1 = try lum(1)
        XCTAssertLessThan(l0, l5); XCTAssertLessThan(l5, l1); XCTAssertEqual(l1, 765, accuracy: 3)
        let old = try JSONDecoder().decode(BackgroundState.self, from: Data(#"{"index":1,"file":"x","overlay":""}"#.utf8)); XCTAssertEqual(old.whiten, 0)
    }
}

@MainActor final class ModeBarTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func model() -> PlayerModel {
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-mb-\(UUID().uuidString)")
        return m
    }

    func testBarOnlyVisibleDuringAutoOrSkip() {
        let m = model()
        XCTAssertFalse(m.modeBarVisible)
        m.autoMode = true; XCTAssertTrue(m.modeBarVisible)
        m.autoMode = false; m.skipMode = true; XCTAssertTrue(m.modeBarVisible)
        m.openBacklog(); XCTAssertFalse(m.modeBarVisible)                                  // layar sistem menutupnya
    }

    func testSliderValueMapsPixelToZeroThroughThirtyTwo() {
        let s = a.buttonRows[ModeBarUI.ids(skip: false).slider]
        let x0 = ModeBarUI.origin(skip: false, assets: a).x + s.x.d
        XCTAssertEqual(ModeBarUI.value(at: x0 - 50, skip: false, assets: a), 0)
        XCTAssertEqual(ModeBarUI.value(at: x0 + s.c2.d + 50, skip: false, assets: a), 32)
        XCTAssertEqual(ModeBarUI.value(at: x0 + s.c2.d / 2, skip: false, assets: a), 16)
    }

    func testClickingSliderAndDraggingChangesAutoSpeedAndExitStopsMode() throws {
        let m = model(); m.autoMode = true
        let id = ModeBarUI.ids(skip: false), w = ModeBarUI.widgets(skip: false, assets: a)
        let slider = try XCTUnwrap(w.first { $0.id == .slider(id.slider) }), exit = try XCTUnwrap(w.first { $0.id == .bar(id.exit) })
        XCTAssertTrue(m.pointerDown(CGPoint(x: slider.rect.minX + 9, y: slider.rect.midY), button: .left))
        XCTAssertEqual(m.settings.autoSpeed, 0); XCTAssertEqual(m.engine.autoSpeed, 0)
        m.pointerMoved(CGPoint(x: slider.rect.maxX - 9, y: slider.rect.midY))
        XCTAssertEqual(m.settings.autoSpeed, 32)
        m.pointerUp(); m.pointerMoved(CGPoint(x: slider.rect.minX + 9, y: slider.rect.midY)); XCTAssertEqual(m.settings.autoSpeed, 32)   // setelah dilepas tak menyeret
        XCTAssertTrue(m.pointerDown(CGPoint(x: exit.rect.midX, y: exit.rect.midY), button: .left)); XCTAssertFalse(m.autoMode)
    }

    func testSkipBarEditsSkipSpeedNotAutoSpeed() throws {
        let m = model(); m.skipMode = true
        let sl = try XCTUnwrap(ModeBarUI.widgets(skip: true, assets: a).first { $0.id == .slider(ModeBarUI.ids(skip: true).slider) })
        _ = m.pointerDown(CGPoint(x: sl.rect.maxX - 9, y: sl.rect.midY), button: .left); m.pointerUp()
        XCTAssertEqual(m.settings.skipSpeed, 8); XCTAssertEqual(m.settings.autoSpeed, 16)
    }

    func testBarIsDrawnIntoFrame() throws {
        let m = model(); m.tick(); let before = try XCTUnwrap(m.frame)
        m.autoMode = true; m.refresh()
        XCTAssertNotNil(m.frame); XCTAssertNotEqual(before.dataProvider?.data as Data?, m.frame?.dataProvider?.data as Data?)
    }

    func testOption132DisablesWaitingForVoices() {
        var s = PlayerSettings(); XCTAssertFalse(s.autoSkipsVoice)
        let e = PlayerEngine(assets: a, audio: NullAudio()); e.apply(s); XCTAssertTrue(e.autoWaitsForVoice)
        ConfigStore.setCheck(&s, 132, true); XCTAssertTrue(s.autoSkipsVoice)
        e.apply(s); XCTAssertFalse(e.autoWaitsForVoice)
    }
}

final class InputMapTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testDefaultsMatchOriginalConfigScreen() {
        let s = PlayerSettings()
        XCTAssertEqual(InputMap.role(s, code: 6), .a); XCTAssertEqual(InputMap.role(s, code: 7), .b); XCTAssertEqual(InputMap.role(s, code: 8), .c)
        XCTAssertEqual(InputMap.role(s, code: 122), .panic); XCTAssertEqual(InputMap.role(s, code: 98), .configMenu)
        XCTAssertEqual(InputMap.name(code: 6), "Z"); XCTAssertEqual(InputMap.name(code: 122), "F1"); XCTAssertEqual(InputMap.name(code: 98), "F7")
        XCTAssertEqual(InputMap.action(s, group: InputMap.rightClickGroup), .closeWindow)
        XCTAssertEqual(InputMap.action(s, group: InputMap.middleClickGroup), .skipRead)
        XCTAssertEqual(InputMap.action(s, group: InputMap.bButtonGroup), .closeWindow)
        XCTAssertEqual(InputMap.action(s, group: InputMap.cButtonGroup), .skipRead)
        XCTAssertEqual(InputMap.action(s, group: InputMap.controlGroup), .skipRead)
        XCTAssertEqual(InputMap.action(s, group: InputMap.shiftGroup), .autoMode)
    }

    func testAssignSwapsConflictingRoles() {
        var s = PlayerSettings()
        InputMap.assign(&s, id: 161, code: 7)                                  // A ← kode B: B mendapat kode lama A
        XCTAssertEqual(InputMap.role(s, code: 7), .a); XCTAssertEqual(InputMap.role(s, code: 6), .b)
        InputMap.assign(&s, id: 169, code: 0)
        XCTAssertEqual(InputMap.role(s, code: 0), .panic); XCTAssertNil(InputMap.role(s, code: 122))
    }

    func testRadioSelectionChangesAction() {
        var s = PlayerSettings()
        ConfigStore.selectRadio(&s, group: 176, ids: [176, 177, 178, 179], index: 3)
        XCTAssertEqual(InputMap.action(s, group: 176), .skipAll)
    }
}

@MainActor final class KeyboardAndMouseInputTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func model() -> PlayerModel {
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-in-\(UUID().uuidString)")
        let name = a.library.list().first { $0.lowercased().hasPrefix("act_t") }!
        m.engine.start(script: name, entry: 105); m.engine.resume()                        // layar menu butuh permainan yang menunggu (klik/pilihan)
        for _ in 0..<30 { m.engine.runAutoClicking(maxClicks: 60); if m.engine.status == .waitingEffect { m.engine.skipEffects() } else { break } }
        return m
    }

    func testRightClickAndBButtonCloseWindowThenAnyClickRestores() {
        let m = model()
        XCTAssertTrue(m.mouseAction(.right)); XCTAssertTrue(m.messageHidden)
        XCTAssertTrue(m.pointerDown(CGPoint(x: 100, y: 100), button: .left)); XCTAssertFalse(m.messageHidden)
        XCTAssertTrue(m.keyDown(7)); XCTAssertTrue(m.messageHidden)                       // tombol B
        XCTAssertTrue(m.keyDown(7)); XCTAssertFalse(m.messageHidden)
    }

    func testMiddleClickAndCKeyHoldSkipReadByDefault() {
        let m = model()
        _ = m.mouseAction(.middle); XCTAssertTrue(m.skipMode); XCTAssertFalse(m.engine.skipUnread)      // bawaan exe: tengah = skip read (`DAT_006329a4` = 4)
        m.pointerUp(); XCTAssertFalse(m.skipMode)                                                        // dilepas → padam
        _ = m.keyDown(8); XCTAssertTrue(m.skipMode); m.keyUp(8); XCTAssertFalse(m.skipMode)               // tombol C: `DAT_006329ac` = 4
    }

    func testAutoActionTogglesOncePerPress() {
        let m = model(); var s = m.settings; ConfigStore.selectRadio(&s, group: 180, ids: [180, 181, 182, 183], index: 1); m.settings = s
        _ = m.mouseAction(.middle); m.pointerUp(); XCTAssertTrue(m.autoMode)
        _ = m.mouseAction(.middle); m.pointerUp(); XCTAssertFalse(m.autoMode)
    }

    func testRemappedRightClickToSkipAllHoldsSkipUnread() {
        let m = model(); var s = m.settings; ConfigStore.selectRadio(&s, group: 176, ids: [176, 177, 178, 179], index: 3); m.settings = s
        _ = m.mouseAction(.right); XCTAssertTrue(m.skipMode); XCTAssertTrue(m.engine.skipUnread)
        m.pointerUp(); XCTAssertFalse(m.skipMode); XCTAssertEqual(m.engine.skipUnread, m.settings.skipUnread)      // kembali ke pengaturan
    }

    func testModifiersFollowPressAndHoldRules() {
        let m = model()
        m.modifiersChanged(control: true, shift: false); XCTAssertTrue(m.skipMode); XCTAssertFalse(m.engine.skipUnread)     // ctrl bawaan = skip read (tahan)
        m.modifiersChanged(control: false, shift: false); XCTAssertFalse(m.skipMode)
        m.modifiersChanged(control: false, shift: true); XCTAssertTrue(m.autoMode)                                         // shift bawaan = auto (`DAT_006329b4` = 2): sekali per tekan
        m.modifiersChanged(control: false, shift: false); XCTAssertTrue(m.autoMode)
        m.modifiersChanged(control: false, shift: true); XCTAssertFalse(m.autoMode)
    }

    func testFunctionKeysOpenScreensAndPlatformCommands() {
        let m = model(); var cmds: [PlatformCommand] = []; m.onPlatform = { cmds.append($0) }
        XCTAssertTrue(m.keyDown(98)); XCTAssertNotNil(m.config); m.escape(); XCTAssertNil(m.config)          // F7
        XCTAssertTrue(m.keyDown(96)); XCTAssertNotNil(m.menu); m.escape()                                      // F5
        XCTAssertTrue(m.keyDown(97)); XCTAssertNotNil(m.menu); m.escape()                                      // F6
        _ = m.keyDown(118); XCTAssertEqual(cmds, [.screenMode(fullscreen: true)])
        XCTAssertFalse(m.keyDown(0))                                                                           // tombol tak terikat tidak dipakai
        _ = m.keyDown(98, isRepeat: false); XCTAssertTrue(m.keyDown(98, isRepeat: true))                       // ulang diabaikan
    }

    func testHighSpeedKeyHoldsSkip() {
        let m = model()
        _ = m.keyDown(120); XCTAssertTrue(m.skipMode); XCTAssertTrue(m.engine.skipUnread)
        m.keyUp(120); XCTAssertFalse(m.skipMode)
    }

    func testScreenshotWritesPNG() throws {
        let m = model(); m.tick()
        let url = try XCTUnwrap(m.takeScreenshot())
        let d = try Data(contentsOf: url); XCTAssertEqual(Array(d.prefix(4)), [0x89, 0x50, 0x4e, 0x47])
        XCTAssertEqual(m.infoText, "Screenshot saved")
    }

    func testKeyCaptureRebindsFromConfigScreen() throws {
        let m = model(); m.openConfig()
        var c = try XCTUnwrap(m.config); c.capturingKey = 169; m.config = c
        XCTAssertTrue(m.keyDown(0))                                                                           // tombol A pada keyboard → F1 diganti
        XCTAssertEqual(InputMap.keyCode(m.settings, id: 169), 0); XCTAssertNil(m.config?.capturingKey)
        c = try XCTUnwrap(m.config); c.capturingKey = 170; m.config = c
        XCTAssertTrue(m.keyDown(53)); XCTAssertEqual(InputMap.keyCode(m.settings, id: 170), 120)             // Esc membatalkan
        XCTAssertNotNil(m.config)
    }

    func testRebindingPersistsInSettings() throws {
        let m = model(); var s = m.settings; InputMap.assign(&s, id: 161, code: 36); m.settings = s
        XCTAssertEqual(InputMap.role(m.settings, code: 36), .a)
        let data = try JSONEncoder().encode(m.settings); let back = try JSONDecoder().decode(PlayerSettings.self, from: data)
        XCTAssertEqual(InputMap.role(back, code: 36), .a)
    }
}

/// Tombol bar kontrol 6/10: kembali ke pilihan sebelumnya / skip ke pilihan berikutnya.
@MainActor final class ChoiceNavigationTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func engine() -> PlayerEngine {
        let a = PlayerTestEnv.assets
        let name = a.library.list().first { $0.lowercased().hasPrefix("act_t") }!
        let e = PlayerEngine(assets: a, audio: NullAudio()); e.trackChoiceCheckpoints = true
        e.start(script: name, entry: 105); e.resume(); e.runAutoClicking(maxClicks: 60)
        return e
    }

    func testCheckpointRecordedWhenMenuAppearsAndRestoredOnPrevious() throws {
        let e = engine()
        XCTAssertEqual(e.status, .waitingChoice); XCTAssertEqual(e.choiceHistory.count, 1)
        let slots = try XCTUnwrap(e.choiceMenu).sortedSlots
        XCTAssertFalse(e.goToPreviousChoice(), "di menu pilihan pertama tidak ada pilihan sebelumnya")
        e.choose(slots[0]); e.runAutoClicking(maxClicks: 3)
        XCTAssertTrue(e.goToPreviousChoice())
        XCTAssertEqual(e.status, .waitingClick); XCTAssertNotNil(e.scene.message)                    // mendarat di pesan terakhir sebelum menu
        e.runAutoClicking(maxClicks: 5)
        XCTAssertEqual(e.status, .waitingChoice); XCTAssertEqual(try XCTUnwrap(e.choiceMenu).sortedSlots, slots)
        XCTAssertEqual(e.choiceHistory.count, 1)                                                    // ditambahkan lagi saat menu tercapai
    }

    func testCheckpointsOffByDefaultAndClearedOnLoad() throws {
        let a = PlayerTestEnv.assets
        let name = a.library.list().first { $0.lowercased().hasPrefix("act_t") }!
        let plain = PlayerEngine(assets: a, audio: NullAudio()); plain.start(script: name, entry: 105); plain.resume(); plain.runAutoClicking(maxClicks: 60)
        XCTAssertTrue(plain.choiceHistory.isEmpty)
        let e = engine(); let sv = try XCTUnwrap(e.choiceHistory.last)
        XCTAssertTrue(e.load(sv)); XCTAssertTrue(e.choiceHistory.isEmpty)
    }

    /// Perilaku asli: `Func_a9_RunChoiceMenu` memanggil `Func_2c_AutoSave` setelah menu dibuat (a3 ≠ 0) — simpan otomatis SEBELUM memilih; memuatnya menampilkan menu yang sama lagi.
    func testChoiceMenuAutoSavesBeforePickingAndReloadsToSameMenu() throws {
        let m = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-cas-\(UUID().uuidString)")
        let a = PlayerTestEnv.assets, name = a.library.list().first { $0.lowercased().hasPrefix("act_t") }!
        m.engine.realtime = false; m.engine.trackChoiceCheckpoints = true
        m.engine.start(script: name, entry: 105); m.engine.resume(); m.engine.runAutoClicking(maxClicks: 60)
        XCTAssertEqual(m.engine.status, .waitingChoice); XCTAssertEqual(m.engine.choiceMenu?.autoSave, true)
        XCTAssertNotNil(m.engine.choiceAutoSave)
        let slots = try XCTUnwrap(m.engine.choiceMenu).sortedSlots
        XCTAssertNil(m.store.meta(SaveStore.normalCount + 1))
        m.frameSource = FixedFrames(1); m.tick()
        XCTAssertNil(m.engine.choiceAutoSave); XCTAssertNotNil(m.store.meta(SaveStore.normalCount + 1))
        XCTAssertEqual(m.infoText, "autosave completed.")
        m.engine.choose(slots[0]); m.engine.runAutoClicking(maxClicks: 3)
        let sv = try m.store.read(SaveStore.normalCount + 1)
        XCTAssertTrue(m.engine.load(sv)); XCTAssertEqual(m.engine.status, .waitingClick)
        m.engine.runAutoClicking(maxClicks: 5)
        XCTAssertEqual(m.engine.status, .waitingChoice); XCTAssertEqual(try XCTUnwrap(m.engine.choiceMenu).sortedSlots, slots)
    }

    /// Mode ulang/peristiwa (`galleryPlayback`) tidak menyimpan, seperti `0x2c`.
    func testChoiceAutoSaveSkippedDuringGalleryPlayback() throws {
        let a = PlayerTestEnv.assets, name = a.library.list().first { $0.lowercased().hasPrefix("act_t") }!
        let g = PlayerEngine(assets: a, audio: NullAudio()); g.trackChoiceCheckpoints = true; g.realtime = false
        g.start(script: name, entry: 105); g.galleryPlayback = true; g.resume(); g.runAutoClicking(maxClicks: 60)
        XCTAssertEqual(g.status, .waitingChoice)
        XCTAssertNil(g.choiceAutoSave, "mode ulang/peristiwa tidak menyimpan")
    }

    func testSkipToNextChoiceStopsAtMenuAndTurnsSkipOff() {
        let a = PlayerTestEnv.assets
        let name = a.library.list().first { $0.lowercased().hasPrefix("act_t") }!
        let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = true; e.start(script: name, entry: 105); e.resume()
        e.skipToChoice = true; e.skipUnread = true; e.skipMode = true
        var n = 0
        while e.status != .waitingChoice, n < 5000 { e.advance(frames: 1); n += 1 }
        e.advance(frames: 1)
        XCTAssertEqual(e.status, .waitingChoice); XCTAssertFalse(e.skipMode); XCTAssertFalse(e.skipToChoice)
    }

    func testToolbarButtonsAskConfirmationAndModelStaysInSync() throws {
        let m = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-ch-\(UUID().uuidString)")
        m.toolbarButton(6); XCTAssertEqual(m.infoText, "No previous choice")
        let a = PlayerTestEnv.assets, name = a.library.list().first { $0.lowercased().hasPrefix("act_t") }!
        m.engine.realtime = true; m.engine.start(script: name, entry: 105); m.engine.resume()
        m.toolbarButton(10); XCTAssertEqual(m.dialog?.kind, 7); XCTAssertEqual(m.dialog?.action, .nextChoice)
        m.dialog = nil
        var s = m.settings; s.confirm[6] = false; m.settings = s
        m.toolbarButton(10)
        XCTAssertTrue(m.skipMode); XCTAssertTrue(m.engine.skipToChoice)
        m.frameSource = FixedFrames(1)
        var n = 0
        while m.engine.status != .waitingChoice, n < 5000 { m.tick(); n += 1 }
        m.tick()
        XCTAssertEqual(m.engine.status, .waitingChoice); XCTAssertFalse(m.skipMode)
        XCTAssertEqual(m.engine.choiceHistory.count, 1)
        s.confirm[7] = false; m.settings = s
        m.engine.choose(m.engine.choiceMenu!.sortedSlots[0]); m.engine.runAutoClicking(maxClicks: 3)
        m.toolbarButton(6); XCTAssertEqual(m.engine.status, .waitingClick)
    }
}

/// Butir D: keadaan baru (pivot gambar, pemutihan/zoom latar, ukuran huruf per bagian, warna kelompok, penanda `@k`) bertahan lewat simpan → JSON → muat.
final class SaveRoundTripNewStateTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func settled() throws -> PlayerEngine {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()); e.realtime = true
        let name = PlayerTestEnv.assets.library.list().first { $0.lowercased().hasPrefix("act_r") }!
        e.start(script: name, entry: 400); e.resume()
        for _ in 0..<3000 where e.status == .waitingEffect { e.advance(frames: 1) }
        XCTAssertEqual(e.status, .waitingClick)
        return e
    }

    func testNewSceneStateSurvivesJSONRoundTrip() throws {
        let e = try settled()
        var bg = try XCTUnwrap(e.scene.background)
        bg.whiten = 0.4; bg.scaleX = 1.5; bg.scaleY = 1.5; bg.pivotX = 120; bg.pivotY = 80; bg.brightness = 0.25
        e.scene.background = bg
        if var (k, im) = e.scene.images.first.map({ ($0.key, $0.value) }) { im.pivotX = 10; im.pivotY = -20; e.scene.images[k] = im }
        var m = try XCTUnwrap(e.scene.message)
        m.sizeRuns = [SizeRun(offset: 0, size: 40, cell: 40)]; m.keep = true; m.colorGroup = 3
        e.scene.message = m
        let save = try XCTUnwrap(e.makeSave())
        let back = try JSONDecoder().decode(PlayerEngine.SaveFile.self, from: try JSONEncoder().encode(save))
        let f = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio())
        XCTAssertTrue(f.load(back))
        let b = try XCTUnwrap(f.scene.background)
        XCTAssertEqual(b.whiten, 0.4); XCTAssertEqual(b.scaleX, 1.5); XCTAssertEqual(b.pivotX, 120); XCTAssertEqual(b.pivotY, 80); XCTAssertEqual(b.brightness, 0.25)
        if let (k, im0) = e.scene.images.first.map({ ($0.key, $0.value) }) {
            let im = try XCTUnwrap(f.scene.images[k]); XCTAssertEqual(im.pivotX, im0.pivotX); XCTAssertEqual(im.pivotY, -20)
        }
        let r = try XCTUnwrap(f.scene.message)
        XCTAssertEqual(r.sizeRuns, m.sizeRuns); XCTAssertTrue(r.keep); XCTAssertEqual(r.colorGroup, 3); XCTAssertEqual(r.text, m.text)
        XCTAssertEqual(f.scene, back.scene)
    }

    func testOldSaveWithoutNewKeysStillLoads() throws {
        let e = try settled(); let sv = try XCTUnwrap(e.makeSave())
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: try JSONEncoder().encode(sv)) as? [String: Any])
        var scene = try XCTUnwrap(obj["scene"] as? [String: Any])
        if var bg = scene["background"] as? [String: Any] { for k in ["whiten", "scaleX", "scaleY", "pivotX", "pivotY"] { bg.removeValue(forKey: k) }; scene["background"] = bg }
        if var msg = scene["message"] as? [String: Any] { for k in ["sizeRuns", "keep", "colorGroup"] { msg.removeValue(forKey: k) }; scene["message"] = msg }
        obj["scene"] = scene
        let back = try JSONDecoder().decode(PlayerEngine.SaveFile.self, from: try JSONSerialization.data(withJSONObject: obj))
        XCTAssertEqual(back.scene.background?.whiten, 0); XCTAssertEqual(back.scene.background?.pivotX, 400)
        XCTAssertEqual(back.scene.message?.colorGroup, -1); XCTAssertEqual(back.scene.message?.sizeRuns, [])
        let f = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()); XCTAssertTrue(f.load(back))
    }

    func testShakeAndLetterAgesAreNotPersistedAndLoadResetsThem() throws {
        let e = try settled()
        e.scene.screenShakeX = 5; e.scene.screenShakeY = -7
        var m = try XCTUnwrap(e.scene.message); m.shown = 3; m.ages = [1, 1, 1]; e.scene.message = m
        let back = try JSONDecoder().decode(PlayerEngine.SaveFile.self, from: try JSONEncoder().encode(try XCTUnwrap(e.makeSave())))
        XCTAssertEqual(back.scene.message?.shown, Int.max); XCTAssertEqual(back.scene.message?.ages, [])
        XCTAssertEqual(back.scene.screenShakeX, 0); XCTAssertEqual(back.scene.screenShakeY, 0)      // getar layar hanya berarti selama animasi
    }
}

/// Opsi Config 150 (keburaman jendela pesan): `FUN_00468a40` mengalikan alfa jendela dengan `DAT_0063298c`/32; bawaan 32 (buram penuh).
@MainActor final class WindowOpacityTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets

    func testDefaultIsFullyOpaqueAndSliderRangeCoversIt() throws {
        XCTAssertEqual(PlayerSettings().windowOpacity, 32)
        let c = try XCTUnwrap(ConfigLayout.controls(a).first { $0.id == 150 })
        guard case .slider(_, let mx) = c.kind else { return XCTFail("opsi 150 bukan penggeser") }
        XCTAssertEqual(mx, 32)
    }

    func testOldConfigFilesDoNotCarryTheWrongDefault() throws {
        let old = #"{"windowOpacity":16,"textSpeed":9}"#.data(using: .utf8)!
        let s = try JSONDecoder().decode(PlayerSettings.self, from: old)
        XCTAssertEqual(s.windowOpacity, 32); XCTAssertEqual(s.textSpeed, 9)
        var t = PlayerSettings(); t.windowOpacity = 10
        let back = try JSONDecoder().decode(PlayerSettings.self, from: try JSONEncoder().encode(t)); XCTAssertEqual(back.windowOpacity, 10)
    }

    func testWindowAlphaChangesThePanelPixels() throws {
        var sc = SceneState(); sc.windowOpen = true
        sc.message = MessageState(name: "", text: "Teks uji", voice: nil, characterId: 0, spriteId: -1, face: nil, approximated: false)
        func frame(_ alpha: Double) throws -> Data {
            let img = try XCTUnwrap(SceneRenderer.composite(sc, assets: a, options: .init(windowAlpha: alpha)))
            return try XCTUnwrap(img.dataProvider?.data) as Data
        }
        let full = try frame(1), none = try frame(0), half = try frame(0.5)
        XCTAssertNotEqual(full, none); XCTAssertNotEqual(full, half); XCTAssertNotEqual(half, none)
        XCTAssertEqual(try frame(1), full)                                                       // deterministik
    }
}

/// Opsi Config 68–70 (mode layar) dan 71–73 (kursor tetikus) kini berefek.
@MainActor final class ScreenModeAndCursorTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func model() -> PlayerModel {
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-sc-\(UUID().uuidString)")
        return m
    }

    func testCursorImagesComeFromInterfaceSpm() throws {
        let c1 = try XCTUnwrap(GameUI.cursor(type: 1, assets: a)), c2 = try XCTUnwrap(GameUI.cursor(type: 2, assets: a))
        XCTAssertEqual(c1.width, 41); XCTAssertEqual(c1.height, 43); XCTAssertEqual(c2.width, 41)
        XCTAssertNotEqual(c1.dataProvider?.data as Data?, c2.dataProvider?.data as Data?)
    }

    func testCursorFollowsRadioOption() {
        let m = model()
        XCTAssertNotNil(m.cursorImage)                                                  // bawaan: jenis 1
        var s = m.settings; ConfigStore.selectRadio(&s, group: 71, ids: [71, 72, 73], index: 1); m.settings = s
        XCTAssertNotNil(m.cursorImage)
        ConfigStore.selectRadio(&s, group: 71, ids: [71, 72, 73], index: 2); m.settings = s
        XCTAssertNil(m.cursorImage)                                                     // kursor sistem
    }

    func testScreenModeOptionEmitsPlatformCommandOnlyOnChange() {
        let m = model(); var cmds: [PlatformCommand] = []; m.onPlatform = { cmds.append($0) }
        XCTAssertFalse(m.wantsFullscreen)
        var s = m.settings; ConfigStore.selectRadio(&s, group: 68, ids: [68, 69, 70], index: 0); m.settings = s
        XCTAssertTrue(m.wantsFullscreen); XCTAssertEqual(cmds, [.screenMode(fullscreen: true)])
        s.textSpeed = 5; m.settings = s; XCTAssertEqual(cmds.count, 1)                // perubahan lain tidak memicu
        ConfigStore.selectRadio(&s, group: 68, ids: [68, 69, 70], index: 2); m.settings = s
        XCTAssertEqual(cmds.last, .screenMode(fullscreen: false))
    }

    func testLoadingSavedSettingsDoesNotEmitCommandAtInit() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-sc2-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var st = PlayerSettings(); st.options["68"] = 68
        try JSONEncoder().encode(st).write(to: dir.appendingPathComponent("config.json"))
        let m = PlayerModel(assets: a, audio: NullAudio()); var cmds: [PlatformCommand] = []; m.onPlatform = { cmds.append($0) }
        m.dataDirectory = dir
        XCTAssertTrue(m.wantsFullscreen); XCTAssertTrue(cmds.isEmpty)                  // aplikasi menerapkannya sendiri saat jendela siap
    }
}


/// Mode panik (F1): `PanicMode.bmp`, permainan dijeda dan dibisukan sampai tombol/klik apa pun.
@MainActor final class PanicModeTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func model() -> PlayerModel {
        let a = PlayerTestEnv.assets
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-pn-\(UUID().uuidString)")
        let name = a.library.list().first { $0.lowercased().hasPrefix("act_t") }!
        m.engine.start(script: name, entry: 105); m.engine.resume(); m.refresh()
        return m
    }

    func testF1ShowsFakeNotepadPausesAndMutes() throws {
        let m = model(); let before = m.engine.frameCount
        XCTAssertTrue(m.keyDown(122)); XCTAssertTrue(m.panicActive); XCTAssertTrue(m.muted)
        let panic = try XCTUnwrap(PlayerTestEnv.assets.image("PanicMode.bmp"))
        XCTAssertTrue(m.frame === panic)
        m.frameSource = FixedFrames(10); m.tick(); XCTAssertEqual(m.engine.frameCount, before)
    }

    func testAnyKeyOrClickLeavesPanicAndRestoresMuteState() {
        let m = model()
        _ = m.keyDown(122); XCTAssertTrue(m.keyDown(0)); XCTAssertFalse(m.panicActive); XCTAssertFalse(m.muted)
        m.muted = true
        _ = m.keyDown(122); XCTAssertTrue(m.pointerDown(CGPoint(x: 10, y: 10), button: .left)); XCTAssertFalse(m.panicActive); XCTAssertTrue(m.muted)   // sudah bisu sebelumnya → tetap bisu
    }

    func testAutoAndSkipAreOffAfterPanic() {
        let m = model(); m.autoMode = true
        _ = m.keyDown(122); _ = m.keyDown(122)
        XCTAssertFalse(m.autoMode)
    }
}

/// Temuan audit korpus: nama aset yang dirujuk skrip tidak persis sama dengan arsip.
final class AssetNameFallbackTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets

    func testSENamesAreResolvedByNumericValue() {
        XCTAssertEqual(a.resolveSE("SE78.ogg"), "SE078.ogg")           // skrip tanpa nol, arsip 3 digit
        XCTAssertEqual(a.resolveSE("SE0208.ogg"), "SE208.ogg")         // skrip 4 digit, arsip 3 digit
        XCTAssertEqual(a.resolveSE("SE078.ogg"), "SE078.ogg")          // nama persis diutamakan
        XCTAssertEqual(a.resolveSE("SE137.ogg"), "SE137.ogg")          // memang tak ada di arsip → tak diubah
        XCTAssertEqual(a.resolveSE("Bukan.ogg"), "Bukan.ogg")
        XCTAssertTrue(a.has(a.resolveSE("SE78.ogg")))
    }

    func testPngRequestFallsBackToBmpSibling() {
        XCTAssertNotNil(a.data("CI000001.png")); XCTAssertTrue(a.has("CI000001.png"))
        XCTAssertNotNil(a.image("CI000001.png"))
        XCTAssertFalse(a.has("F_S20_AZUMI_0_0_00A_04_02_N.png"))       // tidak ada keduanya
    }
}

/// Opsi Config 118/119: skit keluar (`DAT_00632ae0`).
@MainActor final class ExitSkitOptionTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testSkitIsOnByDefaultAndRunsTheExitScript() {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: NullAudio())
        XCTAssertTrue(PlayerSettings().exitSkitEnabled); XCTAssertTrue(e.exitSkit)
        e.requestExit()
        XCTAssertTrue(e.exitScriptRunning); XCTAssertNotEqual(e.status, .quit)
    }

    func testOptionNineteenQuitsImmediately() {
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: NullAudio())
        var s = PlayerSettings(); ConfigStore.selectRadio(&s, group: 118, ids: [118, 119], index: 1)
        XCTAssertFalse(s.exitSkitEnabled); e.apply(s); XCTAssertFalse(e.exitSkit)
        e.requestExit(); XCTAssertEqual(e.status, .quit); XCTAssertFalse(e.exitScriptRunning)
        ConfigStore.selectRadio(&s, group: 118, ids: [118, 119], index: 0); XCTAssertTrue(s.exitSkitEnabled)
    }
}

/// Antrean putar galeri (`CPlayList`): klik tengah, klik kanan, rantai putar tanpa menu.
@MainActor final class GalleryPlaylistTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private lazy var data = GalleryData(assets: a)
    private func allUnlocked() -> FlagTables {
        var f: FlagTables = [:]
        f[0x168] = Dictionary(uniqueKeysWithValues: (0..<data.event.count).map { (Int32($0), Int32(1)) })
        var seen: [Int32: Int32] = [:]
        for v in data.replay where v >= 0 { seen[Int32(v)] = 1 }
        f[0x162] = seen
        return f
    }

    func testQueueTogglesNumbersAndResetsOnModeChange() {
        let e = PlayerEngine(assets: a, audio: NullAudio())
        e.toggleQueued(mode: 8, payload: 5); e.toggleQueued(mode: 8, payload: 9); e.toggleQueued(mode: 8, payload: 2)
        XCTAssertEqual(e.galleryQueue, [5, 9, 2])
        e.toggleQueued(mode: 8, payload: 9); XCTAssertEqual(e.galleryQueue, [5, 2])                 // nomor butir sesudahnya turun
        e.toggleQueued(mode: 7, payload: 1); XCTAssertEqual(e.galleryQueue, [1]); XCTAssertEqual(e.galleryQueueMode, 7)
        e.toggleQueued(mode: 5, payload: 3); XCTAssertEqual(e.galleryQueue, [1])                    // CG tidak mengantre (hanya musik/adegan/peristiwa)
        e.clearQueue(); XCTAssertTrue(e.galleryQueue.isEmpty)
    }

    func testMiddleRightAndLeftClicksOnItems() throws {
        let f = allUnlocked()
        var s = GalleryState(mode: .event); s.enabled = [true, true, true, true, true]
        let w = GalleryUI.widgets(s, data: data, assets: a)
        let item = try XCTUnwrap(w.first { $0.id == .item(0) })
        let p = CGPoint(x: item.rect.midX, y: item.rect.midY)
        XCTAssertEqual(s.pointerDown(p, button: .middle, data: data, flags: f, assets: a), .toggleQueue(0))
        XCTAssertEqual(s.pointerDown(p, button: .left, data: data, flags: f, assets: a), .playEvent(data.event[0]))
        XCTAssertEqual(s.pointerDown(p, button: .right, data: data, flags: [:], assets: a), .close)           // antrean kosong → tutup
        s.queue = [0]; XCTAssertEqual(s.pointerDown(p, button: .right, data: data, flags: f, assets: a), .clearQueue)
        var locked = GalleryState(mode: .event)
        XCTAssertNil(locked.pointerDown(p, button: .middle, data: data, flags: [:], assets: a))               // terkunci: tak bisa masuk antrean
        var cg = GalleryState(mode: .cg); let cgw = GalleryUI.widgets(cg, data: data, assets: a)
        let ci = try XCTUnwrap(cgw.first { $0.id == .item(0) })
        XCTAssertNil(cg.pointerDown(CGPoint(x: ci.rect.midX, y: ci.rect.midY), button: .middle, data: data, flags: f, assets: a))
    }

    func testBalloonsAreDrawnForQueuedItems() throws {
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-gq-\(UUID().uuidString)")
        m.engine.setFlagTables(allUnlocked()); m.engine.status = .waitingScreen(.gallery(8)); m.refresh()
        let before = try XCTUnwrap(m.frame).dataProvider?.data as Data?
        m.engine.toggleQueued(mode: 8, payload: data.event[0]); m.refresh()
        XCTAssertEqual(m.gallery?.queue, [0])
        XCTAssertNotEqual(before, m.frame?.dataProvider?.data as Data?)
    }

    func testChainPlaysQueuedEventsInOrderThenReturnsToMenu() throws {
        let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = false
        e.setFlagTables(allUnlocked()); e.status = .waitingScreen(.gallery(8))
        let rows = [data.event[0], data.event[1], data.event[2]]
        rows.forEach { e.toggleQueued(mode: 8, payload: $0) }
        XCTAssertTrue(e.playFromQueue(mode: 8, payload: rows[0]))
        var seen: [Int] = [e.eventIndex]
        for _ in 0..<20_000 {
            if case .waitingScreen(.gallery(8)) = e.status { break }
            switch e.status {
            case .waitingClick: e.click()
            case .waitingEffect: e.skipEffects()
            case .waitingChoice: if let m = e.choiceMenu { e.choose(m.sortedSlots[0]) } else { break }
            case .waitingMenu: if let m = e.layerMenu, m.cancelAllowed { e.cancelMenu() } else { e.advance(frames: 1) }
            default: e.advance(frames: 1)
            }
            if e.eventIndex != seen.last { seen.append(e.eventIndex) }
        }
        XCTAssertEqual(seen.filter { $0 >= 0 }, rows)                                    // tiga butir berurutan, tanpa menu di antaranya
        guard case .waitingScreen(.gallery(8)) = e.status else { return XCTFail("tidak kembali ke menu: \(e.status)") }
        XCTAssertEqual(e.galleryQueue, rows); XCTAssertEqual(e.galleryQueuePos, -1)       // antrean tetap, kursor habis
    }

    func testPlayingAnUnqueuedItemPlaysOnlyThatItem() {
        let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = false
        e.setFlagTables(allUnlocked()); e.status = .waitingScreen(.gallery(8))
        e.toggleQueued(mode: 8, payload: data.event[3])
        XCTAssertTrue(e.playFromQueue(mode: 8, payload: data.event[0]))
        XCTAssertEqual(e.galleryQueuePos, -1)
    }
}

@MainActor final class DataDirectorySettingsIsolationTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testNewDataDirectoryWithoutConfigGivesDefaults() throws {
        let m = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-iso-\(UUID().uuidString)")
        var s = m.settings; s.options["118"] = 119; s.textSpeed = 3; m.settings = s
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-iso-\(UUID().uuidString)")   // folder lain tanpa config.json
        XCTAssertEqual(m.settings, PlayerSettings()); XCTAssertTrue(m.engine.exitSkit)
    }
}


/// Kecepatan skip 0…8 (langkah/frame = nilai + 1) dan gaya teks Config (gradasi/tebal/tepi/bayangan).
@MainActor final class SkipSpeedAndGlyphStyleTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets

    func testSkipSpeedRangeDefaultAndConfigSlider() throws {
        XCTAssertEqual(PlayerSettings().skipSpeed, 8)
        let c = try XCTUnwrap(ConfigLayout.controls(a).first { $0.id == 133 })
        guard case .slider(_, let mx) = c.kind else { return XCTFail() }
        XCTAssertEqual(mx, 8)
        let old = try JSONDecoder().decode(PlayerSettings.self, from: #"{"skipSpeed":16}"#.data(using: .utf8)!)
        XCTAssertEqual(old.skipSpeed, 8)                                                           // berkas lama (16) dijepit
        let e = PlayerEngine(assets: a, audio: NullAudio()); e.skipSpeed = 99; XCTAssertEqual(e.skipSpeed, 8); e.skipSpeed = -3; XCTAssertEqual(e.skipSpeed, 0)
        XCTAssertEqual(ModeBarUI.maxValue(skip: true), 8); XCTAssertEqual(ModeBarUI.maxValue(skip: false), 32)
    }

    func testSkipStepsPerFrameFollowSpeedAndHold() {
        func clicks(speed: Int, held: Bool) -> Int {
            let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = true
            let name = a.library.list().first { $0.lowercased().hasPrefix("act_t") }!
            e.start(script: name, entry: 105); e.resume()
            e.skipSpeed = speed; e.skipHeld = held; e.skipUnread = true; e.skipMode = true
            for _ in 0..<3 { e.advance(frames: 1) }
            return e.stats.messages
        }
        let slow = clicks(speed: 0, held: false), fast = clicks(speed: 8, held: false), held = clicks(speed: 0, held: true)
        XCTAssertGreaterThan(fast, slow); XCTAssertEqual(held, fast)    // ditahan = 9 langkah apa pun nilainya
    }

    func testGlyphStyleFromSettingsDefaultsAndRadios() {
        var s = PlayerSettings()
        XCTAssertEqual(s.glyphStyle, .standard); XCTAssertEqual(SceneRenderer.GlyphStyle.standard, .init(gradation: 2, bold: 0, border: 1, shadow: 1))
        ConfigStore.selectRadio(&s, group: 137, ids: [137, 138, 139, 140], index: 3)
        ConfigStore.selectRadio(&s, group: 141, ids: [141, 142, 143], index: 2)
        ConfigStore.selectRadio(&s, group: 144, ids: [144, 145, 146], index: 0)
        ConfigStore.selectRadio(&s, group: 147, ids: [147, 148, 149], index: 2)
        XCTAssertEqual(s.glyphStyle, .init(gradation: 3, bold: 2, border: 0, shadow: 2))
        XCTAssertEqual(SceneRenderer.GlyphStyle(gradation: 9, bold: -1, border: 7, shadow: 5), .init(gradation: 3, bold: 0, border: 2, shadow: 2))     // dijepit
    }

    func testGradationOffsetsMatchExeTableAndStandardKeepsCalibratedColors() throws {
        XCTAssertEqual(SceneRenderer.GlyphStyle.gradationOffsets.map { [$0.top, $0.bottom] }, [[0, 0], [0, -128], [64, -64], [128, 0]])
        let top = SceneRenderer.TextStyle.gradientTop, bottom = SceneRenderer.TextStyle.gradientBottom
        let std = SceneRenderer.gradient(top: top, bottom: bottom, style: .standard)
        XCTAssertEqual(std.0, top); XCTAssertEqual(std.1, bottom)
        func rgb(_ c: CGColor) -> [Double] { (c.components ?? []).prefix(3).map { Double($0) * 255 } }
        let off = SceneRenderer.gradient(top: top, bottom: bottom, style: .init(gradation: 0))
        for k in 0..<3 { XCTAssertEqual(rgb(off.0)[k], rgb(off.1)[k], accuracy: 0.01) }                    // nonaktif: satu warna (dasar = bawah + 64)
        XCTAssertEqual(rgb(off.0)[0], rgb(bottom)[0] + 64, accuracy: 0.01)
        let dark = SceneRenderer.gradient(top: top, bottom: bottom, style: .init(gradation: 1)), bright = SceneRenderer.gradient(top: top, bottom: bottom, style: .init(gradation: 3))
        XCTAssertEqual(rgb(dark.1)[0], max(0, rgb(bottom)[0] + 64 - 128), accuracy: 0.01)                 // gelap: bawah −128 dari dasar
        XCTAssertEqual(rgb(bright.0)[0], min(255, rgb(bottom)[0] + 64 + 128), accuracy: 0.01)             // terang: atas +128
    }

    func testEachGlyphOptionChangesTheRenderedMessage() throws {
        var sc = SceneState(); sc.windowOpen = true
        sc.message = MessageState(name: "", text: "Teks uji", voice: nil, characterId: 0, spriteId: -1, face: nil, approximated: false)
        func frame(_ st: SceneRenderer.GlyphStyle) throws -> Data {
            let img = try XCTUnwrap(SceneRenderer.composite(sc, assets: a, options: .init(glyphStyle: st)))
            return try XCTUnwrap(img.dataProvider?.data) as Data
        }
        let base = try frame(.standard)
        XCTAssertEqual(try frame(.standard), base)                                                          // deterministik
        for st in [SceneRenderer.GlyphStyle(gradation: 0), .init(gradation: 1), .init(gradation: 3), .init(bold: 1), .init(bold: 2), .init(border: 0), .init(border: 2), .init(shadow: 2)] {
            XCTAssertNotEqual(try frame(st), base, "\(st)")
        }
        XCTAssertNotEqual(try frame(.init(border: 0, shadow: 2)), try frame(.init(border: 0, shadow: 0)))   // bayangan tanpa tepi tetap tampak
    }
}

/// Ikon tunggu pesan: 10 bingkai beranimasi, merah muda (belum dibaca) / abu-abu (sudah dibaca).
@MainActor final class MessageIconTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func frame(phase: Int, read: Bool) throws -> [UInt8] {
        var sc = SceneState(); sc.windowOpen = true
        sc.message = MessageState(name: "", text: "Teks uji", voice: nil, characterId: 0, spriteId: -1, face: nil, approximated: false)
        let img = try XCTUnwrap(SceneRenderer.composite(sc, assets: a, options: .init(iconPhase: phase, messageRead: read)))
        let d = try XCTUnwrap(img.dataProvider?.data) as Data, w = img.width
        var out: [UInt8] = []
        for y in 555..<580 { out += d[((y * w + 740) * 4)..<((y * w + 768) * 4)] }
        return out
    }

    func testMotionsAreTheTenFrameFlowerAnimations() throws {
        let d = try XCTUnwrap(a.spmDocument("Interface.spm"))
        XCTAssertEqual(d.motions[5].frames.count, 10); XCTAssertEqual(d.motions[6].frames.count, 10)
        XCTAssertTrue(d.motions[5].nameString.contains("メッセージアイコン")); XCTAssertTrue(d.motions[6].nameString.contains("既読"))
    }

    func testPhaseAndReadStateChangeTheIcon() throws {
        let p0 = try frame(phase: 0, read: false), p5 = try frame(phase: 5, read: false), r5 = try frame(phase: 5, read: true)
        XCTAssertNotEqual(p0, p5); XCTAssertNotEqual(p5, r5)
        XCTAssertEqual(try frame(phase: 3, read: false), try frame(phase: 3, read: false))
    }

    func testModelAnimatesIconWhileWaitingAndMarksReadMessages() throws {
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-ic-\(UUID().uuidString)")
        m.engine.setReadKeys([])      // `PlayerModel.init` memuat read.json asli pemain; tes ini harus terlepas dari data itu
        let name = a.library.list().first { $0.lowercased().hasPrefix("act_t") }!
        m.engine.start(script: name, entry: 105); m.engine.resume()
        for _ in 0..<30 { m.engine.runAutoClicking(maxClicks: 1); if m.engine.status == .waitingEffect { m.engine.skipEffects() } else { break } }
        m.frameSource = FixedFrames(4); m.tick(); let f0 = m.frame
        m.tick(); m.tick()
        XCTAssertNotEqual(f0?.dataProvider?.data as Data?, m.frame?.dataProvider?.data as Data?)       // bingkai ikon maju meski adegan tak berubah
        XCTAssertFalse(m.engine.messageIsRead)
    }
}

/// Bar suara tombol 49 "Hide buttons and thumbnails".
@MainActor final class SoundBarHideButtonsTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private lazy var data = GalleryData(assets: a)

    func testButton49TogglesAndLeavesOnlyTheSoundBarClickable() throws {
        var s = GalleryState(mode: .music)
        let w0 = GalleryUI.widgets(s, data: data, assets: a)
        let b49 = try XCTUnwrap(w0.first { $0.id == .bar(49) })
        XCTAssertTrue(w0.contains { if case .item = $0.id { return true } else { return false } })
        XCTAssertNil(s.pointerDown(CGPoint(x: b49.rect.midX, y: b49.rect.midY), button: .left, data: data, flags: [:], assets: a))
        XCTAssertTrue(s.hideButtons)
        let w1 = GalleryUI.widgets(s, data: data, assets: a)
        XCTAssertFalse(w1.contains { if case .item = $0.id { return true } else { return false } })
        XCTAssertTrue(w1.contains { $0.id == .bar(49) }); XCTAssertEqual(Set(w1.map(\.id)), Set((49...54).map { UIWidgetID.bar($0) }))
        _ = s.pointerDown(CGPoint(x: b49.rect.midX, y: b49.rect.midY), button: .left, data: data, flags: [:], assets: a)
        XCTAssertFalse(s.hideButtons)
    }

    func testHiddenModeDrawsFewerPixels() throws {
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-hb-\(UUID().uuidString)")
        m.engine.status = .waitingScreen(.gallery(6)); m.refresh()
        let shown = m.frame?.dataProvider?.data as Data?
        var g = try XCTUnwrap(m.gallery); g.hideButtons = true; m.gallery = g; m.refresh()
        XCTAssertNotEqual(shown, m.frame?.dataProvider?.data as Data?)
    }
}

/// Slideshow CG otomatis (penggeser bar slideshow, `DAT_00632988`): selang `(35 − nilai) × 10` frame.
@MainActor final class SlideshowSpeedTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private lazy var data = GalleryData(assets: a)
    private func flagsAllCG() -> FlagTables {
        var seen: [Int32: Int32] = [:]
        for row in data.cg { for v in row { seen[Int32(v)] = 1 } }
        return [0x162: seen]
    }
    private func viewerState(speed: Int) -> GalleryState {
        var s = GalleryState(mode: .cg); s.slideshowSpeed = speed
        s.viewer = GalleryState.Viewer(row: 0, pos: 0, variants: GalleryUnlock.cgVariants(data.cg[0], flagsAllCG()))
        return s
    }

    func testSliderValueMapsBarPositionToZeroThrough32() {
        let r = a.buttonRows[59]
        XCTAssertEqual(GalleryUI.slideshowValue(at: r.x.d - 40, assets: a), 0)
        XCTAssertEqual(GalleryUI.slideshowValue(at: r.x.d + r.c2.d + 40, assets: a), 32)
        XCTAssertEqual(GalleryUI.slideshowValue(at: r.x.d + r.c2.d / 2, assets: a), 16)
    }

    func testTickAdvancesOnlyWhenSpeedPositiveAndIntervalElapsed() {
        let f = flagsAllCG()
        var off = viewerState(speed: 0); XCTAssertFalse(off.slideshowTick(frames: 10_000, data: data, flags: f)); XCTAssertEqual(off.viewer?.row, 0)
        var s = viewerState(speed: 31)                                                            // (35 − 31) × 10 = 40 frame
        XCTAssertFalse(s.slideshowTick(frames: 40, data: data, flags: f))
        let before = s.viewer
        XCTAssertTrue(s.slideshowTick(frames: 1, data: data, flags: f)); XCTAssertNotEqual(s.viewer, before)
        var slow = viewerState(speed: 1)                                                          // 340 frame
        XCTAssertFalse(slow.slideshowTick(frames: 340, data: data, flags: f)); XCTAssertTrue(slow.slideshowTick(frames: 1, data: data, flags: f))
        var grid = GalleryState(mode: .cg); grid.slideshowSpeed = 31
        XCTAssertFalse(grid.slideshowTick(frames: 1000, data: data, flags: f))                    // tanpa viewer: diam
    }

    func testSliderDragEditsSpeedAndModelPersistsIt() throws {
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-ss-\(UUID().uuidString)")
        m.engine.setFlagTables(flagsAllCG()); m.engine.status = .waitingScreen(.gallery(5)); m.refresh()
        var g = try XCTUnwrap(m.gallery); g.viewer = GalleryState.Viewer(row: 0, pos: 0, variants: GalleryUnlock.cgVariants(data.cg[0], flagsAllCG())); g.barLocked = true; m.gallery = g
        let sl = try XCTUnwrap(GalleryUI.widgets(g, data: data, assets: a).first { $0.id == .slider(59) })
        XCTAssertTrue(m.pointerDown(CGPoint(x: sl.rect.maxX - 9, y: sl.rect.midY), button: .left))
        XCTAssertEqual(m.settings.slideshowSpeed, 32)
        m.pointerMoved(CGPoint(x: sl.rect.minX + 9, y: sl.rect.midY)); XCTAssertEqual(m.settings.slideshowSpeed, 0)
        m.pointerUp(); m.pointerMoved(CGPoint(x: sl.rect.maxX - 9, y: sl.rect.midY)); XCTAssertEqual(m.settings.slideshowSpeed, 0)
        let back = try JSONDecoder().decode(PlayerSettings.self, from: try JSONEncoder().encode({ var s = PlayerSettings(); s.slideshowSpeed = 12; return s }()))
        XCTAssertEqual(back.slideshowSpeed, 12)
    }
}

/// Antrean musik galeri: lagu diputar sekali, 180 frame setelah selesai butir berikut.
@MainActor final class MusicPlaylistTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private lazy var data = GalleryData(assets: a)

    func testQueuedTracksChainAfterFinishPlusThreeSeconds() {
        let rec = RecordingAudio(); let e = PlayerEngine(assets: a, audio: rec)
        let t = Array(data.music.prefix(3))
        t.forEach { e.toggleQueued(mode: 6, payload: $0) }
        XCTAssertEqual(e.galleryQueue, t); XCTAssertEqual(e.galleryQueueMode, 6)
        XCTAssertTrue(e.playFromQueue(mode: 6, payload: t[0]))
        XCTAssertEqual(rec.onceBGM.count, 1)                                            // butir antrean: sekali putar
        XCTAssertNil(e.musicQueueTick(frames: 1000))                                    // belum selesai
        rec.finished = true
        XCTAssertNil(e.musicQueueTick(frames: 180))                                     // tepat 180 belum cukup
        XCTAssertEqual(e.musicQueueTick(frames: 1), t[1]); XCTAssertEqual(e.galleryQueuePos, 1)
        XCTAssertNil(e.musicQueueTick(frames: 100)); XCTAssertEqual(e.musicQueueTick(frames: 100), t[2])
        XCTAssertNil(e.musicQueueTick(frames: 500)); XCTAssertNil(e.musicQueueTick(frames: 500))     // antrean habis
        XCTAssertEqual(e.galleryQueuePos, -1)
        XCTAssertEqual(rec.onceBGM.count, 3)
    }

    func testUnqueuedTrackLoopsAndNeverChains() {
        let rec = RecordingAudio(); let e = PlayerEngine(assets: a, audio: rec)
        e.toggleQueued(mode: 6, payload: data.music[1])
        XCTAssertTrue(e.playFromQueue(mode: 6, payload: data.music[0]))
        XCTAssertTrue(rec.onceBGM.isEmpty); XCTAssertEqual(e.galleryQueuePos, -1)
        rec.finished = true; XCTAssertNil(e.musicQueueTick(frames: 5000))
    }

    func testMiddleClickQueuesMusicAndBalloonsFollow() throws {
        var f: FlagTables = [:]; f[0x164] = Dictionary(uniqueKeysWithValues: data.music.map { (Int32($0), Int32(1)) })
        var s = GalleryState(mode: .music)
        let w = GalleryUI.widgets(s, data: data, assets: a)
        let it = try XCTUnwrap(w.first { $0.id == .item(2) })
        XCTAssertEqual(s.pointerDown(CGPoint(x: it.rect.midX, y: it.rect.midY), button: .middle, data: data, flags: f, assets: a), .toggleQueue(2))
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-mq-\(UUID().uuidString)")
        m.engine.setFlagTables(f); m.engine.status = .waitingScreen(.gallery(6)); m.refresh()
        m.perform(.toggleQueue(2)); m.refresh()
        XCTAssertEqual(m.engine.galleryQueue, [data.music[2]]); XCTAssertEqual(m.gallery?.queue, [2])
        m.perform(.clearQueue); m.refresh(); XCTAssertEqual(m.gallery?.queue, [])
    }
}

/// Font pesan (panah 135/136) dan opsi 160 "Do not stop voices until next voice".
@MainActor final class FontChoiceAndVoiceOptionTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets

    func testFontChoicesStartWithGameFontAndOnlyJapaneseCapableFamilies() {
        let c = a.fontChoices
        XCTAssertEqual(c.first, a.fontDisplayName); XCTAssertGreaterThan(c.count, 1)
        XCTAssertEqual(Set(c).count, c.count)
        XCTAssertEqual(CTFontCopyFamilyName(a.messageFont(size: 20, choice: 0)) as String, CTFontCopyFamilyName(a.font(size: 20)) as String)   // 0 = font game
        XCTAssertEqual(CTFontGetSize(a.messageFont(size: 20, choice: 1)), 20)
        XCTAssertEqual(CTFontCopyFamilyName(a.messageFont(size: 20, choice: 99)) as String, CTFontCopyFamilyName(a.font(size: 20)) as String) // di luar rentang → font game
    }

    func testArrowsCycleThroughTheListAndWrap() throws {
        var s = ConfigScreenState(); var st = PlayerSettings(); let controls = ConfigLayout.controls(a)
        let prev = try XCTUnwrap(controls.first { $0.id == 135 }), next = try XCTUnwrap(controls.first { $0.id == 136 })
        func click(_ c: ConfigControl) {
            s.scroll = ConfigLayout.offsets(a)[c.tab] + c.y - 200; s.clampScroll(assets: a)
            let w = ConfigUI.widgets(s, controls: controls, assets: a).first { $0.id == .option(c.id) }!
            _ = s.pointerDown(CGPoint(x: w.rect.midX, y: w.rect.midY), button: .left, settings: &st, controls: controls, assets: a)
        }
        XCTAssertEqual(st.fontChoice, 0)
        click(next); XCTAssertEqual(st.fontChoice, 1)
        click(prev); XCTAssertEqual(st.fontChoice, 0)
        click(prev); XCTAssertEqual(st.fontChoice, a.fontChoices.count - 1)                      // melingkar ke belakang
        click(next); XCTAssertEqual(st.fontChoice, 0)
    }

    func testChosenFontChangesRenderedMessage() throws {
        var sc = SceneState(); sc.windowOpen = true
        sc.message = MessageState(name: "", text: "Teks uji", voice: nil, characterId: 0, spriteId: -1, face: nil, approximated: false)
        func frame(_ k: Int) throws -> Data { try XCTUnwrap(SceneRenderer.composite(sc, assets: a, options: .init(fontChoice: k)).flatMap { $0.dataProvider?.data } as Data?) }
        XCTAssertNotEqual(try frame(0), try frame(1))
    }

    func testOption160KeepsVoiceAcrossMessagesWithoutVoice() {
        func stops(keep: Bool) -> Int {
            let rec = RecordingAudio(); let e = PlayerEngine(assets: a, audio: rec); e.realtime = false
            var s = PlayerSettings(); if keep { ConfigStore.setCheck(&s, 160, true) }; e.apply(s)
            let name = a.library.list().first { $0.lowercased().hasPrefix("act_e") }!
            e.start(script: name, entry: 4002); e.resume()
            for _ in 0..<400 { switch e.status { case .waitingClick: e.click(); case .waitingEffect: e.skipEffects(); case .waitingChoice: if let m = e.choiceMenu { e.choose(m.sortedSlots[0]) }; default: break } }
            return rec.events.filter { $0 == .stopVoice }.count
        }
        XCTAssertGreaterThan(stops(keep: false), 0); XCTAssertEqual(stops(keep: true), 0)
    }
}

/// Opsi Config 84/85: jendela tak aktif.
@MainActor final class InactiveWindowOptionTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func model() -> PlayerModel {
        let m = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-ia-\(UUID().uuidString)")
        let name = PlayerTestEnv.assets.library.list().first { $0.lowercased().hasPrefix("act_t") }!
        m.engine.realtime = true; m.engine.start(script: name, entry: 105); m.engine.resume()
        return m
    }

    func testInactiveWindowPausesAndMutesByDefaultAndRestores() {
        let m = model(); m.frameSource = FixedFrames(5)
        m.tick(); let f0 = m.engine.frameCount
        m.appActive = false; XCTAssertTrue(m.muted)
        m.tick(); m.tick(); XCTAssertEqual(m.engine.frameCount, f0)                      // dijeda
        m.appActive = true; XCTAssertFalse(m.muted); m.tick(); XCTAssertGreaterThan(m.engine.frameCount, f0)
    }

    func testKeepRunningAndKeepSoundsOptions() {
        let m = model(); m.frameSource = FixedFrames(5)
        var s = m.settings; ConfigStore.setCheck(&s, 84, true); m.settings = s
        let f0 = m.engine.frameCount
        m.appActive = false; XCTAssertTrue(m.muted)                                        // 85 mati → tetap bisu
        m.tick(); XCTAssertGreaterThan(m.engine.frameCount, f0)                            // 84 menyala → tetap jalan
        s = m.settings; ConfigStore.setCheck(&s, 85, true); m.settings = s; XCTAssertFalse(m.muted)    // menyalakan 85 saat tak aktif membunyikan lagi
        m.appActive = true; XCTAssertFalse(m.muted)
    }

    func testUserMuteSurvivesFocusChanges() {
        let m = model(); m.muted = true
        m.appActive = false; m.appActive = true
        XCTAssertTrue(m.muted)
    }
}


@MainActor final class MuteSilencesRunningAudioTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testMuteSilencesTheRealOutputInsteadOfSwappingSinks() {
        let rec = RecordingAudio()
        let m = PlayerModel(assets: PlayerTestEnv.assets, audio: rec)
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-mu-\(UUID().uuidString)")
        m.muted = true; XCTAssertTrue(rec.silencedFlag); XCTAssertTrue(m.engine.audio === rec)           // keluaran tetap sama (lagu terus dilacak)
        m.muted = false; XCTAssertFalse(rec.silencedFlag)
        m.keyDown(122); XCTAssertTrue(rec.silencedFlag)                                                   // panik membisukan juga lagu yang sedang main
        m.keyDown(0); XCTAssertFalse(rec.silencedFlag)
    }
}

/// `0x1a` (tanggal permainan): satu-satunya panggilan jendela-hari di korpus; tidak ada `0x1b/0x1c/0x1d`.
@MainActor final class GameDateTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets

    func testCorpusHasExactlyOneDateCallAndNoWindowShowCalls() throws {
        var count: [Int: Int] = [:], args1a: [[Int32]] = []
        for n in a.library.list() where n.lowercased().hasSuffix(".bin") {
            guard let f = try? ScriptFile(data: try a.library.read(n)) else { continue }
            for c in f.calls() where [0x1a, 0x1b, 0x1c, 0x1d].contains(c.function) {
                count[c.function, default: 0] += 1
                if c.function == 0x1a { args1a.append(c.args.map(\.signed)) }
            }
        }
        XCTAssertEqual(count, [0x1a: 1]); XCTAssertEqual(args1a, [[8, 3]])                    // jendela hari tidak pernah ditampilkan oleh skrip game ini
    }

    func testWeekdayFormulaFromExe() {
        // basis 3 (system.dat kol. 63), bukan kabisat: (3 + hari − 1 + hari bulan sebelumnya) % 7
        XCTAssertEqual(GameCalendar.weekday(month: 1, day: 1, baseWeekday: 3, leapYear: false), 3)
        XCTAssertEqual(GameCalendar.weekday(month: 8, day: 3, baseWeekday: 3, leapYear: false), (3 + 2 + 212) % 7)
        XCTAssertEqual(GameCalendar.weekday(month: 3, day: 1, baseWeekday: 0, leapYear: true), (0 + 0 + 60) % 7)
        XCTAssertEqual(GameCalendar.weekday(month: 3, day: 1, baseWeekday: 0, leapYear: false), (0 + 0 + 59) % 7)
        XCTAssertEqual(a.sysInt(63), 3); XCTAssertEqual(a.sysInt(64), 0)
    }

    func testOpcodeStoresDateAndItSurvivesSaveLoad() throws {
        let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = false
        XCTAssertNil(e.gameDate); XCTAssertEqual(PlayerFunctions.support(0x1a), .verified)
        let name = a.library.list().first { $0.lowercased().hasPrefix("act_t") }!
        e.start(script: name, entry: 105); e.resume()
        for _ in 0..<30 { e.runAutoClicking(maxClicks: 60); if e.status == .waitingEffect { e.skipEffects() } else { break } }
        let vm = ScriptInterpreter(script: a.script(named: "System.bin")!.file)
        _ = e.call(function: 0x1a, args: [8, 3], flags: [0, 0], interpreter: vm)
        XCTAssertEqual(e.gameDate, [8, 3, (3 + 2 + 212) % 7])
        if e.status == .waitingChoice { e.status = .waitingClick }
        guard let sv = e.makeSave() else { return }                                           // hanya bila sedang menunggu klik
        let back = try JSONDecoder().decode(PlayerEngine.SaveFile.self, from: try JSONEncoder().encode(sv))
        let f = PlayerEngine(assets: a, audio: NullAudio()); XCTAssertTrue(f.load(back))
        XCTAssertEqual(f.gameDate, e.gameDate)
        // simpanan lama tanpa kunci gameDate tetap termuat
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: try JSONEncoder().encode(sv)) as? [String: Any]); obj.removeValue(forKey: "gameDate")
        let old = try JSONDecoder().decode(PlayerEngine.SaveFile.self, from: try JSONSerialization.data(withJSONObject: obj)); XCTAssertNil(old.gameDate)
    }
}

/// Tanda sudah-dibaca dan fade ikon tunggu (`CModeIcon`, `FUN_0045ee80` / `FUN_0045efe0`).
@MainActor final class ReadMarkAndIconFadeTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func scene() -> SceneState {
        var sc = SceneState(); sc.windowOpen = true
        sc.message = MessageState(name: "", text: "Teks uji", voice: nil, characterId: 0, spriteId: -1, face: nil, approximated: false)
        return sc
    }
    private func region(_ img: CGImage, x: Int, y: Int, w: Int, h: Int) -> [UInt8] {
        let d = img.dataProvider!.data! as Data; var out: [UInt8] = []
        for yy in y..<(y + h) {
            let start = (yy * img.width + x) * 4, end = start + w * 4
            out += d[start..<end]
        }
        return out
    }

    func testSystemDatColumnsGiveTheMarkPositions() {
        XCTAssertEqual([a.sysInt(123), a.sysInt(124), a.sysInt(125), a.sysInt(128)], [5, 6, 7, 8])         // gerakan: ikon biasa / sudah dibaca / ENTER / tanda sudah-dibaca
        XCTAssertEqual(CGPoint(x: a.sysInt(117) + a.sysInt(126), y: a.sysInt(118) + a.sysInt(127)), CGPoint(x: 753, y: 568))
        XCTAssertEqual(CGPoint(x: a.sysInt(117) + a.sysInt(129), y: a.sysInt(118) + a.sysInt(130)), CGPoint(x: 751, y: 410))
    }

    func testReadMarkAppearsOnlyAtItsPositionForReadMessages() throws {
        let unread = try XCTUnwrap(SceneRenderer.composite(scene(), assets: a, options: .init(messageRead: false)))
        let read = try XCTUnwrap(SceneRenderer.composite(scene(), assets: a, options: .init(messageRead: true)))
        XCTAssertNotEqual(region(unread, x: 751, y: 410, w: 18, h: 36), region(read, x: 751, y: 410, w: 18, h: 36))
        XCTAssertEqual(region(unread, x: 100, y: 100, w: 100, h: 100), region(read, x: 100, y: 100, w: 100, h: 100))      // tempat lain tak berubah
    }

    func testIconFadesInOverEightFramesAndOutAgain() throws {
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-if-\(UUID().uuidString)")
        let name = a.library.list().first { $0.lowercased().hasPrefix("act_t") }!
        m.engine.start(script: name, entry: 105); m.engine.resume()
        for _ in 0..<30 { m.engine.runAutoClicking(maxClicks: 1); if m.engine.status == .waitingEffect { m.engine.skipEffects() } else { break } }
        XCTAssertEqual(m.engine.status, .waitingClick); XCTAssertTrue(m.engine.scene.message?.isFullyShown ?? false)
        m.frameSource = FixedFrames(1)
        m.tick(); XCTAssertEqual(m.iconAlpha, 1.0 / 8, accuracy: 0.001)
        for _ in 0..<7 { m.tick() }; XCTAssertEqual(m.iconAlpha, 1, accuracy: 0.001)
        m.engine.status = .running                                                                 // tidak lagi menunggu
        for _ in 0..<4 { m.tick() }; XCTAssertEqual(m.iconAlpha, 0.5, accuracy: 0.001)
    }
}

final class GameFolderCheckTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func temp(_ files: [String], movie: Bool = false) throws -> URL {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-gf-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        for f in files { try Data([0]).write(to: d.appendingPathComponent(f)) }
        if movie { try FileManager.default.createDirectory(at: d.appendingPathComponent("Movie"), withIntermediateDirectories: true); try Data([0]).write(to: d.appendingPathComponent("Movie/op.mpg")) }
        return d
    }

    func testRealGameFolderIsComplete() throws {
        let c = GameFolderCheck(folder: PlayerTestEnv.assets.folder)
        XCTAssertTrue(c.canStart); XCTAssertTrue(c.missingRequired.isEmpty); XCTAssertTrue(c.missingRecommended.isEmpty)
        XCTAssertTrue(c.hasMovies); XCTAssertTrue(c.fontPresent); XCTAssertEqual(c.message, "")
    }

    func testEmptyFolderCannotStartAndNamesTheMissingFiles() throws {
        let c = GameFolderCheck(folder: try temp([]))
        XCTAssertFalse(c.canStart); XCTAssertEqual(c.missingRequired, GameFolderCheck.required)
        XCTAssertTrue(c.message.contains("Script.pac")); XCTAssertTrue(c.message.contains("Folder ini bukan folder game"))
    }

    func testOnlyRecommendedMissingStillStartsWithWarnings() throws {
        let c = GameFolderCheck(folder: try temp(GameFolderCheck.required))
        XCTAssertTrue(c.canStart); XCTAssertEqual(c.missingRecommended, GameFolderCheck.recommended)
        XCTAssertFalse(c.hasMovies); XCTAssertFalse(c.fontPresent)
        XCTAssertTrue(c.message.contains("Voice.pac")); XCTAssertTrue(c.message.contains("Movie/")); XCTAssertTrue(c.message.contains("MotoyaLMaruM.ttf"))
        let d = GameFolderCheck(folder: try temp(GameFolderCheck.required + GameFolderCheck.recommended + ["MotoyaLMaruM.ttf"], movie: true))
        XCTAssertEqual(d.message, ""); XCTAssertTrue(d.hasMovies)
    }

    func testFileNamesAreCaseInsensitiveAndMissingFolderIsHandled() throws {
        let c = GameFolderCheck(folder: try temp(GameFolderCheck.required.map { $0.lowercased() }))
        XCTAssertTrue(c.canStart)
        XCTAssertFalse(GameFolderCheck(folder: URL(fileURLWithPath: "/tidak/ada/folder")).canStart)
    }
}

/// Opsi 128 "Skip already read text": maju cepat sendiri melewati pesan yang sudah dibaca.
@MainActor final class AutoSkipReadTextTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func readKeysAfterFirstPass() -> Set<String> {
        let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = false
        let name = a.library.list().first { $0.lowercased().hasPrefix("act_t") }!
        e.start(script: name, entry: 105); e.resume()
        for _ in 0..<12 { switch e.status { case .waitingClick: e.click(); case .waitingEffect: e.skipEffects(); default: break } }
        return e.readKeys
    }
    private func second(option: Bool, keys: Set<String>) -> PlayerEngine {
        let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = true
        var s = PlayerSettings(); if option { ConfigStore.setCheck(&s, 128, true) }; e.apply(s)
        e.setReadKeys(keys)
        let name = a.library.list().first { $0.lowercased().hasPrefix("act_t") }!
        e.start(script: name, entry: 105); e.resume()
        return e
    }

    func testReadTextIsSkippedAutomaticallyOnlyWhenOptionIsOn() {
        let keys = readKeysAfterFirstPass(); XCTAssertGreaterThan(keys.count, 3)
        let off = second(option: false, keys: keys), on = second(option: true, keys: keys)
        for _ in 0..<4000 where off.stats.messages == 0 || on.stats.messages == 0 { off.advance(frames: 1); on.advance(frames: 1) }       // sampai pesan pertama tampil
        for _ in 0..<60 { off.advance(frames: 1); on.advance(frames: 1) }
        XCTAssertGreaterThan(on.stats.messages, off.stats.messages + 2)
        XCTAssertLessThanOrEqual(on.stats.messages, keys.count + 1)                        // berhenti di pesan pertama yang belum dibaca
        for _ in 0..<3000 where on.readSkipActive { on.advance(frames: 1) }
        XCTAssertTrue(!on.readSkipActive || on.status == .waitingChoice)                  // mati lagi di pesan belum-dibaca (atau berhenti di menu pilihan)
    }

    func testUserInputCancelsAutoSkip() {
        let keys = readKeysAfterFirstPass()
        let e = second(option: true, keys: keys)
        for _ in 0..<4000 where !e.readSkipActive { e.advance(frames: 1) }; XCTAssertTrue(e.readSkipActive)
        e.cancelReadSkip(); let n = e.stats.messages
        for _ in 0..<30 { e.advance(frames: 1) }
        XCTAssertLessThanOrEqual(e.stats.messages, n + 1)                                 // tidak lanjut sendiri
    }

    func testNothingIsSkippedOnAFirstPlaythrough() {
        let e = second(option: true, keys: [])
        for _ in 0..<600 { e.advance(frames: 1) }
        XCTAssertFalse(e.readSkipActive); XCTAssertLessThanOrEqual(e.stats.messages, 2)
    }
}

/// Opsi 94 (kecepatan animasi jendela): fade buka/tutup panel pesan.
@MainActor final class WindowFadeTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func model(animated: Bool = true) -> PlayerModel {
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-wf-\(UUID().uuidString)")
        m.windowAnimationEnabled = animated; m.frameSource = FixedFrames(1)
        return m
    }
    private func openWindow(_ m: PlayerModel) {
        m.engine.scene.windowOpen = true
        m.engine.scene.message = MessageState(name: "", text: "Teks uji", voice: nil, characterId: 0, spriteId: -1, face: nil, approximated: false)
    }

    func testFadeLengthFollowsSpeedOption() {
        let m = model()
        XCTAssertEqual(m.windowFadeFrames, 16)                                           // bawaan 16 → 32 − 16 frame
        var s = m.settings; s.windowSpeed = 32; m.settings = s; XCTAssertEqual(m.windowFadeFrames, 1)      // paling cepat: 1 frame
        s.windowSpeed = 0; m.settings = s; XCTAssertEqual(m.windowFadeFrames, 32)        // paling lambat
    }

    func testPanelFadesInOverSixteenFramesAndOutAgain() {
        let m = model(); openWindow(m)
        m.tick(); XCTAssertEqual(m.windowFade, 1.0 / 16, accuracy: 0.001)
        for _ in 0..<15 { m.tick() }; XCTAssertEqual(m.windowFade, 1, accuracy: 0.001)
        m.engine.scene.windowOpen = false; m.engine.scene.message = nil
        for _ in 0..<8 { m.tick() }; XCTAssertEqual(m.windowFade, 0.5, accuracy: 0.001)
        for _ in 0..<8 { m.tick() }; XCTAssertEqual(m.windowFade, 0, accuracy: 0.001)
    }

    func testFadingPanelIsDrawnAfterTheScriptClosedTheWindowAndFrameChanges() throws {
        let m = model(); openWindow(m)
        for _ in 0..<16 { m.tick() }; m.refresh()
        let open = m.frame?.dataProvider?.data as Data?
        m.engine.scene.windowOpen = false; m.engine.scene.message = nil
        m.tick(); m.tick(); m.refresh()
        let ghost = m.frame?.dataProvider?.data as Data?
        for _ in 0..<20 { m.tick() }; m.refresh()
        let gone = m.frame?.dataProvider?.data as Data?
        XCTAssertNotEqual(ghost, gone); XCTAssertNotEqual(open, ghost)                    // panel masih tampak sebagian lalu hilang
    }

    func testNoAnimationWhenDisabledKeepsTestsDeterministic() {
        let m = model(animated: false); openWindow(m)
        m.tick(); XCTAssertEqual(m.windowFade, 1)
        m.engine.scene.windowOpen = false; m.engine.scene.message = nil
        m.tick(); XCTAssertEqual(m.windowFade, 0)
    }
}

@MainActor final class InactiveFullscreenRuleTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testRealFullscreenAlwaysPausesEvenWithKeepRunning() {
        let m = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-if2-\(UUID().uuidString)")
        var s = m.settings; ConfigStore.setCheck(&s, 84, true); m.settings = s
        m.appActive = false; XCTAssertFalse(m.inactivePaused)                              // jendela + opsi → tetap jalan
        ConfigStore.selectRadio(&s, group: 68, ids: [68, 69, 70], index: 0); m.settings = s
        XCTAssertTrue(m.inactivePaused)                                                    // layar penuh sungguhan → selalu jeda (`FUN_0041bbf0`)
        ConfigStore.selectRadio(&s, group: 68, ids: [68, 69, 70], index: 1); m.settings = s
        XCTAssertFalse(m.inactivePaused)                                                   // layar penuh virtual masih boleh jalan
    }
}

/// Opsi 151 (jendela sederhana, `DAT_0063294c`): bawaan menyala; mati → semua jendela tampil normal.
@MainActor final class SimpleWindowOptionTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    func testDefaultOnAndCheckboxShowsIt() {
        var s = PlayerSettings(); XCTAssertTrue(s.simpleWindowEnabled); XCTAssertTrue(ConfigStore.check(s, 151))
        ConfigStore.setCheck(&s, 151, false); XCTAssertFalse(s.simpleWindowEnabled); XCTAssertFalse(ConfigStore.check(s, 151))
        XCTAssertFalse(ConfigStore.check(PlayerSettings(), 128))                               // yang lain tetap mati bawaan
    }
    func testSimpleStyleChangesRenderOnlyWhenOptionIsOn() throws {
        var sc = SceneState(); sc.windowOpen = true; sc.windowStyle = 1
        sc.message = MessageState(name: "", text: "Teks uji", voice: nil, characterId: 0, spriteId: -1, face: nil, approximated: false)
        func frame(_ simple: Bool) throws -> Data { try XCTUnwrap(SceneRenderer.composite(sc, assets: a, options: .init(simpleWindow: simple)).flatMap { $0.dataProvider?.data } as Data?) }
        XCTAssertNotEqual(try frame(true), try frame(false))
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-sw-\(UUID().uuidString)")
        m.engine.scene = sc; m.refresh(); let on = m.sceneFrame?.dataProvider?.data as Data?
        var s = m.settings; ConfigStore.setCheck(&s, 151, false); m.settings = s; m.refresh()
        XCTAssertNotEqual(on, m.sceneFrame?.dataProvider?.data as Data?)
    }
}

/// Aplikasi: begitu folder game terhubung, game langsung berjalan (tanpa tombol Boot).
@MainActor final class AutoBootTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testAutoBootStartsTheGameAndNoAutoBootLeavesItReady() throws {
        let folder = PlayerTestEnv.assets.folder
        let on = try PlayerRoot.makeModel(folder: folder, autoBoot: true, audio: NullAudio(), movie: nil)
        XCTAssertNotEqual(on.engine.status, .ready)
        XCTAssertGreaterThan(on.engine.stats.calls, 0)
        XCTAssertNotNil(on.frame)                                                         // layar judul sudah tergambar
        let off = try PlayerRoot.makeModel(folder: folder, autoBoot: false, audio: NullAudio(), movie: nil)
        XCTAssertEqual(off.engine.status, .ready); XCTAssertEqual(off.engine.stats.calls, 0)
    }
}

/// Regresi "dialog kedip-kedip": setelah fade selesai, nilainya harus TETAP (bukan turun-naik tiap frame).
@MainActor final class WindowFadeSteadyStateTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testFadeStaysExactlyAtItsTargetOnceReached() throws {
        let a = PlayerTestEnv.assets
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-fs-\(UUID().uuidString)")
        m.windowAnimationEnabled = true; m.frameSource = FixedFrames(1)
        for _ in 0..<50 { m.tick() }; XCTAssertEqual(m.windowFade, 0)                      // tertutup: tetap 0
        m.engine.scene.windowOpen = true
        m.engine.scene.message = MessageState(name: "", text: "Teks uji", voice: nil, characterId: 0, spriteId: -1, face: nil, approximated: false)
        for _ in 0..<16 { m.tick() }
        var seen = Set<Double>()
        for _ in 0..<200 { m.tick(); seen.insert(m.windowFade) }
        XCTAssertEqual(seen, [1.0])                                                         // terbuka: tetap 1 (sebelumnya berayun 1 ↔ 0,94)
        // frame yang digambar tidak berubah antar tick (tanpa animasi lain) — tidak ada kedip
        m.refresh(); let f0 = m.frame?.dataProvider?.data as Data?
        m.tick(); m.refresh(); XCTAssertEqual(f0, m.frame?.dataProvider?.data as Data?)
    }
}

@MainActor final class ShutdownStopsAllSoundTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testShutdownStopsRealOutputAndEngineOutput() {
        let rec = RecordingAudio()
        let m = PlayerModel(assets: PlayerTestEnv.assets, audio: rec)
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-sd-\(UUID().uuidString)")
        m.shutdown()
        XCTAssertGreaterThanOrEqual(rec.stoppedAll, 1)
        XCTAssertTrue(rec.events.contains(.stopBGM)); XCTAssertTrue(rec.events.contains(.stopVoice))
    }

    func testStopAllIsOnTheProtocolSoNullAndAVOutputsHandleIt() {
        let sinks: [AudioSink] = [NullAudio(), AVAudioOutput()]
        for s in sinks { s.stopAll() }                                                      // tidak crash tanpa suara berjalan
    }
}

/// Teks dan suara baru mulai setelah panel jendela terbuka penuh (animasi buka `(32 − nilai)` frame), bukan bersamaan dengan `0x157`.
@MainActor final class MessageWaitsForWindowOpenTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func gap(wait: Bool, speed: Int = 16) -> (open: Int, message: Int)? {
        let rec = RecordingAudio(); let e = PlayerEngine(assets: a, audio: rec); e.realtime = true
        var s = PlayerSettings(); s.windowSpeed = speed; e.apply(s); e.waitsForWindowOpen = wait
        let name = a.library.list().first { $0.lowercased().hasPrefix("act_t") }!
        e.start(script: name, entry: 105); e.resume()
        var openAt: Int?
        for _ in 0..<6000 {
            if e.status == .waitingClick, e.scene.message != nil { break }
            e.advance(frames: 1)
            if e.scene.windowOpen, openAt == nil { openAt = e.frameCount }
            if e.scene.message != nil, let o = openAt { return (o, e.frameCount) }
        }
        return openAt.map { ($0, e.frameCount) }
    }

    func testFirstMessageAppearsOnlyAfterTheOpenAnimation() throws {
        let off = try XCTUnwrap(gap(wait: false)), on = try XCTUnwrap(gap(wait: true))
        XCTAssertLessThanOrEqual(off.message - off.open, 1)                                // tanpa animasi: segera
        XCTAssertGreaterThanOrEqual(on.message - on.open, 16)                              // bawaan 32 − 16 = 16 frame
    }

    func testWaitLengthFollowsWindowSpeedOption() throws {
        let fast = try XCTUnwrap(gap(wait: true, speed: 31)), slow = try XCTUnwrap(gap(wait: true, speed: 0))
        XCTAssertLessThan(fast.message - fast.open, 4); XCTAssertGreaterThanOrEqual(slow.message - slow.open, 32)
    }

    func testPanelIsDrawnWhileOpenWithoutMessageYet() throws {
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-wo-\(UUID().uuidString)")
        m.windowAnimationEnabled = true; m.frameSource = FixedFrames(1)
        XCTAssertTrue(m.engine.waitsForWindowOpen)                                         // dinyalakan bersama animasi
        m.refresh(); let before = m.frame?.dataProvider?.data as Data?
        m.engine.scene.windowOpen = true                                                    // `0x157` sudah jalan, pesan belum ada
        for _ in 0..<16 { m.tick() }; m.refresh()
        XCTAssertEqual(m.windowFade, 1, accuracy: 0.001)
        XCTAssertNotEqual(before, m.frame?.dataProvider?.data as Data?)                     // panel kosong tampak
    }
}


/// Gelombang `CWaveFade`: amplitudenya hanya hidup di awal transisi (klip asli), kecerahan terus naik.
@MainActor final class WaveEnvelopeTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testEnvelopeFormulaEdgesAndMonotonicity() {
        XCTAssertEqual(SceneRenderer.WaveEnvelope.gain(1), 1); XCTAssertEqual(SceneRenderer.WaveEnvelope.gain(0), 0)
        var prev = 0.0; for k in 0...100 { let v = SceneRenderer.WaveEnvelope.gain(Double(k) / 100); XCTAssertGreaterThanOrEqual(v, prev); prev = v }
    }

    func testRippleStillDistortsTheFrameLateInTheTransition() throws {
        let a = PlayerTestEnv.assets
        var sc = SceneState(); sc.background = BackgroundState(index: 0, file: "HG010000.bmp", overlay: "")
        sc.transitionStyle = .wave(amp: 5, freq: 5); sc.hidden = false
        func data(_ s: SceneState) throws -> Data { try XCTUnwrap(SceneRenderer.composite(s, assets: a, options: .init(labels: false, message: false)).flatMap { $0.dataProvider?.data } as Data?) }
        for q in [0.9, 0.6, 0.3, 0.15] {                                                    // riak asli bertahan sampai akhir transisi (laporan pemakai + klip)
            sc.overlayAlpha = q; var plain = sc; plain.transitionStyle = .fade
            XCTAssertNotEqual(try data(sc), try data(plain), "q = \(q)")
        }
    }
}


/// Tes tidak boleh mengeluarkan suara sungguhan di Mac pemakai (laporan: "suara Minato Soft tiba-tiba muncul, bahkan setelah game ditutup" = suara dari tes yang dijalankan di latar).
@MainActor final class TestsAreSilentTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testPlayerModelDefaultsToNullAudioAndMakeModelAcceptsASilentSink() throws {
        let m = PlayerModel(assets: PlayerTestEnv.assets)
        XCTAssertTrue(m.engine.audio is NullAudio)
        let silent = try PlayerRoot.makeModel(folder: PlayerTestEnv.assets.folder, autoBoot: true, audio: RecordingAudio(), movie: nil)
        XCTAssertTrue(silent.engine.audio is RecordingAudio)
        XCTAssertFalse(silent.engine.audio is AVAudioOutput)
    }
}

/// Regresi "bar kontrol tak muncul saat AUTO": gambar kursor harus objek yang sama antar `refresh()` (identitas dibandingkan lapisan tampilan).
@MainActor final class CursorImageIdentityTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testCursorImageIsStableAcrossRefreshes() throws {
        let m = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-ci-\(UUID().uuidString)")
        let a = try XCTUnwrap(m.cursorImage); m.refresh(); m.autoMode = true; m.refresh()
        XCTAssertTrue(a === m.cursorImage)
        var s = m.settings; ConfigStore.selectRadio(&s, group: 71, ids: [71, 72, 73], index: 1); m.settings = s
        let b = try XCTUnwrap(m.cursorImage); XCTAssertFalse(a === b); XCTAssertTrue(b === m.cursorImage)
    }
}

/// Saat AUTO/SKIP aktif, bar kontrol bawah tidak dipicu; bar mode tetap bisa diklik untuk mematikan mode.
@MainActor final class ControlBarSuppressedDuringAutoTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets
    private func model() -> PlayerModel {
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-cb-\(UUID().uuidString)")
        m.frameSource = FixedFrames(1)
        let name = a.library.list().first { $0.lowercased().hasPrefix("act_t") }!
        m.engine.realtime = true; m.engine.start(script: name, entry: 105); m.engine.resume()
        for _ in 0..<3000 { if m.engine.status == .waitingClick, m.engine.scene.message?.isFullyShown == true { break }; m.tick() }
        return m
    }

    func testPointerAtTheBottomDoesNotOpenTheControlBarWhileAutoIsOn() throws {
        let m = model(); m.autoMode = true
        m.pointerMoved(CGPoint(x: 600, y: 590)); for _ in 0..<30 { m.tick() }
        XCTAssertEqual(m.toolbarSlide, 0); XCTAssertTrue(m.modeBarVisible)
        // klik "keluar mode" pada bar mode mematikan AUTO
        let id = ModeBarUI.ids(skip: false)
        let exit = try XCTUnwrap(ModeBarUI.widgets(skip: false, assets: a).first { $0.id == .bar(id.exit) })
        XCTAssertTrue(m.pointerDown(CGPoint(x: exit.rect.midX, y: exit.rect.midY), button: .left)); m.pointerUp()
        XCTAssertFalse(m.autoMode)
        for _ in 0..<30 { m.tick() }
        XCTAssertEqual(m.toolbarSlide, 1)                                                   // setelah AUTO mati, pointer yang masih di bawah membuka bar kontrol lagi
    }

    func testTurningAutoOnFromTheControlBarRetractsIt() {
        let m = model()
        m.pointerMoved(CGPoint(x: 600, y: 590)); for _ in 0..<30 { m.tick() }
        XCTAssertEqual(m.toolbarSlide, 1)
        m.toolbarButton(8); XCTAssertTrue(m.autoMode)                                       // tombol AUTO di bar kontrol
        for _ in 0..<30 { m.tick() }
        XCTAssertEqual(m.toolbarSlide, 0); XCTAssertTrue(m.modeBarVisible)                  // bar kontrol menyingkir, bar mode tampil
    }

    func testSkipAlsoSuppressesAndLockDoesNotOverrideAuto() {
        let m = model(); m.skipMode = true
        m.pointerMoved(CGPoint(x: 600, y: 590)); for _ in 0..<30 { m.tick() }
        XCTAssertEqual(m.toolbarSlide, 0)
        m.skipMode = false; m.toolbarLocked = true; m.autoMode = true
        for _ in 0..<30 { m.tick() }
        XCTAssertEqual(m.toolbarSlide, 0)
    }
}
