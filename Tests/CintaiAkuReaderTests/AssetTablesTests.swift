import XCTest
@testable import CintaiAkuReader

/// Fase 3a: tabel .dat di Config.pac, .spm di Stand.pac, dan penyelesaian id -> berkas.
final class AssetTablesTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(CintaiAkuReaderTests.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    static let lib: CintaiAkuReaderLibrary = ScriptCallsTests.lib
    static let tables = try! AssetTables(library: lib)
    static var resolver: AssetResolver { AssetResolver(tables: tables, library: lib) }

    func testGenericTableFormatParsesEveryTypedDat() throws {
        var parsed = 0
        for n in Self.lib.list() where n.hasSuffix(".dat") {
            if n == "tdm45.dat" { XCTAssertThrowsError(try DatTable(data: try Self.lib.read(n))); continue }
            _ = try DatTable(data: try Self.lib.read(n))   // melempar bila ada sisa/terpotong
            parsed += 1
        }
        XCTAssertEqual(parsed, 18)
    }

    func testRowCounts() throws {
        func rows(_ n: String) throws -> Int { try DatTable(data: try Self.lib.read(n)).rows.count }
        XCTAssertEqual(try rows("stand.dat"), 16573)
        XCTAssertEqual(try rows("visual.dat"), 961)
        XCTAssertEqual(try rows("bgm.dat"), 58)
        XCTAssertEqual(try rows("char.dat"), 477)
        XCTAssertEqual(try rows("event.dat"), 156)
        XCTAssertEqual(try rows("standpos.dat"), 87)
        XCTAssertEqual(try DatTable(data: try Self.lib.read("system.dat")).columns.count, 498)
    }

    func testKnownRows() {
        let t = Self.tables
        XCTAssertEqual(t.stand[13932].spriteName, "S14_IKURO_0_00A_00_02_N")
        XCTAssertEqual(t.stand[13932].faceFile, "F_S14_IKURO_0_00A_00_02_N.png")
        XCTAssertEqual(t.stand[13932].spmFile, "S14_IKURO_0_00A_00_00_N.spm")
        XCTAssertEqual(t.stand[13932].variant, 2)
        XCTAssertEqual(t.characters[14].name, "Ikurou")
        XCTAssertEqual(t.characters[25].name, "Tesshin")
        XCTAssertTrue(t.characters[25].firstSpriteIds.contains(15971))   // 0x159(25, 15971, "Tesshin", ...)
        XCTAssertEqual(t.visual[715].file, "black.bmp")
        XCTAssertEqual(t.bgm[0].id, "BGM01"); XCTAssertEqual(t.bgm[0].title, "Kazama Family")
    }

    /// Visual.pac punya 962 entri: 961 dirujuk visual.dat + ".ds_store" yang bukan latar.
    func testVisualArchiveHasOneExtraNonBackgroundEntry() throws {
        let arc = try CintaiAkuReaderArchive(path: CintaiAkuReaderTests.gameDir.appendingPathComponent("Visual.pac"))
        XCTAssertEqual(arc.entries.count, 962)
        let referenced = Set(Self.tables.visual.flatMap { [$0.file, $0.overlay] }.filter { !$0.isEmpty }.map { $0.lowercased() })
        let unreferenced = arc.entries.map(\.name).filter { !referenced.contains($0.lowercased()) }
        XCTAssertEqual(unreferenced, [".ds_store"])
    }

    /// Semua panggilan sprite/latar/BGM di 27 script terselesaikan ke berkas yang ada (kecuali 2 PNG yang tidak ada di arsip).
    func testScriptIdsResolveToRealFiles() {
        var counts: [String: (ok: Int, total: Int)] = [:]
        func add(_ k: String, _ ok: Bool) { var c = counts[k] ?? (0, 0); c.total += 1; if ok { c.ok += 1 }; counts[k] = c }
        for (_, cs) in ScriptCallsTests.calls { for c in cs {
            let a = c.args
            switch c.function {
            case 0x120:
                let r = Self.resolver.sprite(Int(a[1].value)); add("sprite", r != nil)
                if let r { add("sprite.png", r.png != nil); add("sprite.spm", r.spm != nil); add("sprite.face", r.face != nil) }
            case 0x159 where a[1].value < 0xFFFF_FFF0:
                let r = Self.resolver.sprite(Int(a[1].value)); add("msg.sprite", r != nil)
                if let r { add("msg.face", r.face != nil) }
            case 0xae:
                let r = Self.resolver.background(Int(a[0].value)); add("bg", r?.file != nil)
            case 0x180:
                let r = Self.resolver.bgm(Int(a[0].value)); add("bgm", r?.file != nil)
            default: break
            }
        } }
        XCTAssertEqual(counts["sprite"]?.total, 47_275); XCTAssertEqual(counts["sprite"]?.ok, 47_275)
        XCTAssertEqual(counts["sprite.spm"]?.ok, 47_275); XCTAssertEqual(counts["sprite.face"]?.ok, 47_275)
        XCTAssertGreaterThanOrEqual(counts["sprite.png"]!.ok, 47_275 - 2)
        XCTAssertEqual(counts["msg.sprite"]?.ok, 43_278); XCTAssertEqual(counts["msg.face"]?.ok, 43_278)
        XCTAssertEqual(counts["bg"]?.ok, 7_213); XCTAssertEqual(counts["bg"]?.total, 7_213)
        XCTAssertEqual(counts["bgm"]?.ok, 2_547); XCTAssertEqual(counts["bgm"]?.total, 2_547)
    }

    func testSpmHeaderMatchesPNG() throws {
        var total = 0, rectOK = 0, pngOK = 0, pngTotal = 0
        for n in Self.lib.list() where n.lowercased().hasSuffix(".spm") {
            let loc = try XCTUnwrap(Self.lib.locate(n))
            let spm = try SpmFile(data: try loc.archive.read(loc.entry))
            total += 1
            XCTAssertEqual(spm.flag, 1, n)
            if spm.right - spm.left == spm.width && spm.bottom - spm.top == spm.height { rectOK += 1 }
            if let png = Self.lib.locate(String(n.dropLast(4)) + ".png"), let sz = pngSize(try png.archive.read(png.entry)) {
                pngTotal += 1; if sz.width == spm.width && sz.height == spm.height { pngOK += 1 }
            }
        }
        XCTAssertEqual(total, 6631); XCTAssertEqual(rectOK, total)
        XCTAssertGreaterThan(Double(pngOK) / Double(pngTotal), 0.995)
    }

    func testSpmSampleKosugi() throws {
        let loc = try XCTUnwrap(Self.lib.locate("S44_KOSUG_0_00A_00_00_N.spm"))
        let spm = try SpmFile(data: try loc.archive.read(loc.entry))
        XCTAssertEqual(spm.partCount, 1)
        XCTAssertEqual([spm.width, spm.height, spm.left, spm.top, spm.right, spm.bottom], [200, 302, -120, -575, 80, -273])
        XCTAssertEqual(spm.partNames, ["S44_KOSUG_0_00A_00_00_N.png"])
    }

    /// stand.dat: kolom 'variant' = indeks bagian di .spm dan nama bagian itu == "<spriteName>.png" (>= 99,9%).
    func testStandVariantIsPartIndexInSpm() throws {
        var cache: [String: SpmFile?] = [:]
        var ok = 0
        for e in Self.tables.stand {
            let k = e.spmFile.lowercased()
            if cache[k] == nil { cache[k] = Self.lib.locate(e.spmFile).flatMap { try? SpmFile(data: try $0.archive.read($0.entry)) } }
            if let spm = cache[k]!, Int(e.variant) < spm.partNames.count,
               spm.partNames[Int(e.variant)].lowercased() == (e.spriteName + ".png").lowercased() { ok += 1 }
        }
        XCTAssertEqual(ok, 16_558)   // 15 sisanya = PNG yang memang tidak ada di Stand.pac
    }

    func testCanvasIs800x600() throws {
        XCTAssertEqual(try DatTable(data: try Self.lib.read("system.dat")).rows[0][11].intValue, 800)
        XCTAssertEqual(try DatTable(data: try Self.lib.read("system.dat")).rows[0][12].intValue, 600)
        let loc = try XCTUnwrap(Self.lib.locate("black.bmp"))
        let sz = try XCTUnwrap(imageSize(try loc.archive.read(loc.entry)))
        XCTAssertEqual([sz.width, sz.height], [800, 600])
    }
}
