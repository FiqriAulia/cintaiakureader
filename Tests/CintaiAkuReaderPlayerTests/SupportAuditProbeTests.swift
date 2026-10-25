import XCTest
@testable import CintaiAkuReaderPlayer

final class SupportAuditProbeTests: XCTestCase {
    func testPrint() throws {
        guard let spec = ProcessInfo.processInfo.environment["CINTAIAKUREADER_SUPPORT_LIST"] else { return }
        var by: [String: [String]] = [:]
        for t in spec.split(separator: " ") {
            let p = t.split(separator: ","); guard p.count == 2, let f = Int(p[0].dropFirst(2), radix: 16) else { continue }
            by["\(PlayerFunctions.support(f))", default: []].append("0x\(String(f, radix: 16))×\(p[1])")
        }
        for (k, v) in by.sorted(by: { $0.key < $1.key }) { print("SUP \(k) (\(v.count)):", v.joined(separator: " ")) }
    }
}
