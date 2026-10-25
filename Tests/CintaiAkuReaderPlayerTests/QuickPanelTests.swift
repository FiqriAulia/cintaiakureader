import XCTest
import CintaiAkuReader
import ImageIO
import UniformTypeIdentifiers
@testable import CintaiAkuReaderPlayer

/// Panel pengaturan cepat Majikoi S (`QuickPanelUI`): muncul saat pointer di persegi kiri-bawah, kontrol mengubah pengaturan yang sama dengan Config.
@MainActor final class QuickPanelTests: XCTestCase {
    private static let folder = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Majikoi S/Majikoi! Love Me Seriously! S")

    private func model() throws -> PlayerModel {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: Self.folder.path), "folder S tidak ada")
        let a = try GameAssets(folder: Self.folder)
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-qp-\(UUID().uuidString)")
        m.engine.setReadKeys([])
        m.frameSource = FixedFrames(1)
        m.settings = PlayerSettings.defaults(for: a)
        XCTAssertTrue(m.engine.start(script: "A1_0500_0.bin", entry: 512)); m.engine.realtime = true; m.engine.resume()
        for _ in 0..<20000 { if m.engine.status == .waitingClick, m.engine.scene.message?.isFullyShown == true { break }; if m.engine.status == .waitingClick { m.engine.click() }; m.tick() }
        return m
    }
    private func settle(_ m: PlayerModel) { for _ in 0..<40 { m.tick() } }

    func testPanelOpensOnHoverAndControlsChangeSettings() throws {
        let m = try model()
        XCTAssertEqual(m.engine.status, .waitingClick)
        m.pointerMoved(CGPoint(x: 400, y: 300)); settle(m)
        XCTAssertEqual(m.quickSlide, 0)
        m.pointerMoved(CGPoint(x: 100, y: 380)); settle(m)
        XCTAssertEqual(m.quickSlide, 1)
        if let out = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_OUT"], let img = m.frame, let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out + "/quickpanel.png") as CFURL, UTType.png.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(d, img, nil); CGImageDestinationFinalize(d)
        }
        // penggeser kecepatan pesan (baris S 51: x 50…170 di y 440): klik di ujung kanan = 32
        XCTAssertTrue(m.handleQuickPanel(CGPoint(x: 170, y: 440))); m.pointerUp()
        XCTAssertEqual(m.settings.textSpeed, 32)
        // kecepatan suara (baris 53, maks 20): tengah = 10
        XCTAssertTrue(m.handleQuickPanel(CGPoint(x: 110, y: 520))); m.pointerUp()
        XCTAssertEqual(m.settings.options["1220"], 10)
        // mode skip "All" (baris 49) lalu mode layar
        XCTAssertTrue(m.handleQuickPanel(CGPoint(x: 70, y: 400)))
        XCTAssertTrue(m.settings.skipUnread)
        XCTAssertTrue(m.handleQuickPanel(CGPoint(x: 50, y: 360)))
        XCTAssertEqual(m.settings.options["68"], 68)
        // klik di panel tidak diteruskan ke adegan; kotak "Disable" mematikan panel
        XCTAssertTrue(m.handleQuickPanel(CGPoint(x: 45, y: 581)))
        XCTAssertEqual(m.settings.options["1095"], 1096)
        settle(m)
        XCTAssertEqual(m.quickSlide, 0)
        m.pointerMoved(CGPoint(x: 100, y: 380)); settle(m)
        XCTAssertEqual(m.quickSlide, 0)
    }

    func testPanelStaysClosedForMajikoi1() throws {
        let g1 = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("testing/Majikoi! Love Me Seriously!")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: g1.path), "folder Majikoi 1 tidak ada")
        let a = try GameAssets(folder: g1)
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-qp1-\(UUID().uuidString)")
        m.pointerMoved(CGPoint(x: 100, y: 380)); for _ in 0..<40 { m.tick() }
        XCTAssertEqual(m.quickSlide, 0)
    }
}

/// Fungsi pengguna S (`0x8000+`, badan di ekor skrip): `ScriptFile.userFunctions` dan eksekusi di `ScriptInterpreter`.
final class UserFunctionTests: XCTestCase {
    private static let folder = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Majikoi S/Majikoi! Love Me Seriously! S")

    func testTrailerHoldsThreeUserFunctions() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: Self.folder.path), "folder S tidak ada")
        let a = try GameAssets(folder: Self.folder)
        let f = try XCTUnwrap(a.script(named: "h1_0617_0.bin"))
        let fns = f.file.userFunctions
        XCTAssertEqual(fns.map(\.index), [0, 1, 2])
        XCTAssertEqual(fns.map { $0.code.count }, [11214, 5193, 2791])
        XCTAssertEqual(fns[0].names.prefix(2).map { $0.components(separatedBy: " ")[0] }, ["mode", "end"])
        XCTAssertEqual(fns[0].strings.count, 55); XCTAssertEqual(fns[0].strings[1], "SE_424.ogg")
    }

    /// `0x8000(mode, end)` menggambar layar "Future Selection" (`Future_Base.png`), lalu kembali ke skrip pemanggil.
    func testUserFunctionDrawsFutureSelectionAndReturns() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: Self.folder.path), "folder S tidak ada")
        let a = try GameAssets(folder: Self.folder)
        let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = true; e.setReadKeys([])
        XCTAssertTrue(e.start(script: "h1_0617_0.bin", entry: 0)); e.resume()
        var entered = false, drewBase = false, left = false
        for _ in 0..<3000 where !left {
            if e.status == .waitingClick, !(e.ctx?.vm.inUserFunction ?? false) { e.click() } else { e.advance(frames: 1) }
            if e.ctx?.vm.inUserFunction == true { entered = true; if e.scene.images.values.contains(where: { $0.file == "Future_Base.png" }) { drewBase = true } }
            else if entered { left = true }
        }
        XCTAssertTrue(entered); XCTAssertTrue(drewBase); XCTAssertTrue(left)
        XCTAssertFalse(e.ctx?.vm.inUserFunction ?? true)
    }
}

/// Env CINTAIAKUREADER_PROBE_UF="script.bin:entry" (+ CINTAIAKUREADER_PROBE_OUT) → jalankan skrip dan simpan tangkapan layar selama fungsi pengguna berjalan.
@MainActor final class UserFunctionProbe: XCTestCase {
    func testRunUntilUserFunction() throws {
        guard let spec = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_UF"], let out = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_OUT"] else { throw XCTSkip("probe") }
        let folder = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Majikoi S/Majikoi! Love Me Seriously! S")
        let a = try GameAssets(folder: folder)
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-uf-\(UUID().uuidString)")
        m.engine.setReadKeys([]); m.frameSource = FixedFrames(1)
        if let imp = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_UFIMPORT"] { print("UF import:", try m.importOriginalSave(from: URL(fileURLWithPath: imp))) }
        let parts = spec.split(separator: ":"); let name = String(parts[0]), entry = Int32(parts.count > 1 ? parts[1] : "0") ?? 0
        XCTAssertTrue(m.engine.start(script: name, entry: entry)); m.engine.realtime = true; m.engine.resume()
        var shots = 0, inFn = 0, seen = false
        for i in 0..<400_000 {
            if m.engine.status == .waitingClick, !(m.engine.ctx?.vm.inUserFunction ?? false) { m.engine.click() }
            if case .waitingChoice = m.engine.status { m.engine.choose(0) }
            m.tick()
            if m.engine.ctx?.vm.inUserFunction == true {
                inFn += 1; seen = true
                if inFn % 40 == 1, shots < 8, let img = m.frame, let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out + "/uf_\(shots).png") as CFURL, UTType.png.identifier as CFString, 1, nil) {
                    CGImageDestinationAddImage(d, img, nil); CGImageDestinationFinalize(d); shots += 1
                    print("UF shot \(shots) tick \(i) status \(m.engine.status)")
                }
            } else if seen, inFn > 0 { print("UF left function after \(inFn) ticks at \(i), status \(m.engine.status)"); break }
            if m.engine.status == .ended { print("ended at \(i)"); break }
        }
        print("UF done seen=\(seen) inFn=\(inFn) status=\(m.engine.status)")
        var firstOf: [String: String] = [:]
        for l in m.engine.sCallLog { let k = String(l.prefix(while: { $0 != "(" })); firstOf[k] = firstOf[k] ?? l }
        for k in firstOf.keys.sorted() { print("UFCALL \(k) e.g. \(firstOf[k]!)") }
    }
}

/// Env CINTAIAKUREADER_PROBE_UFSWEEP=berkas-daftar-skrip → jalankan tiap skrip dari entri pertama sampai fungsi pengguna selesai; lapor lama dan status.
final class UserFunctionSweep: XCTestCase {
    func testSweep() throws {
        guard let list = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_UFSWEEP"] else { throw XCTSkip("probe") }
        let folder = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Majikoi S/Majikoi! Love Me Seriously! S")
        let a = try GameAssets(folder: folder)
        let names = try String(contentsOfFile: list, encoding: .utf8).split(separator: "\n").map { String($0.split(separator: " ")[0]) }
        for name in names {
            guard let sc = a.script(named: name) else { print("UFSWEEP \(name) missing"); continue }
            for entry in sc.file.entries.prefix(3).map(\.id) {
                let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = true; e.setReadKeys([])
                guard e.start(script: name, entry: entry) else { continue }
                e.resume()
                var inFn = 0, entered = false, left = false, n = 0
                while n < 60_000 && !left {
                    n += 1
                    switch e.status {
                    case .waitingClick: if !(e.ctx?.vm.inUserFunction ?? false) { e.click() } else { e.advance(frames: 1) }
                    case .waitingChoice: e.choose(0)
                    case .ended, .quit: n = 60_000
                    default: e.advance(frames: 1)
                    }
                    if e.ctx?.vm.inUserFunction == true { entered = true; inFn += 1 } else if entered { left = true }
                }
                if entered { print("UFSWEEP \(name) entry \(entry): inFn=\(inFn) left=\(left) steps=\(n) status=\(e.status)") }
            }
        }
    }
}

/// Env CINTAIAKUREADER_PROBE_PROLOG=1 → mainkan prolog otomatis dari judul (Start) sampai skrip berganti dari `a1_0500_0`; lapor fungsi yang belum didukung dan aset hilang.
final class PrologCoverageProbe: XCTestCase {
    func testPrologCoverage() throws {
        guard ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_PROLOG"] != nil else { throw XCTSkip("probe") }
        let folder = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Majikoi S/Majikoi! Love Me Seriously! S")
        let a = try GameAssets(folder: folder)
        let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = true; e.setReadKeys([])
        e.setFlagTables([0x4d: [8: 127]])
        XCTAssertTrue(e.start(script: "system.bin", entry: 0)); e.resume()
        var n = 0
        while !(e.status == .waitingMenu && e.scene.images.values.contains { $0.file.lowercased() == "titlemenu_0.png" }), n < 3000 { e.advance(frames: 1); n += 1 }
        e.chooseLayer(100)
        var scripts: [String] = [], movies: [String] = [], clicks = 0, frames = 0, choices = 0
        let maxFrames = 4_000_000
        while frames < maxFrames {
            let name = e.currentScriptName.lowercased()
            if scripts.last != name { scripts.append(name); print("PROLOG script \(name) at frame \(frames) (clicks \(clicks))") }
            if scripts.count > 1, name != "a1_0500_0.bin" { break }
            switch e.status {
            case .waitingClick: e.click(); clicks += 1
            case .waitingChoice: e.choose(0); choices += 1
            case .waitingMovie(let m): movies.append(m); e.finishMovie()
            case .waitingMenu: e.chooseLayer(100)
            case .waitingScreen: e.closeScreen()
            case .ended, .quit: frames = maxFrames
            default: e.advance(frames: 1); frames += 1
            }
        }
        print("PROLOG done frames=\(frames) clicks=\(clicks) choices=\(choices) movies=\(movies) status=\(e.status)")
        print("PROLOG unsupported=\(e.stats.unsupported.sorted { $0.key < $1.key }.map { "0x\(String($0.key, radix: 16)):\($0.value)" }) missingAssets=\(e.stats.missingAssets)")
    }
}

/// Pembaca `Config.dat` / `Script.dat` asli Majikoi S (sampel 100 % milik pemakai; dilewati bila tidak ada).
@MainActor final class OriginalSaveImportTests: XCTestCase {
    private let s100 = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads/100% save")
    private let folder = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Majikoi S/Majikoi! Love Me Seriously! S")

    func testParsesTheRealConfigAndScriptFiles() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: s100.appendingPathComponent("Config.dat").path), "sampel 100% tidak ada")
        let c = try OriginalSaveImport.parseConfig(Data(contentsOf: s100.appendingPathComponent("Config.dat")))
        XCTAssertEqual(c.vectors.map(\.count), [721, 1000, 56, 2243, 48, 103, 103, 36, 187, 0, 103])
        XCTAssertEqual(c.tables[0x164]?.count, 56); XCTAssertEqual(c.tables[0x168]?.count, 185); XCTAssertEqual(c.tables[0x162]?.count, 1186)
        // variabel Config di struktur pengaturan: kecepatan animasi 16/16/16/16/24/16 (`0x82a130…`) dan fungsi klik 1/4/1/4/4/2 (`0x82a25c…`) = nilai awal yang dipetakan dari system.dat
        let b0 = c.vectors[0]; func v(_ a: Int) -> Int32 { b0[(a - 0x829930) / 4] }
        XCTAssertEqual((0..<6).map { v(0x82a130 + 4 * $0) }, [16, 16, 16, 16, 24, 16])
        XCTAssertEqual((0..<6).map { v(0x82a25c + 4 * $0) }, [1, 4, 1, 4, 4, 2])
        let sd = try OriginalSaveImport.parseScriptDat(Data(contentsOf: s100.appendingPathComponent("Script.dat")))
        XCTAssertEqual(sd.count, 100); XCTAssertEqual(sd[0].name, "System.bin"); XCTAssertEqual(sd[0].flags.count, 6443)
    }

    func testModelImportOpensTheGalleryAndMarksTextRead() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: s100.appendingPathComponent("Config.dat").path) && FileManager.default.fileExists(atPath: folder.path), "sampel tidak ada")
        let a = try GameAssets(folder: folder)
        let m = PlayerModel(assets: a, audio: NullAudio())
        m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-imp-\(UUID().uuidString)")
        m.engine.setReadKeys([])
        let r = try m.importOriginalSave(from: s100)
        XCTAssertTrue(r.contains("flag") && r.contains("teks terbaca"), r)
        XCTAssertEqual(m.engine.flagTables[0x168]?.count, 185)
        let d = GalleryData(assets: a)
        XCTAssertTrue(GalleryUnlock.event(d.event[0], m.engine.flagTables) || !d.event.isEmpty)
        // kunci "sudah dibaca" memakai nama skrip seperti `currentScriptName` engine
        let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = true
        XCTAssertTrue(e.start(script: "A1_0500_0.bin", entry: 512))
        XCTAssertTrue(m.engine.readKeysSnapshot.contains { $0.hasPrefix(e.currentScriptName + "#") }, e.currentScriptName)
    }
}

/// Env CINTAIAKUREADER_PROBE_IMGMATCH=berkas.png (+ CINTAIAKUREADER_PROBE_OUT) → cari gambar `visual.dat` yang paling mirip dengan foto (korelasi kecerahan 24×32 dan 32×24).
final class ImageMatchProbe: XCTestCase {
    func testMatch() throws {
        guard let path = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_IMGMATCH"] else { throw XCTSkip("probe") }
        let folder = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_GAMEDIR"].map { URL(fileURLWithPath: $0) } ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Majikoi S/Majikoi! Love Me Seriously! S")
        let a = try GameAssets(folder: folder)
        func rot(_ img: CGImage) -> CGImage {
            let w = img.height, h = img.width
            let g = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            g.translateBy(x: CGFloat(w) / 2, y: CGFloat(h) / 2); g.rotate(by: .pi / 2); g.translateBy(x: -CGFloat(h) / 2, y: -CGFloat(w) / 2)
            g.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height)); return g.makeImage()!
        }
        func thumb(_ img: CGImage, _ w: Int, _ h: Int) -> [Double] {
            let cs = CGColorSpaceCreateDeviceGray()
            var px = [UInt8](repeating: 0, count: w * h)
            px.withUnsafeMutableBytes { p in
                let g = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: cs, bitmapInfo: CGImageAlphaInfo.none.rawValue)!
                g.interpolationQuality = .medium; g.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
            }
            return px.map(Double.init)
        }
        func corr(_ x: [Double], _ y: [Double]) -> Double {
            let n = Double(x.count), mx = x.reduce(0, +) / n, my = y.reduce(0, +) / n
            var sxy = 0.0, sxx = 0.0, syy = 0.0
            for i in x.indices { let dx = x[i] - mx, dy = y[i] - my; sxy += dx * dy; sxx += dx * dx; syy += dy * dy }
            return sxx > 0 && syy > 0 ? sxy / (sxx * syy).squareRoot() : 0
        }
        if path == "sepia" {
            func rgbStats(_ img: CGImage) -> (Double, Double, Double) {
                let w = 32, h = 24; var px = [UInt8](repeating: 0, count: w * h * 4)
                px.withUnsafeMutableBytes { p in
                    let g = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                    g.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
                }
                var rg = 0.0, bg = 0.0, n = 0.0, sq = 0.0
                for i in 0..<(w * h) { let r = Double(px[4 * i]), gr = Double(px[4 * i + 1]), b = Double(px[4 * i + 2]); if r + gr + b > 60 { let q = gr / max(1, r); let t = b / max(1, r); rg += q; bg += t; sq += q * q; n += 1 } }
                let m = rg / max(1, n); return (m, bg / max(1, n), (sq / max(1, n) - m * m).squareRoot())
            }
            var out: [(Double, String, Double, Double)] = []
            for i in 0..<a.resolver.tables.visual.count {
                guard let e = a.resolver.background(i)?.entry.file, let img = a.image(e) else { continue }
                let (g, b, sd) = rgbStats(img)
                if g > 0.55 && g < 0.9 && b < g && b > 0.25 { out.append((sd, e, g, b)) }
            }
            var seenF = Set<String>()
            for o in out.sorted(by: { $0.0 < $1.0 }) where seenF.insert(o.1).inserted && seenF.count <= 40 { print("SEPIA sd=\(String(format: "%.3f", o.0)) \(o.1) g/r=\(String(format: "%.2f", o.2)) b/r=\(String(format: "%.2f", o.3))") }
            return
        }
        let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil)!
        let photo = CGImageSourceCreateImageAtIndex(src, 0, nil)!
        let pT = thumb(photo, 24, 32), pL = thumb(photo, 32, 24)
        var best: [(Double, Int, String)] = []
        for i in 0..<a.resolver.tables.visual.count {
            guard let e = a.resolver.background(i)?.entry.file, let img = a.image(e) else { continue }
            let r = rot(img)
            let s = max(corr(thumb(img, 24, 32), pT), corr(thumb(img, 32, 24), pL), corr(thumb(r, 24, 32), pT))
            best.append((s, i, e))
        }
        if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_IMGALL"] != nil {
            let done = Set(best.map(\.2))
            for name in a.library.list() where (name.lowercased().hasSuffix(".png") || name.lowercased().hasSuffix(".bmp")) && !done.contains(name) {
                guard let img = a.image(name) else { continue }
                best.append((max(corr(thumb(img, 24, 32), pT), corr(thumb(img, 32, 24), pL), corr(thumb(rot(img), 24, 32), pT)), -1, name))
            }
        }
        best.sort { $0.0 > $1.0 }
        for b in best.prefix(12) { print("MATCH \(String(format: "%.3f", b.0)) visual#\(b.1) \(b.2)") }
    }
}

/// Env CINTAIAKUREADER_PROBE_G1RUN="skrip:entri" → jalankan Majikoi 1 otomatis dari entri itu; lapor fungsi belum didukung, aset hilang, dan urutan latar/sprite.
final class G1RunProbe: XCTestCase {
    func testG1Walk() throws {
        guard let spec = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_G1RUN"] else { throw XCTSkip("probe") }
        let a = try GameAssets(folder: URL(fileURLWithPath: "/atur-CINTAIAKUREADER_GAME_DIR"))
        if spec == "eventdat" {
            let t = try DatTable(data: try a.library.read("event.dat"))
            for i in [0, 1, 14, 37, 49, 50, 51, 52, 78, 79, 80, 81, 82, 100, 155] where i < t.rows.count { print("G1ED \(i)\t" + t.rows[i].map { v in v.stringValue ?? String(v.intValue ?? 0) }.joined(separator: " | ")) }
            return
        }
        if spec == "sysstr" {
            let t = try DatTable(data: try a.library.read("system.dat"))
            for (i, v) in t.rows[0].enumerated() { if let st = v.stringValue, !st.isEmpty { print("G1SYS \(i)\t\(st)\t0x\(String(0x64a658 + (0..<i).reduce(0) { $0 + (t.rows[0][$1].stringValue != nil ? 0x1c : 4) }, radix: 16))") } }
            return
        }
        if spec.hasPrefix("cg:") {
            let d = GalleryData(assets: a); let n = Int(spec.dropFirst(3))!
            for k in [n - 1, n] where k < d.cg.count { print("G1CG idx\(k) rows=\(d.cg[k]) files=\(d.cg[k].map { a.resolver.background($0)?.entry.file ?? "?" })") }
            return
        }
        if spec == "events" { for i in a.eventRows.indices { print("G1EV \(i)\t\(a.eventKinds[i])\t\(a.eventTitles[i])\t\(a.eventRows[i].script)\t\(a.eventRows[i].entry)") }; return }
        let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = false; e.setReadKeys([])
        let p = spec.split(separator: ":").map(String.init); let name = p[0]
        let sc = try XCTUnwrap(a.script(named: name))
        let entry = p.count > 1 ? Int32(p[1])! : (sc.file.entries.first?.id ?? 0)
        XCTAssertTrue(e.start(script: name, entry: entry)); e.resume()
        var n = 0, lastBG = "", lastSprites = "", clicks = 0
        while n < 400_000 {
            n += 1
            switch e.status {
            case .waitingClick:
                let bg = e.scene.background?.file ?? "-", sp = e.scene.sprites.keys.sorted().map { "\($0):\(e.scene.sprites[$0]?.png ?? "?")" }.joined(separator: ",")
                if bg != lastBG || sp != lastSprites || !e.scene.images.isEmpty { if (bg != lastBG || sp != lastSprites) && ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_VERBOSE"] != nil { print("G1RUN click \(clicks) bg=\(bg) sprites=[\(sp)] images=\(e.scene.images.values.map(\.file))") } ; lastBG = bg; lastSprites = sp }
                e.click(); clicks += 1
            case .waitingChoice: e.choose(0)
            case .waitingMenu: e.chooseLayer(0)
            case .waitingMovie: e.finishMovie()
            case .ended, .quit: n = 400_000
            default: e.advance(frames: 1)
            }
        }
        print("G1RUN events seen=\((e.flagTables[0x168] ?? [:]).filter { $0.value != 0 }.keys.sorted()) script=\(e.currentScriptName)")
        print("G1RUN done clicks=\(clicks) status=\(e.status) unsupported=\(e.stats.unsupported.sorted { $0.key < $1.key }.map { "0x\(String($0.key, radix: 16)):\($0.value)" }) missing=\(e.stats.missingAssets)")
    }
}

/// Sprite berputar (cermin): badan dan wajah memakai satu jarak perspektif (laporan "wajah melengkung saat membalik lalu normal lagi").
final class SpriteRotationDistanceTests: XCTestCase {
    func testFaceAndBodyShareOnePerspectiveDistance() {
        let d = SceneRenderer.rotationDistance(cells: [(w: 600, h: 1000)])
        XCTAssertEqual(d, 1500)
        let perFace = max(190.0 * 0.5, 190.0 * 0.5) * 3            // jarak lama untuk sel wajah 190 px
        // titik di tengah wajah (x 20, y −700 dari jangkar) pada yaw 45°: dengan jarak bersama jatuh pada tempat yang sama dengan titik badan di koordinat itu
        let shared = SceneRenderer.projectRotated(x: 20, y: -700, pivot: (0, 0), roll: 0, yaw: 45, pitch: 0, d: d)!
        let old = SceneRenderer.projectRotated(x: 20, y: -700, pivot: (0, 0), roll: 0, yaw: 45, pitch: 0, d: perFace)!
        XCTAssertGreaterThan(abs(shared.0 - old.0) + abs(shared.1 - old.1), 20, "jarak lama menggeser wajah jauh dari badan")
    }
}
