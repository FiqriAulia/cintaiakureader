import XCTest
import CoreGraphics
@testable import CintaiAkuReaderPlayer
@testable import CintaiAkuReader

/// Audit fungsi Config Majikoi 1: tiap opsi harus berefek pada mesin/UI, bukan sekadar tersimpan.
@MainActor final class ConfigAuditTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func model() throws -> PlayerModel {
        let m = PlayerModel(assets: PlayerTestEnv.assets, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-cfgaudit-\(UUID().uuidString)")
        m.settings.confirm = [Bool](repeating: false, count: 10)
        return m
    }

    func testBGMNamePopupAppearsWhenOptionOnAndTrackChanges() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        let e = m.engine; e.realtime = true
        e.setReadKeys([])
        m.settings.bgmNames = true
        let name = PlayerTestEnv.assets.library.list().first { $0.lowercased().hasPrefix("act_r") }!
        e.start(script: name, entry: 400); e.resume()
        var shown = false
        for _ in 0..<4000 {
            m.tick()
            if m.bgmPopup != nil { shown = true; break }
            if e.status == .waitingClick { e.advance(frames: 1); m.pointerDown(CGPoint(x: 400, y: 300), button: .left) }
        }
        XCTAssertNotNil(e.bgmId, "skrip harus memutar BGM")
        XCTAssertTrue(shown, "popup nama BGM harus muncul")
    }
}

extension ConfigAuditTests {
    func testEveryBGMHasNamePart() throws {
        let a = PlayerTestEnv.assets
        let d = try XCTUnwrap(a.spmDocument("PlayBGMName.spm"))
        let n = a.resolver.tables.bgm.count
        var missing: [Int] = []
        for i in 0..<n where i >= d.parts.count || d.parts[i].cells.first == nil { missing.append(i) }
        print("BGM table:", n, "parts:", d.parts.count, "tanpa nama:", missing)
        XCTAssertEqual(missing, [57], "BGM 57 (dipakai 3 skrip) memang tak punya bagian nama di PlayBGMName.spm")
    }
}

extension ConfigAuditTests {
    /// Daftar semua kontrol Config g1 dan apakah klik mengubah pengaturan.
    func testListControlsAndClickEffect() throws {
        let a = PlayerTestEnv.assets
        let controls = ConfigLayout.controls(a)
        var lines: [String] = []
        for c in controls {
            var st = ConfigScreenState(tab: c.tab)
            st.scroll = ConfigLayout.offsets(a)[c.tab] + c.y - 200
            st.clampScroll(assets: a)
            var s = PlayerSettings()
            let before = s
            let offs = ConfigLayout.offsets(a)
            let p = CGPoint(x: c.x, y: ConfigUI.screenY(c.y, scroll: st.scroll - offs[c.tab]))
            _ = st.pointerDown(p, button: .left, settings: &s, controls: controls, assets: a)
            st.pointerUp()
            let changed = s != before
            lines.append("\(c.id)\t\(c.tab)\t\(c.kind)\t\(changed ? "ubah" : "TAK-UBAH")\t\(c.help.prefix(60))")
        }
        try lines.joined(separator: "\n").write(toFile: "<tmp>", atomically: true, encoding: .utf8)
    }
}

extension ConfigAuditTests {
    func testBGMPopupIsDrawnTopRight() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        let e = m.engine; e.realtime = true; e.setReadKeys([])
        let name = PlayerTestEnv.assets.library.list().first { $0.lowercased().hasPrefix("act_r") }!
        e.start(script: name, entry: 400); e.resume()
        for _ in 0..<3000 where e.status == .waitingEffect { e.advance(frames: 1) }
        m.settings.bgmNames = true
        m.bgmPopup = (3, BGMPopup.total - 30); m.refresh()
        let on = try XCTUnwrap(m.frame)
        m.bgmPopup = nil; m.refresh()
        let off = try XCTUnwrap(m.frame)
        func crop(_ i: CGImage) -> [UInt8] {
            let r = CGRect(x: 400, y: 0, width: 400, height: 60)
            let c = i.cropping(to: r)!
            var px = [UInt8](repeating: 0, count: 400 * 60 * 4)
            let ctx = CGContext(data: &px, width: 400, height: 60, bitsPerComponent: 8, bytesPerRow: 1600, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(c, in: CGRect(x: 0, y: 0, width: 400, height: 60)); return px
        }
        XCTAssertNotEqual(crop(on), crop(off), "nama BGM harus tergambar di kanan-atas")
    }
}

extension ConfigAuditTests {
    private func vm() throws -> ScriptInterpreter {
        let s = try XCTUnwrap(PlayerTestEnv.assets.script(named: "System.bin")); return ScriptInterpreter(script: s.file, code: s.code)
    }
    /// Lagu yang sama dihentikan lalu diputar lagi dalam satu langkah skrip tetap memunculkan nama (objek BGM baru).
    func testBGMNameShownWhenSameTrackRestartsWithinOneStep() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        let v = try vm()
        m.settings.bgmNames = true
        _ = m.engine.call(function: 0x180, args: [3, 100, 100, 0, 0, 100, 0], flags: [0, 0, 0, 0, 0, 0, 0], interpreter: v)
        m.tick(); XCTAssertEqual(m.bgmPopup?.index, 3)
        for _ in 0..<400 { m.tick() }; XCTAssertNil(m.bgmPopup)
        _ = m.engine.call(function: 0x182, args: [0, 0], flags: [0, 0], interpreter: v)                      // stop seketika
        _ = m.engine.call(function: 0x180, args: [3, 100, 100, 0, 0, 100, 0], flags: [0, 0, 0, 0, 0, 0, 0], interpreter: v)
        m.tick(); XCTAssertEqual(m.bgmPopup?.index, 3, "lagu yang sama dimulai ulang → nama tampil lagi")
    }
    /// Lagu yang sama masih berbunyi dan dipanggil lagi (dilewati oleh exe) tidak memunculkan nama lagi.
    func testBGMNameNotShownWhenSameTrackAlreadyPlaying() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        let v = try vm()
        m.settings.bgmNames = true
        _ = m.engine.call(function: 0x180, args: [3, 100, 100, 0, 0, 100, 0], flags: [0, 0, 0, 0, 0, 0, 0], interpreter: v)
        m.tick(); for _ in 0..<400 { m.tick() }; XCTAssertNil(m.bgmPopup)
        _ = m.engine.call(function: 0x180, args: [3, 100, 100, 0, 0, 100, 0], flags: [0, 0, 0, 0, 0, 0, 0], interpreter: v)
        m.tick(); XCTAssertNil(m.bgmPopup)
    }
    /// Klik opsi 82 di layar Config menyalakan nama BGM, tersimpan ke config.json, dan 83 mematikannya.
    func testConfigClickTogglesBGMNamesAndPersists() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        let a = PlayerTestEnv.assets, controls = ConfigLayout.controls(a)
        func click(_ id: Int) {
            let c = controls.first { $0.id == id }!
            var st = ConfigScreenState(tab: c.tab); st.scroll = ConfigLayout.offsets(a)[c.tab]; st.clampScroll(assets: a)
            var s = m.settings
            let p = CGPoint(x: c.x, y: ConfigUI.screenY(c.y, scroll: st.scroll - ConfigLayout.offsets(a)[c.tab]))
            _ = st.pointerDown(p, button: .left, settings: &s, controls: controls, assets: a); m.settings = s
        }
        XCTAssertFalse(m.settings.bgmNames)
        click(82); XCTAssertTrue(m.settings.bgmNames)
        let m2 = PlayerModel(assets: a, audio: NullAudio()); m2.dataDirectory = m.dataDirectory
        XCTAssertTrue(m2.settings.bgmNames, "tersimpan di config.json")
        click(83); XCTAssertFalse(m.settings.bgmNames)
    }
}

extension ConfigAuditTests {
    private func openConfig(_ m: PlayerModel) { m.openConfig(); XCTAssertNotNil(m.config) }

    /// Kolom 165…167 (tombol gamepad): bawaan Pad A/B/X, tombol gamepad menjalankan peran A/B/C, penetapan ulang lewat Config bekerja, keyboard tak menimpa kolom gamepad.
    func testGamepadButtonsDriveRolesAndCanBeRebound() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        let s = m.settings
        XCTAssertEqual(InputMap.keyCode(s, id: 165), 1000); XCTAssertEqual(InputMap.keyCode(s, id: 166), 1001); XCTAssertEqual(InputMap.keyCode(s, id: 167), 1002)
        XCTAssertEqual(InputMap.role(s, code: 1000), .a); XCTAssertEqual(InputMap.role(s, code: 1001), .b); XCTAssertEqual(InputMap.role(s, code: 1002), .c)
        XCTAssertEqual(InputMap.name(code: 1000), "Pad A")
        // tombol B gamepad (bawaan = tutup jendela) menyembunyikan/memunculkan sama seperti tombol B keyboard
        let e = m.engine; e.realtime = true; e.setReadKeys([])
        let name = PlayerTestEnv.assets.library.list().first { $0.lowercased().hasPrefix("act_r") }!
        e.start(script: name, entry: 400); e.resume()
        for _ in 0..<3000 where e.status == .waitingEffect { e.advance(frames: 1) }
        m.refresh()
        XCTAssertTrue(m.keyDown(1001)); m.keyUp(1001)
        // penetapan ulang: klik kolom 165 → tekan Pad Y
        openConfig(m)
        var c = m.config!; c.capturingKey = 165; m.config = c
        XCTAssertTrue(m.keyDown(6)); XCTAssertEqual(m.config?.capturingKey, 165, "keyboard diabaikan oleh kolom gamepad")
        XCTAssertTrue(m.keyDown(1003)); XCTAssertNil(m.config?.capturingKey)
        XCTAssertEqual(InputMap.keyCode(m.settings, id: 165), 1003)
        XCTAssertEqual(InputMap.role(m.settings, code: 1003), .a)
        XCTAssertNil(InputMap.role(m.settings, code: 1000))
        // kolom keyboard menolak tombol gamepad
        c = m.config!; c.capturingKey = 161; m.config = c
        XCTAssertTrue(m.keyDown(1004)); XCTAssertEqual(m.config?.capturingKey, 161); XCTAssertEqual(InputMap.keyCode(m.settings, id: 161), 6)
        XCTAssertTrue(m.keyDown(53)); XCTAssertNil(m.config?.capturingKey)            // Esc membatalkan
    }
}

extension ConfigAuditTests {
    /// Opsi 78/79: tooltip tombol bawah Config tampil hanya bila "Display tooltips" menyala.
    func testTooltipsFollowConfigOption() throws {
        let m = try model(); defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        let a = PlayerTestEnv.assets
        m.config = ConfigScreenState()
        let w = try XCTUnwrap(ConfigUI.chromeWidgets(assets: a).first { !$0.help.isEmpty })
        m.pointer = CGPoint(x: w.rect.midX, y: w.rect.midY)
        m.settings.tooltips = true; XCTAssertNotNil(m.tooltipTarget())
        m.settings.tooltips = false; XCTAssertNil(m.tooltipTarget())
    }
}
