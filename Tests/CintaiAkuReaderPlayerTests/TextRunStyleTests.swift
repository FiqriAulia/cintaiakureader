import XCTest
import CoreGraphics
@testable import CintaiAkuReaderPlayer

/// Laporan pemain: baris yang berisi simbol besar (`@s4040X`) tampil dengan huruf lain yang tebal/sempit. Penyebab: tebal tepi, isi dan gradien dihitung dari font TERBESAR di baris;
/// kini tiap run font digambar dengan parameternya sendiri.
@MainActor final class TextRunStyleTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private lazy var a = PlayerTestEnv.assets

    private func model() throws -> PlayerModel {
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-trs-\(UUID().uuidString)")
        m.frameSource = FixedFrames(1)
        let name = a.library.list().first { $0.lowercased().hasPrefix("act_t") }!
        m.engine.realtime = true; m.engine.start(script: name, entry: 105); m.engine.resume()
        for _ in 0..<3000 { if m.engine.status == .waitingClick, m.engine.scene.message?.isFullyShown == true { break }; m.tick() }
        return m
    }

    /// Piksel RGBA kanvas 800×600 setelah `raw` dijadikan pesan.
    private func render(_ raw: String, on m: PlayerModel) throws -> [UInt8] {
        let p = parseMessageText(raw)
        var msg = try XCTUnwrap(m.engine.scene.message)
        msg.name = "Azumi"; msg.text = p.text; msg.sizeRuns = p.sizeRuns; msg.shown = Int.max; msg.ages = []
        m.engine.scene.message = msg
        for _ in 0..<10 { m.tick() }
        let img = try XCTUnwrap(m.frame)
        var px = [UInt8](repeating: 0, count: img.width * img.height * 4)
        let ctx = CGContext(data: &px, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: img.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
        return px
    }

    func testLettersBeforeABigSymbolLookTheSameAsInAPlainLine() throws {
        let m = try model()
        let withSymbol = try render("Answer promptly or I may have to leave early today@s4040ｩ@s2228", on: m)
        let plain = try render("Answer promptly or I may have to leave early today.", on: m)
        // daerah teks baris pertama, di kiri simbol (x 160…650, y 440…490 pada kanvas 800×600; tepi atas = baris atas bitmap)
        var diff = 0, total = 0
        for y in 440..<490 { for x in 160..<650 {
            let i = (y * 800 + x) * 4
            for c in 0..<3 { diff += abs(Int(withSymbol[i + c]) - Int(plain[i + c])); total += 255 }
        } }
        XCTAssertLessThan(Double(diff) / Double(total), 0.0005, "huruf biasa berubah gaya karena ada simbol besar di baris yang sama (selisih \(Double(diff) / Double(total)))")
    }

    func testTheSymbolItselfIsDrawnAtTheEndOfTheLine() throws {
        let m = try model()
        let withSymbol = try render("Answer promptly or I may have to leave early today@s4040ｩ@s2228", on: m)
        let plain = try render("Answer promptly or I may have to leave early today", on: m)
        var diff = 0
        for y in 430..<500 { for x in 650..<760 { let i = (y * 800 + x) * 4; for c in 0..<3 { diff += abs(Int(withSymbol[i + c]) - Int(plain[i + c])) } } }
        XCTAssertGreaterThan(diff, 3000, "simbol ☆ tidak tergambar")
    }
}

/// Tambalan Inggris Majikoi S menyisipkan `@s0001/0002` di pesan panjang: itu memilih baris ke-N tabel ukuran huruf `system.dat` (kolom 642…663: (18,24) (20,27) (22,30)=normal …), BUKAN font
/// setinggi 1–2 px (laporan pemain: "tulisannya kecil"). `@sAABB` biasa (AA > 0) tetap tinggi font BB.
final class ShrinkLevelTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    func testPatchShrinkTagSelectsATableRowNotAPixelHeight() {
        let p = parseMessageText("@s0002「For example」")
        XCTAssertEqual(p.sizeRuns.count, 1)
        XCTAssertEqual(p.sizeRuns[0].size, 27); XCTAssertEqual(p.sizeRuns[0].cell, 20)       // baris ke-2 tabel
        XCTAssertEqual(parseMessageText("@s0001X").sizeRuns[0].size, 24)
        XCTAssertEqual(parseMessageText("@s0001X").sizeRuns[0].cell, 18)
        let big = parseMessageText("@s4040X")
        XCTAssertEqual(big.sizeRuns[0].size, 40); XCTAssertEqual(big.sizeRuns[0].cell, 40)
    }

    func testSLinePitchMatchesTheWindowsGame() {
        // video Windows: garis panduan jarak 34 (pesan normal, tinggi 30 + 4) dan 31 (`@s0002`, tinggi 27 + 4)
        func pitch(_ runs: [SizeRun]) -> Double {
            let a = NSMutableAttributedString(string: "a\nb\n"); let l = CTFramesetterCreateWithAttributedString(a)
            let f = CTFramesetterCreateFrame(l, CFRange(location: 0, length: 0), CGPath(rect: CGRect(x: 0, y: 0, width: 1000, height: 600), transform: nil), nil)
            let lines = CTFrameGetLines(f) as! [CTLine]
            let t = SceneRenderer.lineTops(lines: lines, text: "a\nb\n", runs: runs, isS: true, sBase: 30, sGap: 4)
            return t[1] - t[0]
        }
        XCTAssertEqual(pitch([]), 34)
        XCTAssertEqual(pitch([SizeRun(offset: 0, size: 27, cell: 20)]), 31)
        XCTAssertEqual(SceneRenderer.SLayout.baseline(bb: 30, top: 465), 489); XCTAssertEqual(SceneRenderer.SLayout.baseline(bb: 27, top: 465), 486)
        XCTAssertEqual(SceneRenderer.SLayout.hang("「Only", runs: []), 22); XCTAssertEqual(SceneRenderer.SLayout.hang("Only", runs: []), 0)
    }

    /// Nilai tata letak S harus dibaca dari `system.dat` S (bukan angka tetap): kotak teks (170, 425 + 40, lebar 600) dan tabel ukuran huruf.
    func testSLayoutComesFromSystemDat() throws {
        let folder = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Majikoi S/Majikoi! Love Me Seriously! S")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: folder.path), "folder S tidak ada")
        let a = try GameAssets(folder: folder)
        XCTAssertEqual(SceneRenderer.SLayout.left(a), 170); XCTAssertEqual(SceneRenderer.SLayout.top(a), 465); XCTAssertEqual(a.sysInt(290), 600)
        XCTAssertEqual(a.sTextRows.map { $0.h }, [24, 27, 30, 36, 42, 48]); XCTAssertEqual(a.sTextRows.map { $0.w }, [18, 20, 22, 25, 28, 32]); XCTAssertEqual(a.sLineGap, 4)
        XCTAssertEqual(SceneRenderer.SLayout.bodySize(a), 30)
    }

    /// Nilai awal Config S = `system.dat` lewat deskriptor exe (`ConfigMapS.applyExeDefaults`): volume 32/24/32…, kursor sistem, ctrl/shift/klik dari bit 1·2·4·8.
    func testSConfigDefaultsComeFromSystemDat() throws {
        let folder = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Majikoi S/Majikoi! Love Me Seriously! S")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: folder.path), "folder S tidak ada")
        let a = try GameAssets(folder: folder)
        let s = PlayerSettings.defaults(for: a)
        XCTAssertEqual([s.masterVolume, s.bgmVolume, s.seVolume, s.voiceVolume, s.systemVolume], [32, 24, 32, 32, 32])
        XCTAssertEqual([s.transitionSpeed, s.spriteSpeed, s.windowSpeed, s.menuSpeed, s.textSpeed, s.autoSpeed, s.skipSpeed], [16, 16, 24, 16, 16, 16, 8])
        // klik kanan = tutup jendela; tengah/C/ctrl = skip yang sudah dibaca; B = tutup; shift = auto
        func sel(_ g: Int) -> Int { s.options[String(g)] ?? ConfigStore.radioDefaults[g] ?? g }
        XCTAssertEqual([sel(176), sel(180), sel(184), sel(188), sel(192), sel(196)], [176, 182, 184, 190, 194, 197])
        XCTAssertEqual(sel(71), 73)                       // kursor bawaan = kursor sistem (S 122)
        XCTAssertEqual(sel(1091), 1092); XCTAssertEqual(sel(1103), 1104); XCTAssertEqual(sel(1105), 1106)
        XCTAssertEqual(s.options["1111"], 1); XCTAssertEqual(s.options["1113"], 0); XCTAssertEqual(s.options["1127"], 0)
        XCTAssertEqual(sel(137), 139)                      // gradasi huruf "Apply" (S 193 = nilai 2), sama dengan bawaan Majikoi 1
        XCTAssertEqual(sel(144), 145); XCTAssertEqual(sel(147), 148)     // tepi huruf "slightly" (S 199), bayangan "slightly" (S 202)
        XCTAssertFalse(s.skipUnread); XCTAssertTrue(s.quicksaveEnabled); XCTAssertTrue(s.confirm.allSatisfy { $0 })
    }
}
