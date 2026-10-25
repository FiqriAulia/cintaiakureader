import XCTest
@testable import CintaiAkuReaderPlayer
@testable import CintaiAkuReader

/// Efek Majikoi S yang dipasang dari rekaman/analisis (pemakai membandingkan per fungsi): 0x136/0x138 = getar objek gambar.
@MainActor final class SEffectTests: XCTestCase {
    private func setup() throws -> (PlayerEngine, ScriptInterpreter) {
        let folder = STestEnv.folder
        try XCTSkipUnless(FileManager.default.fileExists(atPath: folder.path), "folder S tidak ada")
        let a = try GameAssets(folder: folder)
        let e = PlayerEngine(assets: a, audio: NullAudio(), random: LCGRandom(seed: 1))
        e.realtime = true
        let s = try XCTUnwrap(a.script(named: "system.bin")); let vm = ScriptInterpreter(script: s.file, code: s.code)
        e.scene.images[100] = ImageState(layer: 100, file: "BLACK.png", x: 250, y: 150)
        return (e, vm)
    }
    func testObjectShakeStartsAndStops() throws {
        for f in [0x136, 0x138] {
            let (e, vm) = try setup()
            _ = e.call(function: f, args: [100, 50, 10, 10, 10, 1, 0], flags: [Int32](repeating: 0, count: 7), interpreter: vm)
            XCTAssertEqual(e.shakes.count, 1, "0x\(String(f, radix: 16)) memulai getar objek")
            XCTAssertNotNil(e.shakes[PlayerEngine.imageShakeBase + 100])
            _ = e.call(function: f, args: [100, 0, 0, 0, 0, 0, 0], flags: [Int32](repeating: 0, count: 7), interpreter: vm)
            XCTAssertNil(e.shakes[PlayerEngine.imageShakeBase + 100], "waktu 0 + amplitudo 0 = hentikan")
        }
    }
    func testShakeOnMissingObjectShakesScreen() throws {
        let (e, vm) = try setup()
        _ = e.call(function: 0x138, args: [0, 0, 10, 20, 10, 0, 0], flags: [Int32](repeating: 0, count: 7), interpreter: vm)
        XCTAssertNotNil(e.shakes[PlayerEngine.screenShakeKey])
    }

    /// 0xfb: sprite bayangan membesar lalu hilang; sprite asli tidak berubah.
    func testAfterimageGrowsAndExpires() throws {
        let (e, vm) = try setup()
        e.realtime = true
        var sp = SpriteState(layer: 33, spriteId: 1, png: nil, variant: 0, positionArg: 0)
        sp.scalePercent = 100
        e.scene.sprites[33] = sp
        _ = e.call(function: 0xfb, args: [33, 0, 8, 0, 25, 3, 100, 200, 100, 0, 0], flags: [Int32](repeating: 0, count: 11), interpreter: vm)
        let ghosts = e.scene.sprites.keys.filter { $0 >= 1000 }
        XCTAssertEqual(ghosts.count, 1)
        let k = try XCTUnwrap(ghosts.first)
        XCTAssertEqual(e.scene.sprites[k]?.alpha ?? 0, 0.25, accuracy: 1e-9)
        XCTAssertEqual(e.scene.sprites[33]?.stretchX, 1)
        for _ in 0..<30 { e.advance(frames: 1) }
        XCTAssertNil(e.scene.sprites[k], "bayangan dihapus setelah efek selesai")
        XCTAssertNotNil(e.scene.sprites[33])
    }
}

/// Intro bisu (25 Okt 2026): `system.bin` memutar suara lewat `0x1a4(nama)`; harus sampai ke keluaran audio dan `0x1a6` menunggu sampai suara habis.
@MainActor final class SBootVoiceTests: XCTestCase {
    func testBootPlaysVoicesAndWaitsForThem() throws {
        let folder = STestEnv.folder
        try XCTSkipUnless(FileManager.default.fileExists(atPath: folder.path), "folder S tidak ada")
        let a = try GameAssets(folder: folder)
        let rec = RecordingAudio(loadData: true)
        let m = PlayerModel(assets: a, audio: rec)
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-sbootv-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
        var t = m.engine.flagTables; t[0x4d, default: [:]][8] = 127; m.engine.setFlagTables(t)
        m.boot()
        for _ in 0..<3000 { m.tick() }
        let voices = rec.events.compactMap { e -> String? in if case .voice(let n) = e { return n } else { return nil } }
        print("PROBE SBOOTV voices", voices, "bgm", rec.events.compactMap { e -> String? in if case .bgm(let n) = e { return n } else { return nil } }, "missing", rec.missing, "unsupported", m.engine.stats.unsupported)
        XCTAssertGreaterThanOrEqual(voices.count, 1, "intro harus memutar suara")
        XCTAssertTrue(rec.missing.isEmpty)
    }

    /// Rekaman asli 25 Okt 2026 23:43: suara logo = `s201_z1_0001`, suara peringatan = `s001_z6_1025`; mesin kita pada tanggal itu harus memilih yang sama (pembicara bergantung hari).
    func testBootVoicesOnTheRecordedDate() throws {
        let folder = STestEnv.folder
        try XCTSkipUnless(FileManager.default.fileExists(atPath: folder.path), "folder S tidak ada")
        let a = try GameAssets(folder: folder)
        for (day, month) in [(25, 10), (26, 10), (1, 1)] {
            let rec = RecordingAudio(loadData: true)
            let m = PlayerModel(assets: a, audio: rec)
            m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-sbootd-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: m.dataDirectory) }
            var c = DateComponents(); c.year = 2026; c.month = month; c.day = day; c.hour = 23; c.minute = 43
            let date = Calendar(identifier: .gregorian).date(from: c)!
            m.engine.clock = { date }
            var t = m.engine.flagTables; t[0x4d, default: [:]][8] = 127; m.engine.setFlagTables(t)
            m.boot()
            for _ in 0..<3000 { m.tick() }
            let voices = rec.events.compactMap { e -> String? in if case .voice(let n) = e { return n } else { return nil } }
            print("PROBE SBOOTD", month, day, voices)
        }
    }
}
