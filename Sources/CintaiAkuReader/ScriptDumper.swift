import Foundation

/// Cetak terbaca isi script. Anotasi bertanda `?` adalah DUGAAN (lihat docs/script-format.md);
/// yang tanpa tanda terverifikasi lintas script.
public enum ScriptDumper {
    public struct Options {
        public var from: Int
        public var count: Int?
        public var showHeader: Bool
        public init(from: Int = ScriptFile.commonPrefixSlots, count: Int? = nil, showHeader: Bool = true) {
            self.from = from; self.count = count; self.showHeader = showHeader
        }
    }

    public static func dump(_ f: ScriptFile, options: Options = Options()) -> String {
        var out = ""
        let n = f.rawStrings.count
        if options.showHeader {
            out += "slot: \(f.slotCount) (\(f.slotCount * 8) byte), identik-lintas-script s/d \(ScriptFile.commonPrefixSlots)\n"
            out += "string: \(n) @ 0x\(String(f.stringPoolRange.lowerBound, radix: 16))..0x\(String(f.stringPoolRange.upperBound, radix: 16))\n"
            out += "nama: \(f.names)\n"
            out += "entri: \(f.entries.map { String($0.id) }.joined(separator: ","))\n\n"
        }
        var callsBySlot: [Int: ScriptCall] = [:]
        for c in f.calls() { callsBySlot[c.slot] = c }
        let end = min(f.slotCount, options.from + (options.count ?? f.slotCount))
        var i = max(0, options.from)
        while i < end {
            let s = f.slot(i)
            let off = String(format: "%07x", i * 8)
            var note = ""
            switch s.tag {
            case 27:
                note = "ENTRY id=\(Int32(bitPattern: s.value))"
                if let tid = f.entryId(atSlot: i), tid != Int32(bitPattern: s.value) { note += " table-id=\(tid)" }
            case 28: note = "END_ENTRY"
            case 29 where i > 0 && f.slot(i - 1).tag == 27 && f.slot(i - 1).value == s.value:
                note = "(ulang id entry)"
            case 29 where s.value >= 0x10000 && i > 0 && f.slot(i - 1).tag == 7:
                note = String(format: "CALL? func=0x%x argc=%d", s.value & 0xFFFF, s.value >> 16)
                if let c = callsBySlot[i] { note += " " + describe(c, f) }
            case 29 where s.value < 0x10000 && i > 0 && f.slot(i - 1).tag == 7 && callsBySlot[i] != nil:
                note = String(format: "CALL? func=0x%x argc=0", s.value & 0xFFFF) + " " + describe(callsBySlot[i]!, f)
            default: break
            }
            out += "\(off) #\(i)\t\(String(s.value, radix: 16)):\(s.tag)\t\(note)\n"
            i += 1
        }
        return out
    }

    /// "name?(a, b$"..", ...)" — `?` = nama kandidat; argumen string ditampilkan sebagai teks.
    static func describe(_ c: ScriptCall, _ f: ScriptFile) -> String {
        let info = ScriptFunctions.info(c.function)
        let args = c.args.map { a -> String in
            if a.isString, Int(a.value) < f.rawStrings.count { return quote(f.string(Int(a.value))) }
            if a.value == 0x1869F { return "_" }
            return a.value >= 0xFFFF_0000 ? String(a.signed) : String(a.value)
        }.joined(separator: ", ")
        let name = info.map { "\($0.name)?[\($0.confidence.rawValue)]" } ?? "func_\(String(c.function, radix: 16))"
        return "\(name)(\(args))"
    }

    private static func quote(_ s: String) -> String {
        let t = s.replacingOccurrences(of: "\n", with: "\\n")
        return "\"" + (t.count > 70 ? String(t.prefix(70)) + "…" : t) + "\""
    }
}
