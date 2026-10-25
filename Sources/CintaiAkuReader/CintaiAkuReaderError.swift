import Foundation

public enum CintaiAkuReaderError: Error, CustomStringConvertible {
    case notAPac(String)
    case invalidIndex(String)
    case unsupportedCompression(Int32)
    case corruptData(String)
    case entryNotFound(String)

    public var description: String {
        switch self {
        case .notAPac(let s): return "bukan arsip PAC: \(s)"
        case .invalidIndex(let s): return "index tidak valid: \(s)"
        case .unsupportedCompression(let t): return "tipe kompresi \(t) belum didukung"
        case .corruptData(let s): return "data rusak: \(s)"
        case .entryNotFound(let s): return "entri tidak ditemukan: \(s)"
        }
    }
}
