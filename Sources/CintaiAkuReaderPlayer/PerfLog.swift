import Foundation

/// Pencatat waktu untuk mencari penyebab kedip/lambat di perangkat nyata; HANYA aktif bila env `CINTAIAKUREADER_PERF` ada (tanpa biaya selain satu pemeriksaan bool).
/// Keluaran ke stdout (terlihat lewat `devicectl device process launch --console`).
public enum PerfLog {
    public static let enabled = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PERF"] != nil
    public static func log(_ s: @autoclosure () -> String) {
        guard enabled else { return }
        print("[PERF] " + s()); fflush(stdout)
    }
    @inline(__always) public static func now() -> CFAbsoluteTime { enabled ? CFAbsoluteTimeGetCurrent() : 0 }
    public static func ms(since t: CFAbsoluteTime) -> Double { (CFAbsoluteTimeGetCurrent() - t) * 1000 }
}
