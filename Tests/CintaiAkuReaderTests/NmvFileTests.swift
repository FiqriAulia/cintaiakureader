import XCTest
@testable import CintaiAkuReader

/// `.nmv` Majikoi S. Dilewati bila folder game S tidak ada di `~/Majikoi S/`.
final class NmvFileTests: XCTestCase {
    static let folder = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Majikoi S/Majikoi! Love Me Seriously! S no english")

    private func allNmv() throws -> [(String, Data)] {
        let pacs = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil))?.filter { $0.pathExtension.lowercased() == "pac" } ?? []
        try XCTSkipUnless(!pacs.isEmpty, "folder Majikoi S tidak ada")
        var out: [(String, Data)] = []
        for p in pacs.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let lib = CintaiAkuReaderLibrary(); guard (try? lib.open(path: p)) != nil else { continue }
            for n in lib.list() where n.lowercased().hasSuffix(".nmv") { out.append((n, try lib.read(n))) }
        }
        return out
    }

    /// Kecepatan dekode (ms per frame) untuk kartu judul 800×600 dan kisaran lain — pemutaran 60 fps butuh < 16 ms atau dekode di latar belakang.
    func testDecodeSpeed() throws {
        guard ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_NMVSPEED"] != nil else { throw XCTSkip("probe") }
        guard let (_, d) = try allNmv().first(where: { $0.0.hasPrefix("2009年5") }) else { throw XCTSkip("sampel tidak ada") }
        let f = try NmvFile(d)
        let t0 = Date()
        for i in stride(from: 0, to: 60, by: 3) { _ = try f.image(frame: i) }
        print("PROBE NMV rata-rata ms/frame:", Date().timeIntervalSince(t0) * 1000 / 20)
    }

    /// Env CINTAIAKUREADER_PROBE_NMVUSE=<berkas keluaran> → daftar skrip yang memakai tiap `.nmv` (dari string skrip).
    func testWhichScriptsUseNmv() throws {
        guard let out = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_NMVUSE"] else { throw XCTSkip("probe") }
        let pac = Self.folder.appendingPathComponent("Script.pac")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: pac.path), "folder S tidak ada")
        let lib = CintaiAkuReaderLibrary(); try lib.open(path: pac)
        var lines: [String] = []
        for n in lib.list() {
            guard let f = try? ScriptFile(data: try lib.read(n)) else { continue }
            let names = Set(f.rawStrings.indices.map { f.string($0) }.filter { $0.lowercased().hasSuffix(".nmv") })
            if !names.isEmpty { lines.append("\(n)\t\(names.sorted().joined(separator: "|"))") }
        }
        try lines.joined(separator: "\n").write(toFile: out, atomically: true, encoding: .utf8)
    }

    /// Setiap `.nmv` terparse dan SEMUA frame terdekode (JPEG terbaca, ukuran cocok); alfa terisi.
    func testAllNmvDecode() throws {
        let files = try allNmv()
        try XCTSkipIf(files.isEmpty, "tidak ada .nmv")
        var report: [String] = []
        if let dir = ProcessInfo.processInfo.environment["CINTAIAKUREADER_NMV_DUMP"] {
            for (n, d) in files { try? d.write(to: URL(fileURLWithPath: dir).appendingPathComponent(n)) }
            return
        }
        for (name, d) in files {
            let f: NmvFile
            do { f = try NmvFile(d) } catch { report.append("GAGAL \(name) \(d.count)B head=\([UInt8](d.prefix(24))): \(error)"); continue }
            var maxAlpha = 0
            for i in 0..<f.frameCount where i % 6 == 0 || i == f.frameCount - 1 {
                let px: [UInt8]
                do { px = try f.rgba(frame: i) } catch { report.append("GAGAL \(name) flag=\(f.flag) \(f.width)x\(f.height) frame \(i)/\(f.frameCount): \(error)"); break }
                XCTAssertEqual(px.count, f.width * f.height * 4, name)
                for k in stride(from: 3, to: px.count, by: 4) { maxAlpha = max(maxAlpha, Int(px[k])) }
            }
            if f.hasAlpha && maxAlpha == 0 { report.append("GAGAL \(name) alfa selalu 0") }
            report.append("\(name) flag=\(f.flag) alfa=\(f.hasAlpha) \(f.width)x\(f.height) frame=\(f.frameCount) durasi=\(f.duration)ms")
        }
        XCTAssertTrue(report.allSatisfy { !$0.hasPrefix("GAGAL") }, report.filter { $0.hasPrefix("GAGAL") }.joined(separator: "\n"))
        if let p = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_OUT"] { try? report.joined(separator: "\n").write(toFile: p + ".nmv.txt", atomically: true, encoding: .utf8) }
    }

    /// Kartu judul tanggal: 800×600, 251 frame, 33 ms/frame; frame ke-40 memuat teks putih di tengah-atas dan bukan di sudut.
    func testTitleCardSample() throws {
        guard let (name, d) = try allNmv().first(where: { $0.0.hasPrefix("2009") }) else { throw XCTSkip("sampel tidak ada") }
        let f = try NmvFile(d)
        XCTAssertEqual(name.hasSuffix(".nmv"), true)
        XCTAssertEqual([f.flag, f.width, f.height, f.frameCount], [3, 800, 600, 251])
        XCTAssertEqual(f.frameTimes.prefix(4), [0, 33, 66, 100])
        XCTAssertEqual(f.frameIndex(atMS: 70), 2); XCTAssertEqual(f.frameIndex(atMS: 999_999), 250)
        let px = try f.rgba(frame: 40)
        var covered = 0, white = 0
        for y in 230..<380 { for x in 150..<650 { let o = (y * 800 + x) * 4; if px[o + 3] > 200 { covered += 1; if px[o] > 200 && px[o + 1] > 200 { white += 1 } } } }
        XCTAssertGreaterThan(covered, 3000); XCTAssertGreaterThan(white, covered / 3, "teks putih berkontur hitam; arah baris benar")
        XCTAssertEqual(px[3], 0)   // sudut kiri-atas transparan
    }
}
