import XCTest
@testable import CintaiAkuReader

/// Majikoi S (NeXAS 2012): tata letak skrip dua-seksi. Dilewati bila folder game S tidak ada di `~/Majikoi S/`.
final class MajikoiSLayoutTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(CintaiAkuReaderTests.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    static let dir = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Majikoi S/Majikoi! Love Me Seriously! S no english")

    /// Seksi awal (`u32 c1` + c1 pasang) lalu seksi kode utama berformat klasik, string, nama, tabel nama kedua kecil, entri. Dulu parser menolak dengan "data rusak".
    func testMajikoiSScriptsParseWithTwoSectionLayout() throws {
        let pac = Self.dir.appendingPathComponent("Script.pac")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: pac.path), "folder Majikoi S tidak ada")
        let lib = CintaiAkuReaderLibrary(); try lib.open(path: pac)
        var failed: [String] = []
        for n in lib.list() { do { _ = try ScriptFile(data: try lib.read(n)) } catch { failed.append("\(n): \(error)") } }
        if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_S"] != nil { print("PROBE S gagal \(failed.count)/\(lib.list().count):", failed.prefix(12)) }
        XCTAssertEqual(lib.list().count, 264)
        XCTAssertEqual(failed.count, 1, "hanya __global.bin (16 byte) yang belum terbaca: \(failed.prefix(10))")
        XCTAssertTrue(failed.first?.hasPrefix("__global.bin") ?? false)
        let f = try ScriptFile(data: try lib.read("a1_0607_0.bin"))
        XCTAssertEqual(f.preludeSlotCount, 4563)
        XCTAssertEqual(f.slotCount, 280720)
        XCTAssertEqual(f.rawStrings.count, 450)
        XCTAssertEqual(f.entries.map(\.id), [0, 514])
        XCTAssertEqual(Array(f.names.prefix(3)), ["SC", "SC[1]", "SC[2]"])
        XCTAssertTrue(f.trailer.isEmpty)
        let g = try ScriptFile(data: try lib.read("a1_0608_2.bin"))
        XCTAssertEqual(g.entries.map(\.id), [0, 11, 12, 13, 10, 99, 15])
        XCTAssertEqual(g.trailer.count, 155207)
    }

    /// Patch Inggris (`Update3.pac` menimpa skrip): semua skrip hasil tumpukan juga harus terbaca.
    func testPatchedScriptsParse() throws {
        let folder = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Majikoi S/Majikoi! Love Me Seriously! S")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: folder.appendingPathComponent("Update3.pac").path), "folder S + patch tidak ada")
        let lib = try CintaiAkuReaderLibrary.openFolderEngineOrder(folder, patches: ["Update4", "Update3", "Update2"])
        var failed: [String] = []
        for n in lib.list() where n.lowercased().hasSuffix(".bin") { do { _ = try ScriptFile(data: try lib.read(n)) } catch { failed.append("\(n): \(error)") } }
        if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_S"] != nil { print("PROBE S patched gagal \(failed.count):", failed.prefix(8)) }
        XCTAssertEqual(failed.count, 1, "hanya __global.bin: \(failed.prefix(5))")
    }

    /// Env CINTAIAKUREADER_PROBE_STRAILER="skrip" → ukuran dan awal ekor (fungsi pengguna) skrip S.
    func testTrailerProbe() throws {
        guard let name = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_STRAILER"] else { throw XCTSkip("probe") }
        let pac = Self.dir.appendingPathComponent("Script.pac")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: pac.path), "folder Majikoi S tidak ada")
        let lib = CintaiAkuReaderLibrary(); try lib.open(path: pac)
        let f = try ScriptFile(data: try lib.read(name))
        print("PROBE TRAILER", name, "ekor=\(f.trailer.count) slot=\(f.slotCount) prelude=\(f.preludeSlotCount) entri=\(f.entries.map(\.id)) nama=\(f.names.count)")
        print("PROBE TRAILERHEX", f.trailer.prefix(96).map { String(format: "%02x", $0) }.joined(separator: " "))
    }

    final class NullHost: ScriptHost {
        var calls = 0, byFunc: [Int: Int] = [:]
        func call(function: Int, args: [Int32], flags: [Int32], interpreter: ScriptInterpreter) -> ScriptHostResult {
            calls += 1; byFunc[function, default: 0] += 1; return ScriptHostResult()
        }
    }

    /// Opcode 61–66 Majikoi S: tiap entri tiap skrip bisa dijalankan tanpa lompatan tak terselesaikan / tumpukan kurang / pc keluar jangkauan.
    func testMajikoiSEntriesRunWithoutVMFaults() throws {
        let pac = Self.dir.appendingPathComponent("Script.pac")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: pac.path), "folder Majikoi S tidak ada")
        let lib = CintaiAkuReaderLibrary(); try lib.open(path: pac)
        var reasons: [String: Int] = [:], bad: [String] = [], entries = 0
        for n in lib.list() {
            guard let f = try? ScriptFile(data: try lib.read(n)) else { continue }
            let code = f.instructions()
            for e in f.entries {
                let vm = ScriptInterpreter(script: f, code: code)
                guard vm.enter(entryId: e.id) else { continue }
                entries += 1
                let r = vm.run(host: NullHost(), maxSteps: 300_000)
                let key: String
                switch r { case .end: key = "end"; case .stepLimit: key = "stepLimit"; case .yielded: key = "yielded"
                case .unresolvedJump: key = "unresolvedJump"; case .stackUnderflow: key = "stackUnderflow"; case .pcOutOfRange: key = "pcOutOfRange"
                default: key = "other" }
                reasons[key, default: 0] += 1
                if ["unresolvedJump", "stackUnderflow", "pcOutOfRange", "other"].contains(key), bad.count < 8 { bad.append("\(n)#\(e.id): \(r)") }
            }
        }
        if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_S"] != nil { print("PROBE S run entries", entries, reasons, bad) }
        XCTAssertTrue(bad.isEmpty, "kegagalan VM: \(bad)")
    }

    /// Env CINTAIAKUREADER_PROBE_SCALLS="b1_1122_2.bin:0:150" → cetak 150 panggilan fungsi pertama (string diselesaikan dari pool); host mengembalikan 0.
    func testProbeCallSequence() throws {
        guard let spec = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_SCALLS"] else { throw XCTSkip("probe") }
        let p = spec.split(separator: ":").map(String.init)
        let lib = CintaiAkuReaderLibrary(); try lib.open(path: Self.dir.appendingPathComponent("Script.pac"))
        let f = try ScriptFile(data: try lib.read(p[0]))
        final class Rec: ScriptHost {
            let f: ScriptFile; var n = 0; let limit: Int
            init(_ f: ScriptFile, _ l: Int) { self.f = f; limit = l }
            func call(function: Int, args: [Int32], flags: [Int32], interpreter: ScriptInterpreter) -> ScriptHostResult {
                n += 1
                let a = zip(args, flags).map { (v, fl) -> String in if fl == 1, let t = interpreter.string(handle: v) { return "\"\(t.prefix(40))\"" }; return String(v) }
                print("PROBE scall #\(n) pc=\(interpreter.pc) f=0x\(String(function, radix: 16)) (\(a.joined(separator: ", ")))")
                if n >= limit { return ScriptHostResult(abort: "limit") }
                if function == 0x55, ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_RET55"] != nil { return ScriptHostResult(value: 1) }
                if function == 0x58, let v = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_RET58"].flatMap(Int32.init) { return ScriptHostResult(value: v) }
                return ScriptHostResult()
            }
        }
        let vm = ScriptInterpreter(script: f)
        XCTAssertTrue(vm.enter(entryId: Int32(p[1]) ?? 0))
        print("PROBE scall stop:", vm.run(host: Rec(f, Int(p[2]) ?? 100), maxSteps: 2_000_000))
    }

    /// Tata letak klasik Majikoi 1 tidak berubah (`preludeSlotCount == 0`).
    func testClassicLayoutHasNoPrelude() {
        for f in ScriptFileTests.scripts.values { XCTAssertEqual(f.preludeSlotCount, 0) }
    }
}
