import XCTest
import CintaiAkuReader
@testable import CintaiAkuReaderPlayer

/// Bagian A/B fase 6: hasil pilihan (A ← indeks slot / id layer) diuji pada beberapa script bercabang.
final class ChoiceTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    /// Entri yang mencapai menu 0xa9 pada beberapa script cerita berbeda (ditemukan lewat pemindaian; hanya jumlah dan id).
    static let entries: [(prefix: String, entry: Int32)] = [("act_t", 105), ("act_b", 1008), ("act_e", 4002), ("act_p", 10)]

    func engine(_ prefix: String, _ entry: Int32) -> PlayerEngine {
        let a = PlayerTestEnv.assets
        let name = a.library.list().first { $0.lowercased().hasPrefix(prefix) }!
        let e = PlayerEngine(assets: a, audio: RecordingAudio())
        e.start(script: name, entry: entry); e.resume(); e.runAutoClicking(maxClicks: 60)
        return e
    }

    /// Pada tiap entri: menu 0xa9 ditemukan; memilih slot berbeda menghasilkan jalur berbeda (A diteruskan ke `choices` dan dibandingkan script).
    func testDifferentChoicesTakeDifferentBranches() throws {
        for (prefix, entry) in Self.entries {
            let probe = engine(prefix, entry)
            XCTAssertEqual(probe.status, .waitingChoice, "\(prefix)#\(entry): \(probe.status)")
            let slots = try XCTUnwrap(probe.choiceMenu).sortedSlots
            XCTAssertGreaterThanOrEqual(slots.count, 2)
            var firstJumps: [Set<[Int32]>] = []
            var sigs = Set<[Int32]>()
            for slot in slots {
                let e = engine(prefix, entry)
                let before = e.log.count
                e.choose(slot)
                e.runAutoClicking(maxClicks: 3)
                let jumps = e.log[before...].filter { [0x16a, 0x16c, 0x16d, 0x16e].contains($0.function) }
                guard let j = jumps.first else { XCTFail("tanpa lompatan sesudah pilihan \(slot) di \(prefix)#\(entry)"); continue }
                sigs.insert([Int32(j.function)] + j.args.prefix(2))
                firstJumps.append(Set([[Int32(j.function)] + j.args.prefix(2)]))
            }
            print("\(prefix)#\(entry): slot=\(slots.count) lompatan pertama berbeda=\(sigs.count)")
            XCTAssertEqual(sigs.count, slots.count, "tiap slot harus menuju jalur berbeda: \(prefix)#\(entry)")
        }
    }

    /// Tombol menu judul: tiap klik menjalankan callback, menulis A, dan script bercabang (callback entri 4 dijalankan, A ← id layer, lalu percabangan nSelect).
    func testEachTitleButtonLeadsSomewhereDifferent() {
        let a = PlayerTestEnv.assets
        let probe = PlayerEngine(assets: a, audio: RecordingAudio()); probe.boot()
        let layers = probe.scene.images.values.filter(\.isButton).map(\.layer).sorted()
        var outcomes: [String] = []
        for l in layers {
            let e = PlayerEngine(assets: a, audio: RecordingAudio()); e.boot()
            let before = e.log.count
            e.chooseLayer(l)
            XCTAssertEqual(e.stats.callbacksRun, 1)
            let nxt = e.log[before...].filter { $0.function >= 0 }.prefix(60)
            let jump = nxt.first { [0x16a, 0x16c, 0x16d, 0x16e, 0x16b].contains($0.function) }
            outcomes.append("\(jump.map { String($0.function, radix: 16) } ?? "-"):\(jump?.args.prefix(2).map(String.init).joined(separator: ",") ?? "-"):\(e.status)")
        }
        print("tombol judul → lompatan pertama: \(outcomes)")
        // Data: 5 tombol → 4 hasil berbeda (Muat = layar sistem 0x3 dan Konfigurasi = 0x4 kini membuka layar, §23; dua tombol menuju entri yang sama dengan jejak lanjutan berbeda).
        XCTAssertEqual(Set(outcomes).count, 4, "\(outcomes)")
        XCTAssertEqual(outcomes.filter { $0.contains("waitingScreen") }.count, 2)
    }
}
