import XCTest
import CintaiAkuReader
@testable import CintaiAkuReaderPlayer

/// Audit kelas-bug (alat, bukan uji regresi): jalankan setiap entri setiap script secara headless dan periksa keadaan di tiap klik terhadap kelas bug yang pernah diperbaiki
/// (sprite ganda satu karakter di layar, getar menempel, tombol transparan bisa diklik, sprite terparkir di luar layar yang masih terdaftar, …). Aktif hanya bila `CINTAIAKUREADER_BUGAUDIT=<berkas keluaran>`.
/// Variabel: `CINTAIAKUREADER_BUGAUDIT_CALLS` (batas panggilan per entri, bawaan 20.000), `CINTAIAKUREADER_AUDIT_ONLY` (awalan nama script), `CINTAIAKUREADER_BUGAUDIT_PICK` (`first`/`last` pilihan).
final class BugClassAuditTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testBugClassAudit() throws {
        guard let outPath = ProcessInfo.processInfo.environment["CINTAIAKUREADER_BUGAUDIT"] else { return }
        let env = ProcessInfo.processInfo.environment
        let limit = Int(env["CINTAIAKUREADER_BUGAUDIT_CALLS"] ?? "20000") ?? 20_000
        let only = env["CINTAIAKUREADER_AUDIT_ONLY"]
        let pickLast = env["CINTAIAKUREADER_BUGAUDIT_PICK"] == "last"
        let a = PlayerTestEnv.assets
        let table = a.resolver.tables.standPos
        func physicalX(_ s: SpriteState) -> Double? {
            guard s.layer >= 0, s.layer < table.count else { return nil }
            return Double(table[s.layer].x) + Double(s.offsetX) + s.slideDX
        }
        func charKey(_ s: SpriteState) -> String? {
            guard let spm = s.spm ?? s.png else { return nil }
            let p = spm.split(separator: "_")
            return p.count >= 2 ? "\(p[0])_\(p[1])" : nil
        }
        struct Finding { var kind: String; var script: String; var entry: Int32; var detail: String }
        var findings: [Finding] = []
        var seen = Set<String>()
        func add(_ kind: String, _ script: String, _ entry: Int32, _ key: String, _ detail: String) {
            let k = "\(kind)|\(script)|\(entry)|\(key)"
            if seen.insert(k).inserted { findings.append(Finding(kind: kind, script: script, entry: entry, detail: detail)) }
        }
        let names = a.library.list().filter { $0.lowercased().hasSuffix(".bin") && (only == nil || $0.lowercased().hasPrefix(only!.lowercased())) }
        let t0 = Date()
        for name in names {
            guard let ls = a.script(named: name) else { continue }
            for id in ls.file.entries.map(\.id) {
                let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = false; e.logLimit = 10
                guard e.start(script: name, entry: id) else { continue }
                e.resume()
                var guardN = 0
                func inspect() {
                    guard let m = e.scene.message else { return }
                    let txt = String(m.text.prefix(48)).replacingOccurrences(of: "\n", with: " ")
                    // D1: dua sprite karakter yang sama sama-sama tampak di layar
                    var byChar: [String: [SpriteState]] = [:]
                    for sp in e.scene.sprites.values where sp.alpha > 0.5 { if let k = charKey(sp), let x = physicalX(sp), x >= 0, x <= 800 { byChar[k, default: []].append(sp) } }
                    for (k, v) in byChar where v.count > 1 {
                        add("sprite-ganda", name, id, k + v.map { String($0.layer) }.sorted().joined(separator: ","), "\(k) di layer \(v.map { $0.layer }.sorted()) — pesan: \"\(txt)\"")
                    }
                    // D6: getar menempel pada sprite tanpa efek getar berjalan
                    for sp in e.scene.sprites.values where (abs(sp.shakeDX) > 0.01 || abs(sp.shakeDY) > 0.01) {
                        add("getar-menempel", name, id, "\(sp.layer)", "layer \(sp.layer) \(charKey(sp) ?? "?") shake=(\(sp.shakeDX),\(sp.shakeDY)) — \"\(txt)\"")
                    }
                    // D13: sprite terdaftar tetapi fisiknya di luar layar padahal pembicara = karakternya (wajah-saja disengaja, hanya dicatat)
                    // D14: jumlah sprite tampak > 4
                    let onStage = e.scene.sprites.values.filter { $0.alpha > 0.5 && (physicalX($0).map { $0 >= -50 && $0 <= 850 } ?? false) }
                    if onStage.count > 4 { add("banyak-sprite", name, id, "\(onStage.count)", "\(onStage.count) sprite tampak: \(onStage.map { "L\($0.layer):\(charKey($0) ?? "?")" }.sorted().joined(separator: " ")) — \"\(txt)\"") }
                }
                loop: while guardN < 100_000, e.stats.calls < limit {
                    guardN += 1
                    switch e.status {
                    case .waitingClick: inspect(); e.click()
                    case .waitingChoice: if let m = e.choiceMenu { e.choose(pickLast ? m.sortedSlots.last! : m.sortedSlots[0]) } else { break loop }
                    case .waitingMenu:
                        // D4: tombol layer menu yang tak terlihat tetapi bisa diklik
                        for im in e.scene.images.values where im.isButton && im.alpha < 0.05 { add("tombol-transparan", name, id, "\(im.file)#\(im.layer)", "\(im.file) layer \(im.layer) alfa \(im.alpha)") }
                        if let m = e.layerMenu, m.cancelAllowed { e.cancelMenu() }
                        else if let l = e.scene.images.values.sorted(by: { $0.layer < $1.layer }).first(where: { $0.isButton }) { e.chooseLayer(l.layer) } else { break loop }
                    case .waitingEffect: e.skipEffects()
                    case .waitingScreen: e.closeScreen()
                    case .waitingMovie: e.finishMovie()
                    default: break loop
                    }
                }
            }
            print("BUGAUDIT \(name): \(findings.count) temuan, \(Int(Date().timeIntervalSince(t0))) dtk")
        }
        var rep = "kind\tscript\tentry\tdetail\n"
        for f in findings.sorted(by: { ($0.kind, $0.script, $0.entry) < ($1.kind, $1.script, $1.entry) }) { rep += "\(f.kind)\t\(f.script)\t\(f.entry)\t\(f.detail)\n" }
        try rep.write(to: URL(fileURLWithPath: outPath), atomically: true, encoding: .utf8)
        print("BUGAUDIT selesai: \(findings.count) temuan")
    }
}
