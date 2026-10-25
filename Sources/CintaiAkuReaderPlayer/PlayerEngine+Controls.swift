import Foundation
import CintaiAkuReader

// Kontrol dasar (fase 8, docs/script-format.md §16): mesin ketik, auto, skip, simpan/muat (format sendiri).
extension PlayerEngine {
    /// Dipanggil dari `advance` tiap frame (hanya `realtime`).
    func tickControls() {
        guard realtime else { return }
        // batas waktu menu pilihan (`0xa9` a2): penghitung berkurang 1 per frame sejak menu dibuat
        if status == .waitingChoice, var m = choiceMenu, let left = m.remainingFrames {
            if left <= 1 { timeoutChoice(); return }
            m.remainingFrames = left - 1; choiceMenu = m
        }
        // mesin ketik (rumus exe: `TextTiming`)
        if status == .waitingClick || (status == .waitingEffect && scene.message?.keep == true), var m = scene.message, !m.isFullyShown {
            textClock += 1
            let n = TextTiming.visibleUnits(of: m.displayText, afterFrames: Int(textClock), speed: textSpeed, pauses: m.displayPauses)
            if n > m.shown { m.shown = n; scene.message = m }
        }
        // fade-in per huruf: tiap huruf yang sudah tampil menambah umurnya 1 per frame sampai `fadeFrames`
        if var m = scene.message, m.shown != Int.max, !(m.ages.isEmpty && m.isFullyShown), m.shown > 0 || !m.ages.isEmpty {       // sudah penuh dan umur dibersihkan → selesai (jangan mulai fade lagi: kedip)
            let total = m.displayText.utf16.count
            if m.ages.count != total { m.ages = [UInt8](repeating: 0, count: total) }
            var changed = false
            for k in 0..<min(m.shown, total) where Int(m.ages[k]) < MessageState.fadeFrames { m.ages[k] += 1; changed = true }
            if !changed, m.isFullyShown { m.ages = [] }
            if changed || m.ages.isEmpty { scene.message = m }
        }
        // skip: lewati efek dan teks yang sudah dibaca (atau semua bila skipUnread)
        if (skipMode || readSkipActive), !skipDisabled {
            if skipMode, skipToChoice, status == .waitingChoice { skipToChoice = false; skipMode = false; return }
            var n = 0
            let steps = (skipHeld || !skipMode) ? 9 : skipSpeed + 1
            let allowUnread = skipMode && skipUnread
            if status != .waitingEffect, !tweens.isEmpty { skipEffects() }      // efek yang sudah berjalan saat skip dinyalakan (mis. sprite memudar masuk) langsung selesai, bukan tampak transparan
            while n < steps {
                n += 1
                if status == .waitingEffect { skipEffects(); continue }
                if status == .waitingClick, scene.message == nil || currentMessageRead || allowUnread { click(); if scene.message?.isFullyShown == false { click() }; continue }
                break
            }
            return
        }
        // auto: klik setelah jeda yang bergantung panjang teks
        // pengaman: kunci klik tanpa pesan `@a`/`@k` tidak boleh membuat game macet (tidak terjadi di korpus, 49/49 pesan aman)
        if inputLocked, status == .waitingClick, scene.message?.autoAdvance != true, scene.message?.keep != true {
            lockedWaitFrames += 1; if lockedWaitFrames > 600 { inputLocked = false; lockedWaitFrames = 0 }
        } else { lockedWaitFrames = 0 }
        if autoMode || scene.message?.autoAdvance == true, status == .waitingClick, let m = scene.message, m.isFullyShown {
            autoClock += 1
            if autoClock >= TextTiming.autoDelayFrames(characters: m.displayText.utf16.count, speed: autoSpeed), !autoWaitsForVoice || frameCount >= voiceEndFrame { autoClock = 0; click() }
        } else if status != .waitingClick { autoClock = 0 }
        // `@e` (state 0x20): maju begitu teks penuh dan suara selesai, tanpa jeda AUTO [V `FUN_0043a090`]
        if status == .waitingClick, let m = scene.message, m.endAdvance, m.isFullyShown, frameCount >= voiceEndFrame { click() }
    }

    /// Tombol bar kontrol 5 "Replay voice" (`button.dat`): putar ulang suara pesan yang sedang tampil.
    public func replayVoice() {
        guard status == .waitingClick, let v = scene.message?.voice else { return }
        let file = v + ".ogg"
        audio.playVoice(name: file) { [assets] in assets.data(file) }
        voiceEndFrame = frameCount + voiceFrames(file); voiceDuckUntil = voiceEndFrame
    }

    /// Putar berkas suara pesan `v` (nama tanpa ekstensi), mis. dari klik pesan bersuara di backlog.
    public func playVoiceFile(_ v: String) {
        let file = v + ".ogg"
        audio.setVoiceGain(Float(AudioMix.gain(masterConfig: masterVolume, v: AudioMix.voiceTerm(cfg: voiceVolume))))
        audio.playVoice(name: file) { [assets] in assets.data(file) }
        voiceDuckUntil = frameCount + voiceFrames(file)
    }

    /// Satu langkah penghitung penurunan volume BGM/SE (tiap frame game): maju bila suara karakter berbunyi dan opsinya menyala, mundur bila tidak
    /// (`FUN_0041dea0`/`FUN_0041dfb0`; batas 0…32). Perubahan diteruskan ke keluaran audio.
    func tickDucking() {
        let playing = frameCount < voiceDuckUntil
        func step(_ pos: Int, _ on: Bool) -> Int { on ? min(Self.duckFrames, pos + 1) : max(0, pos - 1) }
        let b = step(duckBGMPos, playing && reduceBGMDuringVoice)
        if b != duckBGMPos { duckBGMPos = b; audio.setBGMGain(Float(currentBGMGain())) }
        let s = step(duckSEPos, playing && reduceSEDuringVoice)
        if s != duckSEPos { duckSEPos = s; audio.setSEDuck(Float(Self.duck256(s)) / 256) }
    }

    /// Lama suara dalam frame game (60 fps), dari berkas Ogg (di-cache); 0 bila tak terbaca.
    func voiceFrames(_ file: String) -> Int {
        if voiceDurations[file] == nil { voiceDurations[file] = assets.data(file).flatMap { OggDuration.seconds($0) } ?? 0 }
        return Int((voiceDurations[file] ?? 0) * 60 + 0.999)
    }

    // MARK: simpan/muat

    public struct SavedFrame: Codable {
        public var kind: String                      // "effect" | "local"
        public var script: String?
        public var state: ScriptInterpreter.State
        public var vars: [Int32]?, readFlags: [Bool]?
    }

    /// Simpanan (format sendiri, bukan format game asli; `Save\Script.dat` dll. tidak dipakai).
    public struct SaveFile: Codable {
        public var version = 1
        public var script: String
        public var vm: ScriptInterpreter.State
        public var vars: [Int32], readFlags: [Bool]
        public var frames: [SavedFrame]
        public var scene: SceneState
        public var sysRegs: [Int32: Int32], flagTables: [Int: [Int32: Int32]]
        public var backlog: [BacklogEntry]
        public var lastMessageKey: String?
        public var exitScriptRunning: Bool, galleryPlayback: Bool
        public var eventIndex: Int, replayIndex: Int
        public var readKeys: [String]
        /// Tanggal permainan `[bulan, hari, hari-dalam-pekan]` dari `0x1a` (ikut di struct simpanan asli); nil = belum pernah diset.
        public var gameDate: [Int]? = nil
    }

    /// Buat simpanan. Hanya saat menunggu klik (pesan tampil); efek yang berjalan diselesaikan dulu. nil bila keadaan lain.
    /// `force`: simpanan titik awal skrip (tanpa klik sebelumnya) — dipakai sebagai titik kembali pilihan pertama; dimuat → menunggu klik → skrip berjalan dari awal.
    public func makeSave(includeReadKeys: Bool = true, force: Bool = false) -> SaveFile? {
        guard force || status == .waitingClick, let c = ctx else { return nil }
        if !force { skipEffects() }
        var fr: [SavedFrame] = []
        for f in frames {
            switch f {
            case .effect(let caller): fr.append(SavedFrame(kind: "effect", script: caller.script.name, state: caller.vm.snapshot(), vars: caller.vm.vars, readFlags: caller.vm.readFlags))
            case .local(let st): fr.append(SavedFrame(kind: "local", script: nil, state: st, vars: nil, readFlags: nil))
            }
        }
        var sc = scene; sc.crossFrom = nil; sc.crossAlpha = 0; sc.transitionStyle = .fade      // gaya transisi tidak disimpan (hanya berarti selama animasi)
        sc.screenShakeX = 0; sc.screenShakeY = 0; sc.message?.shown = Int.max; sc.message?.ages = []      // getar layar dan pemudaran huruf hanya berarti selama animasi; pesan dimuat utuh
        return SaveFile(script: c.script.name, vm: c.vm.snapshot(), vars: c.vm.vars, readFlags: c.vm.readFlags, frames: fr, scene: sc, sysRegs: sysRegs, flagTables: flagTables,
                        backlog: backlog, lastMessageKey: lastMessageKey, exitScriptRunning: exitScriptRunning, galleryPlayback: galleryPlayback,
                        eventIndex: eventIndex, replayIndex: replayIndex, readKeys: includeReadKeys ? readKeys.sorted() : [], gameDate: gameDate)
    }

    /// Simpanan keadaan "selesai" tanpa mengubah permainan yang berjalan: efek yang masih jalan hanya dihitung di salinan (suara/tween asli dibiarkan).
    func settledSave(includeReadKeys: Bool) -> SaveFile? {
        guard status == .waitingClick else { return nil }
        let sc = scene, tw = tweens, sh = shakes, wd = waitDeadline
        for t in tw { apply(t.target, t.to); if t.removeAtEnd, let l = t.target.spriteLayer { scene.sprites[l] = nil } }
        for (l, s) in sh where s.isDecaying { setShakeOffset(l, 0, 0) }
        tweens = []; shakes = [:]; waitDeadline = nil
        let r = makeSave(includeReadKeys: includeReadKeys)
        scene = sc; tweens = tw; shakes = sh; waitDeadline = wd
        return r
    }

    /// Muat simpanan; status menjadi `.waitingClick` (klik melanjutkan skrip). false bila skrip tak ditemukan.
    @discardableResult
    public func load(_ s: SaveFile) -> Bool {
        guard let ls = assets.script(named: s.script) else { return false }
        func context(_ name: String, _ st: ScriptInterpreter.State, _ vars: [Int32], _ rf: [Bool]) -> Context? {
            guard let l = assets.script(named: name) else { return nil }
            let c = Context(script: l); c.vm.restore(st); c.vm.vars = vars; c.vm.setReadFlags(rf); return c
        }
        var newFrames: [Frame] = []
        for f in s.frames {
            if f.kind == "effect" {
                guard let n = f.script, let c = context(n, f.state, f.vars ?? [], f.readFlags ?? []) else { return false }
                newFrames.append(.effect(caller: c))
            } else { newFrames.append(.local(f.state)) }
        }
        let c = Context(script: ls); c.vm.restore(s.vm); c.vm.vars = s.vars; c.vm.setReadFlags(s.readFlags)
        ctx = c; currentScriptName = ls.name; frames = newFrames
        scene = s.scene; scene.crossFrom = nil
        // simpanan yang dibuat sebelum perbaikan simbol ♪/☆ masih berisi katakana setengah-lebar (ｲ, ｩ) di pesan dan backlog → petakan ke karakter ANSI aslinya
        if var m = scene.message { m.text = ansiGlyphs(in: m.text); m.sizeRuns = m.sizeRuns.map { $0.withInferredCell() }; scene.message = m }      // simpanan lama: run tanpa lebar sel (AA) dipulihkan dari tabel korpus
        sysRegs = s.sysRegs; backlog = s.backlog.map { var e = $0; e.text = ansiGlyphs(in: e.text); return e };           // flagTables: global (flags.json), tidak dipulihkan dari simpanan (exe: Config.dat) [V]
         lastMessageKey = s.lastMessageKey
        gameDate = s.gameDate
        exitScriptRunning = s.exitScriptRunning; galleryPlayback = s.galleryPlayback; eventIndex = s.eventIndex; replayIndex = s.replayIndex
        readKeys.formUnion(s.readKeys)
        tweens = []; shakes = [:]; waitCheck = nil; pendingFrom = nil; pending = nil; choiceMenu = nil; layerMenu = nil
        textClock = 0; autoClock = 0; currentMessageRead = true; inputLocked = false; skipLockedFlag = false; uiEnabled = true
        if let b = scene.bgm {
            if let i = assets.resolver.tables.bgm.firstIndex(where: { $0.id + ".ogg" == b }) { bgmId = i; bgmTrack = Int(assets.resolver.tables.bgm[i].b) }
            bgmFade = 1; bgmVolumePercent = 100
            audio.setBGMGain(Float(currentBGMGain()))
            audio.playBGM(name: b) { [assets] in assets.data(b) }
        } else { stopBGMNow() }
        choiceHistory = []; lastClickPoint = nil; entrySave = nil; skipToChoice = false
        status = .waitingClick
        return true
    }

    /// Kembali ke pilihan sebelumnya (tombol bar 6): sedang di menu pilihan → menu pilihan yang sebelumnya; sedang membaca sesudah sebuah pilihan → menu itu sendiri
    /// (dimuat di pesan terakhir sebelum menu; satu klik menampilkan menu lagi). false bila belum ada titik.
    @discardableResult
    public func goToPreviousChoice() -> Bool {
        let idx = status == .waitingChoice ? choiceHistory.count - 2 : choiceHistory.count - 1
        guard idx >= 0, idx < choiceHistory.count else { return false }
        let sv = choiceHistory[idx], keep = Array(choiceHistory[..<idx])
        guard load(sv) else { return false }
        choiceHistory = keep                 // `load` mengosongkan riwayat; titik yang lebih awal tetap berlaku
        return true
    }

    public func setReadKeys(_ k: Set<String>) { readKeys = k }
    public var readKeysSnapshot: Set<String> { readKeys }
    public var readKeyCount: Int { readKeys.count }
}

// Diagnostik berhenti-tanpa-pesan (fase 8, perbaikan).
extension PlayerEngine {
    /// Sisa frame efek yang diketahui: tween terlama dan batas `0xf`; nil bila tak ada penentu waktu.
    public var remainingEffectFrames: Int? {
        var r: Int?
        for tw in tweens { r = max(r ?? 0, tw.start + tw.duration - frameCount) }
        if let d = waitDeadline { r = max(r ?? 0, d - frameCount) }
        for (_, sh) in shakes where sh.isDecaying { r = max(r ?? 0, sh.duration - sh.elapsed) }
        if status == .waitingEffect, let m = scene.message, m.keep, !m.isFullyShown { r = max(r ?? 0, m.displayText.utf16.count * 2 + 16) }       // `@k`: menunggu mesin ketik selesai
        return r
    }

    func diagnoseStop() {
        guard diagnosticsEnabled else { return }
        var reason: String?
        switch status {
        case .waitingClick:
            if pending == .stepBreak { return }                                   // debug/“sampai CALL n”: disengaja
            if scene.message == nil { reason = "menunggu klik tanpa pesan" }
            else if scene.message!.displayText.isEmpty { reason = "menunggu klik pada pesan bertulisan kosong" }
        case .waitingEffect:
            if let chk = waitCheck, !chk(), (remainingEffectFrames ?? 0) <= 0 { reason = "menunggu efek yang tak akan selesai (tanpa sisa durasi)" }
            else if waitCheck == nil { reason = "status menunggu efek tanpa kondisi tunggu" }
        default: return
        }
        guard let reason else { return }
        let last = log.last { $0.function >= 0 }
        let ev = StallEvent(callIndex: stats.calls, function: last?.function ?? -1, args: last?.args ?? [], status: "\(status)", reason: reason, remainingFrames: remainingEffectFrames)
        stalls.append(ev)
        logEvent("DIAG: \(reason); CALL #\(ev.callIndex) 0x\(String(ev.function, radix: 16)) \(ev.args); status \(ev.status); sisa efek \(ev.remainingFrames.map(String.init) ?? "-")")
    }
}


/// Waktu mesin ketik dan auto-mode (docs/script-format.md §23). Semua dari exe, kecuali yang ditandai.
public enum TextTiming {
    /// Satuan penundaan huruf = 1/8 frame (`CChar` state 1 `FUN_00467380`: penundaan −8 tiap frame). Huruf setengah-lebar menambah `(0x20 − S)/2`, huruf lebar-penuh `0x20 − S`
    /// (`FUN_0046b380`/`FUN_00469ca0`; `S` = `DAT_0063297c`), tanda baca lebar-penuh 、 。 … ×4 (opsi `DAT_00632904`, bawaan 1) [V]. Pada S = 16: 1 frame per huruf ASCII, 2 frame per huruf lebar-penuh.
    public static func delayUnits(_ u: UInt16, speed s: Int, punctuationPause: Bool = true) -> Int {
        let base = 0x20 - s
        let half = u < 0x80 || (u >= 0xff61 && u <= 0xff9f)
        if half { return base / 2 }
        if punctuationPause, u == 0x3001 || u == 0x3002 || u == 0x2026 { return base * 4 }
        return base
    }

    /// Jumlah satuan UTF-16 yang sudah tampil `frames` frame sesudah teks dibuat: huruf k tampil pada frame `ceil(Σ_{j<k} d_j / 8) + 1` (penundaan −8/frame; tampil bila < 1) [V dari state machine].
    public static func visibleUnits(of text: String, afterFrames frames: Int, speed: Int, punctuationPause: Bool = true, pauses: [TextPause] = []) -> Int {
        var cum = 0, shown = 0, k = 0
        for u in text.utf16 {
            for p in pauses where p.offset == k { cum += p.units }       // `@wNNNN`: `+0x1e4 += N·24/5` sebelum huruf berikut [V]
            k += 1
            let appear = (cum + 7) / 8 + 1
            if appear > frames { break }
            shown += 1
            cum += delayUnits(u, speed: speed, punctuationPause: punctuationPause)
        }
        return shown
    }

    /// Jeda auto sesudah teks lengkap: `(N + 100) × (0x20 − A) / 0x14 + 1` frame dengan `N` = 2 × jumlah huruf (`FUN_0045b7e0`; penghitung `+0x1dc` naik 2 per huruf), `A` = `DAT_00632980` [V].
    public static func autoDelayFrames(characters: Int, speed a: Int) -> Int { ((2 * characters + 100) * (0x20 - a)) / 0x14 + 1 }
}
