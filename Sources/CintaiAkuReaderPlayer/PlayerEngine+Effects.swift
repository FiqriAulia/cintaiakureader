import Foundation
import CintaiAkuReader

// Efek berwaktu dan penantian (fase 8, docs/script-format.md §15).
extension PlayerEngine {
    // MARK: tween

    func currentValue(_ t: TweenTarget) -> Double {
        switch t {
        case .imageAlpha(let l): return scene.images[l]?.alpha ?? 0
        case .imageAnim(let l): return scene.images[l]?.animTicks ?? 0
        case .viewScaleX: return scene.view.scaleX
        case .viewScaleY: return scene.view.scaleY
        case .viewPanX: return scene.view.panX
        case .viewPanY: return scene.view.panY
        case .viewYaw: return scene.view.yaw
        case .viewPitch: return scene.view.pitch
        case .viewWaveX: return scene.view.wave.amplitudeX
        case .viewWaveY: return scene.view.wave.amplitudeY
        case .spriteWaveX(let l): return scene.sprites[l]?.wave.amplitudeX ?? 0
        case .spriteWaveY(let l): return scene.sprites[l]?.wave.amplitudeY ?? 0
        case .imageWaveX(let l): return scene.images[l]?.wave.amplitudeX ?? 0
        case .imageWaveY(let l): return scene.images[l]?.wave.amplitudeY ?? 0
        case .imageWhite(let l): return scene.images[l]?.whiten ?? 0
        case .imageFx(let l): return scene.images[l]?.fx ?? 0
        case .imageX(let l): return Double(scene.images[l]?.x ?? 0)
        case .imageY(let l): return Double(scene.images[l]?.y ?? 0)
        case .spriteAlpha(let l): return scene.sprites[l]?.alpha ?? 1
        case .spriteX(let l): return Double(scene.sprites[l]?.offsetX ?? 0)
        case .spriteY(let l): return Double(scene.sprites[l]?.offsetY ?? 0)
        case .overlay: return scene.overlayAlpha
        case .crossfade: return scene.crossAlpha
        case .bgBrightness: return scene.background?.brightness ?? 1
        case .bgWhite: return scene.background?.whiten ?? 0
        case .bgScaleX: return scene.background?.scaleX ?? 1
        case .bgScaleY: return scene.background?.scaleY ?? 1
        case .bgmFade: return bgmFade
        case .bgmVolume: return bgmVolumePercent
        case .spriteSlideX(let l): return scene.sprites[l]?.slideDX ?? 0
        case .spriteSlideY(let l): return scene.sprites[l]?.slideDY ?? 0
        case .spriteRoll(let l): return scene.sprites[l]?.roll ?? 0
        case .spriteScale(let l): return Double(scene.sprites[l]?.scalePercent ?? 100)
        case .spriteStretchX(let l): return scene.sprites[l]?.stretchX ?? 1
        case .spriteYaw(let l): return scene.sprites[l]?.yaw ?? 0
        case .spritePitch(let l): return scene.sprites[l]?.pitch ?? 0
        case .spriteCross(let l): return scene.sprites[l]?.crossAlpha ?? 0
        case .imageScaleX(let l): return scene.images[l]?.scaleX ?? 1
        case .imageScaleY(let l): return scene.images[l]?.scaleY ?? 1
        case .imageRoll(let l): return scene.images[l]?.roll ?? 0
        case .imageYaw(let l): return scene.images[l]?.yaw ?? 0
        case .imagePitch(let l): return scene.images[l]?.pitch ?? 0
        }
    }

    func apply(_ t: TweenTarget, _ v: Double) {
        switch t {
        case .imageAlpha(let l): scene.images[l]?.alpha = v
        case .imageAnim(let l): scene.images[l]?.animTicks = v
        case .viewScaleX: scene.view.scaleX = v
        case .viewScaleY: scene.view.scaleY = v
        case .viewPanX: scene.view.panX = v
        case .viewPanY: scene.view.panY = v
        case .viewYaw: scene.view.yaw = v
        case .viewPitch: scene.view.pitch = v
        case .viewWaveX: scene.view.wave.amplitudeX = v
        case .viewWaveY: scene.view.wave.amplitudeY = v
        case .spriteWaveX(let l): scene.sprites[l]?.wave.amplitudeX = v
        case .spriteWaveY(let l): scene.sprites[l]?.wave.amplitudeY = v
        case .imageWaveX(let l): scene.images[l]?.wave.amplitudeX = v
        case .imageWaveY(let l): scene.images[l]?.wave.amplitudeY = v
        case .imageWhite(let l): scene.images[l]?.whiten = v
        case .imageFx(let l): scene.images[l]?.fx = v
        case .imageX(let l): scene.images[l]?.x = Int(v.rounded())
        case .imageY(let l): scene.images[l]?.y = Int(v.rounded())
        case .spriteAlpha(let l): scene.sprites[l]?.alpha = v
        case .spriteX(let l): scene.sprites[l]?.offsetX = Int(v.rounded())
        case .spriteY(let l): scene.sprites[l]?.offsetY = Int(v.rounded())
        case .overlay: scene.overlayAlpha = v
        case .bgBrightness: scene.background?.brightness = v
        case .bgWhite: scene.background?.whiten = v
        case .bgScaleX: scene.background?.scaleX = v
        case .bgScaleY: scene.background?.scaleY = v
        case .bgmFade: bgmFade = v; audio.setBGMGain(Float(currentBGMGain()))
        case .bgmVolume: bgmVolumePercent = v; audio.setBGMGain(Float(currentBGMGain()))
        case .spriteSlideX(let l): scene.sprites[l]?.slideDX = v
        case .spriteCross(let l): scene.sprites[l]?.crossAlpha = v; if v <= 0 { scene.sprites[l]?.crossFrom = nil }
        case .spriteSlideY(let l): scene.sprites[l]?.slideDY = v
        case .spriteRoll(let l): scene.sprites[l]?.roll = v
        case .spriteScale(let l): scene.sprites[l]?.scalePercent = Int(v.rounded())
        case .spriteStretchX(let l): scene.sprites[l]?.stretchX = v
        case .spriteYaw(let l): scene.sprites[l]?.yaw = v
        case .spritePitch(let l): scene.sprites[l]?.pitch = v
        case .imageScaleX(let l): scene.images[l]?.scaleX = v
        case .imageScaleY(let l): scene.images[l]?.scaleY = v
        case .imageRoll(let l): scene.images[l]?.roll = v
        case .imageYaw(let l): scene.images[l]?.yaw = v
        case .imagePitch(let l): scene.images[l]?.pitch = v
        case .crossfade:
            scene.crossAlpha = v
            if v <= 0 { scene.crossFrom = nil }
        }
    }

    /// Mulai tween dari nilai sekarang ke `to`. Tanpa `realtime` (atau durasi ≤ 0) keadaan akhir langsung dicapai.
    /// `queued`: tween dalam antrean objek (`queue` ≠ 0 di exe): mulai sesudah semua tween layer sprite/gambar yang sama selesai, nilai awal diambil saat mulai [D].
    func startTween(_ target: TweenTarget, to: Double, frames n: Int, easeIn: Bool = false, easeOut: Bool = false, removeAtEnd: Bool = false, delayUntilPrevious: Bool = false, queued: Bool = false, objectQueue: Bool = false) {
        let from = currentValue(target)
        var start = frameCount
        if delayUntilPrevious, let last = tweens.last(where: { $0.target == target }) { start = last.start + last.duration }
        if queued {
            // `objectQueue` (0x64 a4 ≠ 0): menunggu hanya tween alfa layer itu yang sedang jalan dan tween yang juga dari antrean; tween lain (geser/skala tanpa antrean) tidak ditunggu [V `FUN_004792a0`]
            let same = assets.isMajikoiS ? tweens.filter {
                // Majikoi S [V video Windows: kamera miring + zoom + sprite naik terjadi serentak dalam ±0,3 detik, bukan berurutan ±1,3 detik]: antrean hanya di antara jenis gerak yang sama pada objek yang sama
                $0.serial != callSerial && $0.target.queueGroup == target.queueGroup
                    && (($0.target.spriteLayer != nil && $0.target.spriteLayer == target.spriteLayer) || ($0.target.imageLayer != nil && $0.target.imageLayer == target.imageLayer))
            } : tweens.filter { (($0.target.spriteLayer != nil && $0.target.spriteLayer == target.spriteLayer) || ($0.target.imageLayer != nil && $0.target.imageLayer == target.imageLayer)) && (!objectQueue || $0.target == target || $0.chained) }
            start = max(start, same.map { $0.start + $0.duration }.max() ?? start)
        } else if !delayUntilPrevious {
            tweens.removeAll { $0.target == target }          // tanpa antrean: antrean lama dibuang (`CActionObject_FlushQueue`) dan gerak baru menggantikan; `0x127` dengan a4 ≠ 0 mengantre di belakang tween yang ada
        }
        if effectsInstant || (n <= 0 && !(queued && start > frameCount)) {      // durasi 0 dalam antrean yang masih menunggu tetap berurutan (jalan di frame mulainya)
            apply(target, to)
            if removeAtEnd, let l = target.spriteLayer { scene.sprites[l] = nil; shakes[l] = nil }
            if removeAtEnd, case .imageAnim(let l) = target { scene.images[l] = nil }
            if removeAtEnd, target == .bgmFade { audio.stopBGM(); bgmFade = 1 }
            return
        }
        var tw = Tween(target: target, from: from, to: to, start: start, duration: n)
        tw.serial = callSerial
        tw.easeIn = easeIn; tw.easeOut = easeOut; tw.removeAtEnd = removeAtEnd; tw.lazyFrom = (queued || delayUntilPrevious) && start > frameCount; tw.chained = queued
        tweens.append(tw)
    }

    /// Efek langsung ke keadaan akhir dan tanpa penantian: tanpa `realtime`, atau saat skip (exe: `FUN_00454c70` melewati fade/penantian di `0x120`/`0x122`).
    var effectsInstant: Bool { !realtime || skipMode }

    // MARK: penantian

    /// Tahan skrip sampai `check()` benar (hanya `realtime`; jika sudah terpenuhi tidak menahan).
    func beginWait(_ check: @escaping () -> Bool, _ r: inout ScriptHostResult) {
        guard !effectsInstant, !check() else { return }
        waitCheck = check; pending = .waitEffect; r.yield = true
    }

    func imageEffectsDone(_ layer: Int) -> () -> Bool {
        { [unowned self] in !self.tweens.contains { tw in tw.target.imageLayer.map { layer < 0 || $0 == layer } ?? false } }
    }

    func spriteEffectsDone(_ layer: Int) -> () -> Bool {
        { [unowned self] in
            !self.tweens.contains { tw in tw.target.spriteLayer.map { layer < 0 || $0 == layer } ?? false }
                && !self.shakes.contains { (l, s) in (layer < 0 || l == layer) && s.isDecaying }
        }
    }

    /// Selesaikan tween layer gambar (−1 = semua) ke keadaan akhir.
    func finishImageEffects(layer: Int) {
        for tw in tweens where tw.target.imageLayer.map({ layer < 0 || $0 == layer }) ?? false { apply(tw.target, tw.to) }
        tweens.removeAll { tw in tw.target.imageLayer.map { layer < 0 || $0 == layer } ?? false }
    }

    /// Selesaikan tween/getar sprite (−1 = semua) ke keadaan akhir (getar meluruh berakhir tanpa getar).
    func finishSpriteEffects(layer: Int) {
        for tw in tweens {
            guard let l = tw.target.spriteLayer, layer < 0 || l == layer else { continue }
            apply(tw.target, tw.to)
            if tw.removeAtEnd { scene.sprites[l] = nil; shakes[l] = nil }
        }
        tweens.removeAll { tw in tw.target.spriteLayer.map { layer < 0 || $0 == layer } ?? false }
        for (l, sh) in shakes where (layer < 0 || l == layer) && sh.isDecaying { shakes[l] = nil; setShakeOffset(l, 0, 0); _ = sh }
    }

    /// Kunci getar: < 10000 = layer sprite, 10000+L = layer gambar L (`0x5b`), 20000 = seluruh adegan.
    static let imageShakeBase = 10_000, screenShakeKey = 20_000
    func setShakeOffset(_ key: Int, _ x: Double, _ y: Double) {
        if key >= Self.screenShakeKey { scene.screenShakeX = x; scene.screenShakeY = y }
        else if key >= Self.imageShakeBase { scene.images[key - Self.imageShakeBase]?.shakeDX = x; scene.images[key - Self.imageShakeBase]?.shakeDY = y }
        else { scene.sprites[key]?.shakeDX = x; scene.sprites[key]?.shakeDY = y }
    }

    public var hasActiveEffects: Bool { !tweens.isEmpty || !shakes.isEmpty }

    // MARK: waktu

    /// Majukan jam game `n` frame (60 fps di UI). Memperbarui tween dan getar, lalu melanjutkan skrip bila penantian terpenuhi.
    public func advance(frames n: Int = 1) {
        for _ in 0..<max(n, 0) {
            frameCount += 1
            var finishedRemove: [Int] = [], finishedAnim: [Int] = []
            for i in tweens.indices {
                var tw = tweens[i]
                if frameCount < tw.start { continue }
                if tw.lazyFrom { tw.from = currentValue(tw.target); tw.lazyFrom = false; tweens[i] = tw }
                apply(tw.target, tw.value(at: frameCount))
                if tw.finished(at: frameCount), tw.removeAtEnd, let l = tw.target.spriteLayer { finishedRemove.append(l) }
                if tw.finished(at: frameCount), tw.removeAtEnd, tw.target == .bgmFade { audio.stopBGM(); bgmFade = 1 }
                if tw.finished(at: frameCount), tw.removeAtEnd, case .imageAnim(let l) = tw.target { finishedAnim.append(l) }
            }
            tweens.removeAll { $0.finished(at: frameCount) }
            for l in finishedAnim { scene.images[l] = nil }
            for l in finishedRemove { scene.sprites[l] = nil; shakes[l] = nil }
            for (l, var sh) in shakes {
                sh.step { [unowned self] n in self.random.next(below: n) }
                if sh.finished { shakes[l] = nil; setShakeOffset(l, 0, 0) }
                else { shakes[l] = sh; setShakeOffset(l, sh.offset.x, sh.offset.y) }
            }
            if status == .waitingEffect, let chk = waitCheck, chk() { waitCheck = nil; waitDeadline = nil; resume(); if status != .waitingEffect { continue } }
            if status == .waitingMenu, var m = layerMenu, let rem = m.remainingFrames {
                m.remainingFrames = rem - 1; layerMenu = m
                if rem - 1 <= 0, let c = ctx {   // batas waktu `0x58` habis: A ← −1 (menu dibuang), skrip lanjut ke putaran berikutnya
                    c.vm.forceA(m.timeoutValue); layerMenu = nil; resume(); if status != .waitingEffect { continue }
                }
            }
            tickDucking()
            tickControls()
            if assets.isMajikoiS { var snap = scene; snap.crossFrom = nil; snap.crossAlpha = 0; prevFrameScene = snap }
        }
    }

    /// Selesaikan semua efek sekarang (keadaan akhir) dan lanjutkan bila sedang menunggu efek.
    public func skipEffects() {
        for tw in tweens {
            apply(tw.target, tw.to)
            if tw.removeAtEnd, let l = tw.target.spriteLayer { scene.sprites[l] = nil; shakes[l] = nil }
            if tw.removeAtEnd, tw.target == .bgmFade { audio.stopBGM(); bgmFade = 1 }
            if tw.removeAtEnd, case .imageAnim(let l) = tw.target { scene.images[l] = nil }
        }
        tweens = []
        for (l, sh) in shakes where sh.isDecaying { shakes[l] = nil; setShakeOffset(l, 0, 0); _ = sh }
        waitDeadline = nil
        if status == .waitingEffect { waitCheck = nil; resume() }
    }

    /// Jalankan sampai CALL ke-`n` selesai: klik otomatis dan efek dipercepat (keadaan akhir); berhenti tepat sesudah CALL itu. Untuk menyejajarkan momen dengan tangkapan layar.
    @discardableResult
    public func runUntilCall(_ n: Int, maxClicks: Int = 100_000) -> Bool {
        let wasRealtime = realtime
        realtime = false
        defer { realtime = wasRealtime }
        stopAfterCall = n
        var clicks = 0
        if status == .ready { resume() }
        while stats.calls < n, clicks < maxClicks {
            switch status {
            case .waitingClick: click()
            case .waitingEffect: skipEffects()
            default: stopAfterCall = nil; return stats.calls >= n
            }
            clicks += 1
        }
        stopAfterCall = nil
        return stats.calls >= n
    }

    // MARK: arah masuk/keluar sprite (§22)

    /// Offset awal gerak masuk (dan tujuan gerak keluar) menurut arah `p1` 1…8 (`CStand` ctor `0x4216a0`, `FUN_004220b0`; W×H = 800×600): 1 −W/16 x · 2 +W/16 x · 3 −H/4 y ·
    /// 4 +H/4 y · 5 (−W/8, −H/4) · 6 (+W/8, −H/4) · 7 (−W/8, +H/4) · 8 (+W/8, +H/4). [V]
    func directionOffset(_ d: Int) -> (x: Double, y: Double)? {
        switch d {
        case 1: return (-50, 0)
        case 2: return (50, 0)
        case 3: return (0, -150)
        case 4: return (0, 150)
        case 5: return (-100, -150)
        case 6: return (100, -150)
        case 7: return (-100, 150)
        case 8: return (100, 150)
        default: return nil
        }
    }

    /// Durasi sprite (frame) = `gameFrames(t)` × (0x20 − kecepatan sprite)/16 (`DAT_00632ac0`) [V]; kecepatan 32 = seketika.
    func spriteFrames(_ t: Int) -> Int { gameFrames(t) * (0x20 - spriteSpeed) / 16 }

    /// Posisi dasar layer di `standpos.dat` (tanpa offset sprite); nil bila di luar tabel.
    func standPosition(_ layer: Int) -> (x: Double, y: Double)? {
        let t = assets.resolver.tables.standPos
        guard layer >= 0, layer < t.count else { return nil }
        return (Double(t[layer].x), Double(t[layer].y))
    }

    func spriteRotationDone(_ layer: Int) -> () -> Bool {
        { [unowned self] in
            !self.tweens.contains { tw in
                switch tw.target { case .spriteRoll(let l), .spriteYaw(let l), .spritePitch(let l): return layer < 0 || l == layer; default: return false }
            }
        }
    }

    // MARK: fungsi efek

    /// Fungsi efek berwaktu yang diketahui. Mengembalikan true bila `f` sudah ditangani di sini.
    func handleEffect(_ f: Int, _ args: [Int32], _ r: inout ScriptHostResult) -> Bool {
        if f == 0xf2 {
            // `FUN_00443560` (mode 2 = mode gambar `0x20`): (waktu, persen, tunggu) — latar memutih ke `persen`% dalam `waktu·3/5` frame (0 = kembali normal); korpus: 0 ×13, 60 ×8, 100 ×4 [V kode; wujud putih-tambah K]
            if scene.background != nil { startTween(.bgWhite, to: Double(arg(args, 1)) / 100, frames: gameFrames(arg(args, 0))) }
            if arg(args, 2) != 0 { beginWait({ [unowned self] in !self.tweens.contains { $0.target == .bgWhite } }, &r) }
            return true
        }
        if f == 0xf1 || f == 0xf3 || f == 0xf4 {
            // mode 1 (gelap) / 9 / 10 (tint kali/tambah; tiga counter warna): tidak ada di korpus (0 panggilan) → tanpa efek [?]
            return true
        }
        if f == 0xf5 {
            // Getar SELURUH layar (bukan filter): (waktu, bendera arah, amplitudo, periode, tunggu) — sama dengan `0x131` (sprite) tanpa layer; `FUN_00443f70` → `FUN_00433810` menyimpan parameter getar pada objek konteks.
            // Klip asli: "BEGIN!!!" (CALL 412 `0xf5 (50, 1, 8, 1, 0)`): seluruh adegan bergetar ±8 px meluruh selama 30 frame (0,5 dtk) [V klip + kode]; dulu no-op (dugaan keliru "filter").
            let key = Self.screenShakeKey
            if arg(args, 2) == 0, gameFrames(arg(args, 0)) == 0 { shakes[key] = nil; setShakeOffset(key, 0, 0); return true }
            shakes[key] = ShakeState(flags: arg(args, 1), amplitude: Double(arg(args, 2)), durationFrames: gameFrames(arg(args, 0)), periodFrames: gameFrames(arg(args, 3)))
            if effectsInstant, shakes[key]!.isDecaying { shakes[key] = nil }
            if arg(args, 4) != 0 { beginWait({ [unowned self] in !(self.shakes[key]?.isDecaying ?? false) }, &r) }
            return true
        }
        if handleSceneFX(f, args, &r) { return true }
        if let tr = TransitionTable.table[f] {
            let dur = gameFrames(arg(args, 0)) * (0x20 - transitionSpeed) / 16
            let noWait = arg(args, tr.nowait) != 0
            scene.transitionStyle = TransitionStyle.style(for: f, args: args)
            // objek transisi baru menggantikan yang lama (exe: `FUN_00433570` menghancurkan objek transisi aktif sebelum membuat yang baru): tween penutup/silang lama dibatalkan,
            // kalau tidak, keluar-hitam tanpa-tunggu (240 frame) menimpa masuk sesudahnya dan judul tertinggal hitam (laporan "setelah tutorial hitam")
            tweens.removeAll { $0.target == .overlay || $0.target == .crossfade }
            switch tr.kind {
            case .enter:
                if scene.background != nil { scene.hidden = false }     // exe: `if (DAT_00632280 ≥ 0) g_SceneHidden = 0` (indeks latar ≥ 0) [V]
                if scene.transitionStyle.usesOldScene {
                    if let from = pendingFrom {
                        scene.crossFrom = SceneSnapshot(from); scene.crossAlpha = 1; pendingFrom = nil
                        startTween(.crossfade, to: 0, frames: dur)
                    }
                } else if scene.background != nil, !scene.hidden || scene.overlayAlpha < 1 {
                    // aturan/tirai/gulir/mosaik/gelombang: adegan lama tidak ikut; layar mulai tertutup hitam (atau putih) lalu adegan baru dibuka lewat topeng [V klip asli]
                    pendingFrom = nil
                    if scene.overlayAlpha < 1 { scene.hiddenWhite = TransitionTable.enterFromWhite.contains(f) }      // sudah tertutup (keluar sebelumnya): warna penutup dipertahankan
                    scene.overlayAlpha = 1
                }
                if scene.overlayAlpha > 0 { startTween(.overlay, to: 0, frames: dur) }       // sisa penutup (mis. keluar-hitam yang dibatalkan) ikut dibuka
            case .exit(let white):
                scene.hidden = true; scene.hiddenWhite = white
                scene.crossAlpha = 0; scene.crossFrom = nil; pendingFrom = nil
                tweens.removeAll { $0.target == .crossfade }
                startTween(.overlay, to: 1, frames: dur)
            }
            if !noWait { beginWait(transitionDone(), &r) }
            return true
        }
        switch f {
        case 0xf:
            let until = frameCount + gameFrames(arg(args, 0))
            waitDeadline = until
            beginWait({ [unowned self] in self.frameCount >= until }, &r)
            return true
        case 0xf0, 0x10b...0x11f:
            beginWait(transitionDone(), &r)        // `transitionDone` juga mencakup efek tingkat adegan (zoom/geser/putar/gaung): menunggu "jenis k" = semua efek adegan
            return true
        case 0x64:
            // (layer, waktu, jenis, alfa target %, antrean, tunggu): FUN_00448940; tween alfa objek layer ke a3·256/100 selama (a1&0xffff)·3/5 frame
            let layer = arg(args, 0)
            guard layer >= 0, scene.images[layer] != nil else { return true }
            let ease = (arg(args, 1) & 0xffff0000) == 0x10000, easeO = (arg(args, 1) & 0xffff0000) == 0x20000
            // a2 = jenis efek (`Func_64_ImageAlphaTween`: `DAT_0057f1b0[layer] ← {0, 0x10, 0x20, 0x80, 0x100, 0x200, 0x100000}[a2]`, penghitung yang sama menggerakkan mode itu): 3 = alfa (mode 0x80,
            // 690 dari 700 panggilan); 2 = mode 0x20 = kilat putih (nilai % → seberapa putih), alfa objek TIDAK berubah. Dulu semua jenis dibaca sebagai alfa: ikon Capt (`(layer, 0, 2, 100)` lalu
            // `(layer, 20, 2, 0)`) berkedip lalu menghilang padahal di exe berkedip putih lalu tetap terlihat [V kode + jejak skrip; wujud mode 0x100/jenis lain belum diketahui → tak tergambar].
            let kind = arg(args, 2)
            if kind != 3 {
                let target: TweenTarget = kind == 2 ? .imageWhite(layer) : .imageFx(layer)
                startTween(target, to: Double(arg(args, 3)) / 100, frames: gameFrames(arg(args, 1)), easeIn: ease, easeOut: easeO, queued: arg(args, 4) != 0, objectQueue: true)
                if arg(args, 5) != 0 { beginWait(imageEffectsDone(layer), &r) }
                return true
            }
            // gambar `0x44` baru terlihat penuh (alfa awal implisit); efek alfa pertama yang menaikkan (target > 0) memulainya dari 0 = fade-in [K, docs/analisis-klip.md §4 G2]
            if scene.images[layer]?.alphaImplicit == true {
                scene.images[layer]?.alphaImplicit = false
                if arg(args, 3) > 0 { scene.images[layer]?.alpha = 0 }
            }
            startTween(.imageAlpha(layer), to: Double(arg(args, 3)) / 100, frames: gameFrames(arg(args, 1)), easeIn: ease, easeOut: easeO, queued: arg(args, 4) != 0, objectQueue: true)
            if arg(args, 5) != 0 { beginWait(imageEffectsDone(layer), &r) }
            return true
        case 0x82:
            // setLayerPivot (layer, x, y): `FUN_004499f0` — pivot skala/rotasi objek gambar (`+0x634/+0x638`); −999999 = tengah. Dipakai sebelum `0x53` (mis. (0, 0) = skala dari sudut kiri-atas) [V kode + klip asli CALL 862–865]
            let layer = arg(args, 0)
            guard layer >= 0, var im = scene.images[layer] else { return true }
            im.pivotX = arg(args, 1) == -999999 ? nil : arg(args, 1); im.pivotY = arg(args, 2) == -999999 ? nil : arg(args, 2)
            scene.images[layer] = im
            return true
        case 0x4f:
            // (layer, waktu, x, y, antre, tunggu): FUN_00447000; SELALU berwaktu a1·3/5 frame — a4 = 0: antrean dikosongkan lalu counter posisi (`FUN_00476340`), a4 ≠ 0: masuk antrean sesudah efek sebelumnya
            // (`FUN_00478940`). Sebelumnya a4 dibaca "berwaktu" (terbalik); klip asli: geser latar CALL 509 mulus 4 dtk [V, docs/analisis-klip.md §4 G1]
            let layer = arg(args, 0)
            guard layer >= 0, scene.images[layer] != nil else { return true }
            let dur = gameFrames(arg(args, 1)), q = arg(args, 4) != 0
            startTween(.imageX(layer), to: Double(arg(args, 2)), frames: dur, queued: q)
            startTween(.imageY(layer), to: Double(arg(args, 3)), frames: dur, queued: q)
            if arg(args, 5) != 0 { beginWait(imageEffectsDone(layer), &r) }
            return true
        case 0x53:
            // (layer, waktu, skala x %, skala y %, antrean, tunggu): FUN_00447460 — counter skala ← a2·256/100, a3·256/100 (`FUN_00476da0`); pivot = tengah objek [V], tween linear [D]
            let layer = arg(args, 0)
            guard layer >= 0, scene.images[layer] != nil else { return true }
            let q = arg(args, 4) != 0, n = gameFrames(arg(args, 1))
            startTween(.imageScaleX(layer), to: Double(arg(args, 2)) / 100, frames: n, queued: q)
            startTween(.imageScaleY(layer), to: Double(arg(args, 3)) / 100, frames: n, queued: q)
            if arg(args, 5) != 0 { beginWait(imageEffectsDone(layer), &r) }
            return true
        case 0x55:
            // (layer, waktu, sudut°, antrean, tunggu): FUN_004476e0 — rotasi bidang (roll): target = sudut·65536/360 (`FUN_004772b0`)
            let layer = arg(args, 0)
            guard layer >= 0, scene.images[layer] != nil else { return true }
            startTween(.imageRoll(layer), to: Double(arg(args, 2)), frames: gameFrames(arg(args, 1)), queued: arg(args, 3) != 0)
            if arg(args, 4) != 0 { beginWait(imageEffectsDone(layer), &r) }
            return true
        case 0x58:
            // (layer, waktu, yaw°, pitch°, antrean, tunggu): FUN_00447a20 — dua sudut (`FUN_004775b0`: yaw lalu pitch di `D3DXMatrixRotationYawPitchRoll`)
            let layer = arg(args, 0)
            guard layer >= 0, scene.images[layer] != nil else { return true }
            let q = arg(args, 4) != 0, n = gameFrames(arg(args, 1))
            startTween(.imageYaw(layer), to: Double(arg(args, 2)), frames: n, queued: q)
            startTween(.imagePitch(layer), to: Double(arg(args, 3)), frames: n, queued: q)
            if arg(args, 5) != 0 { beginWait(imageEffectsDone(layer), &r) }
            return true
        case 0x6f:
            // FUN_00448f00: a1 = 0 → tunggu aksi layer gambar (jenis 1); a1 ≠ 0 → pesan 0x1f "selesaikan sekarang"
            if arg(args, 1) == 0 { beginWait(imageEffectsDone(arg(args, 0)), &r) } else { finishImageEffects(layer: arg(args, 0)) }
            return true
        case 0x70...0x7d, 0x7f, 0x7e, 0x6e:
            // exe (`0x4494a0`, `0x448ea0`, `0x449020` = 0x73, `0x4490e0` = 0x74, …): keluarga "tunggu aksi layer gambar" 0x6e…0x7f, satu fungsi per jenis aksi: a1 = 0 → tunggu (`g_ScriptWaitState = 0x200000`, jenis k, layer a0;
            // −1 = semua); a1 ≠ 0 → antrekan pesan "selesaikan sekarang" ke objek layer. Player tidak melacak jenis aksi, jadi menunggu SEMUA tween layer itu (sama bila hanya satu aksi berjalan) [V kode, D soal jenis]
            if arg(args, 1) == 0 { beginWait(imageEffectsDone(arg(args, 0)), &r) }
            else { finishImageEffects(layer: arg(args, 0)) }
            return true
        case 0xb2:
            // FUN_00450510 (a0 = waktu, a1 = nilai %, a2 ≠ 0 → tunggu): [0x6322b8] ← a1·256/100; objek latar [0x64110c] ← tween mode 0x10 (kecerahan) ke nilai itu selama waktu·3/5 frame
            if scene.background != nil { startTween(.bgBrightness, to: Double(arg(args, 1)) / 100, frames: gameFrames(arg(args, 0))) }
            if arg(args, 2) != 0 { beginWait(bgEffectsDone(), &r) }
            return true
        case 0xb0:
            // FUN_00450340 (a0 = waktu, a1/a2 = skala x/y %, a3/a4 = titik pusat x/y, a5 ≠ 0 → tunggu): `[0x632294/98] ← a·256/100`, `[0x63229c/a0] ← pusat`; tween skala objek latar [0x64110c]
            // (`FUN_00476da0`, linear selama waktu·3/5 frame); pivot objek ← pusat; a5 ≠ 0 → tunggu jenis 1 [V]
            if scene.background != nil {
                scene.background?.pivotX = Double(arg(args, 3)); scene.background?.pivotY = Double(arg(args, 4))
                let n = gameFrames(arg(args, 0))
                startTween(.bgScaleX, to: Double(arg(args, 1)) / 100, frames: n)
                startTween(.bgScaleY, to: Double(arg(args, 2)) / 100, frames: n)
            }
            if arg(args, 5) != 0 { beginWait(bgZoomDone(), &r) }
            return true
        case 0xb5:
            // inline (0x43ed82): g_ScriptWaitState ← 0x100, jenis ← 1 = tunggu zoom latar
            beginWait(bgZoomDone(), &r)
            return true
        case 0xb7:
            // inline (0x43edca): g_ScriptWaitState ← 0x100, jenis ← 3 = tunggu tween latar yang dimulai 0xb2
            beginWait(bgEffectsDone(), &r)
            return true
        case 0x131:
            // (layer, durasi, bendera arah, amplitudo, periode, antrean, tunggu)
            let layer = arg(args, 0)
            guard scene.sprites[layer] != nil else { return true }
            if arg(args, 3) == 0, gameFrames(arg(args, 1)) == 0 { shakes[layer] = nil; scene.sprites[layer]?.shakeDX = 0; scene.sprites[layer]?.shakeDY = 0; return true }
            shakes[layer] = ShakeState(flags: arg(args, 2), amplitude: Double(arg(args, 3)), durationFrames: gameFrames(arg(args, 1)), periodFrames: gameFrames(arg(args, 4)))
            if effectsInstant {
                // tanpa waktu nyata: keadaan akhir = tanpa getar bila meluruh; getar tetap tidak digambar
                if shakes[layer]!.isDecaying { shakes[layer] = nil }
            }
            if arg(args, 6) != 0 { beginWait(spriteEffectsDone(layer), &r) }
            return true
        case 0x5b:
            // `FUN_00447de0` (`CActionObject_StartShake`/`FUN_00478f40`, tabel getar per layer di `0x57f270 + layer·0x1c4`): getar layer gambar. Urutan argumen dari statistik korpus (28 panggilan):
            // (waktu 100/0, layer, bendera arah, amplitudo, periode, antrean, tunggu) [D]; layer gambar yang ada → getar gambar itu, selain itu getar seluruh adegan [D].
            let layer = arg(args, 1)
            let key = scene.images[layer] != nil ? Self.imageShakeBase + layer : Self.screenShakeKey
            if arg(args, 0) == 0 { shakes[key] = nil; setShakeOffset(key, 0, 0); return true }
            shakes[key] = ShakeState(flags: arg(args, 2), amplitude: Double(arg(args, 3)), durationFrames: gameFrames(arg(args, 0)), periodFrames: gameFrames(arg(args, 4)))
            if effectsInstant, shakes[key]!.isDecaying { shakes[key] = nil }
            if arg(args, 6) != 0 { beginWait({ [unowned self] in !(self.shakes[key]?.isDecaying ?? false) }, &r) }
            return true
        case 0x54:
            // `FUN_00447580(a1 time, a2.., layer a0, …)`: nilai persen (a·256/100): pasangan tetap (a2, a3) diset, pasangan (a4, a5) dituju dalam `a1·3/5` frame (`FUN_00478b70(waktu, v1, v3)`); a6 = tunggu.
            // Korpus: a2 = a3 = 100, a4 = a5 ∈ {125, 110, 100} → zoom pelan gambar dari 100% ke 125%/110% [D: arti dua pasangan]
            let layer = arg(args, 0)
            guard layer >= 0, scene.images[layer] != nil else { return true }
            scene.images[layer]?.scaleX = Double(arg(args, 2)) / 100; scene.images[layer]?.scaleY = Double(arg(args, 3)) / 100
            let n = gameFrames(arg(args, 1))
            startTween(.imageScaleX(layer), to: Double(arg(args, 4)) / 100, frames: n)
            startTween(.imageScaleY(layer), to: Double(arg(args, 5)) / 100, frames: n)
            if arg(args, 6) != 0 { beginWait(imageEffectsDone(layer), &r) }
            return true
        case 0x127:
            // (layer, waktu, x, y, antrean, tunggu): Func127_MoveSprite 0x44bfe0 — offset sprite ← (x, y) di atas standpos[layer], bergerak selama a1·3/5 frame
            let layer = arg(args, 0)
            guard scene.sprites[layer] != nil else { return true }
            // durasi: `((a1 & 0xffff)·3/5 · (0x20 − kecepatan sprite))/16` (a1 = 1 → 1 sebelum faktor kecepatan); mode di word atas: 0x10000 percepatan, 0x20000 perlambatan, lainnya linear (`FUN_00476340`) [V]
            let dur = spriteFrames(arg(args, 1)), ease = (arg(args, 1) & 0xffff0000) == 0x10000, easeO = (arg(args, 1) & 0xffff0000) == 0x20000
            startTween(.spriteX(layer), to: Double(arg(args, 2)), frames: dur, easeIn: ease, easeOut: easeO, delayUntilPrevious: arg(args, 4) != 0)
            startTween(.spriteY(layer), to: Double(arg(args, 3)), frames: dur, easeIn: ease, easeOut: easeO, delayUntilPrevious: arg(args, 4) != 0)
            if arg(args, 5) != 0 { beginWait(spriteEffectsDone(layer), &r) }
            return true
        case 0x13a:
            // (layer, waktu, jenis, nilai %, antrean, tunggu): Func13a_SpriteEffect 0x44d970 — mode gambar ← {0, 0x10, 0x20, 0x80, 0x100, 0x200, 0x100000}[jenis], parameter ← nilai·256/100,
            // lalu tween parameter ke nilai. Jenis 3 = mode 0x80 = campur alfa konstan → tween alfa sprite [V]. Jenis lain (7 panggilan, jenis 6) dipotong.
            let layer = arg(args, 0)
            guard scene.sprites[layer] != nil else { return true }
            if arg(args, 2) == 3 {
                startTween(.spriteAlpha(layer), to: Double(arg(args, 3)) / 100, frames: spriteFrames(arg(args, 1)), queued: arg(args, 4) != 0)
            } else { stats.spriteModesSkipped += 1 }
            if arg(args, 5) != 0 { beginWait(spriteEffectsDone(layer), &r) }
            return true
        case 0x12b:
            // (layer, waktu, sudut°, antrean, tunggu): FUN_0044c480 — rotasi bidang (roll) sprite: counter [obj+0x2cc] ← sudut·65536/360; pivot = tengah [K]
            let layer = arg(args, 0)
            guard scene.sprites[layer] != nil else { return true }
            startTween(.spriteRoll(layer), to: Double(arg(args, 2)), frames: spriteFrames(arg(args, 1)), queued: arg(args, 3) != 0)
            if arg(args, 4) != 0 { beginWait(spriteEffectsDone(layer), &r) }
            return true
        case 0x12e:
            // (layer, waktu, yaw°, pitch°, antrean, tunggu): FUN_0044c810 — a2 → counter [obj+0x320] (yaw), a3 → [obj+0x374] (pitch) di D3DXMatrixRotationYawPitchRoll [V]
            let layer = arg(args, 0)
            guard scene.sprites[layer] != nil else { return true }
            let q = arg(args, 4) != 0, n = spriteFrames(arg(args, 1))
            startTween(.spriteYaw(layer), to: Double(arg(args, 2)), frames: n, queued: q)
            startTween(.spritePitch(layer), to: Double(arg(args, 3)), frames: n, queued: q)
            if arg(args, 5) != 0 { beginWait(spriteEffectsDone(layer), &r) }
            return true
        case 0x140:
            // FUN_0044dd90 (layer, bool): a1 = 0 → tunggu aksi rotasi (jenis 4); a1 ≠ 0 → pesan 0x2b "selesaikan sekarang"
            let layer = arg(args, 0)
            if arg(args, 1) == 0 { beginWait(spriteRotationDone(layer), &r) }
            else {
                for tw in tweens { switch tw.target { case .spriteRoll(let l), .spriteYaw(let l), .spritePitch(let l): if layer < 0 || l == layer { apply(tw.target, tw.to) }; default: break } }
                tweens.removeAll { tw in switch tw.target { case .spriteRoll(let l), .spriteYaw(let l), .spritePitch(let l): return layer < 0 || l == layer; default: return false } }
            }
            return true
        case 0x84:
            // (layer, bingkai, acak): FUN_00449630 → objek.vtable+0x7c(a1): ganti bagian/gerakan animasi layer (flipbook; dipakai Effect.bin: a1 maks 70 pada animasi 14–170 bagian).
            // a1 < 0 dengan bit 0x100 pada flag layer = bingkai acak (tidak ditiru). a1 diperlakukan sebagai indeks gerakan → bagian (identitas bila tak ada gerakan).
            let layer = arg(args, 0), frame = arg(args, 1)
            guard frame >= 0, var im = scene.images[layer], im.isAnimation, let doc = assets.spmDocument(im.file) else { return true }
            // Gerakan multi-bingkai pada berkas bukan `EF_*` (pilih karakter `MCSD-*`: skrip memutar `select_<nama>_NN`/`action_<nama>_NN` lalu `0x84(layer, 1|2)` dan `0x17c`):
            // gerakan itu berputar (kedip mulut/aksi) sampai skrip menggantinya (`0x84(layer, 0)` = diam). Hanya satu bingkai → bagian saja seperti dulu [V urutan skrip + data durasi; berputar = D].
            if frame < doc.motions.count, doc.motions[frame].frames.count > 1, !im.file.uppercased().hasPrefix("EF_") {
                im.spmGroup = frame; im.loopMotion = true; im.animStart = frameCount
                scene.images[layer] = im
                return true
            }
            im.loopMotion = false
            let part = assets.partIndex(of: frame, in: doc) ?? (frame < doc.parts.count ? frame : nil)
            if let part { im.spmGroup = part; scene.images[layer] = im }
            return true
        case 0x13c, 0x13d, 0x13e, 0x13f, 0x141, 0x142, 0x143, 0x144, 0x145, 0x146, 0x147, 0x148, 0x149, 0x14a:
            // exe (`0x44dc10` = 0x13c, `0x44de50` = 0x142, `0x44df10` = 0x144, …): keluarga "tunggu aksi sprite" 0x13c…0x14a (0x140 = tunggu rotasi, ditangani terpisah): a1 = 0 → tunggu (`g_ScriptWaitState = 0x200`, jenis k, layer a0);
            // a1 ≠ 0 → pesan "selesaikan sekarang" ke objek sprite [V kode]; jenis aksi tidak dilacak (menunggu semua efek sprite layer itu)
            if arg(args, 1) == 0 { beginWait(spriteEffectsDone(arg(args, 0)), &r) }
            else { finishSpriteEffects(layer: arg(args, 0)) }
            return true
        default:
            return false
        }
    }

    func bgZoomDone() -> () -> Bool {
        { [unowned self] in !self.tweens.contains { $0.target == .bgScaleX || $0.target == .bgScaleY } }
    }

    func bgEffectsDone() -> () -> Bool {
        { [unowned self] in !self.tweens.contains { $0.target == .bgBrightness } }
    }

    func transitionDone() -> () -> Bool {
        { [unowned self] in !self.tweens.contains { tw in
            switch tw.target {
            case .overlay, .crossfade, .viewScaleX, .viewScaleY, .viewPanX, .viewPanY, .viewYaw, .viewPitch, .viewWaveX, .viewWaveY: return true
            default: return false
            }
        } }
    }

    func viewEffectsDone() -> () -> Bool {
        { [unowned self] in !self.tweens.contains { tw in
            switch tw.target {
            case .viewScaleX, .viewScaleY, .viewPanX, .viewPanY, .viewYaw, .viewPitch, .viewWaveX, .viewWaveY: return true
            default: return false
            }
        } }
    }

    /// Mulai tween dengan bit mode di word atas argumen waktu (`0x10000` percepatan, `0x20000` perlambatan; `FUN_00436460`/`FUN_00436410`).
    func modeTween(_ t: TweenTarget, to v: Double, time a0: Int, queued: Bool = false) {
        startTween(t, to: v, frames: gameFrames(a0), easeIn: (a0 & 0xffff0000) == 0x10000, easeOut: (a0 & 0xffff0000) == 0x20000, queued: queued)
    }

    /// Efek tingkat adegan dan varian objek yang tadinya dipotong (53 panggilan, 0,02%). Struktur argumen dan penghitung dibaca dari exe (`CScript_CallFunction`), arti visual DUGAAN [D]:
    /// `0xff` zoom adegan (sama dengan `0xb0` tetapi untuk seluruh adegan), `0x105` geser, `0x101` putar yaw/pitch, `0xf6`/`0xf8` gelombang/riak (amplitudo x, y px, jumlah gelombang),
    /// `0xfc` kecepatan gelombang, `0x102` nol-kan; objek: `0x134` gelombang sprite, `0x5c` gelombang gambar, `0x130` putar sprite, `0x56` sudut gambar (×0,01°), `0x57` yaw/pitch gambar.
    func handleSceneFX(_ f: Int, _ args: [Int32], _ r: inout ScriptHostResult) -> Bool {
        switch f {
        case 0xff:
            // (waktu, skala x %, skala y %, pusat x, pusat y, tunggu)
            scene.view.pivotX = Double(arg(args, 3)); scene.view.pivotY = Double(arg(args, 4))
            modeTween(.viewScaleX, to: Double(arg(args, 1)) / 100, time: arg(args, 0)); modeTween(.viewScaleY, to: Double(arg(args, 2)) / 100, time: arg(args, 0))
            if arg(args, 5) != 0 { beginWait(viewEffectsDone(), &r) }
            return true
        case 0x105:
            // (waktu, dx, dy, tunggu): geser KAMERA — positif = kamera ke kanan/bawah, isi adegan bergeser ke kiri/atas. Tanda disimpulkan dari data: pembuka (`act_a_op`) menaruh `#BG006.bmp`
            // (1600×1200) di (0, −450), zoom 150% di (600, 450), lalu geser −150 → +600 → 0; hanya tanda ini yang menjaga layar tertutup gambar (tanda lain memperlihatkan tepi hitam di kiri) [D kuat]
            modeTween(.viewPanX, to: Double(arg(args, 1)), time: arg(args, 0)); modeTween(.viewPanY, to: Double(arg(args, 2)), time: arg(args, 0))
            if arg(args, 3) != 0 { beginWait(viewEffectsDone(), &r) }
            return true
        case 0x101:
            // (waktu, yaw°, pitch°, tunggu): putar seluruh adegan terhadap pusat layar dengan perspektif (urutan sama dengan `0x12e` sprite). Sumbu dari teks adegan: `0x101(20, 0, 180)` disusul
            // "Kosugi's vision had turned upside-down" (`act_e`) → argumen ke-2 = pitch (terbalik atas-bawah); `act_b` `(50, 360, 360)` = putaran penuh kedua sumbu [V teks]
            modeTween(.viewYaw, to: Double(arg(args, 1)), time: arg(args, 0)); modeTween(.viewPitch, to: Double(arg(args, 2)), time: arg(args, 0))
            if arg(args, 3) != 0 { beginWait(viewEffectsDone(), &r) }
            return true
        case 0xf6, 0xf8:
            // (waktu, amplitudo x px, amplitudo y px, jumlah gelombang, tunggu): gelombang/riak adegan; "nol-kan" = (0, 0, 0). Naskah: (8, 8, 8) = fatamorgana panas; (50, 50, 10) = pusing/berdenging
            if arg(args, 3) > 0 { scene.view.wave.waves = arg(args, 3) }
            modeTween(.viewWaveX, to: Double(arg(args, 1)), time: arg(args, 0)); modeTween(.viewWaveY, to: Double(arg(args, 2)), time: arg(args, 0))
            if arg(args, 4) != 0 { beginWait(viewEffectsDone(), &r) }
            return true
        case 0xfc:
            // kecepatan gelombang: a3 putaran/detik bila a2 > 0, selain itu bawaan 1
            scene.view.wave.speed = arg(args, 2) > 0 ? max(0.25, Double(arg(args, 3))) : 1
            if arg(args, 5) != 0 { beginWait(viewEffectsDone(), &r) }
            return true
        case 0x102:
            modeTween(.viewWaveX, to: 0, time: arg(args, 0)); modeTween(.viewWaveY, to: 0, time: arg(args, 0))
            if arg(args, 2) != 0 { beginWait(viewEffectsDone(), &r) }
            return true
        case 0x134:
            // sprite: (layer, waktu, amplitudo x, amplitudo y, jumlah gelombang, antrean, tunggu)
            let l = arg(args, 0)
            guard scene.sprites[l] != nil else { return true }
            if arg(args, 4) > 0 { scene.sprites[l]?.wave.waves = arg(args, 4) }
            modeTween(.spriteWaveX(l), to: Double(arg(args, 2)), time: arg(args, 1)); modeTween(.spriteWaveY(l), to: Double(arg(args, 3)), time: arg(args, 1))
            if arg(args, 6) != 0 { beginWait(spriteEffectsDone(l), &r) }
            return true
        case 0x5c:
            // gambar: (layer, waktu, amplitudo x, amplitudo y, jumlah gelombang, antrean, tunggu)
            let l = arg(args, 0)
            guard scene.images[l] != nil else { return true }
            if arg(args, 4) > 0 { scene.images[l]?.wave.waves = arg(args, 4) }
            modeTween(.imageWaveX(l), to: Double(arg(args, 2)), time: arg(args, 1)); modeTween(.imageWaveY(l), to: Double(arg(args, 3)), time: arg(args, 1))
            if arg(args, 6) != 0 { beginWait(imageEffectsDone(l), &r) }
            return true
        case 0x130:
            // sprite: (layer, waktu, …, sudut roll a4°, …, tunggu a6): putaran roll
            let l = arg(args, 0)
            guard scene.sprites[l] != nil else { return true }
            modeTween(.spriteRoll(l), to: Double(arg(args, 4)), time: arg(args, 1))
            if arg(args, 6) != 0 { beginWait(spriteEffectsDone(l), &r) }
            return true
        case 0x56:
            // gambar: sudut layar a2 dalam 0,01° langsung (`(a·65536)/36000`, `FUN_004773a0`); tunggu a4
            let l = arg(args, 0)
            guard scene.images[l] != nil else { return true }
            scene.images[l]?.roll = Double(arg(args, 2)) / 100
            return true
        case 0x57:
            // gambar: (layer, waktu, yaw°, pitch°, tunggu) seperti `0x58`
            let l = arg(args, 0)
            guard scene.images[l] != nil else { return true }
            modeTween(.imageYaw(l), to: Double(arg(args, 2)), time: arg(args, 1)); modeTween(.imagePitch(l), to: Double(arg(args, 3)), time: arg(args, 1))
            if arg(args, 4) != 0 { beginWait(imageEffectsDone(l), &r) }
            return true
        default:
            return false
        }
    }
}
