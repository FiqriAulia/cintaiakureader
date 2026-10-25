import Foundation

/// Tabel `.dat` bertipe di Config.pac (fase 3a). Tata letak (terverifikasi pada 18 dari 19 berkas, docs/asset-formats.md):
///   [u32 jumlahKolom][jumlahKolom x u32 tipe][baris ... sampai akhir berkas]
///   tipe 1 = string CP932 diakhiri 0x00, tipe 2 = int32 little-endian. Jumlah baris tidak disimpan.
public struct DatTable {
    public enum ColumnType: UInt32 { case string = 1, int = 2 }
    public enum Cell: Equatable {
        case int(Int32)
        case string(String)
        public var intValue: Int32? { if case .int(let v) = self { return v } else { return nil } }
        public var stringValue: String? { if case .string(let s) = self { return s } else { return nil } }
    }

    public let columns: [ColumnType]
    public let rows: [[Cell]]

    public init(data: Data) throws {
        var pos = 0
        func u32() throws -> UInt32 {
            guard pos + 4 <= data.count else { throw CintaiAkuReaderError.corruptData("tabel .dat terpotong") }
            let i = data.startIndex + pos; pos += 4
            return UInt32(data[i]) | UInt32(data[i + 1]) << 8 | UInt32(data[i + 2]) << 16 | UInt32(data[i + 3]) << 24
        }
        let n = Int(try u32())
        guard n > 0, n <= 1024 else { throw CintaiAkuReaderError.corruptData("jumlah kolom tidak masuk akal: \(n)") }
        var cols: [ColumnType] = []
        for _ in 0..<n {
            guard let t = ColumnType(rawValue: try u32()) else { throw CintaiAkuReaderError.corruptData("tipe kolom tidak dikenal") }
            cols.append(t)
        }
        columns = cols
        var out: [[Cell]] = []
        while pos < data.count {
            var row: [Cell] = []
            for t in cols {
                switch t {
                case .int: row.append(.int(Int32(bitPattern: try u32())))
                case .string:
                    let start = data.startIndex + pos
                    guard let z = data[start...].firstIndex(of: 0) else { throw CintaiAkuReaderError.corruptData("string tanpa terminator") }
                    row.append(.string(ScriptFile.decode(data.subdata(in: start..<z))))
                    pos = z - data.startIndex + 1
                }
            }
            out.append(row)
        }
        rows = out
    }

    public func int(_ row: Int, _ col: Int) -> Int32? { rows[row][col].intValue }
    public func string(_ row: Int, _ col: Int) -> String? { rows[row][col].stringValue }
}
