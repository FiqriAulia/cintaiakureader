import XCTest
@testable import CintaiAkuReader

/// Fase 4a (bagian A): event.dat, system.dat, act_r, skrip hub, dan video — tanpa mengutip cerita.
final class Phase4aTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(CintaiAkuReaderTests.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    static let lib = ScriptCallsTests.lib
    private func script(_ n: String) throws -> ScriptFile { try XCTUnwrap(ScriptFileTests.scripts[n]) }
    private func scriptNamed(_ n: String) throws -> (String, ScriptFile) {
        let loc = try XCTUnwrap(Self.lib.locate(n)); return (loc.entry.name, try XCTUnwrap(ScriptFileTests.scripts[loc.entry.name]))
    }

    /// event.dat: 156 baris; script ada dan id entri ada di tabel entri script itu pada 156/156.
    func testEventDatRowsPointToRealEntries() throws {
        let t = try DatTable(data: try Self.lib.read("event.dat"))
        XCTAssertEqual(t.rows.count, 156)
        var type0 = 0, type1 = 0
        for r in t.rows {
            let (_, f) = try scriptNamed(r[4].stringValue!)
            XCTAssertTrue(f.entries.contains { $0.id == r[5].intValue! }, r[4].stringValue!)
            if r[0].intValue == 0 { type0 += 1 } else { type1 += 1 }
        }
        XCTAssertEqual(type0, 50); XCTAssertEqual(type1, 106)
    }

    /// 0x168(eventIndex, 1, 1): 156 panggilan, nilai a0 tepat 0..155 masing-masing sekali.
    func testMarkEventSeenCoversEveryEventRow() {
        var v: [UInt32] = []
        for cs in ScriptCallsTests.calls.values { for c in cs where c.function == 0x168 {
            XCTAssertEqual([c.args[1].value, c.args[2].value], [1, 1]); v.append(c.args[0].value)
        } }
        XCTAssertEqual(v.sorted(), (0..<156).map(UInt32.init))
    }

    func testSystemDatRecognisedColumns() throws {
        let r = try DatTable(data: try Self.lib.read("system.dat")).rows[0]
        XCTAssertEqual(r.count, 498)
        XCTAssertEqual([r[11].intValue, r[12].intValue], [800, 600])
        XCTAssertEqual(r[13].stringValue, "MotoyaLMaruM"); XCTAssertEqual(r[3].stringValue, "Ver0.9.0e")
        XCTAssertEqual([65, 67].map { r[$0].stringValue }, ["System.bin", "System.bin"])
        XCTAssertEqual([64, 66, 68, 70].map { r[$0].intValue }, [0, 0, 0, 0])   // diduga id entri awal; semua ada
        XCTAssertEqual(r[71].stringValue, "ReplayMode.bin"); XCTAssertEqual(r[72].stringValue, "EventMode.bin")
        XCTAssertEqual((73...80).map { r[$0].stringValue }, ["Update", "Update2", "Update3", "Update4", "Update5", "Voice2", "Voice3", "Voice4"])
        for i in [65, 67, 69, 71, 72] {
            let (_, f) = try scriptNamed(r[i].stringValue!)
            XCTAssertTrue(f.entries.contains { $0.id == 0 }, r[i].stringValue!)   // entri 0 ada di semua script slot
        }
        XCTAssertEqual(try scriptNamed(r[69].stringValue!).0, ScriptFileTests.scripts.keys.first { $0.lowercased().hasPrefix("act_r_") })
    }

    /// Urutan arsip di CintaiAkuReaderLibrary.openFolder vs daftar di system.dat: Voice2..4 sesudah Voice dan berurutan; Update* tidak ada di folder ini.
    func testArchiveOrderVersusSystemDat() {
        let names = Self.lib.archives.map { $0.url.lastPathComponent }
        XCTAssertEqual(names.filter { $0.hasPrefix("Update") }, [])
        let i = ["Voice.pac", "Voice2.pac", "Voice3.pac", "Voice4.pac"].map { names.firstIndex(of: $0)! }
        XCTAssertEqual(i, i.sorted())
    }

    /// act_r: 107 entri = entri 0 (pembuka) + 106 segmen; tiap segmen berakhir gotoScript(System.bin, 15).
    func testActRStructure() throws {
        let name = try XCTUnwrap(ScriptFileTests.scripts.keys.first { $0.lowercased().hasPrefix("act_r_") })
        let f = try script(name)
        XCTAssertEqual(f.entries.count, 107)
        let cs = Self.calls(for: name)
        let gotos = cs.filter { $0.function == 0x16a }
        XCTAssertEqual(gotos.count, 106)
        for g in gotos { XCTAssertEqual(f.string(Int(g.args[0].value)), "System.bin"); XCTAssertEqual(g.args[1].value, 15) }
        // setiap segmen (id != 0) punya tepat satu gotoScript sebagai panggilan terakhir
        var lastCallOfEntry: [Int32: ScriptCall] = [:]
        for c in cs { if let id = f.entryId(atSlot: c.slot) { lastCallOfEntry[id] = c } }
        XCTAssertEqual(lastCallOfEntry.filter { $0.key != 0 }.values.filter { $0.function == 0x16a }.count, 106)
        XCTAssertEqual(cs.filter { $0.function == 0x168 }.count, 106)
    }

    /// Skrip hub linear: act_u hanya berisi opcode 29/44 di luar panggilan; lompatan ke CharSelect.bin (21) dan System.bin (2).
    func testActUIsLinearHubScript() throws {
        let name = try XCTUnwrap(ScriptFileTests.scripts.keys.first { $0.lowercased().hasPrefix("act_u_") })
        let f = try script(name); let cs = Self.calls(for: name)
        let callSlots = Set(cs.map(\.slot))
        for i in ScriptFile.commonPrefixSlots..<f.slotCount where !callSlots.contains(i) {
            XCTAssertTrue([0, 5, 7, 27, 28, 29, 44].contains(f.slot(i).tag), "slot \(i) tag \(f.slot(i).tag)")
        }
        var targets: [String: Int] = [:]
        for c in cs where c.function == 0x16a { targets[f.string(Int(c.args[0].value)), default: 0] += 1 }
        XCTAssertEqual(targets, ["CharSelect.bin": 21, "System.bin": 2])
        XCTAssertEqual(f.entries.count, 23)
    }

    func testEventModeAndReplayModeAreDispatchTables() throws {
        let em = try script("eventmode.bin"), rm = try script("replaymode.bin")
        XCTAssertEqual(em.entries.count, 156)
        XCTAssertEqual(Self.calls(for: "eventmode.bin").map(\.function), Array(repeating: 0x16b, count: 156))
        XCTAssertEqual(rm.entries.count, 20)
        let targets = Self.calls(for: "replaymode.bin").map { rm.string(Int($0.args[0].value)) + "#\($0.args[1].value)" }
        XCTAssertEqual(targets, (0..<20).map { "ReplaySeen.bin#\($0)" })
    }

    func testMovieHeaders() throws {
        let dir = CintaiAkuReaderTests.gameDir.appendingPathComponent("Movie")
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".mpg") }
        XCTAssertEqual(files.count, 7)
        for n in files {
            let h = try FileHandle(forReadingFrom: dir.appendingPathComponent(n))
            let head = try XCTUnwrap(try h.read(upToCount: 1 << 20)); try h.close()
            let m = try XCTUnwrap(MovieProbe(prefix: head), n)
            XCTAssertEqual(m.container, .mpeg1SystemStream); XCTAssertEqual([m.width, m.height], [800, 600])
            XCTAssertFalse(m.hasMPEG2VideoExtension); XCTAssertEqual(m.streamIds, [0xC0, 0xE0])
        }
    }

    private static func calls(for name: String) -> [ScriptCall] { ScriptCallsTests.calls[name]! }
}
