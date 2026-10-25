import XCTest
import Darwin
@testable import CintaiAkuReaderPlayer
@testable import CintaiAkuReader

/// Laporan crash iPad: `EXC_BREAKPOINT` di `Data.init` (alokasi gagal) dengan `mapped file 7.1G`, total virtual 8,6 GB. Arsip tidak boleh dipetakan ke ruang alamat; dibaca per entri.
final class ArchiveMappingTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    private func virtualSize() -> UInt64 {
        var info = mach_task_basic_info(); var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let r = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count) } }
        return r == KERN_SUCCESS ? info.virtual_size : 0
    }

    func testOpeningTheWholeGameDoesNotMapTheArchives() throws {
        let before = virtualSize()
        let assets = try GameAssets(folder: PlayerTestEnv.gameDir)
        XCTAssertGreaterThan(assets.library.list().count, 1000)
        let grown = Double(virtualSize() - min(virtualSize(), before)) / 1_073_741_824
        XCTAssertLessThan(grown, 1.5, "membuka game menambah \(grown) GB ruang alamat virtual (sebelumnya ±7,3 GB karena mmap)")
    }

    func testEveryArchiveStillReadsItsFirstAndLastEntriesWithTheRightSize() throws {
        let fm = FileManager.default
        let pacs = try fm.contentsOfDirectory(at: PlayerTestEnv.gameDir, includingPropertiesForKeys: nil).filter { $0.pathExtension.lowercased() == "pac" }
        XCTAssertEqual(pacs.count, 13)
        for u in pacs {
            let a = try CintaiAkuReaderArchive(path: u)
            for e in [a.entries.first!, a.entries.last!] {
                let d = try a.read(e)
                XCTAssertEqual(d.count, e.isPacked ? e.unpackedSize : e.size, "\(u.lastPathComponent): \(e.name)")
            }
        }
    }

    func testArchiveFileReadsExactRangesAndClipsAtTheEnd() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-af-\(UUID().uuidString).bin")
        try Data((0..<1000).map { UInt8($0 % 251) }).write(to: url); defer { try? FileManager.default.removeItem(at: url) }
        let f = try ArchiveFile(url)
        XCTAssertEqual(f.size, 1000)
        XCTAssertEqual(try f.read(10..<14), Data([10, 11, 12, 13]))
        XCTAssertEqual(try f.read(990..<2000).count, 10)               // dipotong di akhir berkas
        XCTAssertEqual(try f.read(2000..<2100).count, 0)
        XCTAssertEqual(try f.read(500..<500).count, 0)
        XCTAssertThrowsError(try ArchiveFile(URL(fileURLWithPath: "/nonexistent-\(UUID().uuidString)")))
    }
}
