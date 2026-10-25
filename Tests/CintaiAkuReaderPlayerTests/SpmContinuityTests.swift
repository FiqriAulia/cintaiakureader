import XCTest
import CoreGraphics
import CintaiAkuReader
@testable import CintaiAkuReaderPlayer

/// Metrik kontinuitas sambungan bagian `.spm` (fase 8d): tepi opak PNG bagian (sel ≥ 1) dibanding piksel badan (sel 0) di lokasi yang sama.
enum SpmContinuity {
    struct Img { var w: Int, h: Int, px: [UInt8] }

    static func decode(_ cg: CGImage) -> Img {
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        px.withUnsafeMutableBytes { buf in
            let c = CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        return Img(w: cg.width, h: cg.height, px: px)
    }

    /// Piksel tepi: opak (alfa ≥ 250) dengan tetangga-4 tak opak atau di luar gambar. `side`: 0 atas, 1 bawah, 2 kiri, 3 kanan (tetangga yang tak opak).
    static func seam(of im: Img) -> [(x: Int, y: Int, side: Int)] {
        func opaque(_ x: Int, _ y: Int) -> Bool { x >= 0 && y >= 0 && x < im.w && y < im.h && im.px[(y * im.w + x) * 4 + 3] >= 250 }
        var out: [(Int, Int, Int)] = []
        for y in 0..<im.h { for x in 0..<im.w where opaque(x, y) {
            if !opaque(x, y - 1) { out.append((x, y, 0)) } else if !opaque(x, y + 1) { out.append((x, y, 1)) }
            else if !opaque(x - 1, y) { out.append((x, y, 2)) } else if !opaque(x + 1, y) { out.append((x, y, 3)) }
        } }
        return out
    }

    /// Selisih rata-rata RGB antara piksel tepi tambalan (dipindah ke (ox, oy) di sistem koordinat badan) dan piksel badan yang opak; nil bila < 20 pasangan.
    static func meanDiff(patch: Img, seam: [(x: Int, y: Int, side: Int)], body: Img, ox: Int, oy: Int, sideFilter: Int? = nil) -> Double? {
        var sum = 0, n = 0
        for s in seam where sideFilter == nil || s.side == sideFilter {
            let bx = s.x + ox, by = s.y + oy
            guard bx >= 0, by >= 0, bx < body.w, by < body.h else { continue }
            let bi = (by * body.w + bx) * 4, pi = (s.y * patch.w + s.x) * 4
            guard body.px[bi + 3] >= 250 else { continue }
            sum += abs(Int(patch.px[pi]) - Int(body.px[bi])) + abs(Int(patch.px[pi + 1]) - Int(body.px[bi + 1])) + abs(Int(patch.px[pi + 2]) - Int(body.px[bi + 2]))
            n += 1
        }
        return n >= 20 ? Double(sum) / Double(n * 3) : nil
    }
}

final class SpmContinuityExploreTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    struct Row { var spm: String, variant: Int, code: String, used: Bool, d0: Double, best: Double, bdx: Int, bdy: Int, side: [Double?], patchW: Int, bodyW: Int, canvasW: Int, cellDX: Int, cellDY: Int }

    static func percentile(_ v: [Double], _ p: Double) -> Double { v.isEmpty ? 0 : v.sorted()[min(v.count - 1, Int(Double(v.count - 1) * p))] }

    /// Eksplorasi (env CINTAIAKUREADER_SPM_CONT=1): metrik di semua (spm, bagian) stand.dat; hanya angka dan kode sprite.
    func testContinuityDistribution() throws {
        guard ProcessInfo.processInfo.environment["CINTAIAKUREADER_SPM_CONT"] != nil else { return }
        let a = PlayerTestEnv.assets
        var usedIds = Set<Int>()
        for n in a.library.list() where n.lowercased().hasSuffix(".bin") {
            guard let f = try? ScriptFile(data: try a.library.read(n)) else { continue }
            for c in f.calls() where c.function == 0x120 && c.args.count > 1 { usedIds.insert(Int(c.args[1].signed)) }
        }
        var pairs: [String: (spm: String, variant: Int, used: Bool, id: Int)] = [:]
        for (id, e) in a.resolver.tables.stand.enumerated() {
            let key = "\(e.spmFile)#\(e.variant)"
            let u = usedIds.contains(id)
            if let o = pairs[key] { if u && !o.used { pairs[key] = (e.spmFile, Int(e.variant), true, id) } } else { pairs[key] = (e.spmFile, Int(e.variant), u, id) }
        }
        var rows: [Row] = []
        var skipped = 0
        let maxShift = Int(ProcessInfo.processInfo.environment["CINTAIAKUREADER_SPM_SHIFT"] ?? "12") ?? 12
        for (_, p) in pairs.sorted(by: { $0.key < $1.key }) where p.variant > 0 {
            guard let doc = a.spmDocument(p.spm), p.variant < doc.parts.count else { skipped += 1; continue }
            let cells = doc.parts[p.variant].cells
            guard cells.count >= 2, let bodyName = doc.pngName(cells[0]), let bodyCG = a.image(bodyName) else { skipped += 1; continue }
            let body = SpmContinuity.decode(bodyCG)
            for c in cells.dropFirst() {
                guard let nm = doc.pngName(c), let cg = a.image(nm) else { skipped += 1; continue }
                let patch = SpmContinuity.decode(cg)
                let seam = SpmContinuity.seam(of: patch)
                if seam.count < 20 { skipped += 1; continue }
                // lokasi tambalan di koordinat badan (px badan): tambalan (0,0) ↔ dest.left − body.dest.left
                let ox = Int(c.dest.left) - Int(cells[0].dest.left), oy = Int(c.dest.top) - Int(cells[0].dest.top)
                guard let d0 = SpmContinuity.meanDiff(patch: patch, seam: seam, body: body, ox: ox, oy: oy) else { skipped += 1; continue }
                var best = d0, bdx = 0, bdy = 0
                let step = max(1, seam.count / 150)
                let sub = stride(from: 0, to: seam.count, by: step).map { seam[$0] }
                for dy in -maxShift...maxShift { for dx in -maxShift...maxShift {
                    if let d = SpmContinuity.meanDiff(patch: patch, seam: sub, body: body, ox: ox + dx, oy: oy + dy), d < best - 1e-9 { best = d; bdx = dx; bdy = dy }
                } }
                let sides = (0..<4).map { SpmContinuity.meanDiff(patch: patch, seam: seam, body: body, ox: ox, oy: oy, sideFilter: $0) }
                rows.append(Row(spm: p.spm, variant: p.variant, code: String(p.spm.prefix(while: { $0 != "_" || false })), used: p.used, d0: d0, best: best, bdx: bdx, bdy: bdy, side: sides,
                                patchW: patch.w, bodyW: body.w, canvasW: Int(doc.parts[p.variant].width), cellDX: ox, cellDY: oy))
            }
        }
        func summary(_ r: [Row], _ label: String) {
            let d = r.map { $0.d0 }
            print("\(label): n=\(r.count) median=\(String(format: "%.2f", Self.percentile(d, 0.5))) p95=\(String(format: "%.2f", Self.percentile(d, 0.95))) maks=\(String(format: "%.2f", d.max() ?? 0)) | terbaik(setelah geser ±\(maxShift)) median=\(String(format: "%.2f", Self.percentile(r.map { $0.best }, 0.5))) p95=\(String(format: "%.2f", Self.percentile(r.map { $0.best }, 0.95)))")
        }
        print("pasangan (spm,bagian>0): \(pairs.values.filter { $0.variant > 0 }.count), dilewati: \(skipped), tambalan terukur: \(rows.count)")
        summary(rows, "semua"); summary(rows.filter { $0.used }, "dipakai korpus")
        let thr = Self.percentile(rows.map { $0.d0 }, 0.95)
        let out = rows.filter { $0.d0 > thr }
        print("ambang outlier (p95) = \(String(format: "%.2f", thr)); outlier: \(out.count)")
        // geseran terbaik pada outlier dan non-outlier
        func hist(_ r: [Row], _ label: String) {
            var m: [String: Int] = [:]
            for x in r { m["(\(x.bdx),\(x.bdy))", default: 0] += 1 }
            print("\(label) geseran terbaik: \(m.sorted { $0.value > $1.value }.prefix(8).map { "\($0.key)×\($0.value)" }.joined(separator: " "))")
        }
        hist(out, "outlier"); hist(rows.filter { $0.d0 <= thr }, "lainnya")
        let improved = rows.filter { $0.d0 - $0.best > 3 }
        print("tambalan dengan perbaikan > 3 setelah geser: \(improved.count) (\(improved.count * 100 / max(1, rows.count))%); geseran rata-rata dx=\(improved.isEmpty ? 0 : improved.map { $0.bdx }.reduce(0, +) * 100 / improved.count)/100 dy=\(improved.isEmpty ? 0 : improved.map { $0.bdy }.reduce(0, +) * 100 / improved.count)/100")
        var impByChar: [String: Int] = [:], impBySuffix: [String: Int] = [:], shiftMag: [Int] = []
        for r in improved {
            let parts = r.spm.replacingOccurrences(of: ".spm", with: "").split(separator: "_")
            impByChar[parts.count > 1 ? "\(parts[0])_\(parts[1])" : "?", default: 0] += 1; impBySuffix[String(parts.last ?? "?"), default: 0] += 1
            shiftMag.append(max(abs(r.bdx), abs(r.bdy)))
        }
        print("perbaikan>3 per kode: " + impByChar.sorted { $0.value > $1.value }.prefix(8).map { "\($0.key):\($0.value)" }.joined(separator: " ") + " (dari \(impByChar.count) kode) | per akhiran: \(impBySuffix.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value)" }) | |geser| median=\(shiftMag.sorted()[shiftMag.count / 2]) maks=\(shiftMag.max() ?? 0)")
        let leftBias = improved.filter { $0.bdx < 0 }.count, rightBias = improved.filter { $0.bdx > 0 }.count
        print("arah geser x pada perbaikan: kiri \(leftBias), kanan \(rightBias), nol \(improved.count - leftBias - rightBias)")
        // pola: per kelompok kode karakter (4 huruf pertama sesudah "S"), akhiran _L/_N
        var byChar: [String: [Double]] = [:], bySuffix: [String: [Double]] = [:]
        for r in rows {
            let parts = r.spm.replacingOccurrences(of: ".spm", with: "").split(separator: "_")
            byChar[parts.count > 1 ? "\(parts[0])_\(parts[1])" : "?", default: []].append(r.d0)
            bySuffix[String(parts.last ?? "?"), default: []].append(r.d0)
        }
        print("per akhiran: " + bySuffix.sorted { $0.key < $1.key }.map { "\($0.key): n=\($0.value.count) med=\(String(format: "%.1f", Self.percentile($0.value, 0.5))) p95=\(String(format: "%.1f", Self.percentile($0.value, 0.95)))" }.joined(separator: " | "))
        let chars = byChar.sorted { Self.percentile($0.value, 0.5) > Self.percentile($1.value, 0.5) }
        print("kode sprite dengan median tertinggi: " + chars.prefix(10).map { "\($0.key): n=\($0.value.count) med=\(String(format: "%.1f", Self.percentile($0.value, 0.5)))" }.joined(separator: " | "))
        print("kode sprite dengan median terendah: " + chars.suffix(5).map { "\($0.key): n=\($0.value.count) med=\(String(format: "%.1f", Self.percentile($0.value, 0.5)))" }.joined(separator: " | "))
        // lebar: PNG tambalan vs badan vs kanvas
        let canvasNotBody = rows.filter { $0.canvasW != $0.bodyW }.count
        print("kanvas bagian ≠ lebar PNG badan: \(canvasNotBody) dari \(rows.count)")
        // sisi tepi
        for (i, nm) in ["atas", "bawah", "kiri", "kanan"].enumerated() {
            let v = rows.compactMap { $0.side[i] }
            print("sisi \(nm): n=\(v.count) median=\(String(format: "%.2f", Self.percentile(v, 0.5))) p95=\(String(format: "%.2f", Self.percentile(v, 0.95)))")
        }
        let samples = ["S04_YUKI_0_04B_00_00_L.spm", "S04_YUKI_0_04B_00_00_N.spm", "S01_MOMO_0_04A_00_00_N.spm"]
        for s in samples { for r in rows where r.spm == s { print("  contoh \(s) bagian \(r.variant): d0=\(String(format: "%.2f", r.d0)) terbaik=\(String(format: "%.2f", r.best)) geser=(\(r.bdx),\(r.bdy))") } }
    }
}

extension SpmContinuityExploreTests {
    /// Eksplorasi (env CINTAIAKUREADER_SPM_EXTRA=1): histogram dword tak terbaca (part.extra, mask, cell.extra) di semua .spm stand, dan lebar dest sel 0 vs PNG.
    func testUnreadDwordsHistogram() throws {
        guard ProcessInfo.processInfo.environment["CINTAIAKUREADER_SPM_EXTRA"] != nil else { return }
        let a = PlayerTestEnv.assets
        var cellExtra0: [String: Int] = [:], cellExtraN: [String: Int] = [:], partExtra: [String: Int] = [:], masks: [UInt32: Int] = [:]
        var destEqPng = 0, destNeqPng = 0, srcFull = 0, srcPart = 0, partsTotal = 0, rectEqBody = 0, rectNeq = 0
        var files = Set<String>()
        for e in a.resolver.tables.stand { files.insert(e.spmFile) }
        for f in files.sorted() {
            guard let doc = a.spmDocument(f) else { continue }
            for p in doc.parts {
                partsTotal += 1
                partExtra[p.extra.map(String.init).joined(separator: ","), default: 0] += 1; masks[p.mask, default: 0] += 1
                for (i, c) in p.cells.enumerated() {
                    let k = c.extra.map(String.init).joined(separator: ",")
                    if i == 0 { cellExtra0[k, default: 0] += 1 } else { cellExtraN[k, default: 0] += 1 }
                    if i == 0, let nm = doc.pngName(c), let d = a.data(nm), d.count > 24 {
                        let w = Int(d[16]) << 24 | Int(d[17]) << 16 | Int(d[18]) << 8 | Int(d[19]), h = Int(d[20]) << 24 | Int(d[21]) << 16 | Int(d[22]) << 8 | Int(d[23])
                        if c.dest.width == w && c.dest.height == h { destEqPng += 1 } else { destNeqPng += 1 }
                        if Int(c.src.right - c.src.left) == w && Int(c.src.bottom - c.src.top) == h { srcFull += 1 } else { srcPart += 1 }
                        if c.dest == p.rect { rectEqBody += 1 } else { rectNeq += 1 }
                    }
                }
            }
        }
        func fmt(_ m: [String: Int]) -> String { m.sorted { $0.value > $1.value }.prefix(8).map { "(\($0.key)):\($0.value)" }.joined(separator: " ") }
        print("berkas .spm stand: \(files.count), bagian: \(partsTotal)")
        print("part.extra: \(fmt(partExtra)) | mask: \(masks.sorted { $0.value > $1.value }.prefix(4).map { "\($0.key):\($0.value)" })")
        print("cell.extra sel 0: \(fmt(cellExtra0)) | sel ≥ 1: \(fmt(cellExtraN))")
        print("sel 0: dest = ukuran PNG \(destEqPng) / ≠ \(destNeqPng); src = PNG penuh \(srcFull) / sebagian \(srcPart); dest sel 0 = rect bagian \(rectEqBody) / ≠ \(rectNeq)")
    }
}

/// Tes tetap (tanpa env): geometri bagian sprite contoh menyambung dan dword tak terbaca nol.
final class SpmGeometrySampleTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    /// Sprite contoh dari laporan (kode S04_YUKI, varian ≠ 0) dan satu sprite yang dikalibrasi terhadap tangkapan asli (S01_MOMO varian 7, id 218).
    func testSampleSpritesSeamIsContinuousAtZeroShift() throws {
        let a = PlayerTestEnv.assets
        for id in [9396, 9076, 9080, 218] {
            let e = a.resolver.tables.stand[id]
            let doc = try XCTUnwrap(a.spmDocument(e.spmFile))
            let cells = doc.parts[Int(e.variant)].cells
            XCTAssertEqual(cells.count, 2, "id \(id)")
            let body = SpmContinuity.decode(try XCTUnwrap(a.image(try XCTUnwrap(doc.pngName(cells[0])))))
            let patch = SpmContinuity.decode(try XCTUnwrap(a.image(try XCTUnwrap(doc.pngName(cells[1])))))
            let seam = SpmContinuity.seam(of: patch)
            XCTAssertGreaterThan(seam.count, 100)
            let ox = Int(cells[1].dest.left) - Int(cells[0].dest.left), oy = Int(cells[1].dest.top) - Int(cells[0].dest.top)
            let d0 = try XCTUnwrap(SpmContinuity.meanDiff(patch: patch, seam: seam, body: body, ox: ox, oy: oy))
            var best = d0
            for dy in -8...8 { for dx in -8...8 { if let d = SpmContinuity.meanDiff(patch: patch, seam: seam, body: body, ox: ox + dx, oy: oy + dy) { best = min(best, d) } } }
            print("sprite \(id): selisih tepi d0=\(String(format: "%.2f", d0)) terbaik(±8)=\(String(format: "%.2f", best))")
            XCTAssertLessThan(d0, 8.0, "id \(id): di bawah p95 korpus (6,24) + margin")
            XCTAssertLessThan(d0 - best, 3.0, "id \(id): menggeser tambalan tidak memperbaiki sambungan secara berarti")
        }
    }

    func testBodyCellEqualsPngSizeAndCanvas() throws {
        let a = PlayerTestEnv.assets
        for f in ["S04_YUKI_0_04B_00_00_L.spm", "S04_YUKI_0_04B_00_00_N.spm", "S01_MOMO_0_04A_00_00_N.spm"] {
            let doc = try XCTUnwrap(a.spmDocument(f))
            for p in doc.parts {
                XCTAssertEqual(p.extra, [0, 0, 0]); XCTAssertEqual(p.mask, 0)
                let c0 = try XCTUnwrap(p.cells.first)
                XCTAssertEqual(c0.dest, p.rect)
                XCTAssertEqual(Int(p.width), c0.dest.width)
                XCTAssertEqual(c0.extra, [0, 0, 0])
                XCTAssertEqual(try XCTUnwrap(a.image(try XCTUnwrap(doc.pngName(c0)))).width, Int(p.width))
            }
        }
    }
}
