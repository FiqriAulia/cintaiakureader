import Foundation

extension ScriptInterpreter {
    /// Dipakai saat eksekusi berhenti di `.unknownValueBranch` dan pengguna (mode debug) memaksa nilai kondisi: A diganti, tidak lagi tak diketahui.
    public func forceA(_ value: Int32) { a = value; resolveUnknownA() }
}
