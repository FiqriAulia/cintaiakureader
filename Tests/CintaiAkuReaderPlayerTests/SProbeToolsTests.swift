import XCTest
import CoreGraphics
@testable import CintaiAkuReaderPlayer
@testable import CintaiAkuReader

// Probe dan alat uji untuk melanjutkan edisi S (semua dilewati tanpa env var; tidak memuat dialog game). Penjelasan dan urutan kerja: docs/panduan-melanjutkan.md.
//   CINTAIAKUREADER_SSAVE_SCRIPT=<skrip> CINTAIAKUREADER_SSAVE_K=<n>        testMessageK        : nama, suara, teks, pc, hitungan panggilan pesan ke-n sebuah skrip (stdout)
//   CINTAIAKUREADER_SSAVE=1                                       testMessageTrace    : jejak pesan skrip prolog → trace.tsv
//   CINTAIAKUREADER_FX=<sites.json> CINTAIAKUREADER_FX_OUT=<hasil.json>     SProbeFXSites        : titik awal adegan + jumlah klik sampai tiap panggilan efek (masukan tools/save_s.py fx-saves)
//   CINTAIAKUREADER_FXR="skrip:fn:nth:out.png"                    SProbeFXRender      : render adegan mesin kita sesudah panggilan efek tertentu
//   CINTAIAKUREADER_SBOOT=1                                       SProbeBoot         : audio dan film yang diminta saat boot (logo → peringatan → judul)
//   CINTAIAKUREADER_SAVE_DIR=<folder Save asli>                   OriginalSlotSamples : tiap Save%03d.dat harus bisa dibaca dan dimainkan ulang sampai labelnya

/// Jejak pesan skrip (lihat daftar env di atas).
@MainActor final class SProbeMessages: XCTestCase {
    func testMessageTrace() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["CINTAIAKUREADER_SSAVE"] != nil, "probe")
        let a = try GameAssets(folder: STestEnv.folder)
        let e = PlayerEngine(assets: a, audio: NullAudio(), random: LCGRandom(seed: 1))
        e.realtime = false
        XCTAssertTrue(e.start(script: "A1_0500_0.bin", entry: 0)); e.resume()
        var out: [String] = [], k = 0, last = ""
        for _ in 0..<400000 {
            e.advance(frames: 1)
            if e.status == .waitingClick, let m = e.scene.message {
                let t = m.displayText.replacingOccurrences(of: "\n", with: " ")
                if t != last { last = t; k += 1; out.append("\(k)\tpc=\(e.ctx!.vm.pc)\tcalls=\(e.stats.calls)\t\(t.prefix(60))") }
                if k > 520 { break }
                e.click()
            } else if case .stopped = e.status { break }
            else if e.status == .waitingChoice || e.status == .waitingMenu { break }
        }
        try out.joined(separator: "\n").write(toFile: NSTemporaryDirectory() + "trace.tsv", atomically: true, encoding: .utf8)
        print("PROBE trace lines", out.count, "status", e.status, "→", NSTemporaryDirectory() + "trace.tsv")
    }

    /// env CINTAIAKUREADER_SSAVE_SCRIPT=<skrip> CINTAIAKUREADER_SSAVE_K=<pesan ke-k>: cetak nama, suara, teks mentah, pc dan hitungan panggilan pesan ke-k.
    func testMessageK() throws {
        guard let script = ProcessInfo.processInfo.environment["CINTAIAKUREADER_SSAVE_SCRIPT"], let k = Int(ProcessInfo.processInfo.environment["CINTAIAKUREADER_SSAVE_K"] ?? "") else { throw XCTSkip("probe") }
        let a = try GameAssets(folder: STestEnv.folder)
        let e = PlayerEngine(assets: a, audio: NullAudio(), random: LCGRandom(seed: 1))
        e.realtime = false
        XCTAssertTrue(e.start(script: script, entry: 0)); e.resume()
        var n = 0, last = ""
        for _ in 0..<400000 {
            e.advance(frames: 1)
            if e.status == .waitingClick, let m = e.scene.message {
                if m.displayText != last { last = m.displayText; n += 1 }
                if n == k {
                    print("PROBEK name=\(m.name)|voice=\(m.voice ?? "-")|text=\(m.text.replacingOccurrences(of: "\n", with: "@n"))|pc=\(e.ctx!.vm.pc)|calls=\(e.stats.calls)|bgm=\(e.bgmId ?? -1)|chara=\(m.characterId)")
                    return
                }
                e.click()
            } else if e.status == .waitingChoice || e.status == .waitingMenu { break }
        }
        XCTFail("pesan ke-\(k) tidak tercapai")
    }
}

/// env CINTAIAKUREADER_FX=<json de entrada> CINTAIAKUREADER_FX_OUT=<json keluaran>: untuk tiap lokasi efek, mainkan skrip dan catat pc awal adegan (latar terakhir berganti) dan jumlah klik sampai efek.
@MainActor final class SProbeFXSites: XCTestCase {
    func testFXSites() throws {
        guard let inp = ProcessInfo.processInfo.environment["CINTAIAKUREADER_FX"], let outp = ProcessInfo.processInfo.environment["CINTAIAKUREADER_FX_OUT"] else { throw XCTSkip("probe") }
        let sites = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: inp))) as! [[String: Any]]
        let a = try GameAssets(folder: STestEnv.folder)
        var result: [[String: Any]] = []
        for s in sites {
            let script = s["script"] as! String, fnID = Int(s["fn"] as! String, radix: 16)!, nth = s["nth"] as! Int
            // lokasi panggilan di kode yang DIPAKAI mesin (skrip bertambal Update3 bisa bernomor lain dari ekstrak CLI)
            guard let engCode = a.script(named: script)?.code else { continue }
            var count = 0, idx = -1
            for (i, ins) in engCode.enumerated() where ins.opcode == 7 && ins.function == fnID { if count == nth { idx = i; break }; count += 1 }
            guard idx >= 0 else { print("PROBE FX tak ditemukan", script, fnID, nth); continue }
            var rec: [String: Any] = ["script": script, "idx": idx, "fn": s["fn"] as! String, "nth": nth]
            let entries = a.script(named: script).map { Array($0.file.entries.map { Int32($0.id) }.prefix(8)) } ?? [0]
            for entry in entries {
                let e = PlayerEngine(assets: a, audio: NullAudio(), random: LCGRandom(seed: 1))
                e.realtime = false
                guard e.start(script: script, entry: entry) else { continue }
                e.resume()
                let initialPC = e.ctx?.vm.pc ?? 0
                var markPC = initialPC, prevWait = initialPC, clicksAtMark = 0, waits: [Int] = [], clicks = 0, bgKey = "", reached = false
                for _ in 0..<2_000_000 {
                    e.advance(frames: 1)
                    let pc = e.ctx?.vm.pc ?? 0
                    let key = e.scene.background.map { "\($0)" } ?? ""
                    if key != bgKey { bgKey = key; if pc <= idx { markPC = prevWait; clicksAtMark = clicks } }
                    if pc > idx, !(e.ctx?.vm.inUserFunction ?? false) {
                        reached = true
                        rec["before"] = String((e.scene.message?.displayText ?? "").replacingOccurrences(of: "\n", with: " ").prefix(60))
                        rec["beforeName"] = e.scene.message?.name ?? ""
                        // pesan berikutnya yang tampil sesudah efek
                        var extra = 0
                        for _ in 0..<200_000 {
                            if e.status == .waitingClick { e.click(); extra += 1 }
                            e.advance(frames: 1)
                            if e.status == .waitingClick, let m = e.scene.message, m.displayText.replacingOccurrences(of: "\n", with: " ").prefix(60) != (rec["before"] as! String).prefix(60) {
                                rec["after"] = String(m.displayText.replacingOccurrences(of: "\n", with: " ").prefix(60)); rec["afterName"] = m.name; rec["afterClicks"] = extra; break
                            }
                            if case .stopped = e.status { break }
                        }
                        break
                    }
                    switch e.status {
                    case .waitingClick: prevWait = pc; waits.append(pc); clicks += 1; e.click()
                    case .waitingChoice: if let m = e.choiceMenu, let k = m.slots.keys.sorted().first { e.choose(k) } else { break }
                    case .waitingMenu: e.cancelMenu()
                    case .waitingMovie: e.finishMovie()
                    case .stopped, .ended, .quit: break
                    default: break
                    }
                    if case .stopped = e.status { break }
                    if e.status == .ended { break }
                }
                if reached {
                    let code = e.ctx!.vm.mainCode
                    func last(_ op: UInt32, before pc: Int) -> Int? { var i = min(pc, code.count) - 1; while i >= 0 { if code[i].opcode == op { return Int(code[i].operand) }; i -= 1 }; return nil }
                    func first(_ op: UInt32, from pc: Int) -> Int? { code[pc...].first { $0.opcode == op }.map { Int($0.operand) } }
                    rec["label"] = markPC == initialPC ? first(29, from: initialPC) ?? 0 : last(29, before: markPC) ?? 0
                    rec["line"] = markPC == initialPC ? first(44, from: initialPC) ?? 0 : last(44, before: markPC) ?? 0
                    let nearPC = waits[max(0, waits.count - 3)]
                    rec["nearLabel"] = last(29, before: nearPC) ?? first(29, from: initialPC) ?? 0
                    rec["nearLine"] = last(44, before: nearPC) ?? 0
                    rec["nearClicks"] = min(3, waits.count)
                    rec["entry"] = Int(entry); rec["markPC"] = markPC; rec["initialPC"] = initialPC; rec["clicks"] = clicks - clicksAtMark; rec["totalClicks"] = clicks; break }
            }
            print("PROBE FX", rec)
            result.append(rec)
        }
        try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted]).write(to: URL(fileURLWithPath: outp))
    }
}


/// env CINTAIAKUREADER_FXR="skrip:fn(hex):nth:keluar.png": render adegan mesin kita sesudah efek ke-nth itu dijalankan (pesan berikutnya tampil).
@MainActor final class SProbeFXRender: XCTestCase {
    func testRender() throws {
        guard let spec = ProcessInfo.processInfo.environment["CINTAIAKUREADER_FXR"] else { throw XCTSkip("probe") }
        let p = spec.split(separator: ":").map(String.init)
        let script = p[0], fnID = Int(p[1], radix: 16)!, nth = Int(p[2])!, out = p[3]
        let a = try GameAssets(folder: STestEnv.folder)
        guard let code = a.script(named: script)?.code else { return XCTFail("skrip") }
        var c = 0, idx = -1
        for (i, ins) in code.enumerated() where ins.opcode == 7 && ins.function == fnID { if c == nth { idx = i; break }; c += 1 }
        XCTAssertGreaterThanOrEqual(idx, 0)
        let e = PlayerEngine(assets: a, audio: NullAudio(), random: LCGRandom(seed: 1))
        e.realtime = false
        XCTAssertTrue(e.start(script: script, entry: 0)); e.resume()
        var reached = false, afterMsg = false, last = ""
        for _ in 0..<2_000_000 {
            e.advance(frames: 1)
            if !reached, (e.ctx?.vm.pc ?? 0) > idx { reached = true; last = e.scene.message?.displayText ?? "" }
            if e.status == .waitingClick {
                if reached, (e.scene.message?.displayText ?? "") != last { afterMsg = true; break }
                e.click()
            } else if e.status == .waitingChoice, let m = e.choiceMenu, let k = m.slots.keys.sorted().first { e.choose(k) }
        }
        XCTAssertTrue(afterMsg)
        let img = SceneRenderer.composite(e.scene, assets: a, options: .init(waitIcon: false, toolbar: false))
        let data = try XCTUnwrap(img.flatMap { SaveStore.png($0) })
        try data.write(to: URL(fileURLWithPath: out))
        print("PROBE FXR", script, "pesan:", e.scene.message?.displayText.replacingOccurrences(of: "\n", with: " ") ?? "-", "images:", e.scene.images.count, "sprites:", e.scene.sprites.count)
    }
}


/// env CINTAIAKUREADER_SBOOT=1: catat audio/film saat aplikasi S melakukan boot (logo → peringatan → judul), lewat PlayerModel seperti aplikasi.
@MainActor final class SProbeBoot: XCTestCase {
    func testBootLog() throws {
        guard ProcessInfo.processInfo.environment["CINTAIAKUREADER_SBOOT"] != nil else { throw XCTSkip("probe") }
        let a = try GameAssets(folder: STestEnv.folder)
        let rec = RecordingAudio(loadData: true)
        let m = PlayerModel(assets: a, audio: rec)
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-sboot-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        var t = m.engine.flagTables; t[0x4d, default: [:]][8] = 127; m.engine.setFlagTables(t)      // tanggal lahir sudah diisi
        m.boot()
        var movies: [String] = []
        for step in 0..<1800 {
            m.tick()
            if case .waitingMovie(let n) = m.engine.status { movies.append("\(step):\(n)") }
        }
        print("PROBE SBOOT status", m.engine.status, "movies", movies)
        print("PROBE SBOOT events", rec.events)
        print("PROBE SBOOT missing", rec.missing)
        print("PROBE SBOOT unsupported", m.engine.stats.unsupported.sorted { $0.key < $1.key }.map { String($0.key, radix: 16) + "x\($0.value)" })
        print("PROBE SBOOT byFunction", m.engine.stats.byFunction.sorted { $0.key < $1.key }.map { String($0.key, radix: 16) + "x\($0.value)" }.joined(separator: " "))
    }
}

/// Sampel pengguna: setiap `Save%03d.dat` di `CINTAIAKUREADER_SAVE_DIR` terbaca parser dan dimainkan ulang mesin sampai labelnya (posisi simpanan). Tanpa asersi dialog.
@MainActor final class OriginalSlotSamples: XCTestCase {
    func testEverySampleParsesAndReplays() throws {
        guard let dir = ProcessInfo.processInfo.environment["CINTAIAKUREADER_SAVE_DIR"] else { throw XCTSkip("CINTAIAKUREADER_SAVE_DIR tidak diatur") }
        try XCTSkipUnless(FileManager.default.fileExists(atPath: STestEnv.folder.path), "folder S tidak ada")
        let a = try GameAssets(folder: STestEnv.folder)
        let files = try FileManager.default.contentsOfDirectory(atPath: dir).filter { $0.hasPrefix("Save") && $0.hasSuffix(".dat") && $0 != "Save100.dat" }.sorted()
        XCTAssertFalse(files.isEmpty)
        for f in files {
            let s = try OriginalSaveImport.parseSave(Data(contentsOf: URL(fileURLWithPath: dir).appendingPathComponent(f)))
            let e = PlayerEngine(assets: a, audio: NullAudio(), random: LCGRandom(seed: 1))
            var ok = false
            for entry in Int32(0)...3 where !ok { ok = e.replayToLabel(script: s.script, entry: entry, label: s.label, choices: s.choices) }
            XCTAssertTrue(ok, "\(f): \(s.script) label \(s.label)")
        }
    }
}
