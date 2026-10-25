import XCTest
@testable import CintaiAkuReader

/// Menguji klaim "terverifikasi" di docs/script-format.md terhadap 27 script di Script.pac.
final class ScriptFileTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(CintaiAkuReaderTests.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    static let scripts: [String: ScriptFile] = {
        let lib = CintaiAkuReaderLibrary()
        try! lib.open(path: CintaiAkuReaderTests.gameDir.appendingPathComponent("Script.pac"))
        var out: [String: ScriptFile] = [:]
        for n in lib.list() { out[n] = try! ScriptFile(data: try! lib.read(n)) }
        return out
    }()

    func testAll27ScriptsParseWithNoTrailingBytes() {
        XCTAssertEqual(Self.scripts.count, 27)   // ScriptFile.init melempar bila ada sisa byte
    }

    func testActTHeaderAndStrings() throws {
        let f = try XCTUnwrap(Self.scripts[CintaiAkuReaderTests.sampleName])
        XCTAssertEqual(f.slotCount, 6362)
        XCTAssertEqual(f.rawStrings.count, 173)
        XCTAssertEqual(f.string(0), "Kosugi")
        XCTAssertEqual(f.string(1), "@vT00440001 <teks contoh>")
        XCTAssertEqual(f.string(172), "System.bin")
        XCTAssertEqual(f.names, ["count", "choices"])
        XCTAssertEqual(f.entries.map(\.id), [29, 101, 102, 103, 104, 105, 106, 108, 109, 110, 113, 120, 200, 300, 301, 400])
        XCTAssertTrue(f.entries.allSatisfy(\.isBlankTemplate))
    }

    /// 1370 slot pertama (kecuali slot 0 = jumlah slot) sama di semua script.
    func testCommonPrefixIdenticalAcrossScripts() throws {
        let base = try XCTUnwrap(Self.scripts[CintaiAkuReaderTests.sampleName])
        for (name, f) in Self.scripts {
            // 3 script sistem berbeda sedikit di ujung prefix (slot 1370+); batasi ke 1370 slot.
            for i in 1..<ScriptFile.commonPrefixSlots {
                XCTAssertEqual(f.slot(i), base.slot(i), "\(name) slot \(i)")
                if f.slot(i) != base.slot(i) { break }
            }
        }
    }

    func testLastSlotIsOpcode28() {
        for (name, f) in Self.scripts { XCTAssertEqual(f.slot(f.slotCount - 1).tag, 28, name) }
    }

    /// Urutan operand opcode 27 di kode == urutan id di tabel entri (untuk script act_*, event, replay).
    func testEntryMarkersMatchEntryTable() {
        for (name, f) in Self.scripts where name.hasPrefix("act_") || name.hasPrefix("replay") || name == "eventmode.bin" {
            let ids = (0..<f.slotCount).map(f.slot).filter { $0.tag == 27 }.map { Int32(bitPattern: $0.value) }
            XCTAssertEqual(ids, f.entries.map(\.id), name)
        }
    }

    /// Setiap string pool dirujuk TEPAT SATU KALI oleh argumen berflag 1 sebuah panggilan (27 script).
    /// (Koreksi fase 2c: operand kecil opcode 29/44 bukan indeks string.)
    func testEveryPoolStringIsReferencedExactlyOnceByCallArgs() {
        for (name, f) in ScriptFileTests.scripts {
            var count = [Int](repeating: 0, count: f.rawStrings.count)
            for c in f.calls() { for a in c.args where a.isString { count[Int(a.value)] += 1 } }
            XCTAssertTrue(count.allSatisfy { $0 == 1 }, name)
        }
    }

    /// Pola panggilan: `[n slot opcode-5] [0:7] [(argc<<16 | func):29]`. Jumlah slot opcode 5 == argc.
    func testCallArgcMatchesPushCount() throws {
        let f = try XCTUnwrap(Self.scripts["act_g_真与シナリオ.bin"])
        var ok = 0, total = 0
        let passthrough: Set<UInt32> = [0, 5, 4, 6, 17, 2, 3, 8, 25, 11, 43]
        for i in ScriptFile.commonPrefixSlots + 1..<f.slotCount {
            let s = f.slot(i)
            guard s.tag == 29, s.value >= 0x10000, f.slot(i - 1).tag == 7 else { continue }
            var j = i - 2, pushes = 0
            while j > ScriptFile.commonPrefixSlots, passthrough.contains(f.slot(j).tag) {
                if f.slot(j).tag == 5 { pushes += 1 }
                j -= 1
            }
            total += 1
            if pushes == Int(s.value >> 16) { ok += 1 }
        }
        XCTAssertGreaterThan(total, 6000)
        XCTAssertGreaterThan(Double(ok) / Double(total), 0.999)
    }

    func testDumperOutputsKnownMarkers() throws {
        let f = try XCTUnwrap(Self.scripts[CintaiAkuReaderTests.sampleName])
        let text = ScriptDumper.dump(f, options: .init(from: 2068, count: 12))
        XCTAssertTrue(text.contains("CALL? func=0x16c argc=9"))
        XCTAssertTrue(text.contains("ENTRY id=101"))
        XCTAssertTrue(text.contains("END_ENTRY"))
    }
}
