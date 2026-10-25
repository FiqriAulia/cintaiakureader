import XCTest
@testable import CintaiAkuReaderPlayer
@testable import CintaiAkuReader

@MainActor final class RingtoneProbeTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testProbe() throws {
        guard let needle = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_RING"] else { return }
        let a = PlayerTestEnv.assets
        let rec = RecordingAudio()
        let e = PlayerEngine(assets: a, audio: rec); e.realtime = true
        e.start(script: "act_a_op.bin", entry: 10); e.resume()
        var n = 0, found = false, after = 0
        while n < 600_000, after < 40 {
            if let m = e.scene.message, m.displayText.contains(needle) { found = true }
            if found { after += 1; print("RING msg:", (e.scene.message?.displayText ?? "-").prefix(40), "| status", e.status, "| events tail:", rec.events.suffix(4)) }
            if e.status == .waitingClick || e.status == .waitingEffect { e.click() } else if e.status == .waitingChoice { e.choose(0) } else { e.advance(frames: 1) }
            n += 1
        }
        print("RING found", found, "steps", n, "seChannels:", rec.seChannels.suffix(3), "all stops:", rec.events.filter { if case .stopSEChannel = $0 { return true } else { return false } }.count)
    }
}
