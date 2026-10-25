import Foundation

/// Port dari GameRes.Compression.HuffmanDecompressor (GARbro, ArcFormats/HuffmanCompression.cs).
/// Bitstream MSB-first. Pohon ditulis rekursif: bit 1 = simpul dalam (kiri lalu kanan),
/// bit 0 = daun (8 bit berikutnya = byte).
enum HuffmanDecoder {
    private static let treeSize = 512

    static func decode(_ src: UnsafeRawBufferPointer, unpackedSize: Int) throws -> Data {
        var bitPos = 0
        let bitCount = src.count * 8

        @inline(__always) func bit() throws -> Int {
            guard bitPos < bitCount else {
                throw CintaiAkuReaderError.corruptData("stream Huffman berakhir terlalu cepat")
            }
            let b = Int(src[bitPos >> 3] >> UInt8(7 - (bitPos & 7))) & 1
            bitPos += 1
            return b
        }

        var lhs = [UInt16](repeating: 0, count: treeSize)
        var rhs = [UInt16](repeating: 0, count: treeSize)
        var token = 256

        func createTree() throws -> UInt16 {
            if try bit() != 0 {
                let v = token
                token += 1
                guard v < treeSize else {
                    throw CintaiAkuReaderError.corruptData("pohon Huffman melebihi \(treeSize) simpul")
                }
                lhs[v] = try createTree()
                rhs[v] = try createTree()
                return UInt16(v)
            }
            var byte = 0
            for _ in 0..<8 { byte = (byte << 1) | (try bit()) }
            return UInt16(byte)
        }

        let root = try createTree()
        var out = Data(count: unpackedSize)
        try out.withUnsafeMutableBytes { (dst: UnsafeMutableRawBufferPointer) in
            for i in 0..<unpackedSize {
                var sym = root
                while sym >= 0x100 {
                    sym = try bit() != 0 ? rhs[Int(sym)] : lhs[Int(sym)]
                }
                dst[i] = UInt8(truncatingIfNeeded: sym)
            }
        }
        return out
    }
}
