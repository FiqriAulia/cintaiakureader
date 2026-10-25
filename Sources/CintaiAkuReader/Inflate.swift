import Foundation
import Compression

/// Dekompresi stream zlib (header 2 byte + deflate + adler32).
/// Compression.framework (COMPRESSION_ZLIB) memakai raw deflate, jadi header 2 byte dibuang
/// dan adler32 di ekor diabaikan; ukuran hasil dicocokkan dengan `unpackedSize` dari index.
enum Inflate {
    static func zlibDecode(_ src: UnsafeRawBufferPointer, unpackedSize: Int) throws -> Data {
        guard src.count >= 2, src[0] & 0x0F == 8, (Int(src[0]) << 8 | Int(src[1])) % 31 == 0 else {
            throw CintaiAkuReaderError.corruptData("header zlib tidak valid")
        }
        if unpackedSize == 0 { return Data() }
        var out = Data(count: unpackedSize)
        let written = out.withUnsafeMutableBytes { (dst: UnsafeMutableRawBufferPointer) -> Int in
            compression_decode_buffer(
                dst.bindMemory(to: UInt8.self).baseAddress!, unpackedSize,
                src.bindMemory(to: UInt8.self).baseAddress! + 2, src.count - 2,
                nil, COMPRESSION_ZLIB)
        }
        guard written == unpackedSize else {
            throw CintaiAkuReaderError.corruptData("deflate menghasilkan \(written) byte, diharapkan \(unpackedSize)")
        }
        return out
    }

    /// Seperti `zlibDecode` tetapi ukuran hasil tidak diketahui: `maxSize` hanya batas atas bufer.
    static func zlibDecode(_ src: UnsafeRawBufferPointer, maxSize: Int) throws -> Data {
        guard src.count >= 2, src[0] & 0x0F == 8, (Int(src[0]) << 8 | Int(src[1])) % 31 == 0 else {
            throw CintaiAkuReaderError.corruptData("header zlib tidak valid")
        }
        var out = Data(count: maxSize)
        let written = out.withUnsafeMutableBytes { (dst: UnsafeMutableRawBufferPointer) -> Int in
            compression_decode_buffer(
                dst.bindMemory(to: UInt8.self).baseAddress!, maxSize,
                src.bindMemory(to: UInt8.self).baseAddress! + 2, src.count - 2,
                nil, COMPRESSION_ZLIB)
        }
        guard written > 0, written < maxSize else { throw CintaiAkuReaderError.corruptData("deflate gagal atau melebihi \(maxSize) byte") }
        out.removeSubrange(written...)
        return out
    }
}

/// Dekompresi zlib publik untuk berkas simpanan asli (`Save\\Config.dat`, `Save\\Script.dat`): ukuran hasil diketahui dari kepala berkas.
public enum Zlib {
    public static func inflate(_ data: Data, size: Int) throws -> Data {
        try data.withUnsafeBytes { try Inflate.zlibDecode($0, unpackedSize: size) }
    }
}
