import Foundation

/// Jenis string di pool script, ditentukan dari ISI string (heuristik, lihat docs/script-format.md §7).
/// Opcode 29/44 tidak membedakan nama/teks (distribusi isi keduanya identik), jadi tidak dipakai di sini.
public enum StringKind: String {
    case voiced      // "@vT00440001 teks..." (tag suara)
    case narration   // diawali spasi (narasi/pikiran, tanpa suara)
    case taggedText  // diawali tag lain, mis. "@hS02_KAZU_... teks", "@a teks"
    case empty
    case assetFile   // "Effect.bin", "CI000012.bmp", ...
    case assetID     // "SE022", "BGM03"
    case plain       // nama pembicara, label pilihan, dll. (tidak bisa dibedakan dari isi saja)

    public var isText: Bool { self == .voiced || self == .narration || self == .taggedText }
}

public struct DialogueLine: Equatable {
    /// Indeks string pool dari teks.
    public let poolIndex: Int
    /// String tepat sebelum teks di pool bila berjenis `plain` (nama pembicara); nil untuk narasi/tak ada.
    public let speaker: String?
    public let speakerIndex: Int?
    /// Id suara tanpa awalan "@v", mis. "T00440001"; nil bila tak bersuara.
    public let voice: String?
    /// Teks tanpa token suara; "@n" diganti baris baru. Tag lain (@s, @k, @h, @w, @a, ...) dibiarkan apa adanya.
    public let text: String
    /// String asli dari pool.
    public let rawText: String
    public let kind: StringKind
    /// Id entri (dari tabel entri) tempat string dirujuk oleh sebuah panggilan.
    public let entryId: Int32?
}

public enum TextItem: Equatable {
    case line(DialogueLine)
    /// String yang bukan teks dan tidak terpakai sebagai nama pembicara (aset, label, pilihan, nama yatim).
    case other(index: Int, kind: StringKind, text: String)
}

public enum ScriptTextReader {
    /// Pembaca teks linear berbasis STRUKTUR KODE (sejak fase 2c): teks = argumen `a3` panggilan `0x159`
    /// (nama pembicara = `a2`) atau `a0` panggilan `0x15a` (tanpa pembicara). Urutan = urutan string pool, yang sama
    /// dengan urutan rujukan oleh panggilan di kode (100%, 27 script). Setiap indeks pool muncul tepat satu kali:
    /// sebagai teks, sebagai nama pembicara dari teksnya, atau sebagai `.other` (aset, label pilihan, dll.).
    /// Jenis string (`kind`) tetap dari isi string, tetapi tidak lagi menentukan peran.
    public static func read(_ f: ScriptFile) -> [TextItem] {
        let n = f.rawStrings.count
        let strings = (0..<n).map { f.string($0) }
        let kinds = strings.map(classify)
        let entryOfString = entryIds(f)

        var speakerOf: [Int: Int] = [:]   // indeks teks -> indeks nama
        var bareText = Set<Int>()         // teks tanpa pembicara (0x15a)
        var speakerIndices = Set<Int>()
        for c in f.calls() {
            if c.function == 0x159, c.args.count == 4, c.args[2].isString, c.args[3].isString,
               Int(c.args[2].value) < n, Int(c.args[3].value) < n {
                speakerOf[Int(c.args[3].value)] = Int(c.args[2].value)
                speakerIndices.insert(Int(c.args[2].value))
            } else if c.function == 0x15a, c.args.count == 1, c.args[0].isString, Int(c.args[0].value) < n {
                bareText.insert(Int(c.args[0].value))
            }
        }

        var items: [TextItem] = []
        items.reserveCapacity(n)
        for k in 0..<n {
            if speakerIndices.contains(k), !speakerOf.keys.contains(k) { continue }   // dikonsumsi teksnya
            if speakerOf[k] != nil || bareText.contains(k) {
                let sIdx = speakerOf[k]
                let sName = sIdx.map { strings[$0] }
                let (voice, body) = splitVoice(strings[k])
                items.append(.line(DialogueLine(
                    poolIndex: k,
                    speaker: (sName?.isEmpty ?? true) ? nil : sName,
                    speakerIndex: sIdx, voice: voice,
                    text: body.replacingOccurrences(of: "@n", with: "\n"), rawText: strings[k],
                    kind: kinds[k].isText ? kinds[k] : .narration, entryId: entryOfString[k])))
            } else {
                items.append(.other(index: k, kind: kinds[k], text: strings[k]))
            }
        }
        return items
    }

    public static func classify(_ s: String) -> StringKind {
        if s.isEmpty { return .empty }
        if s.hasPrefix("@v") { return .voiced }
        if s.hasPrefix(" ") || s.hasPrefix("\u{3000}") { return .narration }
        if s.hasPrefix("@") { return .taggedText }
        if s.range(of: #"^[^ ]+\.(png|ogg|bmp|jpg|spm|bin|dat|csv|wav|mpg|ttf)$"#,
                   options: [.regularExpression, .caseInsensitive]) != nil { return .assetFile }
        if s.range(of: #"^(SE|BGM)\d+$"#, options: .regularExpression) != nil { return .assetID }
        return .plain
    }

    /// "@vT00440001 This is..." -> ("T00440001", "This is..."); token suara berhenti di spasi atau '@' berikutnya.
    public static func splitVoice(_ s: String) -> (voice: String?, body: String) {
        guard s.hasPrefix("@v") else { return (nil, s) }
        let rest = s.dropFirst(2)
        let tokenEnd = rest.firstIndex { !($0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_")) } ?? rest.endIndex
        let token = String(rest[rest.startIndex..<tokenEnd])
        guard !token.isEmpty else { return (nil, s) }
        var body = rest[tokenEnd...]
        if body.hasPrefix(" ") { body = body.dropFirst() }
        return (token, String(body))
    }

    /// entryId[k] = id entri (tabel entri) tempat string k dirujuk. Rujukan string yang sebenarnya adalah argumen
    /// panggilan berflag 1 (docs §8.1); setiap string pool dirujuk tepat sekali. nil bila tak ditemukan.
    static func entryIds(_ f: ScriptFile) -> [Int32?] {
        let n = f.rawStrings.count
        var out = [Int32?](repeating: nil, count: n)
        for c in f.calls() {
            let id = f.entryId(atSlot: c.slot)
            for a in c.args where a.isString && Int(a.value) < n && out[Int(a.value)] == nil { out[Int(a.value)] = id }
        }
        return out
    }

    // MARK: - Statistik

    public struct Stats {
        public var counts: [StringKind: Int] = [:]
        public var lines = 0, voicedWithSpeaker = 0, textWithoutSpeaker = 0
        public var orphanPlain = 0           // string `plain` yang tidak disusul teks
        public var total = 0
    }

    public static func stats(_ items: [TextItem], kinds: [StringKind]) -> Stats {
        var s = Stats(); s.total = kinds.count
        for k in kinds { s.counts[k, default: 0] += 1 }
        for it in items {
            switch it {
            case .line(let l):
                s.lines += 1
                if l.speaker != nil { if l.kind == .voiced { s.voicedWithSpeaker += 1 } } else { s.textWithoutSpeaker += 1 }
            case .other(_, let kind, _): if kind == .plain { s.orphanPlain += 1 }
            }
        }
        return s
    }
}
