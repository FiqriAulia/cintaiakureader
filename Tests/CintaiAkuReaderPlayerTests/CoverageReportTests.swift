import XCTest
import CintaiAkuReader
@testable import CintaiAkuReaderPlayer

/// Coverage terjemahan fungsi skrip → Swift: untuk tiap game, semua panggilan fungsi di seluruh skrip dikelompokkan menurut status dukungan player.
/// Env `CINTAIAKUREADER_COVERAGE_OUT=<berkas.json>` (+ `CINTAIAKUREADER_GAME_DIR` untuk game pertama, `CINTAIAKUREADER_GAME_S_DIR` untuk edisi S; yang tak ada dilewati).
/// Keluaran hanya nomor fungsi, jumlah panggilan, dan status — tanpa isi game. Grafik dibuat `scripts/make-coverage.py`.
final class CoverageReportTests: XCTestCase {
    static func code(_ s: FunctionSupport) -> String {
        switch s { case .verified: return "V"; case .approximated: return "K"; case .noop: return "N"; case .cut: return "C"; case .unsupported: return "U" }
    }
    func testWriteCoverage() throws {
        guard let out = ProcessInfo.processInfo.environment["CINTAIAKUREADER_COVERAGE_OUT"] else { throw XCTSkip("CINTAIAKUREADER_COVERAGE_OUT tidak diatur") }
        let env = ProcessInfo.processInfo.environment
        let dirs: [(String, String?)] = [("g1", env["CINTAIAKUREADER_GAME_DIR"]), ("s", env["CINTAIAKUREADER_GAME_S_DIR"])]
        var result: [String: Any] = [:]
        for (tag, path) in dirs {
            guard let path, FileManager.default.fileExists(atPath: path) else { continue }
            let a = try GameAssets(folder: URL(fileURLWithPath: path))
            var count: [Int: Int] = [:], scripts = 0
            for n in a.library.list() where n.lowercased().hasSuffix(".bin") {
                guard let s = a.script(named: n) else { continue }
                scripts += 1
                for ins in s.code where ins.opcode == 7 { let f = ins.function; if f & 0x8000 == 0 { count[f, default: 0] += 1 } }
            }
            // Edisi S memakai ruang id fungsi dan penyalur sendiri (`callS`), BUKAN tabel `PlayerFunctions` (tabel itu untuk game pertama): klasifikasi lewat pemanggilan nyata pada mesin baru —
            // ada `stats.unsupported` sesudah panggilan = belum diterjemahkan ("U"); selain itu diterjemahkan ("S"; status verifikasi per fungsi tidak dilacak untuk S).
            func classify(_ f: Int) -> String {
                guard tag == "s" else { return Self.code(PlayerFunctions.support(f)) }
                guard let sys = a.script(named: "system.bin") else { return "U" }
                let e = PlayerEngine(assets: a, audio: NullAudio(), random: LCGRandom(seed: 1))
                let vm = ScriptInterpreter(script: sys.file, code: sys.code)
                _ = e.call(function: f, args: [Int32](repeating: 0, count: 12), flags: [Int32](repeating: 0, count: 12), interpreter: vm)
                return e.stats.unsupported.values.reduce(0, +) > 0 ? "U" : "S"
            }
            let rows = count.sorted { $0.key < $1.key }.map { f, n in [f, n, classify(f)] as [Any] }
            result[tag] = ["scripts": scripts, "functions": rows]
        }
        XCTAssertFalse(result.isEmpty, "tidak ada folder game yang bisa dibaca")
        let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: URL(fileURLWithPath: out))
    }
}

