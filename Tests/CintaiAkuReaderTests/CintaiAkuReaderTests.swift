import XCTest
import CryptoKit
@testable import CintaiAkuReader

final class CintaiAkuReaderTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(CintaiAkuReaderTests.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    // Lokasi data bisa diganti lewat environment (CINTAIAKUREADER_GAME_DIR, CINTAIAKUREADER_SAMPLE_DIR).
    static let gameDir = URL(fileURLWithPath: ProcessInfo.processInfo.environment["CINTAIAKUREADER_GAME_DIR"]
        ?? "/atur-CINTAIAKUREADER_GAME_DIR")
    static let sampleDir = URL(fileURLWithPath: ProcessInfo.processInfo.environment["CINTAIAKUREADER_SAMPLE_DIR"]
        ?? "/atur-CINTAIAKUREADER_SAMPLE_DIR")
    /// Folder game ada? Tes yang membacanya dilewati (XCTSkip) bila tidak.
    static var available: Bool { FileManager.default.fileExists(atPath: gameDir.appendingPathComponent("Script.pac").path) }
    static let sampleName = "act_t_チュートリアル.bin"

    func sha(_ d: Data) -> String { SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined() }

    /// Hasil read() harus identik dengan hasil ekstraksi GARbro.
    func testScriptSampleMatchesGARbroExtraction() throws {
        let lib = CintaiAkuReaderLibrary()
        try lib.open(path: Self.gameDir.appendingPathComponent("Script.pac"))
        let got = try lib.read(Self.sampleName)
        let ref = try Data(contentsOf: Self.sampleDir.appendingPathComponent(Self.sampleName))
        XCTAssertEqual(got.count, 58239)
        XCTAssertEqual(sha(got), sha(ref))
        XCTAssertEqual(got, ref)
    }

    func testIndexMetadata() throws {
        let arc = try CintaiAkuReaderArchive(path: Self.gameDir.appendingPathComponent("Script.pac"))
        XCTAssertEqual(arc.packType, .deflate)
        XCTAssertEqual(arc.entries.count, 27)
        let e = try XCTUnwrap(arc.entries.first { $0.name == Self.sampleName })
        XCTAssertEqual(e.size, 9088)
        XCTAssertEqual(e.unpackedSize, 58239)
    }

    func testFolderOpensAllArchivesAndListsEntries() throws {
        let lib = try CintaiAkuReaderLibrary.openFolder(Self.gameDir)
        XCTAssertEqual(lib.archives.count, 13)
        XCTAssertTrue(lib.list().contains(Self.sampleName))
        XCTAssertThrowsError(try lib.read("tidak-ada.bin"))
    }

    /// Arsip tanpa kompresi (Voice*.pac, type 0): ukuran harus sama dengan index.
    func testUncompressedArchiveEntryRoundTrip() throws {
        let arc = try CintaiAkuReaderArchive(path: Self.gameDir.appendingPathComponent("Se.pac"))
        XCTAssertEqual(arc.packType, .none)
        let e = try XCTUnwrap(arc.entries.first)
        XCTAssertEqual(try arc.read(e).count, e.unpackedSize)
    }

    /// Dua arsip memuat nama yang sama: yang dibuka belakangan menang.
    func testLaterArchiveOverridesEarlier() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let src = Self.gameDir.appendingPathComponent("Script.pac")
        let a = tmp.appendingPathComponent("Script.pac"), b = tmp.appendingPathComponent("Update3.pac")
        try FileManager.default.copyItem(at: src, to: a)
        try FileManager.default.copyItem(at: src, to: b)
        let lib = try CintaiAkuReaderLibrary.openFolder(tmp)
        XCTAssertEqual(lib.locate(Self.sampleName)?.archive.url.lastPathComponent, "Update3.pac")
        XCTAssertEqual(lib.overrides.count, 27)
    }

    func testHuffmanRejectsTruncatedStream() throws {
        let bytes: [UInt8] = [0xFF, 0xFF]
        try bytes.withUnsafeBytes { XCTAssertThrowsError(try HuffmanDecoder.decode($0, unpackedSize: 10)) }
    }
}
