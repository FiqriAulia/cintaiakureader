import XCTest
import CintaiAkuReader
@testable import CintaiAkuReaderPlayer

/// Audit korpus (alat, bukan uji regresi): jalankan SETIAP entri SETIAP script secara headless (klik otomatis, pilihan pertama, menu: batal/layer pertama) dan tulis ringkasan ke `CINTAIAKUREADER_AUDIT=<folder>`.
/// Variabel: `CINTAIAKUREADER_AUDIT_CALLS` (batas panggilan per entri, bawaan 400.000), `CINTAIAKUREADER_AUDIT_ONLY` (awalan nama script).
final class CorpusAuditTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    struct Row { var script: String, entry: Int32, stop: String, calls: Int, messages: Int, unsupported: [Int: Int], cut: Int, missing: [String: Int], stalls: [String], tagsLeft: [Character: Int], unknownReturns: Int }

    func testAuditAllEntries() throws {
        guard let out = ProcessInfo.processInfo.environment["CINTAIAKUREADER_AUDIT"] else { return }
        let env = ProcessInfo.processInfo.environment
        let limit = Int(env["CINTAIAKUREADER_AUDIT_CALLS"] ?? "400000") ?? 400_000
        let only = env["CINTAIAKUREADER_AUDIT_ONLY"]
        let a = PlayerTestEnv.assets
        let dir = URL(fileURLWithPath: out); try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var rows: [Row] = []
        let names = a.library.list().filter { $0.lowercased().hasSuffix(".bin") && (only == nil || $0.lowercased().hasPrefix(only!.lowercased())) }
        let t0 = Date()
        for name in names {
            guard let ls = a.script(named: name) else { continue }
            let entries = ls.file.entries.map(\.id)
            for id in entries {
                a.resetMissedAssets()
                let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = false; e.logLimit = 50
                guard e.start(script: name, entry: id) else { rows.append(Row(script: name, entry: id, stop: "start gagal", calls: 0, messages: 0, unsupported: [:], cut: 0, missing: [:], stalls: [], tagsLeft: [:], unknownReturns: 0)); continue }
                e.resume()
                var guardN = 0
                loop: while guardN < 200_000, e.stats.calls < limit {
                    guardN += 1
                    switch e.status {
                    case .waitingClick: e.click()
                    case .waitingChoice: if let m = e.choiceMenu { e.choose(m.sortedSlots[0]) } else { break loop }
                    case .waitingMenu:
                        if let m = e.layerMenu, m.cancelAllowed { e.cancelMenu() }
                        else if let l = e.scene.images.values.sorted(by: { $0.layer < $1.layer }).first(where: { $0.isButton }) { e.chooseLayer(l.layer) } else { break loop }
                    case .waitingEffect: e.skipEffects()
                    case .waitingScreen: e.closeScreen()
                    case .waitingMovie: e.finishMovie()
                    default: break loop
                    }
                }
                var stop = "\(e.status)"
                if e.stats.calls >= limit { stop = "batas panggilan" } else if guardN >= 200_000 { stop = "batas langkah" }
                let st = e.stats
                rows.append(Row(script: name, entry: id, stop: stop, calls: st.calls, messages: st.messages, unsupported: st.unsupported, cut: st.cut.values.reduce(0, +),
                                missing: a.missedAssets, stalls: e.stalls.prefix(3).map { "CALL \($0.callIndex) 0x\(String($0.function, radix: 16)) \($0.reason)" }, tagsLeft: st.ignoredTags, unknownReturns: st.unknownReturns.values.reduce(0, +)))
            }
            print("AUDIT \(name): \(entries.count) entri, \(Int(Date().timeIntervalSince(t0))) dtk")
        }
        // ringkasan
        var rep = "# Audit korpus\n\nentri dijalankan: \(rows.count) dari \(names.count) script; waktu \(Int(Date().timeIntervalSince(t0))) dtk\n\n"
        var stops: [String: Int] = [:]; for r in rows { stops[r.stop.prefix(60).description, default: 0] += 1 }
        rep += "## Alasan berhenti\n" + stops.sorted { $0.value > $1.value }.map { "- \($0.value)× \($0.key)" }.joined(separator: "\n") + "\n\n"
        var unsup: [Int: Int] = [:]; for r in rows { for (k, v) in r.unsupported { unsup[k, default: 0] += v } }
        rep += "## Fungsi tak didukung (total panggilan)\n" + (unsup.isEmpty ? "(tidak ada)" : unsup.sorted { $0.value > $1.value }.map { "- 0x\(String($0.key, radix: 16)): \($0.value)" }.joined(separator: "\n")) + "\n\n"
        var miss: [String: Int] = [:]; for r in rows { for (k, v) in r.missing { miss[k, default: 0] += v } }
        rep += "## Aset dirujuk tapi tidak ada (\(miss.count) nama)\n" + miss.sorted { $0.value > $1.value }.prefix(200).map { "- \($0.key): \($0.value)" }.joined(separator: "\n") + "\n\n"
        var tags: [Character: Int] = [:]; for r in rows { for (k, v) in r.tagsLeft { tags[k, default: 0] += v } }
        rep += "## Tag teks dibuang (per huruf, total)\n" + tags.sorted { $0.value > $1.value }.map { "- @\($0.key): \($0.value)" }.joined(separator: "\n") + "\n\n"
        let stalled = rows.filter { !$0.stalls.isEmpty }
        rep += "## Entri dengan stall (\(stalled.count))\n" + stalled.prefix(60).map { "- \($0.script) #\($0.entry): \($0.stalls.joined(separator: "; "))" }.joined(separator: "\n") + "\n\n"
        let bad = rows.filter { $0.stop.hasPrefix("stopped") }
        rep += "## Entri berhenti dengan kesalahan (\(bad.count))\n" + bad.prefix(100).map { "- \($0.script) #\($0.entry): \($0.stop)" }.joined(separator: "\n") + "\n"
        try rep.write(to: dir.appendingPathComponent("summary.md"), atomically: true, encoding: .utf8)
        var tsv = "script\tentry\tstop\tcalls\tmessages\tcut\tunknownReturns\tmissing\tunsupported\n"
        for r in rows { tsv += "\(r.script)\t\(r.entry)\t\(r.stop)\t\(r.calls)\t\(r.messages)\t\(r.cut)\t\(r.unknownReturns)\t\(r.missing.keys.sorted().joined(separator: ","))\t\(r.unsupported.keys.sorted().map { String($0, radix: 16) }.joined(separator: ","))\n" }
        try tsv.write(to: dir.appendingPathComponent("entries.tsv"), atomically: true, encoding: .utf8)
        print("AUDIT selesai: \(rows.count) entri")
    }
}
