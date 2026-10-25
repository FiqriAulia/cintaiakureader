import XCTest
@testable import CintaiAkuReaderPlayer
@testable import CintaiAkuReader

@MainActor final class KaomojiProbeTests: XCTestCase {
    override func setUpWithError() throws { try XCTSkipUnless(PlayerTestEnv.available, "folder game tidak ada (CINTAIAKUREADER_GAME_DIR)") }
    /// Env CINTAIAKUREADER_PROBE_BOOT=1: render menu utama (boot) ke probe-boot.png; CINTAIAKUREADER_PROBE_CHOICE=1: render menu pilihan pertama prolog ke probe-choice.png.
    func testBootAndChoice() throws {
        let a = PlayerTestEnv.assets
        if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_BOOT"] != nil {
            let e = PlayerEngine(assets: a, audio: NullAudio()); e.boot()
            print("PROBE boot status", e.status, "layerMenu.cancelAllowed=\(String(describing: e.layerMenu?.cancelAllowed))", "images:", e.scene.images.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value.file)#\($0.value.spmGroup) a=\($0.value.alpha)" })
            var o = SceneRenderer.Options(labels: false, waitIcon: false, toolbar: false); o.hoverLayer = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_HOVER"].flatMap(Int.init)
            if let img = SceneRenderer.composite(e.scene, assets: a, options: o) { _ = try? RenderTests.writePNG(img, name: "probe-boot.png") }
        }
        if let needle = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_FX"] {
            let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = true
            e.start(script: "act_a_op.bin", entry: 10); e.resume()
            var n = 0, seen = false
            while n < 600000 {
                if let m = e.scene.message, m.displayText.contains(needle) { seen = true }
                if seen, e.currentScriptName.lowercased() == "effect.bin" { break }
                if seen, e.status == .waitingClick, e.scene.message?.displayText.contains(needle) == true { e.scene.message?.shown = Int.max; e.click(); print("PROBE fx clicked → status", e.status, "script", e.currentScriptName, "calls", e.stats.calls); for f in 0..<400 { e.advance(frames: 1); if [0, 10, 20, 30, 40, 50, 60, 70, 77].contains(f), let img = SceneRenderer.composite(e.scene, assets: a, options: .init(labels: false, message: false, waitIcon: false, toolbar: false)) { _ = try? RenderTests.writePNG(img, name: "splash-\(f).png") }; if f % 10 == 0 || e.currentScriptName.lowercased() == "effect.bin" { print("PROBE fx+\(f) status=\(e.status) script=\(e.currentScriptName) images=\(e.scene.images.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value.file)#\($0.value.spmGroup) a=\(String(format: "%.2f", $0.value.alpha)) t=\($0.value.animTicks)" }) msg=\(e.scene.message?.displayText.prefix(18) ?? "-")"); if e.scene.images[100] == nil && f > 3 { print("PROBE fx anim ended at +\(f) script=\(e.currentScriptName)"); break } } }; break }
                if e.status == .waitingClick || e.status == .waitingEffect { e.click() } else if e.status == .waitingChoice { e.choose(0) } else { e.advance(frames: 1) }
                n += 1
            }
            print("PROBE fx reached", e.currentScriptName, "steps", n)
            for f in 0..<240 {
                if f % 6 == 0 {
                    print("PROBE fx f\(f) bg=\(e.scene.background?.file ?? "-") hidden=\(e.scene.hidden) overlay=\(String(format: "%.2f", e.scene.overlayAlpha)) images=\(e.scene.images.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value.file)#\($0.value.spmGroup)@(\($0.value.x),\($0.value.y)) a=\(String(format: "%.2f", $0.value.alpha))" })")
                    if let img = SceneRenderer.composite(e.scene, assets: a, options: .init(labels: false, message: false, waitIcon: false, toolbar: false)) { _ = try? RenderTests.writePNG(img, name: "fx-\(f).png") }
                }
                e.advance(frames: 1)
                if e.currentScriptName.lowercased() != "effect.bin" { print("PROBE fx left at", f); break }
            }
        }
        if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_STANDPOS"] != nil {
            let t = a.resolver.tables.standPos
            print("PROBE standpos distinct y:", Set(t.map { $0.y }).sorted(), "flags:", Set(t.map { $0.flag }).sorted(), "all:", t.enumerated().map { "\($0.offset):\($0.element.x),\($0.element.y),\($0.element.flag)" }.joined(separator: " "))
            print("PROBE standpos count", t.count, (28...32).map { "L\($0):(\(t[$0].x),\(t[$0].y),f=\(t[$0].flag))" }.joined(separator: " "), (50...60).map { "L\($0):(\(t[$0].x),\(t[$0].y),f=\(t[$0].flag))" }.joined(separator: " "))
        }
        if let spec = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_MENU"] {
            // "act_b_百代シナリオ.bin:222:Scoop!"
            let p = spec.split(separator: ":").map(String.init)
            let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = true
            e.start(script: p[0], entry: Int32(p[1]) ?? 0); e.resume()
            var n = 0
            while n < 300000 {
                if e.status == .waitingChoice, let m = e.choiceMenu, m.slots.values.contains(p[2]) { break }
                if e.status == .waitingClick || e.status == .waitingEffect { e.click() } else if e.status == .waitingChoice { e.choose(0) } else { e.advance(frames: 1) }
                n += 1
            }
            print("PROBE menu status", e.status, "steps", n, "timeLimitArg", e.choiceMenu?.timeLimitArg ?? -1, "slots", e.choiceMenu?.slots ?? [:], "window", e.scene.windowOpen)
            print("PROBE menu images:", e.scene.images.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value.file)#\($0.value.spmGroup)@(\($0.value.x),\($0.value.y)) a=\(String(format: "%.2f", $0.value.alpha)) anim=\($0.value.isAnimation)" })
            if let img = SceneRenderer.composite(e.scene, assets: a, options: .init(labels: false, waitIcon: false, toolbar: false)) { _ = try? RenderTests.writePNG(img, name: "probe-menu.png") }
            if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_MENUTIME"] != nil {
                print("PROBE menutime frame", e.frameCount, "tweens", e.tweens.filter { if case .imageAlpha(let l) = $0.target { return [0, 1, 2, 3, 50, 100, 150].contains(l) }; return false }.map { "\($0.target) \($0.from)->\($0.to) start=\($0.start) dur=\($0.duration)" })
                for f in 0..<240 {
                    if f % 20 == 0 { print("PROBE menutime f\(f) status=\(e.status) tweens=\(e.tweens.count)", e.scene.images.sorted { $0.key < $1.key }.filter { $0.value.file.hasPrefix("SelectMenuTimeLimit") }.map { "\($0.key):\(String(format: "%.2f", $0.value.alpha))" }) }
                    if [0, 10, 20, 30, 40, 50, 60, 80, 100].contains(f), let img = SceneRenderer.composite(e.scene, assets: a, options: .init(labels: false, waitIcon: false, toolbar: false)) { _ = try? RenderTests.writePNG(img, name: "menutime-\(f).png") }
                    e.advance(frames: 1)
                }
            }
        }
        if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_CHARSEL"] != nil {
            let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = true
            e.start(script: "charselect.bin", entry: 0); e.resume()
            var n = 0, picked = false
            while n < 40000 {
                if e.status == .waitingMenu, !picked {
                    let btns = e.scene.images.values.filter(\.isButton).sorted { $0.layer < $1.layer }
                    print("PROBE charsel buttons:", btns.map { "\($0.layer):\($0.file)#\($0.spmGroup)@(\($0.x),\($0.y))" })
                    if let b = btns.first(where: { $0.file.hasPrefix("MCSD-") }) { picked = true; e.chooseLayer(b.layer); print("PROBE charsel picked", b.layer, b.file) }
                    else { break }
                } else if e.status == .waitingClick || e.status == .waitingEffect { e.click() } else if e.status == .waitingChoice { e.choose(0) } else if e.status == .waitingMenu { break } else { e.advance(frames: 1) }
                if picked, e.log.contains(where: { $0.description.contains("0x84") || $0.description.contains("setLayerFrame") }) {
                    print("PROBE charsel 0x84 seen; loop images:", e.scene.images.values.filter { $0.loopMotion }.map { "\($0.layer):\($0.file)#\($0.spmGroup) start=\($0.animStart)" }, "frame", e.frameCount)
                    break
                }
                n += 1
            }
            print("PROBE charsel end status", e.status, "steps", n, "script", e.currentScriptName, "picked", picked)
            print("PROBE charsel last calls:", e.log.suffix(6).map { $0.description })
        }
        if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_EXTRAMENU"] != nil {
            let probe = PlayerEngine(assets: a, audio: NullAudio()); probe.flagTables[0x160, default: [:]][0] = 1; probe.boot()
            let layers = probe.scene.images.values.filter(\.isButton).map(\.layer).sorted()
            print("PROBE extramenu title buttons", layers)
            for l in layers {
                let e = PlayerEngine(assets: a, audio: NullAudio()); e.flagTables[0x160, default: [:]][0] = 1; e.boot()
                e.chooseLayer(l)
                var n = 0
                while n < 3000, !(e.status == .waitingMenu && e.layerMenu != nil) && e.status != .stopped("") { if e.status == .waitingClick || e.status == .waitingEffect { e.click() } else if e.status == .waitingChoice { e.choose(0) } else { e.advance(frames: 1) }; n += 1; if case .stopped = e.status { break }; if case .waitingScreen = e.status { break } }
                if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_EXTRAMENU_DUMP"] != nil, e.layerMenu != nil {
                    print("PROBE extramenu L\(l) images:", e.scene.images.values.sorted { $0.layer < $1.layer }.map { "\($0.layer):\($0.file)#\($0.spmGroup)@(\($0.x),\($0.y)) a=\(String(format: "%.2f", $0.alpha)) btn=\($0.isButton) click=\($0.clickable)/\($0.enabled)" })
                    if let img = SceneRenderer.composite(e.scene, assets: a, options: .init(labels: false, waitIcon: false, toolbar: false)) { _ = try? RenderTests.writePNG(img, name: "probe-extramenu-\(l).png") }
                }
                print("PROBE extramenu layer", l, "→ status", e.status, "cancel", e.layerMenu?.cancelAllowed as Any, "script", e.currentScriptName, "buttons", e.scene.images.values.filter(\.isButton).map(\.layer).sorted(), "steps", n)
            }
        }
        if let path = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_AFTER"] {
            // flags.json (kunci desimal tabel → {indeks: nilai}) → klik EXTRA (layer 18) lalu tiap tombol 20…25; cetak hasilnya
            let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as? [String: [String: Int]] ?? [:]
            func run(_ over: [Int: [Int32: Int32]], layer: Int, _ tag: String) {
                let e = PlayerEngine(assets: a, audio: NullAudio())
                for (k, m) in raw { for (i, v) in m { e.flagTables[Int(k)!, default: [:]][Int32(i)!] = Int32(v) } }
                for (t, m) in over { for (i, v) in m { e.flagTables[t, default: [:]][i] = v } }
                e.boot(); e.chooseLayer(18)
                var w = 0
                while w < 3000, !(e.status == .waitingMenu && e.layerMenu != nil) { if e.status == .waitingClick || e.status == .waitingEffect { e.click() } else { e.advance(frames: 1) }; w += 1 }
                let before = e.log.count
                e.chooseLayer(layer)
                print("PROBE after-log layer \(layer):", e.log.dropFirst(before).prefix(14).map { $0.description }, "| status", e.status)
                var n = 0
                while n < 1500, !(e.status == .waitingMenu && e.layerMenu != nil && n > 400), e.status != .waitingChoice { if e.status == .waitingClick || e.status == .waitingEffect { e.click() } else if case .waitingScreen = e.status { break } else { e.advance(frames: 1) }; n += 1 }
                let btns = e.scene.images.values.filter(\.isButton).sorted { $0.layer < $1.layer }
                print("PROBE after [\(tag)] layer \(layer) → status", e.status, "script", e.currentScriptName, "buttons:", btns.map { "\($0.layer):\($0.file)#\($0.spmGroup)" }, "choice:", e.choiceMenu?.slots.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" } ?? [])
            }
            for l in 20...25 { run([:], layer: l, "pemain") }
            if let ov = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_AFTER_SET"] {   // "352:14=1,352:15=1"
                var m: [Int: [Int32: Int32]] = [:]
                for part in ov.split(separator: ",") { let kv = part.split(separator: "="); let ti = kv[0].split(separator: ":"); m[Int(ti[0])!, default: [:]][Int32(ti[1])!] = Int32(kv[1])! }
                for l in 20...25 { run(m, layer: l, ov) }
            }
        }
        if let spec = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_CAPT"] {
            struct ZeroRandom: RandomSource { mutating func next(below n: Int) -> Int { 0 } }
            let e = PlayerEngine(assets: a, audio: NullAudio(), random: ZeroRandom()); e.realtime = true
            if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_CAPT_FLAGS"] != nil { for i in 0...4 { e.flagTables[0x160, default: [:]][Int32(i)] = 1 } }
            if let d = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_CAPT_DAY"].flatMap({ Int32($0) }) { e.sysRegs[3] = d }
            e.start(script: "charselect.bin", entry: 0); e.resume()
            var n = 0
            while n < 4000, !(e.status == .waitingMenu && n > 200) { if e.status == .waitingClick || e.status == .waitingEffect { e.click() } else { e.advance(frames: 1) }; n += 1 }
            func dump(_ tag: String) {
                print("PROBE capt", tag, "frame", e.frameCount, "status", e.status, "tweens", e.tweens.count)
                for im in e.scene.images.values.sorted(by: { $0.layer < $1.layer }) where im.layer < 100 {
                    print("   L\(im.layer) \(im.file)#\(im.spmGroup) @(\(im.x),\(im.y)) a=\(String(format: "%.2f", im.alpha)) click=\(im.clickable)/\(im.enabled) loop=\(im.loopMotion)")
                }
            }
            dump("menu-ready steps \(n)")
            for f in 0..<(Int(spec) ?? 120) { e.advance(frames: 1); if f % 20 == 19 { dump("t+\(f + 1)") } }
        }
        if let day = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_CAPSEEDS"].flatMap({ Int32($0) }) {
            for seed in 1...(ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_SEEDN"].flatMap { Int($0) } ?? 40) {
                let e = PlayerEngine(assets: a, audio: NullAudio(), random: LCGRandom(seed: UInt32(seed))); e.realtime = true
                e.sysRegs[3] = day
                e.start(script: "charselect.bin", entry: 0); e.resume()
                var n = 0
                while n < 3000, !(e.status == .waitingMenu && n > 150) { if e.status == .waitingClick || e.status == .waitingEffect { e.click() } else { e.advance(frames: 1) }; n += 1 }
                for _ in 0..<60 { e.advance(frames: 1) }
                let layers = e.scene.images.values.filter { $0.file.hasPrefix("MCSD-") }.sorted { $0.layer < $1.layer }
                print("PROBE capseed", seed, layers.map { "\($0.layer):\($0.file.dropFirst(5).dropLast(4))@(\($0.x),\($0.y)) a=\(String(format: "%.1f", $0.alpha)) c=\($0.clickable && $0.enabled ? 1 : 0)" }.joined(separator: " "))
            }
        }
        if let day = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_CALLLOG"].flatMap({ Int32($0) }) {
            struct ZR: RandomSource { mutating func next(below n: Int) -> Int { 0 } }
            let seedZero = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_CALLLOG_RAND"] == nil
            let e = PlayerEngine(assets: a, audio: NullAudio(), random: seedZero ? ZR() : LCGRandom(seed: UInt32(ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_CALLLOG_RAND"]!) ?? 1)); e.realtime = true
            e.sysRegs[3] = day
            if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_CAPT_FLAGS"] != nil { for i in 0...4 { e.flagTables[0x160, default: [:]][Int32(i)] = 1 } }
            e.start(script: "charselect.bin", entry: 0); e.resume()
            var n = 0
            while n < 3000, !(e.status == .waitingMenu && n > 150) { if e.status == .waitingClick || e.status == .waitingEffect { e.click() } else { e.advance(frames: 1) }; n += 1 }
            for l in e.log.filter({ $0.description.contains("setSysReg") || $0.description.contains("callEntry") || $0.description.contains("rand(") || $0.description.contains("getFlag160") || $0.description.contains("0x6c") || $0.description.contains("setLayerClickable") || $0.description.contains("showAnimationFile") || $0.description.contains("imageLayerFade") || $0.description.contains("clearImageLayer") || $0.description.contains("0x64") }).prefix(150) { print("PROBE calllog", l.description) }
        }
        if let list = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_BGINFO"] {
            for tok in list.split(separator: ",") {
                guard let i = Int(tok), let b = a.resolver.background(i) else { print("PROBE bg \(tok): tidak ada"); continue }
                var info = "file=\(b.entry.file) overlay=\(b.entry.overlay) fill=\(b.entry.fill)"
                if let img = a.image(b.entry.file) {
                    let w = img.width, h = img.height
                    var sum = 0, cnt = 0
                    if let cs = CGColorSpace(name: CGColorSpace.sRGB), let ctx = CGContext(data: nil, width: 40, height: 30, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
                        ctx.draw(img, in: CGRect(x: 0, y: 0, width: 40, height: 30))
                        if let d = ctx.data?.assumingMemoryBound(to: UInt8.self) { for k in 0..<(40 * 30) { sum += Int(d[k * 4]) + Int(d[k * 4 + 1]) + Int(d[k * 4 + 2]); cnt += 3 } }
                    }
                    info += " \(w)x\(h) rataRGB=\(cnt > 0 ? sum / cnt : -1)"
                } else { info += " (gambar tak terbaca)" }
                print("PROBE bg \(tok):", info)
            }
        }
        if let spec = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_SPR"] {
            // "act_f_クリスシナリオ.bin:230:Yes, I am fine now"  (entri awal : potongan teks)
            let p = spec.split(separator: ":", maxSplits: 2).map(String.init)
            for rt in [false, true] {
                let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = rt
                e.start(script: p[0], entry: Int32(p[1]) ?? 0); e.resume()
                var n = 0
                while n < 200000 {
                    if let m = e.scene.message, m.text.contains(p[2]) { break }
                    if e.status == .waitingClick || (rt && e.status == .waitingEffect) { e.click() } else if e.status == .waitingChoice { e.choose(0) } else if e.status == .waitingEffect { e.skipEffects(); e.resume() } else { e.advance(frames: 1) }
                    n += 1
                }
                for _ in 0..<(rt ? 80 : 0) { e.advance(frames: 1) }
                print("PROBE spr realtime=\(rt) steps=\(n) status=\(e.status) msg=\(e.scene.message?.text.prefix(30) ?? "-")")
                for (l, sp) in e.scene.sprites.sorted(by: { $0.key < $1.key }) { print("   sprite L\(l): \(sp.spm ?? sp.png ?? "?") variant=\(sp.variant) alpha=\(String(format: "%.2f", sp.alpha)) slide=(\(Int(sp.slideDX)),\(Int(sp.slideDY))) off=(\(sp.offsetX),\(sp.offsetY))") }
            }
        }
        if let spec = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_SPRLOG"] {
            // "act_g_真与シナリオ.bin:6020:Semester finals:looks like you're in a pinch" → panggilan skrip dari pesan A sampai pesan B (mode realtime, frame game dicatat)
            let p = spec.split(separator: ":", maxSplits: 3).map(String.init)
            let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = true
            e.logLimit = 200_000
            e.start(script: p[0], entry: Int32(p[1]) ?? 0); e.resume()
            var n = 0, startIdx = -1, seenA = false
            while n < 400000 {
                if let m = e.scene.message?.text, !seenA, m.contains(p[2]) { seenA = true; startIdx = e.log.count; print("PROBE sprlog A frame", e.frameCount) }
                if let m = e.scene.message?.text, seenA, m.contains(p[3]) { print("PROBE sprlog B frame", e.frameCount); break }
                let seen = Set(e.tweens.map { "\($0.target)|\($0.start)|\($0.duration)|\($0.to)" })
                if e.status == .waitingClick || e.status == .waitingEffect { e.click(); if seenA { for _ in 0..<4 { e.advance(frames: 1); if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_LOOPSHOTS"] != nil, let img = SceneRenderer.composite(e.scene, assets: a, options: .init(labels: false, waitIcon: false, toolbar: false)) { _ = try? RenderTests.writePNG(img, name: String(format: "loop-%03d.png", e.frameCount)) } } } } else if e.status == .waitingChoice { e.choose(Int(ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_PICK"] ?? "") ?? 0) } else { e.advance(frames: 1) }
                if seenA, ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_LOOPSHOTS"] != nil, let img = SceneRenderer.composite(e.scene, assets: a, options: .init(labels: false, waitIcon: false, toolbar: false)) { _ = try? RenderTests.writePNG(img, name: String(format: "loop-%03d.png", e.frameCount)) }
                if seenA { for t in e.tweens where !seen.contains("\(t.target)|\(t.start)|\(t.duration)|\(t.to)") { print("PROBE sprlog   tween f\(e.frameCount): \(t.target) \(String(format: "%.1f", t.from))→\(String(format: "%.1f", t.to)) start=\(t.start) dur=\(t.duration)") } }
                n += 1
            }
            for l in e.log.dropFirst(max(0, startIdx)) { print("PROBE sprlog", l.description.prefix(170)) }
            if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_SHOTS"] != nil {
                for f in 0..<48 {
                    if f % 3 == 0, let img = SceneRenderer.composite(e.scene, assets: a, options: .init(labels: false, waitIcon: false, toolbar: false)) { _ = try? RenderTests.writePNG(img, name: "sprshot-\(f).png") }
                    for sid in [30, 50] { if let s = e.scene.sprites[sid], f % 6 == 0 { print("PROBE sprlog shot f\(f) layer \(sid) offX=\(s.offsetX) offY=\(s.offsetY) slide=\(s.slideDX),\(s.slideDY) alpha=\(s.alpha)") } }
                    e.advance(frames: 1)
                }
            }
            print("PROBE sprlog end tweens:", e.tweens.filter { if case .spriteX = $0.target { return true }; return false }.map { "\($0.target) \($0.from)→\($0.to) s=\($0.start) d=\($0.duration) in=\($0.easeIn) out=\($0.easeOut) lazy=\($0.lazyFrom)" }, "frame", e.frameCount, "sprite53 offX", e.scene.sprites[53]?.offsetX ?? -999)
            let sup = Dictionary(grouping: e.log.dropFirst(max(0, startIdx)), by: { "\($0.support)" }).mapValues { $0.count }
            print("PROBE sprlog support:", sup, "non-verified:", Set(e.log.dropFirst(max(0, startIdx)).filter { "\($0.support)" != "verified" }.map { "0x\(String($0.function, radix: 16))/\($0.support)" }).sorted())
            print("PROBE sprlog settings: spriteSpeed", e.spriteSpeed, "transitionSpeed", e.transitionSpeed)
        }
        if let spec = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_CGPATH"] {
            // "act_d_京シナリオ.bin:220:0,1:654,655,656,657" → mulai di entri, pilihan ke-k memilih opsi picks[k] (urutan slot), lalu laporkan flag 0x162 (latar sudah dilihat) untuk indeks visual
            let p = spec.split(separator: ":").map(String.init)
            let picks = p[2].split(separator: ",").compactMap { Int($0) }, vis = p[3].split(separator: ",").compactMap { Int32($0) }
            let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = picks.contains(-1); e.logLimit = 400_000
            e.start(script: p[0], entry: Int32(p[1]) ?? 0); e.resume()
            if let rg = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_REG"] { for kv in rg.split(separator: ",") { let x = kv.split(separator: "="); if x.count == 2, let i = Int32(x[0]), let v = Int32(x[1]) { e.sysRegs[i] = v } } }
            var n = 0, k = 0
            while n < 400000, e.status != .ended {
                if e.status == .waitingChoice, let m = e.choiceMenu {
                    let slots = m.slots.sorted { $0.key < $1.key }
                    let pick = k < picks.count ? picks[k] : 0
                    print("PROBE cgpath choice#\(k) options \(slots.map { $0.value }) → pick \(pick) script \(e.currentScriptName) timeLimitArg \(m.timeLimitArg) remaining \(String(describing: m.remainingFrames))")
                    if pick < 0 { for _ in 0..<2000 where e.status == .waitingChoice { e.advance(frames: 1) }; print("PROBE cgpath timeout → status", e.status); k += 1; n += 1; continue }
                    e.choose(slots[min(pick, slots.count - 1)].key); k += 1
                } else if e.status == .waitingClick || e.status == .waitingEffect { e.click() } else { e.advance(frames: 1) }
                n += 1
            }
            e.logLimit = 400_000
            print("PROBE cgpath calls:", e.log.filter { $0.function == 0x16c || ($0.function == 0xae && vis.contains($0.args.first ?? -1)) }.map { String($0.description.prefix(60)) })
            print("PROBE cgpath end status", e.status, "steps", n, "seen:", vis.map { "\($0)=\(e.flagTables[0x162]?[$0] ?? 0)" })
        }
        if let ids = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_SPRGEOM"] {
            // "8304,10918,7758": entri stand.dat, ukuran PNG, geometri sel .spm (dest relatif jangkar; sumbu y ke bawah)
            for sid in ids.split(separator: ",").compactMap({ Int($0) }) {
                guard let sp = a.resolver.sprite(sid) else { print("PROBE sprgeom \(sid): tanpa baris"); continue }
                let img = a.image(sp.entry.spriteName + ".png")
                print("PROBE sprgeom \(sid): png=\(sp.entry.spriteName) \(img?.width ?? 0)x\(img?.height ?? 0) spm=\(sp.entry.spmFile)#\(sp.entry.variant)")
                if let doc = a.spmDocument(sp.entry.spmFile), Int(sp.entry.variant) < doc.parts.count {
                    for c in doc.parts[Int(sp.entry.variant)].cells { print("PROBE sprgeom   cell dest L\(c.dest.left) T\(c.dest.top) R\(c.dest.right) B\(c.dest.bottom) (\(c.dest.width)x\(c.dest.height)) src \(c.src.left),\(c.src.top) \(c.src.width)x\(c.src.height)") }
                }
            }
        }
        if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_SPRIDS"] != nil {
            // semua id sprite yang dipanggil `0x120`/`0x121` di korpus: apakah ada di stand.dat, gambarnya terbaca, dan `.spm`/bagian punya sel
            var calls: [Int: Int] = [:], first: [Int: String] = [:]
            for name in a.library.list() where name.lowercased().hasSuffix(".bin") {
                guard let f = try? ScriptFile(data: try a.library.read(name)) else { continue }
                for c in f.calls() where c.function == 0x120 || c.function == 0x121 { if c.args.count > 1 { let id = Int(c.args[1].signed); calls[id, default: 0] += 1; if first[id] == nil { first[id] = name } } }
            }
            var noRow = 0, noPng = 0, noImage = 0, noCells = 0
            for (id, n) in calls.sorted(by: { $0.key < $1.key }) {
                guard let sp = a.resolver.sprite(id) else { noRow += 1; print("PROBE sprids tanpa baris stand.dat: id \(id) ×\(n) (\(first[id] ?? "?"))"); continue }
                guard sp.png != nil else { noPng += 1; print("PROBE sprids tanpa png: id \(id) ×\(n) file=\(sp.entry.spriteName) (\(first[id] ?? "?"))"); continue }
                if a.image(sp.entry.spriteName + ".png") == nil { noImage += 1; print("PROBE sprids gambar tak terbaca: id \(id) ×\(n) \(sp.entry.spriteName)") }
                if sp.entry.variant != 0 { if let doc = a.spmDocument(sp.entry.spmFile), Int(sp.entry.variant) < doc.parts.count, !doc.parts[Int(sp.entry.variant)].cells.isEmpty {} else { noCells += 1; print("PROBE sprids bagian kosong: id \(id) ×\(n) \(sp.entry.spmFile)#\(sp.entry.variant)") } }
            }
            print("PROBE sprids ringkas: id berbeda \(calls.count), tanpa baris \(noRow), tanpa png \(noPng), gambar tak terbaca \(noImage), bagian kosong \(noCells)")
        }
        if let text = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_TOOLTIP"] {
            // render tooltip HelpChip di atas bidang teal polos (800×600), perbesar 3× untuk dibandingkan dengan klip asli
            let cs = CGColorSpace(name: CGColorSpace.sRGB)!
            let ctx = CGContext(data: nil, width: 800, height: 600, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.setFillColor(CGColor(red: 0.3, green: 0.62, blue: 0.6, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: 800, height: 600))
            GameUI.tooltip(text, above: CGRect(x: 300, y: 560, width: 40, height: 30), in: ctx, assets: a)
            ConfigUI.drawHelp(text, near: CGPoint(x: 300, y: 300), in: ctx, assets: a)
            if let img = ctx.makeImage() { _ = try? RenderTests.writePNG(img, name: "tooltip.png") }
            print("PROBE tooltip done")
        }
        if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_SUPPORT"] != nil {
            // status dukungan tiap fungsi yang dipanggil korpus (jumlah panggilan dan jumlah fungsi berbeda per kategori)
            var calls: [Int: Int] = [:]
            for name in a.library.list() where name.lowercased().hasSuffix(".bin") {
                guard let f = try? ScriptFile(data: try a.library.read(name)) else { continue }
                for c in f.calls() { calls[c.function, default: 0] += 1 }
            }
            let total = calls.values.reduce(0, +)
            var byCat: [String: (calls: Int, fns: Int)] = [:]
            for (f, n) in calls { let k = PlayerFunctions.support(f).rawValue; let o = byCat[k] ?? (0, 0); byCat[k] = (o.calls + n, o.fns + 1) }
            print("PROBE support total panggilan \(total), fungsi berbeda \(calls.count)")
            for (k, v) in byCat.sorted(by: { $0.value.calls > $1.value.calls }) { print("PROBE support \(k): \(v.calls) panggilan (\(String(format: "%.2f", 100 * Double(v.calls) / Double(total)))%), \(v.fns) fungsi") }
            for cat in [FunctionSupport.unsupported, .cut, .approximated, .noop] {
                let list = calls.filter { PlayerFunctions.support($0.key) == cat }.sorted { $0.value > $1.value }
                print("PROBE support daftar \(cat.rawValue):", list.map { "0x\(String($0.key, radix: 16))(\(PlayerFunctions.name($0.key)))×\($0.value)" }.joined(separator: " "))
            }
        }
        if let names = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_IMGSIZE"] {
            for n in names.split(separator: ",") { if let i = a.image(String(n)) { print("PROBE imgsize \(n): \(i.width)x\(i.height)") } else { print("PROBE imgsize \(n): tidak ada") } }
        }
        if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_VIEW"] != nil {
            let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = true
            let sc = a.script(named: "System.bin")!; let vm = ScriptInterpreter(script: sc.file, code: sc.code)
            func call(_ f: Int, _ args: [Int]) { _ = e.call(function: f, args: args.map { Int32($0) }, flags: [Int32](repeating: 0, count: args.count), interpreter: vm) }
            call(0xae, [755, 0, 100, 100, 100]); e.scene.hidden = false
            call(0x121, [57, 13713, 120, 0, 100, 0, 0, 1, 100, 100, 100, 100]); e.advance(frames: 5)
            func shot(_ name: String) { if let img = SceneRenderer.composite(e.scene, assets: a, options: .init(labels: false, message: false, waitIcon: false, toolbar: false)) { _ = try? RenderTests.writePNG(img, name: name) } }
            shot("view-0.png")
            call(0xff, [0, 180, 180, 400, 100, 0]); shot("view-zoom.png"); call(0xff, [0, 100, 100, 400, 300, 0])
            call(0x105, [0, -150, 0, 0]); shot("view-pan.png"); call(0x105, [0, 0, 0, 0])
            call(0x101, [0, 0, 180, 0]); shot("view-yaw180.png"); call(0x101, [0, 0, 60, 0]); shot("view-yaw60.png"); call(0x101, [0, 40, 0, 0]); shot("view-pitch40.png"); call(0x101, [0, 0, 0, 0])
            call(0xf6, [0, 50, 50, 10, 0]); shot("view-blur.png"); call(0xf6, [0, 8, 8, 8, 0]); shot("view-blur-mild.png"); call(0xfc, [100, 0, 100, 4, 2, 0]); shot("view-blur-vert.png")
            print("PROBE view done")
        }
        if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_LAB"] != nil {
            let m = PlayerModel(assets: a, audio: NullAudio())
            m.dataDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-lab-probe-\(UUID().uuidString)")
            m.boot(); m.openConfig(); m.refresh()
            if let f = m.frame { _ = try? RenderTests.writePNG(f, name: "lab-config.png") }
            m.openLab()
            m.lab?.perform(.roll(30)); m.lab?.perform(.yaw(60)); m.lab?.perform(.kind(6, 0)); m.lab?.engine.advance(frames: 60); m.refresh()
            if let f = m.frame { _ = try? RenderTests.writePNG(f, name: "lab-main.png") }
            print("PROBE lab done")
        }
        if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_ROT"] != nil {
            let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = true
            e.start(script: "act_g_真与シナリオ.bin", entry: 6020); e.resume()
            var n = 0
            while n < 200_000, !(e.scene.message?.text.contains("Route confirmed") ?? false) { if e.status == .waitingClick || e.status == .waitingEffect { e.click() } else if e.status == .waitingChoice { e.choose(0) } else { e.advance(frames: 1) }; n += 1 }
            e.advance(frames: 40)
            for (i, (r, y, p)) in [(0.0, 0.0, 0.0), (30.0, 0.0, 0.0), (0.0, 60.0, 0.0), (0.0, 0.0, 40.0), (20.0, 45.0, 25.0), (0.0, 150.0, 0.0)].enumerated() {
                var sc = e.scene; sc.message = nil; sc.sprites = sc.sprites.filter { $0.key == 53 }
                sc.sprites[53]?.roll = r; sc.sprites[53]?.yaw = y; sc.sprites[53]?.pitch = p
                if let img = SceneRenderer.composite(sc, assets: a, options: .init(labels: false, message: false, waitIcon: false, toolbar: false)) { _ = try? RenderTests.writePNG(img, name: "rot-\(i).png") }
            }
            print("PROBE rot done")
        }
        if let spec = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_CROSS"] {
            // "act_g_真与シナリオ.bin:6020:Route confirmed" → render sprite pada frame 0/3/6/9/12 sesudah pesan (crossfade)
            let p = spec.split(separator: ":", maxSplits: 2).map(String.init)
            let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = true
            e.start(script: p[0], entry: Int32(p[1]) ?? 0); e.resume()
            var n = 0
            while n < 200_000, !(e.scene.message?.text.contains(p[2]) ?? false) { if e.status == .waitingClick || e.status == .waitingEffect { e.click() } else if e.status == .waitingChoice { e.choose(0) } else { e.advance(frames: 1) }; n += 1 }
            for f in 0...12 {
                if f % 3 == 0, let img = SceneRenderer.composite(e.scene, assets: a, options: .init(labels: false, message: false, waitIcon: false, toolbar: false)) { _ = try? RenderTests.writePNG(img, name: "cross-\(f).png") }
                e.advance(frames: 1)
            }
            print("PROBE cross bg index:", e.scene.background?.index ?? -1, e.scene.background?.file ?? "-")
            print("PROBE cross done")
        }
        if let spec = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_INK"] {
            // "replayseen.bin:1:We kissed more deeply" → render jendela pesan dengan dan tanpa warna @i
            let p = spec.split(separator: ":", maxSplits: 2).map(String.init)
            let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = false
            e.start(script: p[0], entry: Int32(p[1]) ?? 0); e.resume()
            var n = 0
            while n < 20000, !(e.scene.message?.text.contains(p[2]) ?? false) { if e.status == .waitingClick || e.status == .waitingEffect { e.click() } else if e.status == .waitingChoice { e.choose(0) } else { e.advance(frames: 1) }; n += 1 }
            print("PROBE ink msg:", e.scene.message?.text ?? "-", "runs:", e.scene.message?.colorRuns ?? [])
            if let img = SceneRenderer.composite(e.scene, assets: a, options: .init(labels: false, waitIcon: false, toolbar: false)) { _ = try? RenderTests.writePNG(img, name: "ink-on.png") }
            var plain = e.scene; plain.message?.colorRuns = []
            if let img = SceneRenderer.composite(plain, assets: a, options: .init(labels: false, waitIcon: false, toolbar: false)) { _ = try? RenderTests.writePNG(img, name: "ink-off.png") }
        }
        if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_EXTRA"] != nil {
            for idx in [nil, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11] as [Int?] {
                let e = PlayerEngine(assets: a, audio: NullAudio())
                if let i = idx { e.flagTables[0x160, default: [:]][Int32(i)] = 1 }
                e.boot()
                print("PROBE extra flag160[\(idx.map(String.init) ?? "-")]=1 → title layers:", e.scene.images.keys.sorted())
            }
            let e = PlayerEngine(assets: a, audio: NullAudio()); for i in 12...19 { e.flagTables[0x160, default: [:]][Int32(i)] = 1 }; e.boot()
            print("PROBE extra semua 12…19 → layers:", e.scene.images.keys.sorted())
        }
        if let spec = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_ANIM"] {
            // "EF_11_A.spm:0:0,20,40,70"
            let p = spec.split(separator: ":").map(String.init)
            for t in p[2].split(separator: ",").compactMap({ Double($0) }) {
                var sc = SceneState(); sc.background = BackgroundState(index: 0, file: "BG200000.bmp", overlay: "")
                var im = ImageState(layer: 100, file: p[0], x: 0, y: 0, isAnimation: true); im.spmGroup = Int(p[1]) ?? 0; im.alpha = 1; im.animTicks = t; sc.images[100] = im
                print("PROBE anim", p[0], "t=\(t) part=\(SceneRenderer.animatedPart(im, assets: a))")
                if let img = SceneRenderer.composite(sc, assets: a, options: .init(labels: false, message: false, waitIcon: false, toolbar: false)) { _ = try? RenderTests.writePNG(img, name: "anim-\(p[0])-\(Int(t)).png") }
            }
        }
        if let list = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_SPMSUM"] {
            for f in list.split(separator: ",").map(String.init) {
                guard let doc = a.spmDocument(f) else { print("PROBE sum \(f): tidak ada"); continue }
                var h: [Int: Int] = [:]; for m in doc.motions { h[m.frames.count, default: 0] += 1 }
                print("PROBE sum \(f): motions=\(doc.motions.count) frameCountHistogram=\(h.sorted { $0.key < $1.key }.map { "\($0.key)f×\($0.value)" }.joined(separator: " ")) a/b0=\(doc.motions.first.map { "\($0.a),\($0.b)" } ?? "-") dur0=\(doc.motions.first?.frames.prefix(3).map { $0.first } ?? []) distinctFirst=\(doc.motions.map { Set($0.frames.map { $0.first }).sorted() })")
            }
        }
        if let f = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_SPM"], let doc = a.spmDocument(f) {
            print("PROBE spm \(f) parts=\(doc.parts.count) motions=\(doc.motions.count)")
            for (i, part) in doc.parts.enumerated() { print("PROBE part \(i):", part.cells.map { c in "\(doc.pngName(c) ?? "?") src=\(c.src.left),\(c.src.top),\(c.src.width)x\(c.src.height) dest=\(c.dest.left),\(c.dest.top)" }) }
            for (i, m) in doc.motions.enumerated() { print("PROBE motion \(i): frames=\(m.frames.count)", m.frames.prefix(4).map { $0.values }, "…", m.frames.suffix(2).map { $0.values }, "a=\(m.a) b=\(m.b) first=", m.frames.prefix(6).map { $0.first }, "pv=\(doc.valuesPerFrame)") }
        }
        if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_CLICK"] != nil {
            let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = true; e.boot()
            e.chooseLayer(14)
            for f in 0..<40 {
                if f % 4 == 0 { print("PROBE click f\(f) status=\(e.status) images:", e.scene.images.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value.file)#\($0.value.spmGroup) a=\(String(format: "%.2f", $0.value.alpha))" }) }
                if f == 8, let img = SceneRenderer.composite(e.scene, assets: a, options: .init(labels: false, waitIcon: false, toolbar: false)) { _ = try? RenderTests.writePNG(img, name: "probe-click8.png") }
                e.advance(frames: 1)
            }
        }
        if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_CHOICE"] != nil {
            let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = false
            e.start(script: "act_a_op.bin", entry: 10); e.resume()
            var n = 0
            while n < 60000, e.status != .waitingChoice { if e.status == .waitingClick { e.click() } else if e.status == .waitingEffect { e.skipEffects(); e.resume() } else { e.advance(frames: 1) }; n += 1 }
            print("PROBE choice status", e.status, "steps", n, "images:", e.scene.images.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value.file)#\($0.value.spmGroup) a=\($0.value.alpha)" })
            if let img = SceneRenderer.composite(e.scene, assets: a, options: .init(labels: false, waitIcon: false, toolbar: false)) { _ = try? RenderTests.writePNG(img, name: "probe-choice.png") }
        }
    }

    func testProbe() throws {
        guard let needle = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_TEXT"] else { return }
        let a = PlayerTestEnv.assets
        let e = PlayerEngine(assets: a, audio: NullAudio()); e.realtime = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_REALTIME"] != nil
        let spec = (ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_SCRIPT"] ?? "act_a_op.bin:10").split(separator: ":").map(String.init)
        e.start(script: spec[0], entry: Int32(spec[1]) ?? 10); e.resume()
        var n = 0
        var trace: [String] = []; var lastSig = ""
        let afterLimit = Int(ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_AFTER"] ?? "0") ?? 0
        var seenNeedle = false, afterCount = 0, lastTraceCount = 0
        while n < 400000 {
            if ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_TRACE"] != nil {
                let sig = e.scene.sprites.sorted { $0.key < $1.key }.map { "L\($0.key):\(String(($0.value.spm ?? "-").prefix(8)))\($0.value.spriteId)(o\($0.value.offsetX),s\(Int($0.value.slideDX)),a\(String(format: "%.1f", $0.value.alpha)))" }.joined(separator: " ") + " | " + (e.scene.message?.displayText.prefix(24) ?? "-")
                if sig != lastSig { lastSig = sig; trace.append(sig); if trace.count > 70 { trace.removeFirst() } }
            }
            if let m = e.scene.message, m.displayText.contains(needle) { if afterLimit == 0 { break }; seenNeedle = true }
            if seenNeedle, trace.count != lastTraceCount { lastTraceCount = trace.count; afterCount += 1; if afterCount > afterLimit + 40 { break } }
            if e.status == .waitingClick || (e.realtime && e.status == .waitingEffect) { e.click() } else if e.status == .waitingChoice { e.choose(0) } else if e.status == .waitingEffect { e.skipEffects(); e.resume() } else { e.advance(frames: 1) }
            n += 1
        }
        if !trace.isEmpty { for t in trace { print("PROBE trace:", t) } }
        if let fr = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_FRAMES"].flatMap(Int.init) {
            for f in 0..<fr {
                if f % 4 == 0 { print("PROBE frame f\(f) status=\(e.status) msg=\(e.scene.message?.displayText.prefix(14) ?? "-") sprites=", e.scene.sprites.sorted { $0.key < $1.key }.map { "L\($0.key):\(String(($0.value.spm ?? "-").prefix(8)))(o\($0.value.offsetX),s\(Int($0.value.slideDX)),a\(String(format: "%.1f", $0.value.alpha)))" }) }
                e.advance(frames: 1)
            }
        }
        guard let m = e.scene.message else { print("PROBE not found"); return }
        print("PROBE steps", n, "raw:", m.text.unicodeScalars.map { String($0.value, radix: 16) }.joined(separator: " "))
        print("PROBE runs:", m.sizeRuns)
        print("PROBE shakes:", e.shakes.map { "\($0.key): target=\($0.value.target) dur=\($0.value.duration) per=\($0.value.period) decaying=\($0.value.isDecaying)" }, "spriteShake:", e.scene.sprites.map { "L\($0.key) dx=\($0.value.shakeDX) dy=\($0.value.shakeDY)" })
        print("PROBE sprites:", e.scene.sprites.sorted { $0.key < $1.key }.map { "L\($0.key) a=\($0.value.alpha) v=\($0.value.variant) \($0.value.spm ?? "-")" })
        e.skipEffects()
        if let variants = ProcessInfo.processInfo.environment["CINTAIAKUREADER_PROBE_VARIANTS"] {
            for (i, v) in variants.components(separatedBy: "|||").enumerated() {
                var sc = e.scene; sc.message?.text = " \n" + v; sc.message?.shown = Int.max; sc.message?.ages = []
                if let img = SceneRenderer.composite(sc, assets: a, options: .init(labels: false, waitIcon: false, toolbar: false)) { _ = try? RenderTests.writePNG(img, name: "probe-var\(i).png") }
            }
            return
        }
        if let img = SceneRenderer.composite(e.scene, assets: a, options: .init(labels: false, waitIcon: false, toolbar: false)) { _ = try? RenderTests.writePNG(img, name: "probe-msg.png") }
    }
}
