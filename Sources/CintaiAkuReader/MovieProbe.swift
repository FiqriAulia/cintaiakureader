import Foundation

/// Pemeriksaan header MPEG-1/2 program stream (.mpg) dari beberapa MB pertama; tidak mendekode apa pun.
public struct MovieProbe {
    public enum Container: String { case mpeg1SystemStream = "MPEG-1 system stream", mpeg2ProgramStream = "MPEG-2 program stream" }
    public let container: Container
    public let width: Int, height: Int
    public let frameRateCode: Int      // 5 = 30 fps pada MPEG-1
    public let hasMPEG2VideoExtension: Bool
    public let streamIds: [UInt8]      // 0xC0.. = audio MPEG, 0xE0.. = video, 0xBD = private

    public init?(prefix d: Data) {
        let b = [UInt8](d)
        func find(_ code: [UInt8], from: Int = 0) -> Int? {
            guard b.count > code.count, from <= b.count - code.count else { return nil }
            var i = from
            while i <= b.count - code.count { if Array(b[i..<(i + code.count)]) == code { return i }; i += 1 }
            return nil
        }
        guard let pack = find([0, 0, 1, 0xBA]), pack + 5 < b.count else { return nil }
        let marker = b[pack + 4]
        if marker >> 6 == 1 { container = .mpeg2ProgramStream } else if marker >> 4 == 2 { container = .mpeg1SystemStream } else { return nil }
        guard let seq = find([0, 0, 1, 0xB3]), seq + 8 < b.count else { return nil }
        width = Int(b[seq + 4]) << 4 | Int(b[seq + 5]) >> 4
        height = Int(b[seq + 5] & 0xF) << 8 | Int(b[seq + 6])
        frameRateCode = Int(b[seq + 7] & 0xF)
        hasMPEG2VideoExtension = b[seq..<min(seq + 60, b.count)].contains(0xB5) && find([0, 0, 1, 0xB5], from: seq) != nil
        var ids = Set<UInt8>()
        var i = 0
        while i + 4 <= b.count {
            if b[i] == 0, b[i + 1] == 0, b[i + 2] == 1, b[i + 3] >= 0xBD, b[i + 3] <= 0xEF { ids.insert(b[i + 3]) }
            i += 1
        }
        streamIds = ids.sorted()
    }
}
