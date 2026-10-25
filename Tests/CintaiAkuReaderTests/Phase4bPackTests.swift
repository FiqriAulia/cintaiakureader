import XCTest
@testable import CintaiAkuReader

/// Fase 4b (CPack): kebijakan nama ganda engine = entri pertama menang (docs/script-format.md §11.9).
final class Phase4bPackTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(CintaiAkuReaderTests.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testEngineOrderCoversEveryArchiveInTheFolder() throws {
        let files = try FileManager.default.contentsOfDirectory(at: CintaiAkuReaderTests.gameDir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension.lowercased() == "pac" }.map { $0.deletingPathExtension().lastPathComponent }
        let patches = ["Voice4", "Voice3", "Voice2"]
        XCTAssertTrue(Set(files).isSubset(of: Set(patches + CintaiAkuReaderLibrary.engineBaseOrder)), "arsip di folder yang tidak ada di urutan engine")
    }

    /// Selisih antara perilaku lama (terakhir menang, urut nama) dan engine (pertama menang, urutan engine).
    func testFirstWinsDiffersFromLegacyOnlyInDuplicates() throws {
        let legacy = ScriptCallsTests.lib
        let engine = try CintaiAkuReaderLibrary.openFolderEngineOrder(CintaiAkuReaderTests.gameDir, patches: ["Voice4", "Voice3", "Voice2"])
        XCTAssertEqual(Set(legacy.list()), Set(engine.list()))
        var different: [String: [String]] = [:]
        for n in legacy.list() {
            let a = legacy.locate(n)!, b = engine.locate(n)!
            if a.archive.url != b.archive.url || a.entry.offset != b.entry.offset {
                different[b.archive.url.lastPathComponent, default: []].append(n)
            }
        }
        let summary = different.mapValues(\.count)
        print("selisih legacy vs engine per arsip pemenang (engine):", summary, "black.bmp ->", engine.locate("black.bmp")!.archive.url.lastPathComponent)
        // Satu-satunya nama yang beda ANTAR arsip: black.bmp (System.pac menang di engine, Visual.pac di perilaku lama).
        XCTAssertEqual(engine.locate("black.bmp")!.archive.url.lastPathComponent, "System.pac")
        XCTAssertEqual(legacy.locate("black.bmp")!.archive.url.lastPathComponent, "Visual.pac")
        XCTAssertEqual(summary, ["Face.pac": 5769, "Bgm.pac": 58, "Voice4.pac": 7, "System.pac": 1, "Thumbnail.pac": 1])
    }
}

extension Phase4bPackTests {
    /// Nama ganda DALAM satu arsip: berapa yang isinya sama persis vs berbeda (Bgm.pac, Voice4.pac, Face.pac).
    func testDuplicateEntriesWithinOneArchive() throws {
        var report: [String: (groups: Int, identical: Int, differentSize: Int)] = [:]
        for name in ["Bgm", "Voice4", "Face", "Thumbnail", "System"] {
            let arc = try CintaiAkuReaderArchive(path: CintaiAkuReaderTests.gameDir.appendingPathComponent(name + ".pac"))
            var by: [String: [PacEntry]] = [:]
            for e in arc.entries { by[e.name.lowercased(), default: []].append(e) }
            var r = (groups: 0, identical: 0, differentSize: 0)
            for (_, es) in by where es.count > 1 {
                r.groups += 1
                if Set(es.map(\.unpackedSize)).count > 1 { r.differentSize += 1 }
                let first = try arc.read(es[0])
                if try es.dropFirst().allSatisfy({ try arc.read($0) == first }) { r.identical += 1 }
            }
            report[name] = r
        }
        XCTAssertEqual(report["Face"]!.groups, 5769); XCTAssertEqual(report["Face"]!.identical, 4652); XCTAssertEqual(report["Face"]!.differentSize, 1117)
        XCTAssertEqual(report["Bgm"]!.groups, 58); XCTAssertEqual(report["Bgm"]!.identical, 58)       // salinan identik: kebijakan tak berpengaruh
        XCTAssertEqual(report["Voice4"]!.groups, 7); XCTAssertEqual(report["Voice4"]!.identical, 7)
        XCTAssertEqual(report["System"]!.groups + report["Thumbnail"]!.groups, 0)
    }
}
