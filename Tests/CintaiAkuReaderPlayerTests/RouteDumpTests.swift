import XCTest
import AVFoundation
import CintaiAkuReader
@testable import CintaiAkuReaderPlayer

/// Alat analisis (bukan uji regresi): jalankan rute Start dalam mode AUTO berjam game 60 fps dan tulis log CALL, kejadian suara, dan pilihan ke folder `CINTAIAKUREADER_ROUTE`.
/// Variabel: `CINTAIAKUREADER_ROUTE=<folder>`, `CINTAIAKUREADER_CHOICES=0,1,…` (pilihan per menu 0xa9, bawaan 0), `CINTAIAKUREADER_SECONDS` (bawaan 600), `CINTAIAKUREADER_READ=<read.json>` (opsional).
final class RouteDumpTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    /// Mencatat acara suara dengan waktu game.
    final class TimedAudio: AudioSink {
        var events: [(frame: Int, kind: String, name: String)] = []
        var frame: () -> Int = { 0 }
        func playBGM(name: String, load: () -> Data?) { events.append((frame(), "bgm", name)) }
        func stopBGM() { events.append((frame(), "stopBGM", "")) }
        func playSE(name: String, volume: Float, load: () -> Data?) { events.append((frame(), "se", name)) }
        func playVoice(name: String, load: () -> Data?) { events.append((frame(), "voice", name)) }
        func stopVoice() { events.append((frame(), "stopVoice", "")) }
    }

    func testDumpRoute() throws {
        guard let out = ProcessInfo.processInfo.environment["CINTAIAKUREADER_ROUTE"] else { return }
        let env = ProcessInfo.processInfo.environment
        let dir = URL(fileURLWithPath: out); try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let choices = (env["CINTAIAKUREADER_CHOICES"] ?? "").split(separator: ",").compactMap { Int($0) }
        let maxFrames = (Int(env["CINTAIAKUREADER_SECONDS"] ?? "600") ?? 600) * 60
        let a = PlayerTestEnv.assets
        let audio = TimedAudio()
        let e = PlayerEngine(assets: a, audio: audio); e.realtime = true; e.logLimit = 10_000_000
        audio.frame = { e.frameCount }
        if let p = env["CINTAIAKUREADER_READ"], let d = try? Data(contentsOf: URL(fileURLWithPath: p)), let ks = try? JSONDecoder().decode([String].self, from: d) { e.setReadKeys(Set(ks)) }
        e.boot()
        for _ in 0..<3000 where e.status != .waitingMenu { if e.status == .waitingEffect { e.skipEffects() } else if e.status == .waitingClick { e.click() } else { break } }
        e.chooseLayer(14)
        e.frameCount = 0; let startCalls = e.stats.calls
        e.autoMode = true
        var frameOf: [Int: Int] = [:], seen = 0, chosen: [String] = [], ci = 0
        var msgs = "callIdx\tframe\tspeaker\tvoice\ttext\n", lastMsgKey = ""
        var f = 0
        while f < maxFrames, ![.ended, .quit].contains(e.status) {
            if e.status == .waitingChoice, let m = e.choiceMenu {
                let slots = m.sortedSlots; let pick = ci < choices.count ? choices[ci] : 0; ci += 1
                chosen.append("\(e.stats.calls)\t\(slots)\t\(pick)\t\(m.slots.sorted { $0.key < $1.key }.map { $0.value }.joined(separator: " | "))")
                e.choose(slots.indices.contains(pick) ? slots[pick] : slots[0])
            }
            if e.status == .waitingMenu || { if case .stopped = e.status { return true }; return false }() { break }
            e.advance(frames: 1); f += 1
            while seen < e.log.count { frameOf[e.log[seen].index] = e.frameCount; seen += 1 }
            if let m = e.scene.message { let k = "\(e.stats.messages)|\(m.name)|\(m.text)"; if k != lastMsgKey { lastMsgKey = k; msgs += "\(e.stats.calls)\t\(e.frameCount)\t\(m.name)\t\(m.voice ?? "")\t\(m.displayText.replacingOccurrences(of: "\n", with: "⏎"))\n" } }
        }
        var calls = "idx\tframe\tscript\tfunc\tsupport\targs\tdesc\n"
        for l in e.log where l.index > startCalls {
            calls += "\(l.index)\t\(frameOf[l.index] ?? -1)\t\(l.script)\t0x\(String(l.function, radix: 16))\t\(l.support)\t\(l.args.map(String.init).joined(separator: ","))\t\(l.description.replacingOccurrences(of: "\n", with: "⏎").replacingOccurrences(of: "\t", with: " "))\n"
        }
        try msgs.write(to: dir.appendingPathComponent("messages.tsv"), atomically: true, encoding: .utf8)
        try calls.write(to: dir.appendingPathComponent("calls.tsv"), atomically: true, encoding: .utf8)
        try ("callIdx\tslots\tpick\tlabels\n" + chosen.joined(separator: "\n")).write(to: dir.appendingPathComponent("choices.tsv"), atomically: true, encoding: .utf8)
        // suara: durasi aset, dipotong oleh apa
        var v = "frame\tsec\tvoice\tfound\tdurSec\tendedBy\tplayedSec\tcut\n"
        let ev = audio.events
        for (i, x) in ev.enumerated() where x.kind == "voice" {
            let data = a.data(x.name)
            let dur = data.flatMap { try? AVAudioPlayer(data: $0).duration } ?? -1
            let nxt = ev[(i + 1)...].first { $0.kind == "voice" || $0.kind == "stopVoice" }
            let endFrame = nxt?.frame ?? e.frameCount
            let played = Double(endFrame - x.frame) / 60
            let by = nxt.map { $0.kind == "voice" ? "voiceBerikut" : "stopVoice" } ?? "akhirRun"
            v += "\(x.frame)\t\(String(format: "%.2f", Double(x.frame) / 60))\t\(x.name)\t\(data != nil)\t\(String(format: "%.2f", dur))\t\(by)\t\(String(format: "%.2f", played))\t\(dur > 0 && played + 0.05 < dur)\n"
        }
        try v.write(to: dir.appendingPathComponent("voice.tsv"), atomically: true, encoding: .utf8)
        var evs = "frame\tkind\tname\n"; for x in ev { evs += "\(x.frame)\t\(x.kind)\t\(x.name)\n" }
        try evs.write(to: dir.appendingPathComponent("audio-events.tsv"), atomically: true, encoding: .utf8)
        print("ROUTE calls \(e.stats.calls - startCalls) frames \(e.frameCount) status \(e.status) choices \(chosen.count)")
    }
}

/// Alat: jalankan rute AUTO sampai CALL `CINTAIAKUREADER_TRACE_CALL` lalu cetak keadaan layer gambar/latar tiap 10 frame selama `CINTAIAKUREADER_TRACE_FRAMES`.
final class RouteTraceTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testTraceImages() throws {
        guard let cs = ProcessInfo.processInfo.environment["CINTAIAKUREADER_TRACE_CALL"], let target = Int(cs) else { return }
        let nf = Int(ProcessInfo.processInfo.environment["CINTAIAKUREADER_TRACE_FRAMES"] ?? "200") ?? 200
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: RecordingAudio()); e.realtime = true
        e.boot()
        for _ in 0..<3000 where e.status != .waitingMenu { if e.status == .waitingEffect { e.skipEffects() } else if e.status == .waitingClick { e.click() } else { break } }
        e.chooseLayer(14); e.autoMode = true
        var f = 0
        while f < 200_000, e.stats.calls < target, ![.ended, .quit].contains(e.status) { if e.status == .waitingChoice, let m = e.choiceMenu { e.choose(m.sortedSlots[0]) }; e.advance(frames: 1); f += 1 }
        print("TRACE at call \(e.stats.calls) status \(e.status)"); var lastCall = -1
        for k in 0..<nf {
            if k % 10 == 0 || e.stats.calls != lastCall {
                lastCall = e.stats.calls
                let im = e.scene.images.values.sorted { $0.layer < $1.layer }.map { "L\($0.layer):\($0.file.prefix(8)) a\(String(format: "%.2f", $0.alpha)) xy(\($0.x),\($0.y)) s\(String(format: "%.2f", $0.scaleX)) fl\($0.flags)" }
                let bg = e.scene.background.map { "bg \($0.file) b\(String(format: "%.2f", $0.brightness)) z\(String(format: "%.2f", $0.scaleX))" } ?? "-"
                print("TRACE k\(k) call \(e.stats.calls) \(bg) | \(im.joined(separator: " ; ")) | sprites \(e.scene.sprites.keys.sorted()) style \(e.scene.transitionStyle) cross \(String(format: "%.2f", e.scene.crossAlpha)) ov \(String(format: "%.2f", e.scene.overlayAlpha)) tw \(e.tweens.count) st \(e.status)")
            }
            if e.status == .waitingChoice, let m = e.choiceMenu { e.choose(m.sortedSlots[0]) }
            e.advance(frames: 1)
        }
    }
}
