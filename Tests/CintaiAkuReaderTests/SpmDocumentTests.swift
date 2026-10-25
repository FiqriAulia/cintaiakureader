import XCTest
@testable import CintaiAkuReader

/// Fase 6 (C): `.spm` penuh menurut `CAnime::Load` (`FUN_0052d850`, docs/script-format.md §13.4).
final class SpmDocumentTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(CintaiAkuReaderTests.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    // MARK: pembangun berkas sintetis (urutan byte = urutan baca di exe)

    struct B {
        var d = [UInt8]()
        mutating func str(_ s: String) { d += Array(s.utf8) + [0] }
        mutating func u(_ v: Int) { var x = UInt32(truncatingIfNeeded: v); for _ in 0..<4 { d.append(UInt8(x & 0xff)); x >>= 8 } }
        mutating func rect(_ l: Int, _ t: Int, _ r: Int, _ b: Int) { u(l); u(t); u(r); u(b) }
        mutating func cell(_ name: Int, dest: (Int, Int, Int, Int), src: (Int, Int, Int, Int), extra: [Int] = [0, 0, 0]) {
            u(name); rect(dest.0, dest.1, dest.2, dest.3); u(dest.2 - dest.0); u(dest.3 - dest.1); rect(src.0, src.1, src.2, src.3); extra.forEach { u($0) }
        }
    }

    /// 2 bagian: bagian 0 = badan (PNG 0, 100×200); bagian 1 = badan + bagian kecil (PNG 1, 20×10) di dest (-10,-150,10,-140).
    static func sample(trailing: [UInt8] = []) -> Data {
        var b = B()
        b.str("SPM VER-2.00"); b.u(2)
        for part in 0..<2 {
            b.u(part == 0 ? 1 : 2); b.u(100); b.u(200); b.rect(-50, -190, 50, 10); b.u(0); b.u(0); b.u(0); b.u(0)   // K, w, h, rect, 3 dword, mask=0
            b.cell(0, dest: (-50, -190, 50, 10), src: (0, 0, 100, 200))
            if part == 1 { b.cell(1, dest: (-10, -150, 10, -140), src: (0, 0, 20, 10)) }
        }
        b.u(2); b.str("body.png"); b.str("mouth.png")
        b.u(1); b.u(2)                                                   // P=1, Q=2
        for i in 0..<2 { b.str(""); b.u(1); b.u(0); b.u(0); b.u(0); b.u(i) }   // gerakan: nama, F=1, a, b, bingkai (dword + P dword)
        b.d += trailing
        return Data(b.d)
    }

    func testParsesSyntheticFileExactlyToEOF() throws {
        let d = try SpmDocument(data: SpmDocumentTests.sample())
        XCTAssertEqual(d.parts.count, 2)
        XCTAssertEqual(d.names, ["body.png", "mouth.png"])
        XCTAssertEqual(d.parts[0].cells.count, 1)
        XCTAssertEqual(d.parts[1].cells.count, 2)
        XCTAssertEqual(d.parts[1].cells[1].dest, SpmRect(left: -10, top: -150, right: 10, bottom: -140))
        XCTAssertEqual(d.parts[1].cells[1].src, SpmRect(left: 0, top: 0, right: 20, bottom: 10))
        XCTAssertEqual(d.pngName(d.parts[1].cells[1]), "mouth.png")
        XCTAssertEqual(d.parts[0].rect.height, 200)
        XCTAssertEqual(d.valuesPerFrame, 1)
        XCTAssertEqual(d.motions.count, 2)
        XCTAssertEqual(d.motions[1].frames[0].values, [1])
        XCTAssertTrue(d.trailing.isEmpty)
    }

    func testBytesAfterMotionsAreKeptAsTrailing() throws {
        let d = try SpmDocument(data: SpmDocumentTests.sample(trailing: [1, 2, 3]))
        XCTAssertEqual(Array(d.trailing), [1, 2, 3])
    }

    func testMaskReadsOneEntryOf28BytesPerSetBit() throws {
        var b = B()
        b.str("SPM VER-2.00"); b.u(1)
        b.u(1); b.u(10); b.u(10); b.rect(0, 0, 10, 10); b.u(0); b.u(0); b.u(0)
        b.u(0b101)                                     // bit 0 dan 2 → 2 entri × 7 dword
        for v in 0..<14 { b.u(v) }
        b.cell(0, dest: (0, 0, 10, 10), src: (0, 0, 10, 10))
        b.u(1); b.str("a.png"); b.u(0); b.u(0)         // M=1, P=0, Q=0
        let d = try SpmDocument(data: Data(b.d))
        XCTAssertEqual(d.parts[0].maskEntries.map(\.index), [0, 2])
        XCTAssertEqual(d.parts[0].maskEntries[1].values, [7, 8, 9, 10, 11, 12, 13])
        XCTAssertEqual(d.parts[0].cells.count, 1)
        XCTAssertTrue(d.trailing.isEmpty)
    }

    func testRejectsWrongMagicTruncationAndAbsurdCounts() {
        XCTAssertThrowsError(try SpmDocument(data: Data("SPM VER-1.00\0".utf8)))
        let ok = SpmDocumentTests.sample()
        for cut in [5, 14, 40, ok.count / 2, ok.count - 3] {
            XCTAssertThrowsError(try SpmDocument(data: ok.prefix(cut)), "dipotong di \(cut)")
        }
        var b = B(); b.str("SPM VER-2.00"); b.u(0x7fff_ffff)
        XCTAssertThrowsError(try SpmDocument(data: Data(b.d)))
    }

    // MARK: korpus nyata (semua .spm)

    /// Seluruh .spm di Stand.pac dan System.pac terbaca habis tepat di EOF; ekor hanya ada di System.pac.
    func testEverySpmInTheGameParsesToEOF() throws {
        let lib = ScriptCallsTests.lib
        var total = 0, withTrailing = 0, standTrailing = 0
        for n in lib.list() where n.lowercased().hasSuffix(".spm") {
            let loc = try XCTUnwrap(lib.locate(n))
            let doc = try SpmDocument(data: try loc.archive.read(loc.entry))
            total += 1
            if !doc.trailing.isEmpty { withTrailing += 1; if loc.archive.url.lastPathComponent == "Stand.pac" { standTrailing += 1 } }
        }
        XCTAssertEqual(total, 6631)
        XCTAssertEqual(withTrailing, 124)
        XCTAssertEqual(standTrailing, 0)
    }

    /// Hubungan stand.dat ↔ .spm: variant = indeks bagian; bagian variant 0 = 1 sel (badan), variant ≠ 0 = 2 sel (badan + PNG bagian).
    func testStandDatVariantIsPartIndexWithBodyPlusPartCells() throws {
        let lib = ScriptCallsTests.lib
        let tables = try AssetTables(library: lib)
        var cache: [String: SpmDocument] = [:]
        var matches = 0, shapeOK = 0, nonZero = 0
        for e in tables.stand {
            let key = e.spmFile.lowercased()
            if cache[key] == nil, let loc = lib.locate(e.spmFile) { cache[key] = try SpmDocument(data: try loc.archive.read(loc.entry)) }
            let doc = try XCTUnwrap(cache[key], e.spmFile)
            let v = Int(e.variant)
            XCTAssertLessThan(v, doc.parts.count)
            let cells = doc.parts[v].cells
            if cells.last.flatMap(doc.pngName)?.lowercased() == (e.spriteName + ".png").lowercased() { matches += 1 }
            if cells.count == (v == 0 ? 1 : 2) { shapeOK += 1 }
            if v != 0 { nonZero += 1 }
        }
        XCTAssertEqual(tables.stand.count, 16573)
        XCTAssertEqual(nonZero, 10080)
        XCTAssertEqual(matches, 16558)     // 15 baris anomali: .spm 2 bagian tapi 1 nama (bagian 1 menggambar badan saja)
        XCTAssertEqual(shapeOK, 16558)
    }

    /// Keseragaman Stand.pac: sel 0 sama pada semua bagian satu berkas; rect sumber = seluruh PNG; ukuran sel = rect dest.
    func testStandSpmRecordsAreUniform() throws {
        let lib = ScriptCallsTests.lib
        var files = 0, cells = 0, srcFull = 0, sizeOK = 0, sameBase = 0
        for n in lib.list() where n.lowercased().hasSuffix(".spm") {
            let loc = try XCTUnwrap(lib.locate(n))
            guard loc.archive.url.lastPathComponent == "Stand.pac" else { continue }
            let doc = try SpmDocument(data: try loc.archive.read(loc.entry))
            files += 1
            if doc.parts.allSatisfy({ $0.cells.first == doc.parts[0].cells.first }) { sameBase += 1 }
            for p in doc.parts { for c in p.cells {
                cells += 1
                if c.src == SpmRect(left: 0, top: 0, right: c.width, bottom: c.height) { srcFull += 1 }
                if Int(c.width) == c.dest.width && Int(c.height) == c.dest.height { sizeOK += 1 }
            } }
        }
        XCTAssertEqual(files, 6507)
        XCTAssertEqual(sameBase, 6507)
        XCTAssertEqual(srcFull, cells)
        XCTAssertEqual(sizeOK, cells)
    }
}
