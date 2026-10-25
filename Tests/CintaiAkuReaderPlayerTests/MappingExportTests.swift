import XCTest
@testable import CintaiAkuReaderPlayer

/// Mengekspor tabel pemetaan Config edisi S ke `docs/data/` (tanpa game, tanpa teks game): `CINTAIAKUREADER_EXPORT_MAPPING=<folder> swift test --filter MappingExportTests`.
final class MappingExportTests: XCTestCase {
    func testExportConfigMapping() throws {
        guard let dir = ProcessInfo.processInfo.environment["CINTAIAKUREADER_EXPORT_MAPPING"] else { throw XCTSkip("CINTAIAKUREADER_EXPORT_MAPPING tidak diatur") }
        let url = URL(fileURLWithPath: dir)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var a = ["id_s\tid_aplikasi\tsetara_game1\ttab"]
        for s in 88...308 {
            let app = ConfigMapS.appID(s), g1 = ConfigMapS.toG1[s] != nil
            let tab = ConfigMapS.tab(ofS: s).map(String.init) ?? "-"
            a.append("\(s)\t\(app)\t\(g1 ? "ya" : "tidak")\t\(tab)")
        }
        try a.joined(separator: "\n").appending("\n").write(to: url.appendingPathComponent("config-s-ke-game1.tsv"), atomically: true, encoding: .utf8)
        var b = ["jenis\tid_s_pertama\tnilai_per_tombol\tkolom_system_dat"]
        for r in ConfigMapS.exeRadios { b.append("radio\t\(r.first)\t\(r.values.map(String.init).joined(separator: ","))\t\(r.col)") }
        for r in ConfigMapS.exeScalars { b.append("penggeser_atau_centang\t\(r.id)\t-\t\(r.col)") }
        try b.joined(separator: "\n").appending("\n").write(to: url.appendingPathComponent("config-s-nilai-awal.tsv"), atomically: true, encoding: .utf8)
        XCTAssertGreaterThan(a.count, 200); XCTAssertGreaterThan(b.count, 60)
    }
}
