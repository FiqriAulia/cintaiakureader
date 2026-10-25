import Foundation
import CintaiAkuReader

// Dukungan mesin untuk galeri (docs/script-format.md §28).
extension PlayerEngine {
    /// Dengarkan BGM di mode musik: memakai jalur BGM yang sama dengan `0x180` (faktor lagu `bgm.dat`, volume, fade-masuk 1) tanpa menyentuh `scene.bgm` dan tabel flag.
    public func previewBGM(_ index: Int, once: Bool = false) {
        let tb = assets.resolver.tables.bgm
        guard index >= 0, index < tb.count else { return }
        let file = tb[index].id + ".ogg"
        guard assets.has(file) else { return }
        bgmId = index; bgmTrack = Int(tb[index].b); bgmFade = 1; bgmVolumePercent = 100
        audio.setBGMGain(Float(currentBGMGain()))
        if once { audio.playBGMOnce(name: file) { [assets] in assets.data(file) } } else { audio.playBGM(name: file) { [assets] in assets.data(file) } }
    }

    public func stopPreviewBGM() { if scene.bgm == nil { stopBGMNow() } }

    /// Adegan hanya berisi latar `visual.dat[i]` (+ overlay) untuk tampilan CG layar penuh; nil bila indeks/aset tak ada.
    public func cgScene(visual i: Int) -> SceneState? {
        guard let b = assets.resolver.background(i), b.file != nil else { return nil }
        var bg = BackgroundState(index: i, file: b.entry.file, overlay: b.entry.overlay)
        if !b.entry.overlay.isEmpty, b.overlay != nil {
            bg.overlayX = Int(b.entry.extra.first ?? 0); bg.overlayY = Int(b.entry.extra.dropFirst().first ?? 0)
        } else { bg.overlay = "" }
        var sc = SceneState(); sc.background = bg
        return sc
    }

    private func startGallery(scriptColumn: Int, entry: Int, replay: Int, event: Int) -> Bool {
        // Majikoi S: `ReplayMode.bin` / `EventMode.bin` = kolom 69 / 71; entri 0 menerima nomor butir sebagai parameter dan melompat (`0x3d`) ke skrip adegan [V skrip]
        let sCol = scriptColumn == 71 ? 69 : 71
        let col = assets.isMajikoiS ? sCol : scriptColumn
        guard case .waitingScreen(.gallery) = status, col < assets.systemRow.count,
              let name = assets.systemRow[col].stringValue, let ls = assets.script(named: name) else { return false }
        let c = Context(script: ls)
        guard c.vm.enter(entryId: assets.isMajikoiS ? 0 : Int32(entry), args: assets.isMajikoiS ? [Int32(entry)] : []) else { return false }
        ctx = c; currentScriptName = ls.name; frames = []
        galleryPlayback = true; replayIndex = replay; eventIndex = event
        scene = SceneState(); tweens = []; shakes = [:]; waitCheck = nil; pendingFrom = nil; choiceMenu = nil; layerMenu = nil
        stopBGMNow()
        status = .running
        resume()
        return true
    }

    /// Mode adegan (`0x7`): jalankan entri `i` dari `ReplayMode.bin` (`system.dat` kolom 71) = `gotoScript("ReplaySeen.bin", i)`; `0x33()` menjadi 1 [V dari skrip].
    @discardableResult public func playGalleryReplay(_ i: Int) -> Bool { startGallery(scriptColumn: 71, entry: i, replay: i, event: -1) }

    /// Mode peristiwa (`0x8`): entri `row` dari `EventMode.bin` (kolom 72) = `0x16b(row)`; `0x34()` menjadi 1 dan ekor segmen kembali ke menu [V].
    @discardableResult public func playGalleryEvent(_ row: Int) -> Bool { startGallery(scriptColumn: 72, entry: row, replay: -1, event: row) }

    // MARK: playlist (CPlayList, `FUN_0048e4f0/0048e980/0048e790`)

    /// Klik tengah pada butir terbuka menambah/mencabut butir dari antrean bernomor (`FUN_0048e4f0`: bila indeks sudah ada → dicabut dan nomor berikutnya turun; bila belum → ditambah,
    /// nomor = jumlah + 1). Antrean satu per mode (7 adegan / 8 peristiwa); ganti mode = antrean baru. Musik (mode 6, isi = indeks `bgm.dat`): lagu diputar sekali; 180 frame setelah selesai butir antrean berikutnya mulai (`FUN_00489b90` kasus 2 + `FUN_0048f1b0`) [K].
    public func toggleQueued(mode: Int, payload: Int) {
        guard mode == 6 || mode == 7 || mode == 8 else { return }
        if mode != galleryQueueMode { galleryQueue = []; galleryQueueMode = mode; galleryQueuePos = -1 }
        if let k = galleryQueue.firstIndex(of: payload) { galleryQueue.remove(at: k) } else { galleryQueue.append(payload) }
        galleryQueuePos = -1
    }

    /// Klik kanan pada galeri saat antrean terisi: kosongkan (`FUN_0048e790`) alih-alih menutup.
    public func clearQueue() { galleryQueue = []; galleryQueuePos = -1 }

    /// Klik kiri butir `payload`: bila ada di antrean, putar dari butir itu lalu lanjut ke butir antrean berikutnya tanpa menampilkan menu (`FUN_0048e980` dipanggil `0x7/0x8`);
    /// bila tidak, putar sendiri.
    @discardableResult
    public func playFromQueue(mode: Int, payload: Int) -> Bool {
        galleryQueuePos = (mode == galleryQueueMode ? galleryQueue.firstIndex(of: payload) : nil) ?? -1
        musicEndClock = 0
        if mode == 6 { previewBGM(payload, once: galleryQueuePos >= 0); return true }
        return mode == 7 ? playGalleryReplay(payload) : playGalleryEvent(payload)
    }

    /// Antrean musik: dipanggil tiap frame galeri. Setelah lagu selesai + 180 frame, putar butir berikut; mengembalikan indeks `bgm.dat` yang kini diputar (nil bila tak berubah).
    public func musicQueueTick(frames n: Int) -> Int? {
        guard galleryQueueMode == 6, galleryQueuePos >= 0, audio.bgmFinished else { musicEndClock = 0; return nil }
        musicEndClock += n
        guard musicEndClock > 180 else { return nil }
        musicEndClock = 0
        guard galleryQueuePos + 1 < galleryQueue.count else { galleryQueuePos = -1; return nil }
        galleryQueuePos += 1
        let bgm = galleryQueue[galleryQueuePos]
        previewBGM(bgm, once: true)
        return bgm
    }

    /// Dipanggil saat skrip memanggil `0x7/0x8` (menu): bila ada butir antrean berikutnya, putar dan jangan buka menu.
    func advanceQueue(for f: Int) -> Bool {
        guard f == galleryQueueMode, galleryQueuePos >= 0, galleryQueuePos + 1 < galleryQueue.count else { galleryQueuePos = -1; return false }
        galleryQueuePos += 1
        let payload = galleryQueue[galleryQueuePos]
        status = .waitingScreen(.gallery(f))
        if f == 7 { _ = playGalleryReplay(payload) } else { _ = playGalleryEvent(payload) }
        return true
    }
}
