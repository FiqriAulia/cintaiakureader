import Foundation
import CintaiAkuReader
import CryptoKit

func sha256(_ d: Data) -> String {
    SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined()
}

func usage() -> Never {
    FileHandle.standardError.write(Data("""
    pemakaian:
      cintaiakureader-cli list <folder|file.pac>              daftar entri
      cintaiakureader-cli hash <folder|file.pac> <nama>       SHA-256 hasil read(nama)
      cintaiakureader-cli extract <folder|file.pac> <nama> <out>
      cintaiakureader-cli dump <folder|file.pac> <script.bin> [dari-slot] [jumlah-slot]   bongkar script
      cintaiakureader-cli disasm <folder|file.pac> <script.bin> [idEntri | @dari] [jumlah]   disassembler VM (opcode, operand; tanpa teks cerita)
      cintaiakureader-cli text <folder|file.pac> <script.bin>      pembaca teks linear (nama | suara | teks)
      cintaiakureader-cli textstats <folder|file.pac>              statistik klasifikasi string tiap script
      cintaiakureader-cli funcs <folder|file.pac>                  tabel fungsi (frekuensi, argc, jenis argumen, nama kandidat)
      cintaiakureader-cli funcpairs <folder|file.pac>              pasangan panggilan berurutan yang sering
      cintaiakureader-cli assetcheck <folder>                      cocokkan argumen dengan aset/entri nyata
      cintaiakureader-cli tables <folder>                          skema dan jumlah baris tiap .dat di Config.pac
      cintaiakureader-cli resolve <folder>                         selesaikan id sprite/latar/BGM di semua script lewat tabel .dat
      cintaiakureader-cli facedups <folder>                        analisis nama ganda di Face.pac vs stand.dat
      cintaiakureader-cli spmcheck <folder>                        bandingkan header .spm dengan ukuran PNG
      cintaiakureader-cli spmstats <folder>                        ukur .spm penuh (SpmDocument): EOF, keseragaman rekaman, varian di script
      cintaiakureader-cli imagesizes <folder>                      histogram ukuran gambar (header PNG/BMP) per arsip
      cintaiakureader-cli eventcheck <folder>                      event.dat: script + id entri ada? (tanpa mencetak judul)
      cintaiakureader-cli systemdat <folder>                       system.dat: satu baris dengan indeks kolom
      cintaiakureader-cli scriptinfo <folder|file.pac> <script.bin> struktur script: entri, fungsi, tujuan lompat (tanpa teks)
      cintaiakureader-cli movies <folder game>                     header berkas Movie/*.mpg
      cintaiakureader-cli verify <folder|file.pac>            dekompres semua entri, cek ukuran vs index

    """.utf8))
    exit(2)
}

struct Histogram {
    var c: [String: Int] = [:]
    mutating func add<T>(_ v: T) { c[String(describing: v), default: 0] += 1 }
    func summary(_ top: Int = 8) -> String { c.sorted { $0.value > $1.value || ($0.value == $1.value && $0.key < $1.key) }.prefix(top).map { "\($0.key)×\($0.value)" }.joined(separator: " ") + (c.count > top ? " …(+\(c.count - top))" : "") }
}

func load(_ path: String) throws -> CintaiAkuReaderLibrary {
    var isDir: ObjCBool = false
    let url = URL(fileURLWithPath: path)
    FileManager.default.fileExists(atPath: path, isDirectory: &isDir)
    if isDir.boolValue { return try CintaiAkuReaderLibrary.openFolder(url) }
    let lib = CintaiAkuReaderLibrary()
    try lib.open(path: url)
    return lib
}

let args = Array(CommandLine.arguments.dropFirst())
guard args.count >= 2 else { usage() }

do {
    let lib = try load(args[1])
    switch args[0] {
    case "list":
        for a in lib.archives {
            print("# \(a.url.lastPathComponent) type=\(a.packType) entri=\(a.entries.count)")
        }
        for n in lib.list() {
            let l = lib.locate(n)!
            print("\(l.archive.url.lastPathComponent)\t\(l.entry.offset)\t\(l.entry.size)\t\(l.entry.unpackedSize)\t\(l.entry.isPacked)\t\(n)")
        }
        for o in lib.overrides { print("# ditimpa: \(o.name) \(o.from) -> \(o.by)") }
    case "hash":
        guard args.count == 3 else { usage() }
        let d = try lib.read(args[2])
        print("\(d.count) byte  sha256 \(sha256(d))")
    case "extract":
        guard args.count == 4 else { usage() }
        try lib.read(args[2]).write(to: URL(fileURLWithPath: args[3]))
    case "verify":
        var ok = 0, bad = 0
        for n in lib.list() {
            let l = lib.locate(n)!
            do {
                let d = try l.archive.read(l.entry)
                if d.count == l.entry.unpackedSize { ok += 1 }
                else { bad += 1; print("UKURAN \(n): \(d.count) != \(l.entry.unpackedSize)") }
            } catch {
                bad += 1; print("GAGAL \(l.archive.url.lastPathComponent)/\(n): \(error)")
            }
        }
        print("ok=\(ok) gagal=\(bad) ditimpa=\(lib.overrides.count)")
        exit(bad == 0 ? 0 : 1)
    case "dump":
        guard args.count >= 3 else { usage() }
        let f = try ScriptFile(data: try lib.read(args[2]))
        var o = ScriptDumper.Options()
        if args.count > 3, let a = Int(args[3]) { o.from = a }
        if args.count > 4, let c = Int(args[4]) { o.count = c }
        print(ScriptDumper.dump(f, options: o), terminator: "")
    case "disasm":
        guard args.count >= 3 else { usage() }
        let f = try ScriptFile(data: try lib.read(args[2]))
        let code = f.instructions()
        var from = ScriptFile.commonPrefixSlots, count = 200
        if args.count > 3 {
            if args[3].hasPrefix("@"), let a = Int(args[3].dropFirst()) { from = a }
            else if let id = Int32(args[3]), let s = code.firstIndex(where: { $0.opcode == 27 && $0.operand == UInt32(bitPattern: id) }) {
                from = s; count = (code[s...].firstIndex { $0.opcode == 28 } ?? code.count - 1) - s + 1
            } else { FileHandle.standardError.write(Data("entri tidak ditemukan\n".utf8)); exit(1) }
        }
        if args.count > 4, let c = Int(args[4]) { count = c }
        print("instruksi=\(code.count) nama-variabel=\(f.names) penghitung-pernyataan=\(f.statementCount())")
        for k in from..<min(code.count, from + count) { print(VMDisassembler.format(code[k], index: k)) }
    case "text":
        guard args.count == 3 else { usage() }
        let f = try ScriptFile(data: try lib.read(args[2]))
        for it in ScriptTextReader.read(f) {
            switch it {
            case .line(let l):
                let sp = l.speaker ?? (l.speakerIndex != nil ? "" : "-")
                let ent = l.entryId.map { "e\($0)" } ?? "e?"
                print("[\(l.poolIndex)] \(ent) | \(sp) | \(l.voice ?? "-") | \(l.text.replacingOccurrences(of: "\n", with: "⏎"))")
            case .other(let i, let k, let t):
                print("[\(i)] ~\(k.rawValue) | \(t)")
            }
        }
    case "textstats":
        func pct(_ a: Int, _ b: Int) -> String { b == 0 ? "-" : String(format: "%.1f", 100 * Double(a) / Double(b)) }
        print("script\tstring\tvoiced%\tnarr%\ttagged%\tempty%\tassetF%\tassetID%\tplain%\tlines\tspeaker/voiced%\torphanPlain")
        for n in lib.list() where n.lowercased().hasSuffix(".bin") {
            guard let f = try? ScriptFile(data: try lib.read(n)) else { continue }
            let kinds = (0..<f.rawStrings.count).map { ScriptTextReader.classify(f.string($0)) }
            let st = ScriptTextReader.stats(ScriptTextReader.read(f), kinds: kinds)
            let c = { (k: StringKind) in pct(st.counts[k] ?? 0, st.total) }
            let voiced = st.counts[.voiced] ?? 0
            print("\(n)\t\(st.total)\t\(c(.voiced))\t\(c(.narration))\t\(c(.taggedText))\t\(c(.empty))\t\(c(.assetFile))\t\(c(.assetID))\t\(c(.plain))\t\(st.lines)\t\(pct(st.voicedWithSpeaker, voiced))\t\(st.orphanPlain)")
        }
    case "funcs", "funcpairs":
        let scripts: [(name: String, file: ScriptFile)] = lib.list().filter { $0.lowercased().hasSuffix(".bin") }
            .compactMap { n in (try? ScriptFile(data: try lib.read(n))).map { (n, $0) } }
        if args[0] == "funcpairs" {
            print("a\tb\tcount\tP(b|a)\tP(a|b)")
            for x in FunctionTable.bigrams(scripts).prefix(40) {
                print(String(format: "0x%x\t0x%x\t%d\t%.2f\t%.2f", x.a, x.b, x.count, x.pGivenA, x.pGivenB))
            }
        } else {
            let table = FunctionTable.build(scripts)
            print("func\tcalls\tscripts\targc\tcandidate\tconfidence\targs")
            for st in table.values.sorted(by: { $0.calls > $1.calls }) {
                let info = ScriptFunctions.info(st.function)
                let argc = st.argc.sorted { $0.value > $1.value }.map { st.argc.count > 1 ? "\($0.key)×\($0.value)" : "\($0.key)" }.joined(separator: "/")
                let a = st.args.enumerated().map { "a\($0.offset): \(FunctionTable.summary($0.element))" }.joined(separator: " | ")
                print("0x\(String(st.function, radix: 16))\t\(st.calls)\t\(st.scripts.count)\t\(argc)\t\(info?.name ?? "-")\t\(info?.confidence.rawValue ?? "belum-diketahui")\t\(a)")
            }
        }
    case "assetcheck":
        var tally: [String: (ok: Int, total: Int, miss: [String])] = [:]
        func chk(_ key: String, _ ok: Bool, _ what: @autoclosure () -> String) {
            var t = tally[key] ?? (0, 0, [])
            t.total += 1
            if ok { t.ok += 1 } else if t.miss.count < 5 { t.miss.append(what()) }
            tally[key] = t
        }
        let scriptNames = lib.list().filter { $0.lowercased().hasSuffix(".bin") }
        var files: [String: ScriptFile] = [:]
        for n in scriptNames { if let f = try? ScriptFile(data: try lib.read(n)) { files[n.lowercased()] = f } }
        let movieDir = URL(fileURLWithPath: args[1]).appendingPathComponent("Movie")
        var bgmMax = 0, bgmCount = lib.list().filter { $0.lowercased().hasPrefix("bgm") && $0.lowercased().hasSuffix(".ogg") }.count
        for (name, f) in files {
            let n = f.rawStrings.count
            func str(_ a: ScriptArg) -> String { Int(a.value) < n ? f.string(Int(a.value)) : "" }
            let ids = Set(f.entries.map { UInt32(bitPattern: $0.id) })
            for c in f.calls() {
                let a = c.args
                switch c.function {
                case 0x159 where a.count == 4:
                    chk("0x159 a2 string tepat sebelum a3 (nama = teks-1)", a[2].isString && a[3].isString && a[2].value + 1 == a[3].value, name)
                    chk("0x159 a3 adalah string teks (suara/narasi/tag)", a[3].isString && ScriptTextReader.classify(str(a[3])).isText, name)
                    let (v, _) = ScriptTextReader.splitVoice(str(a[3]))
                    if let v { chk("0x159 token suara = nama file di Voice*.pac", lib.locate(v + ".ogg") != nil, v) }
                case 0x174 where a.count >= 1: chk("0x174 a0 id SE ada di Se.pac", lib.locate(str(a[0]) + ".ogg")?.archive.url.lastPathComponent == "Se.pac", str(a[0]))
                case 0x175 where a.count >= 2: chk("0x175 a1 id SE ada di Se.pac", lib.locate(str(a[1]) + ".ogg")?.archive.url.lastPathComponent == "Se.pac", str(a[1]))
                case 0x16a where a.count >= 2:
                    let t = files[str(a[0]).lowercased()]
                    chk("0x16a a0 adalah script di Script.pac", t != nil, str(a[0]))
                    if let t { chk("0x16a a1 adalah id entri script tujuan", t.entries.contains { UInt32(bitPattern: $0.id) == a[1].value }, "\(str(a[0])):\(a[1].value)") }
                case 0x16b, 0x16c, 0x16e where a.count >= 1:
                    chk("0x\(String(c.function, radix: 16)) a0 adalah id entri di script yang sama", ids.contains(a[0].value), "\(name):\(a[0].value)")
                case 0x16d where a.count >= 2:
                    chk("0x16d a0 selalu Effect.bin", str(a[0]).lowercased() == "effect.bin", str(a[0]))
                    if let t = files["effect.bin"] { chk("0x16d a1 adalah id entri effect.bin", t.entries.contains { UInt32(bitPattern: $0.id) == a[1].value }, "\(a[1].value)") }
                case 0x44 where a.count >= 2, 0x45 where a.count >= 2:
                    chk("0x\(String(c.function, radix: 16)) a1 file ada di salah satu .pac", lib.locate(str(a[1])) != nil, str(a[1]))
                case 0xe where a.count >= 1:
                    chk("0xe a0 file ada di folder Movie/", FileManager.default.fileExists(atPath: movieDir.appendingPathComponent(str(a[0])).path), str(a[0]))
                case 0x180 where a.count >= 1:
                    bgmMax = max(bgmMax, Int(a[0].value))
                    chk("0x180 a0 < jumlah file Bgm.pac", Int(a[0].value) < bgmCount, "\(a[0].value)")
                default: break
                }
            }
        }
        for k in tally.keys.sorted() {
            let t = tally[k]!
            print(String(format: "%-62@ %6d/%-6d %6.2f%%  %@", k as NSString, t.ok, t.total, 100 * Double(t.ok) / Double(t.total), t.miss.isEmpty ? "" : "contoh gagal: \(t.miss)" as NSString))
        }
        print("BGM: indeks terbesar \(bgmMax), file Bgm.pac \(bgmCount)")
    case "tables":
        for n in lib.list() where n.lowercased().hasSuffix(".dat") {
            if let t = try? DatTable(data: try lib.read(n)) {
                print("\(n)\tkolom=\(t.columns.count)\ttipe=\(t.columns.map { String($0.rawValue) }.joined())\tbaris=\(t.rows.count)")
            } else { print("\(n)\tbukan tabel bertipe") }
        }
    case "facedups":
        func dims(_ d: Data) -> String {
            guard d.count > 24, d.prefix(4) == Data([0x89, 0x50, 0x4E, 0x47]) else { return "?" }
            func be(_ o: Int) -> Int { Int(d[o]) << 24 | Int(d[o + 1]) << 16 | Int(d[o + 2]) << 8 | Int(d[o + 3]) }
            return "\(be(16))x\(be(20))"
        }
        let arc = try CintaiAkuReaderArchive(path: URL(fileURLWithPath: args[1]).appendingPathComponent("Face.pac"))
        let tables = try AssetTables(library: lib)
        var rowsByFace: [String: [Int]] = [:]
        for (i, e) in tables.stand.enumerated() { rowsByFace[e.faceFile.lowercased(), default: []].append(i) }
        var entriesByName: [String: [PacEntry]] = [:]
        for e in arc.entries { entriesByName[e.name.lowercased(), default: []].append(e) }
        var pattern: [String: Int] = [:]
        var countMismatch: [String: Int] = [:]
        var same = 0, shown = 0
        var orderOK = 0, orderTotal = 0
        for (name, es) in entriesByName.sorted(by: { $0.key < $1.key }) {
            let rows = rowsByFace[name] ?? []
            if rows.count == es.count { same += 1 } else { countMismatch["entri \(es.count) / baris \(rows.count)", default: 0] += 1 }
            if es.count > 1 {
                // pola kesamaan isi menurut urutan arsip, mis. "AAB" = entri 1 == 2 != 3
                var seen: [Data: Character] = [:]; var sig = ""
                for e in es {
                    let d = try arc.read(e)
                    if let c = seen[d] { sig.append(c) } else { let c = Character(UnicodeScalar(UInt8(65 + seen.count))); seen[d] = c; sig.append(c) }
                }
                let suff = rows.map { String(tables.stand[$0].spriteName.suffix(1)) }.joined()
                pattern["\(sig) (akhiran baris: \(suff))", default: 0] += 1
            }
            if es.count > 1, rows.count == es.count {
                // hipotesis: entri ke-k (urutan arsip) <-> baris ke-k (urutan id); cek rasio ukuran sprite/wajah
                let fd = try es.map { dims(try arc.read($0)) }
                let sd = try rows.map { r -> String in
                    guard let png = lib.locate(tables.stand[r].spriteName + ".png") else { return "?" }
                    return dims(try png.archive.read(png.entry))
                }
                orderTotal += 1
                if shown < 6 { print(name, "entri:", fd, "baris:", rows.map { "\($0):\(tables.stand[$0].spriteName.suffix(1))" }, "sprite:", sd); shown += 1 }
                _ = orderOK
            }
        }
        for (k, v) in pattern.sorted(by: { $0.value > $1.value }).prefix(14) { print("pola \(k): \(v)") }
        print("jumlah tidak sama:", countMismatch.sorted { $0.value > $1.value })
        print("nama wajah unik: \(entriesByName.count); jumlah baris stand.dat == jumlah entri arsip: \(same); nama ganda dengan jumlah sama: \(orderTotal)")
    case "spmcheck":
        var t = [String: Int]()
        var failures = [String: [String]]()
        func note(_ k: String, _ ok: Bool, _ what: @autoclosure () -> String) {
            t[k + " ok", default: 0] += ok ? 1 : 0; t[k + " total", default: 0] += 1
            if !ok, (failures[k]?.count ?? 0) < 4 { failures[k, default: []].append(what()) }
        }
        let tables = try AssetTables(library: lib)
        for n in lib.list() where n.lowercased().hasSuffix(".spm") {
            guard let loc = lib.locate(n) else { continue }
            guard let spm = try? SpmFile(data: try loc.archive.read(loc.entry)) else { note("magic SPM VER-2.00", false, n); continue }
            note("magic SPM VER-2.00", true, n)
            note("rect (kanan-kiri, bawah-atas) == (lebar, tinggi)", spm.right - spm.left == spm.width && spm.bottom - spm.top == spm.height, n)
            note("jumlah nama .png di berkas == jumlahBagian", spm.partNames.count == spm.partCount, "\(n): \(spm.partNames.count) vs \(spm.partCount)")
            note("kolom flag == 1", spm.flag == 1, n)
            let base = String(n.dropLast(4)) + ".png"
            if let png = lib.locate(base), let sz = pngSize(try png.archive.read(png.entry)) {
                note("lebar/tinggi == ukuran PNG pasangan", sz.width == spm.width && sz.height == spm.height, "\(n): \(spm.width)x\(spm.height) vs \(sz)")
            } else { note("PNG pasangan ada", false, n) }
            note("semua nama bagian ada di Stand.pac", spm.partNames.allSatisfy { lib.locate($0) != nil }, n)
        }
        // stand.dat: kolom 'variant' = indeks bagian di .spm; nama bagian itu == "<spriteName>.png"
        var cache: [String: SpmFile?] = [:]
        for e in tables.stand {
            let key = e.spmFile.lowercased()
            if cache[key] == nil {
                cache[key] = lib.locate(e.spmFile).flatMap { try? SpmFile(data: try $0.archive.read($0.entry)) }
            }
            guard let spm = cache[key]! else { continue }
            let i = Int(e.variant)
            note("stand.dat: partNames[variant] == spriteName.png", i < spm.partNames.count && spm.partNames[i].lowercased() == (e.spriteName + ".png").lowercased(),
                 "\(e.spriteName) variant \(i) di \(e.spmFile): \(i < spm.partNames.count ? spm.partNames[i] : "-")")
        }
        let keys = Set(t.keys.map { $0.hasSuffix(" ok") ? String($0.dropLast(3)) : String($0.dropLast(6)) })
        for k in keys.sorted() { print(String(format: "%-56@ %5d/%-5d %@", k as NSString, t[k + " ok"] ?? 0, t[k + " total"] ?? 0, (failures[k] ?? []).isEmpty ? "" : "contoh gagal: \(failures[k]!)" as NSString)) }
    case "spmstats":
        var spmTotal = 0, spmOK = 0, trailingFiles = 0, trailingBytes = 0
        var fails: [String] = [], trailingBy: [String: Int] = [:]
        var nParts = Histogram(), nCells = Histogram(), maskNonZero = 0, extraCell = Histogram(), extraPart = Histogram()
        var checks: [String: (ok: Int, total: Int)] = [:]
        var curPac = ""
        func chk(_ k: String, _ ok: Bool) { let kk = "[\(curPac)] " + k; var t = checks[kk] ?? (0, 0); t.total += 1; if ok { t.ok += 1 }; checks[kk] = t }
        var docs: [String: SpmDocument] = [:]
        for n in lib.list() where n.lowercased().hasSuffix(".spm") {
            spmTotal += 1
            guard let loc = lib.locate(n), let doc = try? SpmDocument(data: try loc.archive.read(loc.entry)) else { fails.append(n.hasPrefix("S") ? String(n.prefix(3)) : "?"); continue }
            spmOK += 1; docs[n.lowercased()] = doc; curPac = loc.archive.url.deletingPathExtension().lastPathComponent
            if !doc.trailing.isEmpty { trailingFiles += 1; trailingBytes += doc.trailing.count; trailingBy[loc.archive.url.lastPathComponent, default: 0] += 1 }
            nParts.add(doc.parts.count)
            chk("sel 0 pada setiap bagian identik dengan sel 0 bagian 0", doc.parts.allSatisfy { $0.cells.first == doc.parts[0].cells.first })
            chk("kunci rect bagian == rect sel 0 bagian itu", doc.parts.allSatisfy { $0.cells.first?.dest == $0.rect })
            chk("lebar/tinggi bagian == ukuran rect", doc.parts.allSatisfy { Int($0.width) == $0.rect.width && Int($0.height) == $0.rect.height })
            chk("jumlah nama == jumlah bagian", doc.names.count == doc.parts.count)
            chk("jumlah gerakan == jumlah bagian", doc.motions.count == doc.parts.count)
            for part in doc.parts {
                nCells.add(part.cells.count)
                if part.mask != 0 { maskNonZero += 1 }
                extraPart.add(part.extra.map(String.init).joined(separator: ","))
                for c in part.cells {
                    chk("indeks nama sel < jumlah nama", c.nameIndex < doc.names.count)
                    chk("ukuran sel == ukuran rect dest", Int(c.width) == c.dest.width && Int(c.height) == c.dest.height)
                    chk("rect sumber == (0,0,w,h)", c.src == SpmRect(left: 0, top: 0, right: c.width, bottom: c.height))
                    extraCell.add(c.extra.map(String.init).joined(separator: ","))
                    if let nm = doc.pngName(c), let png = lib.locate(nm), let sz = pngSize(try png.archive.read(png.entry)) {
                        chk("ukuran PNG nyata == ukuran sel", sz.width == Int(c.width) && sz.height == Int(c.height))
                        chk("rect sumber di dalam PNG nyata", c.src.right <= Int32(sz.width) && c.src.bottom <= Int32(sz.height))
                    } else { chk("PNG sel ada di arsip", false) }
                }
            }
        }
        print("spm: \(spmTotal) berkas, \(spmOK) terbaca penuh; gagal: \(fails.count) \(Set(fails).sorted().prefix(5))")
        print("ekor tak terbaca loader: \(trailingFiles) berkas, \(trailingBytes) byte; per arsip \(trailingBy)")
        print("jumlah bagian per berkas:", nParts.summary()); print("sel per bagian:", nCells.summary())
        print("bagian dengan mask != 0:", maskNonZero, " extra bagian:", extraPart.summary(5), " extra sel:", extraCell.summary(5))
        for k in checks.keys.sorted() { print(String(format: "%-62@ %6d/%-6d", k as NSString, checks[k]!.ok, checks[k]!.total)) }
        // stand.dat: kolom 4 = indeks bagian; PNG bagian == sel terakhir bagian itu
        let tables = try AssetTables(library: lib)
        var st: [String: (ok: Int, total: Int)] = [:]
        func chk2(_ k: String, _ ok: Bool) { var t = st[k] ?? (0, 0); t.total += 1; if ok { t.ok += 1 }; st[k] = t }
        var standVariantNonZero = 0
        var standMismatch: [String] = []
        for e in tables.stand {
            guard let doc = docs[e.spmFile.lowercased()] else { chk2("stand.dat: .spm ada dan terbaca", false); continue }
            chk2("stand.dat: .spm ada dan terbaca", true)
            let v = Int(e.variant)
            if v != 0 { standVariantNonZero += 1 }
            guard v >= 0, v < doc.parts.count else { chk2("stand.dat: variant < jumlah bagian", false); continue }
            chk2("stand.dat: variant < jumlah bagian", true)
            let cells = doc.parts[v].cells
            let match = cells.last.flatMap(doc.pngName)?.lowercased() == (e.spriteName + ".png").lowercased()
            chk2("stand.dat: spriteName.png == PNG sel terakhir bagian[variant]", match)
            if !match, standMismatch.count < 6 { standMismatch.append("\(e.spmFile) v\(v) sprite=\(e.spriteName) parts=\(doc.parts.count) names=\(doc.names.count) cells=\(cells.map { doc.pngName($0) ?? "?" })") }
            chk2("variant == 0 → 1 sel; variant != 0 → 2 sel", v == 0 ? cells.count == 1 : cells.count == 2)
        }
        for m in standMismatch { print("  contoh: \(m)") }
        print("stand.dat: \(tables.stand.count) baris, variant != 0: \(standVariantNonZero)")
        for k in st.keys.sorted() { print(String(format: "%-62@ %6d/%-6d", k as NSString, st[k]!.ok, st[k]!.total)) }
        // pemanggilan 0x120/0x121 di semua script, dikelompokkan per kode sprite "Sxx" (tanpa nama)
        var total = 0, nonZero = 0
        var byChar: [String: (calls: Int, part: Int, spm: Set<String>, variants: Set<Int>)] = [:]
        var spmUsed = Set<String>(), spmUsedNonZero = Set<String>()
        for n in lib.list().filter({ $0.lowercased().hasSuffix(".bin") }) {
            guard let f = try? ScriptFile(data: try lib.read(n)) else { continue }
            for c in f.calls() where (c.function == 0x120 || c.function == 0x121) && c.args.count >= 2 {
                guard let e = tables.stand.indices.contains(Int(c.args[1].value)) ? tables.stand[Int(c.args[1].value)] : nil else { continue }
                total += 1
                let code = String(e.spmFile.prefix(3))
                var t = byChar[code] ?? (0, 0, [], [])
                t.calls += 1; t.spm.insert(e.spmFile.lowercased()); t.variants.insert(Int(e.variant))
                spmUsed.insert(e.spmFile.lowercased())
                if e.variant != 0 { nonZero += 1; t.part += 1; spmUsedNonZero.insert(e.spmFile.lowercased()) }
                byChar[code] = t
            }
        }
        print("0x120/0x121: \(total) panggilan, variant != 0: \(nonZero) (\(total == 0 ? 0 : nonZero * 100 / total)%); .spm berbeda dipakai: \(spmUsed.count), di antaranya dengan variant != 0: \(spmUsedNonZero.count)")
        print("per kode sprite: \(byChar.count) kelompok; (kode: panggilan/variant!=0/.spm berbeda/varian berbeda), 8 teratas menurut panggilan:")
        for (k, v) in byChar.sorted(by: { $0.value.calls > $1.value.calls }).prefix(8) { print("  \(k): \(v.calls)/\(v.part)/\(v.spm.count)/\(v.variants.count)") }
        let ratios = byChar.values.map { Double($0.part) / Double($0.calls) }.sorted()
        if let lo = ratios.first, let hi = ratios.last { print(String(format: "  rasio variant!=0 per kelompok: min %.2f median %.2f maks %.2f", lo, ratios[ratios.count / 2], hi)) }
    case "bgstats":
        let tables = try AssetTables(library: lib)
        var ovInside = (ok: 0, total: 0), ovCenter = (ok: 0, total: 0)
        var withOverlay = 0, ovSizes = Histogram(), ovExtra = Histogram(), mainSizes = Histogram(), fillH = Histogram(), extraLen = Histogram()
        for v in tables.visual {
            fillH.add(v.fill.map(String.init).joined(separator: ","))
            extraLen.add(v.extra.count)
            if let m = lib.locate(v.file), let sz = imageSize(try m.archive.read(m.entry)) { mainSizes.add("\(sz.width)x\(sz.height)") }
            guard !v.overlay.isEmpty else { continue }
            withOverlay += 1
            ovExtra.add(v.extra.prefix(2).map(String.init).joined(separator: ","))
            if let o = lib.locate(v.overlay), let sz = imageSize(try o.archive.read(o.entry)) {
                ovSizes.add("\(sz.width)x\(sz.height)")
                if let m = lib.locate(v.file), let ms = imageSize(try m.archive.read(m.entry)) {
                    ovInside.total += 1
                    if v.extra[0] >= 0, v.extra[1] >= 0, Int(v.extra[0]) + sz.width <= ms.width, Int(v.extra[1]) + sz.height <= ms.height { ovInside.ok += 1 }
                    // alternatif: offset = pusat overlay
                    let cx = Int(v.extra[0]) - sz.width / 2, cy = Int(v.extra[1]) - sz.height / 2
                    if cx >= 0, cy >= 0, cx + sz.width <= ms.width, cy + sz.height <= ms.height { ovCenter.ok += 1 }
                }
            }
        }
        print("overlay + offset(x,y) sebagai sudut kiri-atas masuk di dalam latar: \(ovInside.ok)/\(ovInside.total); sebagai pusat: \(ovCenter.ok)/\(ovInside.total)")
        print("visual.dat: \(tables.visual.count) baris, dengan overlay: \(withOverlay)")
        print("fill:", fillH.summary(5)); print("jumlah kolom extra:", extraLen.summary(5))
        print("ukuran gambar utama:", mainSizes.summary(6)); print("ukuran overlay:", ovSizes.summary(6)); print("offset overlay (extra[0],extra[1]):", ovExtra.summary(8))
        var a1 = Histogram(), a2 = Histogram(), a3 = Histogram(), a4 = Histogram(), calls = 0, callsOverlay = 0, a1WithOverlay = Histogram()
        for n in lib.list().filter({ $0.lowercased().hasSuffix(".bin") }) {
            guard let f = try? ScriptFile(data: try lib.read(n)) else { continue }
            for c in f.calls() where c.function == 0xae && c.args.count == 5 {
                calls += 1; a1.add(c.args[1].signed); a2.add(c.args[2].signed); a3.add(c.args[3].signed); a4.add(c.args[4].signed)
                let i = Int(c.args[0].value)
                if i < tables.visual.count, !tables.visual[i].overlay.isEmpty { callsOverlay += 1; a1WithOverlay.add(c.args[1].signed) }
            }
        }
        print("0xae: \(calls) panggilan, indeks ber-overlay: \(callsOverlay)")
        print("a1:", a1.summary(6), "| a1 pada panggilan ber-overlay:", a1WithOverlay.summary(6)); print("a2:", a2.summary(6)); print("a3:", a3.summary(4)); print("a4:", a4.summary(4))
    case "sprstats":
        let t = try DatTable(data: try lib.read("standpos.dat"))
        print("standpos.dat: \(t.rows.count) baris;", t.rows.prefix(30).enumerated().map { "\($0.offset):(\($0.element.map { String($0.intValue ?? -9999) }.joined(separator: ",")))" }.joined(separator: " "))
        var h: [Int: [String: Int]] = [:], calls = [Int: Int]()
        for n in lib.list().filter({ $0.lowercased().hasSuffix(".bin") }) {
            guard let f = try? ScriptFile(data: try lib.read(n)) else { continue }
            for c in f.calls() where c.function == 0x120 || c.function == 0x121 {
                calls[c.function, default: 0] += 1
                for (i, a) in c.args.enumerated() where i != 1 && i != 0 { h[c.function * 100 + i, default: [:]][String(a.signed), default: 0] += 1 }
            }
        }
        print("calls:", calls)
        var l120 = Histogram(), l121 = Histogram()
        for n in lib.list().filter({ $0.lowercased().hasSuffix(".bin") }) {
            guard let f = try? ScriptFile(data: try lib.read(n)) else { continue }
            for c in f.calls() where (c.function == 0x120 || c.function == 0x121) && !c.args.isEmpty { if c.function == 0x120 { l120.add(c.args[0].signed) } else { l121.add(c.args[0].signed) } }
        }
        print("layer a0 0x120:", l120.summary(30)); print("layer a0 0x121:", l121.summary(30))
        for k in h.keys.sorted() { print("0x\(String(k / 100, radix: 16)) a\(k % 100):", h[k]!.sorted { $0.value > $1.value }.prefix(9).map { "\($0.key)×\($0.value)" }.joined(separator: " "), h[k]!.count > 9 ? "…(\(h[k]!.count) nilai)" : "") }
    case "winstats":
        // 0x157 (a0, a1) versus pesan 0x159 di urutan berkas: pembicara bernama? id sprite >= 0? id karakter >= 0? (hanya angka)
        var tab: [String: Int] = [:], beginArgs: [String: Int] = [:], textOnly: [String: Int] = [:]
        for n in lib.list().filter({ $0.lowercased().hasSuffix(".bin") }) {
            guard let f = try? ScriptFile(data: try lib.read(n)) else { continue }
            var style = "tanpa-Begin", open = false
            for c in f.calls() {
                switch c.function {
                case 0x157: style = "a0=\(c.args.first?.signed ?? -99),a1=\(c.args.count > 1 ? c.args[1].signed : -99)"; open = true; beginArgs[style, default: 0] += 1
                case 0x158: style = "tanpa-Begin"; open = false
                case 0x15a: textOnly[open ? style : "di-luar-jendela", default: 0] += 1
                case 0x159 where c.args.count > 3:
                    var name = ""; if c.args[2].isString { name = f.string(Int(c.args[2].value)) }
                    tab["\(open ? style : "di-luar-jendela") | nama=\(name.isEmpty ? "kosong" : "ada") | sprite=\(c.args[1].signed >= 0 ? ">=0" : "-1") | char=\(c.args[0].signed >= 0 ? ">=0" : "-1")", default: 0] += 1
                default: break
                }
            }
        }
        print("0x157 argumen:"); for k in beginArgs.keys.sorted() { print("  \(k): \(beginArgs[k]!)") }
        print("0x159 per (gaya | nama | sprite | char):"); for k in tab.keys.sorted() { print("  \(k): \(tab[k]!)") }
        print("0x15a per gaya:"); for k in textOnly.keys.sorted() { print("  \(k): \(textOnly[k]!)") }
    case "afstats":
        // 0xaf (FUN_00450310: g_SceneHidden = 0): jumlah, fungsi sebelum/sesudahnya (hanya angka)
        var n = 0, before: [Int: Int] = [:], after: [Int: Int] = [:], files = Set<String>()
        for nm in lib.list().filter({ $0.lowercased().hasSuffix(".bin") }) {
            guard let f = try? ScriptFile(data: try lib.read(nm)) else { continue }
            let cs = f.calls()
            for (i, c) in cs.enumerated() where c.function == 0xaf {
                n += 1; files.insert(nm)
                if i > 0 { before[cs[i - 1].function, default: 0] += 1 }
                if i + 1 < cs.count { after[cs[i + 1].function, default: 0] += 1 }
            }
        }
        func fmt(_ d: [Int: Int]) -> String { d.sorted { $0.value > $1.value }.prefix(8).map { "0x\(String($0.key, radix: 16)):\($0.value)" }.joined(separator: " ") }
        print("0xaf: \(n) panggilan di \(files.count) skrip; sebelum: \(fmt(before)); sesudah: \(fmt(after))")
    case "imgflags":
        // 0x44 showImageFile: histograma a4 (kata bendera) dan a5; berapa BMP yang dipakai per kelas bit 4 (hanya angka)
        var h4: [Int: Int] = [:], h5: [Int: Int] = [:]
        for nm in lib.list().filter({ $0.lowercased().hasSuffix(".bin") }) {
            guard let f = try? ScriptFile(data: try lib.read(nm)) else { continue }
            for c in f.calls() where c.function == 0x44 && c.args.count > 5 { h4[Int(c.args[4].signed), default: 0] += 1; h5[Int(c.args[5].signed), default: 0] += 1 }
        }
        print("0x44 a4:", h4.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value)" }.joined(separator: " "))
        print("0x44 a5:", h5.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value)" }.joined(separator: " "))
    case "b2stats":
        // 0xb2 (kecerahan latar): histogram a0 (waktu), a1 (nilai %), a2 (tunggu); 0xb7 sesudahnya (hanya angka)
        var h: [Int: [Int: Int]] = [:], n = 0, withB7 = 0
        for nm in lib.list().filter({ $0.lowercased().hasSuffix(".bin") }) {
            guard let f = try? ScriptFile(data: try lib.read(nm)) else { continue }
            let cs = f.calls()
            for (i, c) in cs.enumerated() where c.function == 0xb2 && c.args.count >= 3 {
                n += 1
                for k in 0..<3 { h[k, default: [:]][Int(c.args[k].signed), default: 0] += 1 }
                if i + 1 < cs.count, cs[i + 1].function == 0xb7 { withB7 += 1 }
            }
        }
        print("0xb2: \(n) panggilan; langsung disusul 0xb7: \(withB7)")
        for k in 0..<3 { print("  a\(k): " + (h[k] ?? [:]).sorted { $0.value > $1.value }.prefix(8).map { "\($0.key)×\($0.value)" }.joined(separator: " ")) }
    case "fxstats":
        // histograma argumen untuk fungsi efek layer/sprite (hanya angka): n panggilan, tiap argumen: 6 nilai teratas
        let ids = [0x13a, 0x12b, 0x12e, 0x140, 0x64, 0x4f, 0x53, 0x54, 0x55, 0x58, 0x5b, 0x6f, 0x131, 0x123, 0x127, 0x122, 0x126]
        var calls: [Int: Int] = [:], hist: [Int: [Int: [Int: Int]]] = [:]
        for nm in lib.list().filter({ $0.lowercased().hasSuffix(".bin") }) {
            guard let f = try? ScriptFile(data: try lib.read(nm)) else { continue }
            for c in f.calls() where ids.contains(c.function) {
                calls[c.function, default: 0] += 1
                for (i, a) in c.args.enumerated() { hist[c.function, default: [:]][i, default: [:]][Int(a.signed), default: 0] += 1 }
            }
        }
        for id in ids {
            print("0x\(String(id, radix: 16)): \(calls[id] ?? 0) panggilan")
            for i in (hist[id] ?? [:]).keys.sorted() {
                let h = hist[id]![i]!
                print("   a\(i): " + h.sorted { $0.value > $1.value }.prefix(6).map { "\($0.key)×\($0.value)" }.joined(separator: " ") + (h.count > 6 ? " …(\(h.count) nilai)" : ""))
            }
        }
    case "dattable":
        // cetak seluruh isi tabel .dat (angka; string hanya bila ada) — dipakai untuk tabel konfigurasi/UI (bukan cerita)
        guard args.count > 2 else { print("pemakaian: dattable <folder> <nama.dat>"); break }
        let t = try DatTable(data: try lib.read(args[2]))
        for (i, r) in t.rows.enumerated() { print("[\(i)] " + r.map { $0.stringValue ?? String($0.intValue ?? -99999) }.joined(separator: " | ")) }
    case "sysscreens":
        // fungsi layar sistem: jumlah, skrip pemanggil (jumlah), histogram argumen
        let ids = [0x3, 0x4, 0x5, 0x6, 0x7, 0x8, 0x1a, 0x2c, 0x2d, 0x176, 0xe]
        var perScript: [Int: [String: Int]] = [:], hist: [Int: [Int: [Int: Int]]] = [:]
        for nm in lib.list().filter({ $0.lowercased().hasSuffix(".bin") }) {
            guard let f = try? ScriptFile(data: try lib.read(nm)) else { continue }
            for c in f.calls() where ids.contains(c.function) {
                perScript[c.function, default: [:]][nm, default: 0] += 1
                for (i, a) in c.args.enumerated() { hist[c.function, default: [:]][i, default: [:]][Int(a.signed), default: 0] += 1 }
            }
        }
        for id in ids {
            print("0x\(String(id, radix: 16)): " + (perScript[id] ?? [:]).sorted { $0.key < $1.key }.map { "\($0.key)×\($0.value)" }.joined(separator: " "))
            for i in (hist[id] ?? [:]).keys.sorted() { print("   a\(i): " + hist[id]![i]!.sorted { $0.value > $1.value }.prefix(6).map { "\($0.key)×\($0.value)" }.joined(separator: " ")) }
        }
    case "fnstats":
        // fnstats <folder> <id hex,id hex,...>: jumlah panggilan dan histogram tiap argumen (hanya angka)
        guard args.count > 2 else { print("pemakaian: fnstats <folder> <id,id,...>"); break }
        let ids = args[2].split(separator: ",").compactMap { Int($0, radix: 16) }
        var calls: [Int: Int] = [:], hist: [Int: [Int: [Int: Int]]] = [:]
        for nm in lib.list().filter({ $0.lowercased().hasSuffix(".bin") }) {
            guard let f = try? ScriptFile(data: try lib.read(nm)) else { continue }
            for c in f.calls() where ids.contains(c.function) {
                calls[c.function, default: 0] += 1
                for (i, a) in c.args.enumerated() { hist[c.function, default: [:]][i, default: [:]][a.isString ? -77777 : Int(a.signed), default: 0] += 1 }
            }
        }
        for id in ids {
            print("0x\(String(id, radix: 16)): \(calls[id] ?? 0) panggilan")
            for i in (hist[id] ?? [:]).keys.sorted() {
                let h = hist[id]![i]!
                print("   a\(i): " + h.sorted { $0.value > $1.value }.prefix(7).map { "\($0.key == -77777 ? "S" : String($0.key))×\($0.value)" }.joined(separator: " ") + (h.count > 7 ? " …(\(h.count) nilai)" : ""))
            }
        }
    case "spmmotions":
        // spmmotions <folder> <nama.spm>: indeks gerakan, nama (Shift-JIS), bagian pertama, ukuran bagian
        guard args.count > 2 else { print("pemakaian: spmmotions <folder> <nama.spm>"); break }
        let doc = try SpmDocument(data: try lib.read(args[2]))
        for (i, m) in doc.motions.enumerated() {
            let part = m.frames.first?.values.first.map { Int($0) }
            var dim = ""
            if let p = part, p >= 0, p < doc.parts.count { dim = "\(doc.parts[p].width)x\(doc.parts[p].height) \(doc.parts[p].cells.map { doc.names.indices.contains($0.nameIndex) ? doc.names[$0.nameIndex] : "?" }.first ?? "")" }
            print("\(i)\t\(m.nameString)\tbagian=\(part.map(String.init) ?? "-")\t\(dim)\tbingkai=\(m.frames.count)")
        }
    case "spmparts":
        // spmparts <folder> <nama.spm> <gerakan...>: bagian tiap gerakan dengan rect sumber/tujuan sel (hanya angka)
        guard args.count > 3 else { print("pemakaian: spmparts <folder> <nama.spm> <gerakan...>"); break }
        let doc = try SpmDocument(data: try lib.read(args[2]))
        for a in args[3...] {
            guard let mi = Int(a), mi >= 0, mi < doc.motions.count, let p = doc.motions[mi].frames.first?.values.first.map({ Int($0) }), p >= 0, p < doc.parts.count else { print("\(a): tidak ada"); continue }
            let cells = doc.parts[p].cells.map { c in "dest(\(c.dest.left),\(c.dest.top) \(c.dest.width)x\(c.dest.height)) src(\(c.src.left),\(c.src.top)) png=\(doc.names.indices.contains(c.nameIndex) ? doc.names[c.nameIndex] : "?")" }
            print("gerakan \(mi) bagian \(p): " + cells.joined(separator: "; "))
        }
    case "bmpstats":
        // header BMP semua berkas di folder (hanya angka); DIB: ukuran header, bpp, kompresi, kanal alfa
        var table: [String: Int] = [:], alphaNonZero: [String: Int] = [:], used: [String: Int] = [:], examples: [String: [String]] = [:]
        var usedNames = Set<String>()
        for n in lib.list().filter({ $0.lowercased().hasSuffix(".bin") }) {
            guard let f = try? ScriptFile(data: try lib.read(n)) else { continue }
            for c in f.calls() where c.function == 0x44 && c.args.count > 1 && c.args[1].isString {
                usedNames.insert(f.string(Int(c.args[1].value)).lowercased())
            }
        }
        for n in lib.list() where n.lowercased().hasSuffix(".bmp") {
            guard let loc = lib.locate(n), let d = try? loc.archive.read(loc.entry), d.count >= 54, d[d.startIndex] == 0x42, d[d.startIndex + 1] == 0x4D else { table["bukan BMP/rusak", default: 0] += 1; continue }
            func u32(_ o: Int) -> Int { Int(d[d.startIndex + o]) | Int(d[d.startIndex + o + 1]) << 8 | Int(d[d.startIndex + o + 2]) << 16 | Int(d[d.startIndex + o + 3]) << 24 }
            func u16(_ o: Int) -> Int { Int(d[d.startIndex + o]) | Int(d[d.startIndex + o + 1]) << 8 }
            let hdr = u32(14), bpp = u16(28), comp = u32(30), off = u32(10), w = u32(18)
            var hasAlpha = false
            if bpp == 32 {
                let rowBytes = w * 4, h = abs(Int(Int32(truncatingIfNeeded: u32(22))))
                var nz = 0
                var y = 0
                while y < h, off + (y + 1) * rowBytes <= d.count { var x = 0; while x < w { if d[d.startIndex + off + y * rowBytes + x * 4 + 3] != 0 { nz += 1 } ; x += 7 }; y += 7 }
                hasAlpha = nz > 0
            }
            let key = "dib=\(hdr) bpp=\(bpp) kompresi=\(comp)" + (bpp == 32 ? (hasAlpha ? " alfa≠0" : " alfa=0") : "")
            table[key, default: 0] += 1
            if usedNames.contains(n.lowercased()) { used[key, default: 0] += 1 }
            if examples[key, default: []].count < 3, usedNames.contains(n.lowercased()) || n.lowercased().hasPrefix("ef_") || n.lowercased() == "black.bmp" || n.lowercased() == "miya01.bmp" { examples[key, default: []].append(n) }
        }
        print("BMP per jenis header (semua / dipakai showImageFile 0x44):")
        for k in table.keys.sorted() { print("  \(k): \(table[k]!) / \(used[k] ?? 0)  contoh: \(examples[k] ?? [])") }
        print("nama BMP berbeda yang dipakai 0x44: \(usedNames.count)")
    case "resolve":
        let tables = try AssetTables(library: lib)
        let resolver = AssetResolver(tables: tables, library: lib)
        var tally: [String: (ok: Int, total: Int, miss: [String])] = [:]
        func chk(_ key: String, _ ok: Bool, _ what: @autoclosure () -> String) {
            var t = tally[key] ?? (0, 0, [])
            t.total += 1
            if ok { t.ok += 1 } else if t.miss.count < 4 { t.miss.append(what()) }
            tally[key] = t
        }
        // pemilik id sprite menurut char.dat: karakter dengan id awal terbesar yang <= id
        var starts: [(start: Int, char: Int)] = []
        for (ci, c) in tables.characters.enumerated() { for st in c.firstSpriteIds { starts.append((Int(st), ci)) } }
        starts.sort { $0.start < $1.start }
        func owner(_ id: Int) -> Int? { starts.last { $0.start <= id }?.char }
        for n in lib.list().filter({ $0.lowercased().hasSuffix(".bin") }) {
            guard let f = try? ScriptFile(data: try lib.read(n)) else { continue }
            for c in f.calls() {
                let a = c.args
                switch c.function {
                case 0x120 where a.count == 9:
                    let r = resolver.sprite(Int(a[1].value))
                    chk("0x120 a1: id sprite < jumlah baris stand.dat (\(tables.stand.count))", r != nil, "\(n): \(a[1].value)")
                    if let r {
                        chk("0x120 -> berkas PNG sprite ada di Stand.pac", r.png != nil, r.entry.spriteName)
                        chk("0x120 -> berkas .spm ada di Stand.pac", r.spm != nil, r.entry.spmFile)
                        chk("0x120 -> berkas wajah ada di Face.pac", r.face != nil, r.entry.faceFile)
                    }
                case 0x159 where a.count == 4 && a[1].value < 0xFFFF_FFF0:
                    let r = resolver.sprite(Int(a[1].value))
                    chk("0x159 a1: id sprite < jumlah baris stand.dat", r != nil, "\(n): \(a[1].value)")
                    if let r {
                        chk("0x159 -> berkas PNG sprite ada di Stand.pac", r.png != nil, r.entry.spriteName)
                        chk("0x159 -> berkas wajah ada di Face.pac", r.face != nil, r.entry.faceFile)
                        if a[0].value < 477 { chk("0x159 a0 (id karakter) == pemilik id sprite menurut char.dat", owner(r.id) == Int(a[0].value), "\(n): char \(a[0].value) sprite \(r.id) -> \(owner(r.id).map(String.init) ?? "-")") }
                    }
                case 0xae where a.count == 5:
                    let r = resolver.background(Int(a[0].value))
                    chk("0xae a0: indeks latar < jumlah baris visual.dat (\(tables.visual.count))", r != nil, "\(n): \(a[0].value)")
                    if let r {
                        chk("0xae -> berkas latar ada di Visual.pac", r.file != nil, r.entry.file)
                        if !r.entry.overlay.isEmpty { chk("0xae -> berkas kedua (overlay) ada di Visual.pac", r.overlay != nil, r.entry.overlay) }
                    }
                case 0x180 where a.count >= 1:
                    let r = resolver.bgm(Int(a[0].value))
                    chk("0x180 a0: indeks BGM < jumlah baris bgm.dat (\(tables.bgm.count))", r != nil, "\(n): \(a[0].value)")
                    if let r { chk("0x180 -> berkas BGMnn.ogg ada di Bgm.pac", r.file != nil, r.entry.id) }
                default: break
                }
            }
        }
        for k in tally.keys.sorted() {
            let t = tally[k]!
            print(String(format: "%-72@ %6d/%-6d %6.2f%%  %@", k as NSString, t.ok, t.total, 100 * Double(t.ok) / Double(t.total), t.miss.isEmpty ? "" : "gagal: \(t.miss)" as NSString))
        }
    case "imagesizes":
        for pac in ["Visual", "Thumbnail", "System", "Stand", "Face"] {
            let arc = try CintaiAkuReaderArchive(path: URL(fileURLWithPath: args[1]).appendingPathComponent(pac + ".pac"))
            var hist: [String: Int] = [:], n = 0
            for e in arc.entries where ["png", "bmp"].contains((e.name as NSString).pathExtension.lowercased()) {
                // hanya membaca awal entri: entri yang terkompresi perlu didekompresi penuh
                guard let sz = imageSize(try arc.read(e)) else { hist["?", default: 0] += 1; continue }
                hist["\(sz.width)x\(sz.height)", default: 0] += 1; n += 1
            }
            print("\(pac).pac: \(n) gambar, \(hist.count) ukuran berbeda; teratas:", hist.sorted { $0.value > $1.value }.prefix(6).map { "\($0.key)×\($0.value)" }.joined(separator: "  "))
        }
    case "eventcheck":
        let t = try DatTable(data: try lib.read("event.dat"))
        var stat: [String: (rows: Int, found: Int, entry: Int)] = [:]
        var fails: [String] = []
        var perScript: [String: (n: Int, ok: Int)] = [:]
        for (i, r) in t.rows.enumerated() {
            let type = "tipe \(r[0].intValue ?? -1)"
            let script = r[4].stringValue ?? "", entry = UInt32(bitPattern: r[5].intValue ?? 0)
            var st = stat[type] ?? (0, 0, 0)
            st.rows += 1
            if let loc = lib.locate(script), let f = try? ScriptFile(data: try loc.archive.read(loc.entry)) {
                st.found += 1
                let ok = f.entries.contains { UInt32(bitPattern: $0.id) == entry }
                if ok { st.entry += 1 } else { fails.append("baris \(i): \(script) id \(entry)") }
                var ps = perScript[script.lowercased()] ?? (0, 0); ps.n += 1; ps.ok += ok ? 1 : 0; perScript[script.lowercased()] = ps
            } else { fails.append("baris \(i): script tidak ditemukan \(script)") }
            stat[type] = st
        }
        for (k, v) in stat.sorted(by: { $0.key < $1.key }) { print("\(k): baris=\(v.rows) script ditemukan=\(v.found) id entri ada=\(v.entry)") }
        print("gagal (maks 10):", fails.prefix(10).map { $0 })
        print("per script:", perScript.sorted { $0.key < $1.key }.map { "\($0.key.prefix(8))…:\($0.value.ok)/\($0.value.n)" })
    case "systemdat":
        let t = try DatTable(data: try lib.read("system.dat"))
        for (i, c) in t.rows[0].enumerated() {
            let v: String
            switch c { case .int(let x): v = String(x); case .string(let x): v = "\"\(x)\"" }
            print("[\(i)] \(t.columns[i] == .int ? "I" : "S")\t\(v)")
        }
    case "scriptinfo":
        guard args.count == 3 else { usage() }
        let f = try ScriptFile(data: try lib.read(args[2]))
        let cs = f.calls()
        var fn: [Int: Int] = [:]; var goto: [String: Int] = [:]
        for c in cs {
            fn[c.function, default: 0] += 1
            if c.function == 0x16a, c.args.count >= 2, Int(c.args[0].value) < f.rawStrings.count { goto["\(f.string(Int(c.args[0].value))) #\(c.args[1].value)", default: 0] += 1 }
        }
        let callSlots = Set(cs.map(\.slot))
        var other: [UInt32: Int] = [:]
        for i in ScriptFile.commonPrefixSlots..<f.slotCount where !callSlots.contains(i) {
            let t = f.slot(i).tag
            if ![0, 5, 7, 27, 28, 29, 44].contains(t) { other[t, default: 0] += 1 }
        }
        print("entri=\(f.entries.count) slot=\(f.slotCount) string=\(f.rawStrings.count) panggilan=\(cs.count) fungsi-berbeda=\(fn.count)")
        print("fungsi:", fn.sorted { $0.value > $1.value }.prefix(14).map { "\(ScriptFunctions.info($0.key)?.name ?? "0x" + String($0.key, radix: 16))×\($0.value)" }.joined(separator: ", "))
        print("lompat gotoScript:", goto.sorted { $0.value > $1.value }.prefix(8).map { "\($0.key)×\($0.value)" })
        print("opcode di luar bingkai panggilan (selain 0,5,7,27,28,29,44):", other.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value)" })
    case "movies":
        let dir = URL(fileURLWithPath: args[1]).appendingPathComponent("Movie")
        for name in try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted() where name.lowercased().hasSuffix(".mpg") {
            let url = dir.appendingPathComponent(name)
            let size = (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
            let h = try FileHandle(forReadingFrom: url); let head = try h.read(upToCount: 4 << 20) ?? Data(); try h.close()
            if let m = MovieProbe(prefix: head) {
                print("\(name)\t\(size) byte\t\(m.container.rawValue)\t\(m.width)x\(m.height)\tfps-code \(m.frameRateCode)\tMPEG2-ext \(m.hasMPEG2VideoExtension)\tstream ids \(m.streamIds.map { String($0, radix: 16) })")
            } else { print("\(name)\t\(size) byte\tkepala tidak dikenali") }
        }
    case "dups":
        // Nama ganda di dalam satu arsip: bandingkan ukuran dan isinya.
        for a in lib.archives {
            let groups = Dictionary(grouping: a.entries, by: { $0.name.lowercased() }).filter { $0.value.count > 1 }
            var identical = 0, differ = 0
            for (_, g) in groups {
                let hashes = Set(try g.map { sha256(try a.read($0)) })
                if hashes.count == 1 { identical += 1 } else { differ += 1 }
            }
            if !groups.isEmpty {
                print("\(a.url.lastPathComponent): \(groups.count) nama ganda, isi identik=\(identical), isi beda=\(differ)")
            }
        }
    case "smallest":
        // Per arsip: varian index, tipe kompresi, dan 3 entri terkecil yang namanya unik di arsipnya.
        for a in lib.archives {
            let counts = Dictionary(grouping: a.entries, by: { $0.name.lowercased() }).mapValues(\.count)
            let uniq = a.entries.filter { counts[$0.name.lowercased()] == 1 }
            let top = uniq.sorted { ($0.unpackedSize, $0.size) < ($1.unpackedSize, $1.size) }.prefix(3)
            print("\(a.url.lastPathComponent): index=\(a.indexVariant) pack=\(a.packType) entri=\(a.entries.count) unik=\(uniq.count)")
            for e in top { print("    \(e.unpackedSize) byte (tersimpan \(e.size), packed=\(e.isPacked))  \(e.name)") }
        }
    default: usage()
    }
} catch {
    FileHandle.standardError.write(Data("error: \(error)\n".utf8))
    exit(1)
}
