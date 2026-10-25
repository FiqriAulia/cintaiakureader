import XCTest
import CintaiAkuReader
@testable import CintaiAkuReaderPlayer

/// (b) jalur keluar: `act_r` entri 0 (slot 3 system.dat) dengan seed tetap, lalu satu segmen sampai ekornya.
final class ExitPathTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    static func expectedSegment(seed: UInt32) -> Int {
        var r = LCGRandom(seed: seed)
        if r.next(below: 25) >= 22 { return 1060 }
        return max(10, r.next(below: 106) * 10)
    }

    func runExit(random: any RandomSource, manual: Int32? = nil) -> (PlayerEngine, RecordingAudio) {
        let rec = RecordingAudio(loadData: true)
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: rec, random: random)
        if let m = manual { e.debug.manualValues[0x34] = m }
        e.requestExit()
        e.resume()
        e.runAutoClicking()
        return (e, rec)
    }

    /// Beberapa seed: id segmen yang dipilih = hitungan manual dari rumus (rand(25) ≥ 22 → 1060; selain itu max(10, 10·rand(106))).
    func testSeededSegmentChoiceMatchesFormula() {
        var special = 0, ids = Set<Int>()
        for seed in UInt32(1)...UInt32(40) {
            let e = PlayerEngine(assets: PlayerTestEnv.assets, random: LCGRandom(seed: seed))
            e.requestExit(); e.resume()   // berhenti di pesan pertama segmen
            let id = Int(e.lastCall(0x16c)!.args[0])
            XCTAssertEqual(id, Self.expectedSegment(seed: seed), "seed \(seed)")
            XCTAssertEqual(e.stats.randCalls, id == 1060 ? 1 : 2)
            if id == 1060 { special += 1 }
            ids.insert(id)
        }
        print("seed 1…40: \(ids.count) id berbeda, jalur khusus (1060) \(special)×")
    }

    /// Setara tes 2.650 skenario di ScriptVMTests, tetapi lewat engine: semua (r1, r2) → tepat 106 id segmen.
    func testAll2650RandomPairsReachAll106Segments() {
        var reached = Set<Int>(), runs = 0
        for r1 in 0..<25 { for r2 in 0..<106 {
            let rnd = FixedRandom([r1, r2])
            let e = PlayerEngine(assets: PlayerTestEnv.assets, random: rnd)
            e.requestExit(); e.resume()
            XCTAssertEqual(rnd.asked, r1 >= 22 ? [25] : [25, 106])
            let id = Int(e.lastCall(0x16c)!.args[0])
            XCTAssertEqual(id, r1 >= 22 ? 1060 : max(10, r2 * 10))
            reached.insert(id); runs += 1
            XCTAssertEqual(e.status, .waitingClick)   // segmen mulai menampilkan pesan
        } }
        XCTAssertEqual(runs, 2650)
        XCTAssertEqual(reached, Set(stride(from: 10, through: 1060, by: 10)))
    }

    /// Satu segmen penuh sampai ekornya: `0x34()` = 0 di luar galeri (terverifikasi dari disassembly) → `0xa(1)` → karena skrip keluar
    /// sudah berjalan → `.quit`, tanpa nilai manual.
    func testSegmentOnExitPathEndsInQuit() {
        let (e, rec) = runExit(random: FixedRandom([0, 4]))      // id 40
        XCTAssertEqual(Int(e.lastCall(0x16c)!.args[0]), 40)
        XCTAssertEqual(e.status, .quit)
        XCTAssertEqual(e.lastCall(0xa)?.args, [1])
        XCTAssertNotNil(e.lastCall(0x34)); XCTAssertEqual(e.stats.unknownReturns[0x34], nil)
        XCTAssertEqual(e.flagTables[0x168]?.count, 1)             // 0x168(n,1,1): satu "event dilihat"
        XCTAssertEqual(e.flagTables[0x168]?.values.first, 1)
        XCTAssertGreaterThanOrEqual(e.stats.messages, 2)
        XCTAssertEqual(rec.missing, [])                            // BGM dan voice segmen ada di arsip
        XCTAssertEqual(e.stats.unsupported, [:])                   // jalur keluar memakai hanya fungsi yang didukung
        print(PlayerTestEnv.report(e, label: "act_r segmen 40 (jalur keluar)"))
    }

    /// Dari galeri (`galleryPlayback` dan indeks event ≥ 0): `0x34() = 1` → `gotoScript("System.bin", 15)`.
    func testGalleryPlaybackTakesTheReturnToMenuBranch() {
        let rec = RecordingAudio()
        let e = PlayerEngine(assets: PlayerTestEnv.assets, audio: rec, random: FixedRandom([0, 4]))
        e.galleryPlayback = true; e.eventIndex = 52
        e.requestExit(); e.resume(); e.runAutoClicking()
        XCTAssertEqual(e.lastCall(0x34)?.args, [])
        let g = e.lastCall(0x16a)!
        XCTAssertEqual(g.args[1], 15)
        XCTAssertTrue(g.description.contains("System.bin"))
        XCTAssertNil(e.lastCall(0xa))
        print(PlayerTestEnv.report(e, label: "act_r segmen 40 → System.bin#15 (galeri)"))
    }

    /// Predikat 0x33/0x34 menurut rumus disassembly, untuk semua kombinasi keadaan.
    func testPredicatesMatchDisassemblyFormula() {
        for gallery in [false, true] { for idx in [-1, 0, 5] {
            let e = PlayerEngine(assets: PlayerTestEnv.assets)
            e.galleryPlayback = gallery; e.replayIndex = idx; e.eventIndex = idx
            let vm = ScriptInterpreter(script: PlayerTestEnv.assets.script(named: "System.bin")!.file)
            let want: Int32 = (gallery && idx >= 0) ? 1 : 0
            XCTAssertEqual(e.callResult(0x33, vm), want); XCTAssertEqual(e.callResult(0x34, vm), want)
        } }
    }
}

extension PlayerEngine {
    func callResult(_ f: Int, _ vm: ScriptInterpreter) -> Int32 { call(function: f, args: [], flags: [], interpreter: vm).value }
}
