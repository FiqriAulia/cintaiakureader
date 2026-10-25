import XCTest
import CintaiAkuReader
@testable import CintaiAkuReaderPlayer

/// Audit kelas-bug (alat, bukan uji regresi): jalankan tiap entri tiap script DUA kali — mode instan (`realtime = false`, keadaan akhir tiap efek) dan mode realtime (efek berjalan menurut waktu, 80 frame
/// tenang sebelum tiap klik) — lalu bandingkan sprite yang tampak di tiap pesan. Beda = tween/penghapusan yang tertinggal memengaruhi sprite lain (kelas bug Kazuko hilang, geser −400 Mayo).
/// Aktif hanya bila `CINTAIAKUREADER_SPRITEAUDIT=<berkas keluaran>`; `CINTAIAKUREADER_AUDIT_ONLY` = awalan nama script; `CINTAIAKUREADER_SPRITEAUDIT_MSGS` = batas pesan per entri (bawaan 600).
final class SpriteSettleAuditTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testSpriteSettleAudit() throws {
        guard let outPath = ProcessInfo.processInfo.environment["CINTAIAKUREADER_SPRITEAUDIT"] else { return }
        let env = ProcessInfo.processInfo.environment
        let only = env["CINTAIAKUREADER_AUDIT_ONLY"]
        let maxMsgs = Int(env["CINTAIAKUREADER_SPRITEAUDIT_MSGS"] ?? "600") ?? 600
        let settle = Int(env["CINTAIAKUREADER_SPRITEAUDIT_SETTLE"] ?? "80") ?? 80
        // `CINTAIAKUREADER_SPRITEAUDIT_ENTRIES=<tsv keluaran audit sebelumnya>`: hanya entri yang tercantum (periksa ulang dengan waktu tenang lebih lama)
        var wanted: Set<String>? = nil
        if let f = env["CINTAIAKUREADER_SPRITEAUDIT_ENTRIES"], let t = try? String(contentsOfFile: f, encoding: .utf8) {
            wanted = Set(t.split(separator: "\n").dropFirst().compactMap { l in let c = l.split(separator: "\t", omittingEmptySubsequences: false); return c.count > 1 ? "\(c[0])|\(c[1])" : nil })
        }
        let a = PlayerTestEnv.assets
        func sig(_ e: PlayerEngine) -> [Int: String] {
            var d: [Int: String] = [:]
            for (l, s) in e.scene.sprites where l < 1000 && s.alpha > 0.5 {
                d[l] = "\((s.spm ?? s.png ?? "?").replacingOccurrences(of: ".spm", with: "").replacingOccurrences(of: ".png", with: ""))@\(s.offsetX),\(s.offsetY)"
            }
            return d
        }
        func run(_ name: String, _ id: Int32, realtime: Bool) -> [(text: String, sprites: [Int: String])] {
            let e = PlayerEngine(assets: a, audio: NullAudio(), random: LCGRandom(seed: 1)); e.realtime = realtime; e.logLimit = 10
            guard e.start(script: name, entry: id) else { return [] }
            e.resume()
            var out: [(String, [Int: String])] = []
            var n = 0, waited = 0
            while n < 200_000, out.count < maxMsgs {
                n += 1
                switch e.status {
                case .waitingClick:
                    if realtime { for _ in 0..<settle { e.advance(frames: 1) } }
                    if let m = e.scene.message { out.append((String(m.text.prefix(40)), sig(e))) }
                    e.click(); waited = 0
                case .waitingChoice: if let m = e.choiceMenu { e.choose(m.sortedSlots[0]) } else { return out }
                case .waitingMenu: return out
                case .waitingEffect:
                    if realtime { e.advance(frames: 1); waited += 1; if waited > 900 { e.skipEffects(); waited = 0 } } else { e.skipEffects() }
                case .waitingScreen: e.closeScreen()
                case .waitingMovie: e.finishMovie()
                case .ready: e.resume()
                default: if realtime { e.advance(frames: 1); waited += 1; if waited > 900 { return out } } else { return out }
                }
            }
            return out
        }
        var rep = "script\tentry\tmsg#\tpesan\tselisih (L=layer: instan | realtime)\n"
        var total = 0
        let t0 = Date()
        let names = a.library.list().filter { $0.lowercased().hasPrefix("act_") && $0.lowercased().hasSuffix(".bin") && (only == nil || $0.lowercased().hasPrefix(only!.lowercased())) }
        for name in names {
            guard let ls = a.script(named: name) else { continue }
            for id in ls.file.entries.map(\.id) {
                if let w = wanted, !w.contains("\(name)|\(id)") { continue }
                let i = run(name, id, realtime: false), r = run(name, id, realtime: true)
                var seen = Set<String>()
                var j = 0
                for k in 0..<r.count {
                    // sejajarkan menurut teks (mode instan melewati/menggabungkan beberapa pesan `@k`/`@a`): cari pesan yang sama dalam 8 pesan ke depan
                    guard let m = (j..<min(i.count, j + 8)).first(where: { i[$0].text == r[k].text }) else { continue }
                    j = m + 1
                    var diffs: [String] = []
                    for l in Set(i[m].sprites.keys).union(r[k].sprites.keys).sorted() where i[m].sprites[l] != r[k].sprites[l] {
                        diffs.append("L\(l): \(i[m].sprites[l] ?? "-") | \(r[k].sprites[l] ?? "-")")
                    }
                    if !diffs.isEmpty, seen.insert(diffs.joined()).inserted { total += 1; rep += "\(name)\t\(id)\t\(k)\t\(r[k].text.replacingOccurrences(of: "\n", with: " "))\t\(diffs.joined(separator: "; "))\n" }
                }
            }
            print("SPRITEAUDIT \(name): \(total) selisih, \(Int(Date().timeIntervalSince(t0))) dtk")
        }
        try rep.write(toFile: outPath, atomically: true, encoding: .utf8)
        print("SPRITEAUDIT selesai: \(total) selisih → \(outPath)")
    }
}
