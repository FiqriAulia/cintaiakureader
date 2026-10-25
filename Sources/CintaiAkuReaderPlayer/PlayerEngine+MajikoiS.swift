import Foundation
import CintaiAkuReader

// Majikoi S: lapisan penerjemah id fungsi S → perilaku engine (id Majikoi 1). Bentuk argumen dikonfirmasi dari urutan panggilan nyata
// (probe `CINTAIAKUREADER_PROBE_SCALLS`) dan handler exe (`FUN_00570b70`); lihat docs/script-format.md "Majikoi S".
extension PlayerEngine {
    /// Panggilan fungsi skrip S. Fungsi yang belum dipahami = tanpa efek, mengembalikan 0 (bukan "tak diketahui") supaya alur skrip tetap berjalan.
    func callS(_ f: Int, _ args: [Int32], _ flags: [Int32], _ vm: ScriptInterpreter) -> ScriptHostResult {
        if sCallLog.count > 3000 { sCallLog.removeFirst(1000) }
        sCallLog.append("0x\(String(f, radix: 16))(" + args.indices.map { i in (i < flags.count && flags[i] == 1 ? vm.string(handle: args[i]).map { "\"\($0.prefix(30))\"" } : nil) ?? String(args[i]) }.joined(separator: ", ") + ")")
        func a(_ i: Int) -> Int32 { i < args.count ? args[i] : 0 }
        func fl(_ i: Int) -> Int32 { i < flags.count ? flags[i] : 0 }
        switch f {
        case 0x1a8, 0x1a9, 0x1aa, 0x1ab, 0x1ac: return stringFunction(f, args, flags, vm)
        case 0x5d:
            // pesan `(charId, idSprite/-1, 0x80000000 | nama, teks)`; nama pembicara belum diketahui sumbernya (S: dari variabel skrip) [?]
            sNameOverride = (fl(2) == 1 ? str(vm, args, flags, 2) : nil) ?? sSpeaker
            sSpeaker = ""
            return callCore(function: 0x159, args: [a(0), a(1), 0, a(3)], flags: [fl(0), fl(1), 0, fl(3)], interpreter: vm)
        case 0x3d:
            // lompat skrip; ke `system.bin` (kembali ke judul, mis. akhir tutorial `gotoScript("System.bin", 11)`) adegan dibersihkan: jendela pesan, sprite, objek [V klip asli: judul bersih setelah tutorial]
            if str(vm, args, flags, 0)?.lowercased() == "system.bin" {
                let bgm = scene.bgm
                scene = SceneState(); scene.bgm = bgm
                tweens = []; shakes = [:]; waitCheck = nil; pendingFrom = nil; frames.removeAll(); galleryPlayback = false; choiceMenu = nil; layerMenu = nil
            }
            return callCore(function: 0x16a, args: args, flags: flags, interpreter: vm)                 // gotoScript("nama.bin", entri, 99999 ×8)
        case 0x3f: return callCore(function: 0x16c, args: args, flags: flags, interpreter: vm)                 // lompat/panggil entri di skrip yang sama (9 argumen) [D]
        case 0x4c:
            // variabel global `(indeks, nilai, simpan)`: `DAT_0083a5e0[indeks] = nilai`; `simpan ≠ 0` → juga ditulis ke penyimpanan permanen (`FUN_0057d340`) [V exe; urutan argumen dari skrip: `0x4d(8)` lalu `0x4c(8, 127, 1)`]
            sGlobals[Int(a(0))] = a(1); stats.calls += 1; stats.byFunction[f, default: 0] += 1
            if a(2) != 0 { var t = flagTables[0x4d] ?? [:]; t[a(0)] = a(1); flagTables[0x4d] = t }   // persisten: `flags.json` tabel 0x4d (tanggal lahir terisi, dll.)
            return ScriptHostResult()
        case 0x4d:
            var r = ScriptHostResult(); r.value = a(0) == 2 ? (exitSkit ? 1 : 0) : (sGlobals[Int(a(0))] ?? flagTables[0x4d]?[a(0)] ?? 0); stats.calls += 1; stats.byFunction[f, default: 0] += 1
            return r
        case 0x4e, 0x50, 0x52:
            // tabel bilangan persisten tambahan `(indeks, nilai, simpan)` [V `FUN_0057cb90/70/50`: `tabel[indeks] = nilai`, simpan ≠ 0 → `FUN_0057d340`]; tabel di `0x83a5f0/0x83a610/0x83a600`
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            flagTables[f, default: [:]][a(0)] = a(1)
            return ScriptHostResult()
        case 0x4f, 0x51, 0x53:
            // pembaca tabel di atas `(indeks)` → nilai (0 bila belum pernah ditulis) [V `FUN_0057cb10/00/f0`]
            var r = ScriptHostResult(); stats.calls += 1; stats.byFunction[f, default: 0] += 1
            r.value = flagTables[f - 1]?[a(0)] ?? 0
            return r
        case 0xb5:
            // getar layar `(waktu, bendera, amplitudo, periode, tunggu)` — arah/bentuk getar sama dengan `0xf5` Majikoi 1; bit 0x1000/0x2000 memilih lapisan yang ikut bergetar (latar/sprite) [V `FUN_0055a000`: ofset ditulis ke dua pasang variabel
            // dan dipakai penggambar]; di sini seluruh layar bergetar [D]
            return callCore(function: 0xf5, args: [a(0), a(1) & ~0x3000, a(2), a(3), a(4)], flags: [0, 0, 0, 0, 0], interpreter: vm)
        case 0x149:
            // tunggu efek objek gambar `(id, 0)` [V `FUN_00587d70`: `DAT_00829624 = 0x80000`, id disimpan]; argumen kedua ≠ 0 = bentuk tanpa tunggu
            var r = ScriptHostResult(); stats.calls += 1; stats.byFunction[f, default: 0] += 1
            if a(1) == 0 { beginWait(imageEffectsDone(Int(a(0))), &r) }
            return r
        case 0x4:
            // acak `(n)` = `rand() % n`, n < 1 → 0 [V exe `FUN_00569b20`]
            var r = ScriptHostResult(); r.value = a(0) < 1 ? 0 : Int32(random.next(below: Int(a(0)))); stats.calls += 1; stats.byFunction[f, default: 0] += 1
            return r
        case 0x5a: return callCore(function: 0x157, args: [a(0)], flags: [0], interpreter: vm)                 // buka jendela pesan `(gaya)`: 0 normal, 1 sederhana [D: pola `0x5a(n)` sebelum tiap pesan, `FUN_00558ca0`]
        case 0x5b: return callCore(function: 0x158, args: [], flags: [], interpreter: vm)                       // tutup jendela pesan [D: `0x5b()` sebelum ganti adegan]
        case 0xa5:
            // transisi aturan `(waktu, nomor aturan, tanpa-tunggu)` = `CRuleFade` (`FUN_00537240`: berkas `Rule%02d.fil`, nomor + 1): dipanggil SESUDAH adegan baru disusun; layar LAMA = frame sebelumnya
            // ditutupi/dibuka lewat peta aturan [V kode; klip asli: lubang hitam membesar saat "<kalimat>"]
            var r = ScriptHostResult()
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            guard !effectsInstant, let old = prevFrameScene else { return r }
            let dur = gameFrames(Int(a(0))) * (0x20 - transitionSpeed) / 16
            scene.transitionStyle = .rule(max(0, Int(a(1)) & 0xffff))
            scene.crossFrom = SceneSnapshot(old); scene.crossAlpha = 1
            tweens.removeAll { $0.target == .crossfade }
            startTween(.crossfade, to: 0, frames: max(1, dur))
            if a(2) == 0 { beginWait({ [unowned self] in !self.tweens.contains { $0.target == .crossfade } }, &r) }
            return r
        case 0x3:
            // muat/putar berkas `(nama, volume%, ?, ?)`: `.mpg` di `Effect.pac` (`A1_01.mpg` … klip duel) = video layar penuh yang ditunggu sampai selesai; selain itu (gambar latar) hanya pramuat [D; `0x3("A1_01.mpg", 100, 0, 1)` di duel prolog]
            var r = ScriptHostResult()
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            guard let name = str(vm, args, flags, 0), name.lowercased().hasSuffix(".mpg") else { return r }
            guard let mv = movie, let data = assets.data(name) else { if movie != nil { stats.missingAssets += 1; sMissing[name, default: 0] += 1 }; return r }
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("majikoi-s-movie", isDirectory: true)
            let url = dir.appendingPathComponent(name)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            if (try? url.checkResourceIsReachable()) != true || ((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) != data.count { try? data.write(to: url, options: .atomic) }
            mv.play(url: url, gain: MovieMix.gain(bgmVolume: bgmVolume, masterVolume: masterVolume, a1: arg(args, 1)))
            movieA1 = arg(args, 1)
            pending = .waitMovie(name); r.yield = true
            return r
        case 0x15:
            // layar mode tambahan `(mode, tab)`: mode 1 = CG, 2 = musik, 4 = kenangan (replay), 8 = event, 0x10 = karakter (skit); `tab` = bit tab yang tersedia [V `FUN_0058ea10`]
            var r = ScriptHostResult()
            let mode: Int? = [1: 5, 2: 6, 4: 7, 8: 8][Int(a(0))]
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            if let m = mode { pending = .waitScreen(.gallery(m)); r.yield = true }
            return r
        case 0x13, 0x14:
            // layar sistem asli: 0x13 = Muat, 0x14 = Konfigurasi (tombol judul 101/102 memanggilnya tanpa argumen) — di sini memakai layar Majikoi 1 [D]
            var r = ScriptHostResult(); pending = .waitScreen(f == 0x13 ? .load : .config); r.yield = true
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            return r
        case 0x2:
            // keluar `(skit)`: 0 = keluar langsung; ≠ 0 = jalankan skrip keluar (`system.bin` entri 1: skit acak lalu `0x2(0)`) bila opsi skit menyala — sama dengan `0xa` Majikoi 1 [D; tombol judul 105 memanggil `0x2(1)`]
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            return callCore(function: 0xa, args: args, flags: flags, interpreter: vm)
        case 0x22:
            // buka URL `(url, "", "")` (tombol survei judul `enquete.png`) — diabaikan [D]
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            return ScriptHostResult()
        case 0x4a:
            sUser[Int(a(0))] = a(1); stats.calls += 1; stats.byFunction[f, default: 0] += 1
            return ScriptHostResult()
        case 0x4b:
            var r = ScriptHostResult(); r.value = sUser[Int(a(0))] ?? 0; stats.calls += 1; stats.byFunction[f, default: 0] += 1
            return r
        case 0x9:
            // waktu setempat → variabel pengguna: `(tahun, bulan, hari, jam, menit, detik)` = indeks tujuan (−1 = lewati) [V exe `FUN_00569d80`: GetLocalTime]
            let c = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: Date())
            for (i, v) in [c.year, c.month, c.day, c.hour, c.minute, c.second].enumerated() where i < args.count && a(i) >= 0 { sUser[Int(a(i))] = Int32(v ?? 0) }
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            return ScriptHostResult()
        case 0x41: return callCore(function: 0x16e, args: args, flags: flags, interpreter: vm)                 // panggil entri (dengan kembali): menambah kedalaman panggilan (`DAT_007e4640`) [D]
        case 0x40: return callCore(function: 0x16d, args: args, flags: flags, interpreter: vm)                 // panggil skrip lain dengan kembali (10 argumen) [D]
        case 0x42: return callCore(function: 0x16f, args: args, flags: flags, interpreter: vm)                 // kembali [D]
        case 0x0, 0x1f, 0x35, 0x19:
            // pemuatan tabel data (`0x0("System.dat")`, `0x1f(slot, "EventGroup.dat")`) dan inisialisasi layar; tabel belum dipakai [D]
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            return ScriptHostResult()
        case 0x58:
            // menu objek `(teks, waktu, batal, ?, ?, ?)` = `0xab` Majikoi 1 untuk objek yang diaktifkan `0x146`: klik objek → A = id objek; klik kanan → A = `batal` (a2); `waktu` (a1) belum diketahui artinya dan diabaikan
            // [D; `FUN_005901c0`: `DAT_00829624 = 0x10000`, hasil objek terpilih dari manajer tombol]
            var r = ScriptHostResult()
            var m = LayerMenu(callbackEntry: -1, initialLayer: 0, cancelAllowed: true, timeLimitArg: Int(a(1)), hideUI: false)
            m.cancelValue = a(2); m.timeoutValue = -1
            // tanpa objek yang bisa diklik: hanya giliran 1 frame (A = −1); dengan objek: menunggu klik tanpa batas waktu — A = −1 berarti BATAL di submenu (kembali ke judul), jadi waktu habis tidak boleh mengembalikannya [V uji: submenu Extras langsung menutup bila waktu habis → −1]
            if !scene.images.values.contains(where: \.isButton) { m.remainingFrames = 1 }
            layerMenu = m; pending = .waitMenu; r.yield = true
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            return r
        case 0x146:
            // objek bisa diklik `(id, ?, klik, aktif, ?)` — seperti `0x6c` Majikoi 1 [D]
            if scene.images[Int(a(0))] != nil { scene.images[Int(a(0))]?.clickable = a(2) != 0; scene.images[Int(a(0))]?.enabled = a(3) != 0 }
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            return ScriptHostResult()
        case 0x7f:
            // tunggu `(waktu, mode)`; mode 0 = tunggu selesai (`FUN_0050f100` mengatur `DAT_00829624 = 0x80`) [D]
            var r = ScriptHostResult()
            if a(1) == 0 { let until = frameCount + gameFrames(Int(a(0))); beginWait({ [unowned self] in self.frameCount >= until }, &r) }
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            return r
        case 0xbf:
            // zoom latar `(waktu, skala x%, skala y%, pusat x, pusat y, tunggu)` — sama dengan `0xb0` Majikoi 1 [V `FUN_00510010`: skala × 256 / 100, pusat; tunggu = jenis 0xc]
            return callCore(function: 0xb0, args: args, flags: flags, interpreter: vm)
        case 0x88, 0x9f, 0xa0:
            // mulai/akhiri efek layar khusus (objek efek `0x1b8`; zoom radial?) `(waktu, …, tunggu)`: bentuk visual belum diterjemahkan; hanya jeda waktu dipertahankan
            // [V `FUN_0050eb90/0050e0b0/0050e040`: tunggu bila argumen terakhir = 0, `DAT_00829624 = 0x80`; D: arti visual]
            var r = ScriptHostResult(); stats.calls += 1; stats.byFunction[f, default: 0] += 1
            if a(f == 0x88 ? 6 : 1) == 0 { let until = frameCount + gameFrames(Int(a(0))); beginWait({ [unowned self] in self.frameCount >= until }, &r) }
            return r
        case 0x5:
            // tunggu `(waktu, ?)` — waktu dalam satuan 10 ms (`0x5(830)` menutup kartu judul 8,33 s; 444 panggilan, a1 ∈ {0, 1} belum diketahui) [D]; dilewati bila efek instan (tes / lewati)
            var r = ScriptHostResult()
            let until = frameCount + gameFrames(arg(args, 0))
            beginWait({ [unowned self] in self.frameCount >= until }, &r)
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            return r
        case 0x11d: return callCore(function: 0x45, args: args, flags: flags, interpreter: vm)                  // objek animasi `.spm` `(id, "SelectMenuTimeLimit.spm", grup, x, y, bendera)` — sama dengan `0x45` Majikoi 1 [V bentuk argumen; 129 petak pengukur batas waktu pilihan]
        case 0x11c, 0x125:
            // objek gambar bernomor `(id, nama berkas | indeks visual.dat, x, y, jenis, 0, 100, 100, 100)`; `0x125` = bentuk yang sama dengan indeks [V `FUN_0058b130` vs `FUN_0058be30`: dua pembuat objek 0x27e0 byte]; (x, y) = sudut kiri-atas; jenis 4 = di bawah sprite (latar), 1 = di atasnya (tombol/UI).
            // Argumen teks yang bukan berkas (mis. kalimat narasi) = objek teks: belum digambar [?]
            if let file = sImageFile(args, flags, vm, 1) {
                var im = ImageState(layer: arg(args, 0), file: file, x: arg(args, 2), y: arg(args, 3), flags: arg(args, 4))
                im.alpha = 1; im.alphaImplicit = true
                startFilmIfNeeded(&im)
                markVisualSeen(file)
                tweens.removeAll { $0.target.imageLayer == im.layer }
                scene.images[im.layer] = im
                stats.calls += 1; stats.byFunction[f, default: 0] += 1
                return ScriptHostResult()
            }
        case 0x127:
            // ganti gambar objek `(id, nama, x, y, ?)`
            if let file = sImageFile(args, flags, vm, 1), var im = scene.images[arg(args, 0)] { im.file = file; im.x = arg(args, 2); im.y = arg(args, 3); startFilmIfNeeded(&im); scene.images[im.layer] = im }
            else if let file = sImageFile(args, flags, vm, 1) { var im = ImageState(layer: arg(args, 0), file: file, x: arg(args, 2), y: arg(args, 3), flags: file.lowercased().hasSuffix(".nmv") ? arg(args, 4) : 4); im.alpha = 1; im.alphaImplicit = true; startFilmIfNeeded(&im); scene.images[im.layer] = im }
        case 0x128:
            if arg(args, 0) < 0 {
                // layar menu `system.bin`: isi lama memudar (silang-pudar 14 frame) alih-alih lenyap seketika ke hitam [V klip asli: judul menggelap bertahap sebelum layar CG]
                if realtime, !effectsInstant, currentScriptName.lowercased() == "system.bin", !scene.images.isEmpty {
                    var snap = scene; snap.message = nil; snap.windowOpen = false; snap.crossFrom = nil; snap.crossAlpha = 0
                    scene.crossFrom = SceneSnapshot(snap); scene.crossAlpha = 1; tweens.removeAll { $0.target == .crossfade }
                    startTween(.crossfade, to: 0, frames: 14)
                }
                scene.images.removeAll(); tweens.removeAll { $0.target.imageLayer != nil }
            }
            else { scene.images[arg(args, 0)] = nil; tweens.removeAll { $0.target.imageLayer == arg(args, 0) } }
        case 0x167, 0x168:
            // lebar / tinggi objek `id` (skrip memakainya untuk memusatkan: x = (800 − lebar) / 2, lalu `0x129`) [K dari pola skrip]
            var r = ScriptHostResult()
            if let im = scene.images[arg(args, 0)] {
                if let film = filmSize(im.file) { r.value = Int32(f == 0x167 ? film.width : film.height) }
                else if let img = assets.image(im.file) { r.value = Int32(f == 0x167 ? img.width : img.height) }
            }
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            return r
        case 0xfb:
            // sprite bayangan `(layer, t1, t2, a3, a4, mode, %awal, %x, %y, jenis, tunggu)` — `FUN_00546ab0`: objek efek yang menyalin sprite, mode gambar `{0,0x10,0x20,0x80,0x100,0x200,0x100000}[mode]` (mode 3 = 0x80 =
            // campur alfa konstan di semua 39 panggilan), skala awal `%awal`, skala tujuan X `%x` dan Y `%y`, lama `t2·3/5` frame [V kode]. Arti a3/a4 ([25] di hampir semua panggilan) dan t1 belum terpecahkan:
            // dugaan = a4 sebagai alfa awal bayangan (%) yang memudar ke 0 selama t2. Digambar sebagai salinan sprite beralfa biasa (bukan aditif) yang membesar lalu dihapus [D; pemakai membandingkan].
            var r = ScriptHostResult()
            let layer = arg(args, 0)
            if !effectsInstant, let sp = scene.sprites[layer] {
                let dur = max(1, gameFrames(arg(args, 2)))
                let key = nextGhostLayer; nextGhostLayer += 1
                var g = sp
                g.alpha = sp.alpha * Double(arg(args, 4)) / 100; g.stretchX = 1; g.slideDX = sp.slideDX; g.slideDY = sp.slideDY
                g.scalePercent = Int((Double(sp.scalePercent) * Double(arg(args, 6)) / 100).rounded())
                scene.sprites[key] = g
                let ty = Double(sp.scalePercent) * Double(arg(args, 8)) / 100
                startTween(.spriteScale(key), to: ty, frames: dur)
                startTween(.spriteStretchX(key), to: Double(arg(args, 7)) / Double(max(1, arg(args, 8))), frames: dur)
                startTween(.spriteAlpha(key), to: 0, frames: dur)
                for i in tweens.indices where tweens[i].target.spriteLayer == key { tweens[i].removeAtEnd = true }
                if arg(args, 10) != 0 { beginWait(spriteEffectsDone(key), &r) }
            }
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            return r
        case 0x136, 0x138:
            // getar objek `(id, waktu, bendera, amplitudo, periode, antre, tunggu)` — tanda tangan argumen sama dengan `0x131` (getar sprite) dan korpusnya: kartu gambar (`0x11c(100,"M")` + `0x129` + `0x13e`)
            // diikuti `0x136/0x138(100, 50, 10, 10, 10, 1, 0)`; rekaman asli: kartu bergetar ±10 px lalu menghilang [D: arti per argumen dan beda 0x136 vs 0x138 belum dipisahkan; pemakai membandingkan per fungsi].
            // Objek tak ada → seluruh adegan (seperti `0x5b`); waktu 0 + amplitudo 0 = hentikan.
            let id = arg(args, 0)
            let key = scene.images[id] != nil ? Self.imageShakeBase + id : Self.screenShakeKey
            var r = ScriptHostResult()
            if arg(args, 3) == 0, gameFrames(arg(args, 1)) == 0 { shakes[key] = nil; setShakeOffset(key, 0, 0) }
            else {
                shakes[key] = ShakeState(flags: arg(args, 2), amplitude: Double(arg(args, 3)), durationFrames: gameFrames(arg(args, 1)), periodFrames: gameFrames(arg(args, 4)))
                if effectsInstant, shakes[key]!.isDecaying { shakes[key] = nil }
                if arg(args, 6) != 0 { beginWait({ [unowned self] in !(self.shakes[key]?.isDecaying ?? false) }, &r) }
            }
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            return r
        case 0x129:
            // gerak objek `(id, waktu | mode, x, y, antre, tunggu)`: (x, y) = SUDUT KIRI-ATAS objek; kata atas waktu = mode (0x10000 percepat, 0x20000 perlambat) seperti `0x127` Majikoi 1 [K]
            let id = arg(args, 0), t = arg(args, 1)
            if scene.images[id] != nil {
                let n = gameFrames(t & 0xffff), mode = t & 0xffff_0000
                if (n <= 0 && !(arg(args, 4) != 0 && tweens.contains { $0.target.imageLayer == id })) || effectsInstant { scene.images[id]?.x = arg(args, 2); scene.images[id]?.y = arg(args, 3); tweens.removeAll { $0.target == .imageX(id) || $0.target == .imageY(id) } }
                else {
                    let q = arg(args, 4) != 0
                    startTween(.imageX(id), to: Double(arg(args, 2)), frames: n, easeIn: mode == 0x10000, easeOut: mode == 0x20000, queued: q)
                    startTween(.imageY(id), to: Double(arg(args, 3)), frames: n, easeIn: mode == 0x10000, easeOut: mode == 0x20000, queued: q)
                }
                if arg(args, 5) != 0 { var r = ScriptHostResult(); beginWait(imageEffectsDone(id), &r); stats.calls += 1; stats.byFunction[f, default: 0] += 1; return r }
            }
        case 0x12d:
            // skala objek `(id, waktu | mode, skala% x, skala% y, antre, tunggu)`; pivot = tengah gambar [D]
            let id = arg(args, 0), t = arg(args, 1)
            if scene.images[id] != nil {
                let n = gameFrames(t & 0xffff), sx = Double(arg(args, 2)) / 100, sy = Double(arg(args, 3)) / 100, mode = t & 0xffff_0000
                if n <= 0 || effectsInstant { scene.images[id]?.scaleX = sx; scene.images[id]?.scaleY = sy }
                else { let q = arg(args, 4) != 0; startTween(.imageScaleX(id), to: sx, frames: n, easeIn: mode == 0x10000, easeOut: mode == 0x20000, queued: q); startTween(.imageScaleY(id), to: sy, frames: n, easeIn: mode == 0x10000, easeOut: mode == 0x20000, queued: q) }
                if arg(args, 5) != 0 { var r = ScriptHostResult(); beginWait(imageEffectsDone(id), &r); stats.calls += 1; stats.byFunction[f, default: 0] += 1; return r }
            }
        case 0x13e:
            // tween alfa `(id, waktu | mode, jenis, alfa%, antre, tunggu)` pada objek gambar [D]
            let id = arg(args, 0), t = arg(args, 1)
            if scene.images[id] != nil {
                let n = gameFrames(t & 0xffff), to = Double(arg(args, 3)) / 100, mode = t & 0xffff_0000
                scene.images[id]?.alphaImplicit = false
                if n <= 0 || effectsInstant { scene.images[id]?.alpha = to }
                else { startTween(.imageAlpha(id), to: to, frames: n, easeIn: mode == 0x10000, easeOut: mode == 0x20000, queued: arg(args, 4) != 0) }
                if arg(args, 5) != 0 { var r = ScriptHostResult(); beginWait(imageEffectsDone(id), &r); stats.calls += 1; stats.byFunction[f, default: 0] += 1; return r }
            }
        case 0x54:
            // bendera global `(id, ?, nilai)` — "sudah dilihat" (tutorial ke-n, CG): tersimpan di `flags.json` tabel 0x54 [D: arti dari pola `0x55(177)` lalu `0x54(177, -1, 1)`]
            flagTables[0x54, default: [:]][Int32(arg(args, 0))] = Int32(arg(args, 2))
            if arg(args, 2) != 0, flagTables[0x168]?[Int32(arg(args, 0))] ?? 0 == 0 { flagTables[0x168, default: [:]][Int32(arg(args, 0))] = 1 }       // peristiwa (baris `event.dat`) sudah dilihat → mode Event [D: `0x54(177, -1, 1)` di awal tutorial]
        case 0x55:
            var r = ScriptHostResult(); r.value = flagTables[0x54]?[Int32(arg(args, 0))] ?? 0
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            return r
        case 0x56: return callCore(function: 0xa8, args: args, flags: flags, interpreter: vm)                   // tambah pilihan `(indeks, teks, 0)` [K: pola sama dengan `0xa8`]
        case 0x57:
            // tampilkan menu pilihan `(batal, bawaan, simpan-otomatis, batas-waktu)` (urutan a2/a3 dibalik dari `0xa9`; video: "オートセーブしました" muncul bersama menu) [D]
            return callCore(function: 0xa9, args: [a(0), a(1), a(3), a(2)], flags: [0, 0, 0, 0], interpreter: vm)
        // --- gerak kamera / sprite berdiri (video: zoom, miring, geser): bentuk argumen sama dengan Majikoi 1 [K dari pola panggilan]
        case 0xfc: return callCore(function: 0x13a, args: args, flags: flags, interpreter: vm)                  // tween alfa/mode sprite `(layer, waktu, jenis 3, nilai%, antre, tunggu)`
        case 0xed: return callCore(function: 0x12b, args: args, flags: flags, interpreter: vm)                  // putar (roll) sprite `(layer, waktu, sudut°, antre, tunggu)`
        case 0xf0:
            // putar sprite 3D `(waktu, layer, yaw°, pitch°, animasi, tunggu)` [V `FUN_005481e0`: sudut × 0x10000 / 360; a4 = 0 → langsung (`FUN_004f66d0`), ≠ 0 → bergerak selama waktu (`FUN_004f7340`)]
            let layer = Int(a(1))
            if a(4) != 0 { return callCore(function: 0x12e, args: [a(1), a(0), a(2), a(3), 0, a(5)], flags: [0, 0, 0, 0, 0, 0], interpreter: vm) }
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            scene.sprites[layer]?.yaw = Double(a(2)); scene.sprites[layer]?.pitch = Double(a(3))
            return ScriptHostResult()
        case 0xe4: return callCore(function: 0x122, args: args, flags: flags, interpreter: vm)                  // hapus sprite `(layer | −1, arah, waktu, tunggu)`
        case 0xe5: return callCore(function: 0x123, args: [a(0), a(1), a(2) & 0xffff, a(3)], flags: [0, 0, 0, 0], interpreter: vm)   // tukar layer `(a, b, waktu | mode, tunggu)`
        case 0xe6: return callCore(function: 0x120, args: [a(0), a(1), 0, 0, 1, 0, 100, 100, 100], flags: [Int32](repeating: 0, count: 9), interpreter: vm)   // ganti sprite di layer `(layer, id, 0, 100, 100, 100)`
        case 0xeb:
            // skala sprite `(layer, waktu | mode, skala% x, skala% y, antre, tunggu)`: zoom (1,5×–3×) pada tokoh; pivot = jangkar sprite [D]
            let layer = arg(args, 0), t = arg(args, 1)
            if scene.sprites[layer] != nil {
                let n = spriteFrames(t & 0xffff), mode = t & 0xffff_0000
                if n <= 0 || effectsInstant { scene.sprites[layer]?.scalePercent = arg(args, 2) }
                else { startTween(.spriteScale(layer), to: Double(arg(args, 2)), frames: n, easeIn: mode == 0x10000, easeOut: mode == 0x20000, queued: arg(args, 4) != 0) }
            }
        case 0x12f:
            // putar objek gambar `(id, waktu | mode, sudut°, ?, ?)`: miring/tilt kamera pada latar (video: −15°; 180° = cermin) [D]
            let id = arg(args, 0), t = arg(args, 1)
            if scene.images[id] != nil {
                let n = gameFrames(t & 0xffff), mode = t & 0xffff_0000
                if n <= 0 || effectsInstant { scene.images[id]?.roll = Double(arg(args, 2)) }
                else { startTween(.imageRoll(id), to: Double(arg(args, 2)), frames: n, easeIn: mode == 0x10000, easeOut: mode == 0x20000, queued: arg(args, 3) != 0) }
                if arg(args, 4) != 0 { var r = ScriptHostResult(); beginWait(imageEffectsDone(id), &r); stats.calls += 1; stats.byFunction[f, default: 0] += 1; return r }
            }
        case 0xb1:
            // kecerahan layar `(waktu, tingkat%, tunggu)`: 100 = normal, 0 = hitam; objek hitam penuh di atas sprite dengan alfa 1 − tingkat/100. Awal prolog `0xb1(0, 0, 1)` = mulai hitam lalu `0xb1(25, 100, 1)` = muncul; `0xb1(25, 0, 1)` sebelum klip duel = padam [V klip: latar jalan terlihat saat kartu judul dan pesan 1–4]
            var im = scene.images[9000] ?? { var i = ImageState(layer: 9000, file: "BLACK.png", x: 0, y: 0, flags: 1); i.alpha = 0; i.alphaImplicit = false; return i }()
            im.flags = 1; scene.images[9000] = im
            let n = gameFrames(arg(args, 0)), to = 1 - Double(arg(args, 1)) / 100
            if n <= 0 || effectsInstant { scene.images[9000]?.alpha = to; if to <= 0 { scene.images[9000] = nil } }
            else { startTween(.imageAlpha(9000), to: to, frames: n, removeAtEnd: to <= 0) }
        case 0x6d: return callCore(function: 0xae, args: args, flags: flags, interpreter: vm)                   // latar: (indeks visual, 0, 100, 100, 100)
        case 0xe2: return callCore(function: 0x120, args: args, flags: flags, interpreter: vm)                  // tampil sprite: (layer, id, arah, fade, tunggu, 0, 100, 100, 100)
        case 0xe9: return callCore(function: 0x127, args: args, flags: flags, interpreter: vm)                  // gerak sprite: (layer, waktu, x, y, antre, tunggu)
        case 0xe8: return callCore(function: 0x122, args: [a(0), 0, a(1) != 0 ? 20 : 0, 0], flags: [fl(0), 0, 0, 0], interpreter: vm)   // hapus sprite (layer, dengan-efek)
        case 0x17e: return callCore(function: 0x180, args: args, flags: flags, interpreter: vm)                 // putar BGM: (indeks, fade, volume, …)
        case 0xc, 0xd, 0xe, 0x7d, 0x7e, 0x79, 0x7a, 0xb2, 0x197:
            // tanda/reset internal tanpa efek tampak (`0xc/0xd/0xe` menulis satu variabel bendera; `0x7d/0x7e/0x79/0x7a(100, 0)` dan `0xb2(0, 0, 0)` = pengaturan ulang efek layar di awal adegan; `0x197` membuang objek global) [D]
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            return ScriptHostResult()
        case 0xb3:
            // pengali warna layar `(waktu, R, G, B, tunggu)` [V `FUN_00510820`: mode layar 9 = `dest × (R,G,B)/255` lewat tiga penggeser kanal, a4 ≠ 0 → `DAT_00829624 = 0x80` menunggu].
            // Di korpus (849×) R = G = B = 0 dan selalu diikuti `0xb4` (mode 10 mengganti mode 9 — kanal tunggal `DAT_008295c4`) sehingga hanya penantian yang tampak; gambar tidak digelapkan [D].
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            var r = ScriptHostResult()
            if a(4) != 0, !effectsInstant {
                let until = frameCount + gameFrames(Int(a(0)))
                beginWait({ [unowned self] in self.frameCount >= until }, &r)
            }
            return r
        case 0xb4:
            // warna tambahan layar `(waktu, R, G, B, tunggu)` [V `FUN_00510440`: tiga kanal 0…255 lewat fungsi kecerahan, a4 = tunggu]: (255,255,255) = putih penuh (kilat tebasan/pukulan),
            // (0,0,0) = tidak ada; digambar sebagai objek 9001 putih campur aditif dengan alfa = kanal terbesar / 255 [D: warna bukan abu-abu didekati abu-abu]
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            var r = ScriptHostResult()
            let to = Double(max(a(1), a(2), a(3))) / 255
            var im = scene.images[9001] ?? { var i = ImageState(layer: 9001, file: "WHITE.png", x: 0, y: 0, flags: 1); i.alpha = 0; i.alphaImplicit = false; return i }()
            if to > 0 || scene.images[9001] != nil {
                im.flags = 1; scene.images[9001] = im
                let n = gameFrames(Int(a(0)))
                if n <= 0 || effectsInstant { scene.images[9001]?.alpha = to; if to <= 0 { scene.images[9001] = nil } }
                else { startTween(.imageAlpha(9001), to: to, frames: n, removeAtEnd: to <= 0) }
                if a(4) != 0 { beginWait(imageEffectsDone(9001), &r) }
            }
            return r
        case 0xfe:
            // tunggu efek sprite `(layer | −1, 0)` selesai [V `FUN_00545e50`: `DAT_00829624 = 0x200`]
            var r = ScriptHostResult(); stats.calls += 1; stats.byFunction[f, default: 0] += 1
            if a(1) == 0 { beginWait(spriteEffectsDone(Int(a(0))), &r) }
            return r
        case 0x132:
            // putar objek gambar 3D `(id, waktu | mode, yaw°, pitch°, antre, tunggu)` (180 = cermin) [V `FUN_00589f10`: sudut × 0x10000 / 360; sampel `(101,0,180,0,…)`, `(104,0,0,180,…)`, `(100,25,-45,0,1,0)`]
            let id = arg(args, 0), t = arg(args, 1)
            var r = ScriptHostResult(); stats.calls += 1; stats.byFunction[f, default: 0] += 1
            if scene.images[id] != nil {
                let n = gameFrames(t & 0xffff), mode = t & 0xffff_0000, q = arg(args, 4) != 0
                if (n <= 0 && !(q && tweens.contains { $0.target.imageLayer == id })) || effectsInstant { scene.images[id]?.yaw = Double(arg(args, 2)); scene.images[id]?.pitch = Double(arg(args, 3)) }
                else {
                    startTween(.imageYaw(id), to: Double(arg(args, 2)), frames: n, easeIn: mode == 0x10000, easeOut: mode == 0x20000, queued: q)
                    startTween(.imagePitch(id), to: Double(arg(args, 3)), frames: n, easeIn: mode == 0x10000, easeOut: mode == 0x20000, queued: q)
                }
                if arg(args, 5) != 0 { beginWait(imageEffectsDone(id), &r) }
            }
            return r
        case 0x135:
            // getar objek gambar `(id, waktu, arah, amplitudo, periode, antre, tunggu)` — padanan `0x5b` Majikoi 1 (yang berurutan waktu, layer, …) [D: bentuk argumen cocok `FUN_00589a20`]
            return callCore(function: 0x5b, args: [a(1), a(0), a(2), a(3), a(4), a(5), a(6)], flags: [0, 0, 0, 0, 0, 0, 0], interpreter: vm)
        case 0x17f: return callCore(function: 0x182, args: [a(0), a(1)], flags: [0, 0], interpreter: vm)         // hentikan BGM `(fade, tunggu)` — dipanggil sebelum tiap `0x17e` [D]
        case 0x17d:
            // putar BGM varian 5 argumen `(lagu, fade, ?, volume, ?)` (judul: `0x17d(55, 100, 0, 100, 0)`); mencatat lagu sudah didengar (`DAT_0083a610`) [V `FUN_00511980`]
            return callCore(function: 0x180, args: [a(0), a(1), a(3), 0, 0, 100, 0], flags: [0, 0, 0, 0, 0, 0, 0], interpreter: vm)
        case 0x115, 0x116:
            // posisi sprite sekarang `(layer)`: 0x115 = offset x, 0x116 = offset y — dipakai skrip sebelum `0xe9` (lompat kecil: y + 10 lalu kembali) [D dari pola `0x115(33)` lalu `0xe9(33, …, x, y + 10)`]
            var r = ScriptHostResult(); let sp = scene.sprites[Int(a(0))]
            r.value = Int32(f == 0x115 ? (sp?.offsetX ?? 0) : (sp?.offsetY ?? 0)); stats.calls += 1; stats.byFunction[f, default: 0] += 1
            return r
        case 0xf3: return callCore(function: 0x131, args: args, flags: flags, interpreter: vm)                 // getar sprite `(layer, durasi, arah, amplitudo, periode, antre, tunggu)` — bentuk sama dengan `0x131` [D]
        case 0x18c:
            // hentikan SE `(kanal | −1, fade, tunggu)` [D]
            if a(0) < 0 { audio.stopSE(); for c in 0..<8 { audio.stopSEChannel(c) } } else { audio.stopSEChannel(Int(a(0))) }
        case 0x180: return callCore(function: 0x182, args: [a(0), a(1)], flags: [0, 0], interpreter: vm)        // hentikan BGM: (fade, tunggu)
        case 0x18b:
            // efek suara `(kanal, "SE_263", …, volume, …)`: nama berkas = nama + ".ogg"
            if let id = str(vm, args, flags, 1) {
                let file = assets.has(id + ".ogg") ? id + ".ogg" : id.lowercased() + ".ogg"
                if !assets.has(file) { stats.missingAssets += 1 }
                let g = AudioMix.gain(masterConfig: masterVolume, v: AudioMix.seTerm(volumePercent: arg(args, 6) == 0 ? 100 : arg(args, 6), cfg: seVolume))
                if a(0) >= 0 { audio.playSEChannel(Int(a(0)), name: file, volume: Float(g)) { [assets] in assets.data(file) } }
                else { audio.playSE(name: file, volume: Float(g)) { [assets] in assets.data(file) } }
            }
        case 0x189:
            // efek suara tanpa kanal `("SE_059", fade, ulang, volume, tunggu)` [V `FUN_0056ebc0`: objek suara `FUN_0054e480(kanal −1, …)`, a4 ≠ 0 → tunggu `0x400`]; dipakai badan fungsi pengguna (layar Future Selection)
            if let id = str(vm, args, flags, 0) {
                let file = assets.has(id) ? id : (assets.has(id + ".ogg") ? id + ".ogg" : id.lowercased() + ".ogg")
                if !assets.has(file) { stats.missingAssets += 1 }
                let g = AudioMix.gain(masterConfig: masterVolume, v: AudioMix.seTerm(volumePercent: arg(args, 3) == 0 ? 100 : arg(args, 3), cfg: seVolume))
                audio.playSE(name: file, volume: Float(g)) { [assets] in assets.data(file) }
            }
        case 0x1a4:
            // putar suara karakter bernama `(nama)` — `system.bin` merakit nama dari tanggal (`"S000_Z6_" + MMDD + ".ogg"`, `"S0"+n+"_Z1_000"+k+".ogg"`) lalu memanggil ini: suara logo Minato Soft, dua kalimat
            // peringatan 18+, suara judul. Rekaman asli (25 Okt 2026): suara peringatan pertama = `s001_z6_1025.ogg` (cocok 0,991 dengan gelombang rekaman) [V]. Sebelumnya dianggap pembuka adegan dan dilewati (intro bisu).
            if let id = str(vm, args, flags, 0), !id.isEmpty {
                let file = assets.has(id) ? id : (assets.has(id + ".ogg") ? id + ".ogg" : id.lowercased() + (id.lowercased().hasSuffix(".ogg") ? "" : ".ogg"))
                if assets.has(file) {
                    audio.setVoiceGain(Float(AudioMix.gain(masterConfig: masterVolume, v: AudioMix.voiceTerm(cfg: voiceVolume))))
                    audio.playVoice(name: file) { [assets] in assets.data(file) }
                    voiceEndFrame = frameCount + voiceFrames(file); voiceDuckUntil = voiceEndFrame
                } else { stats.missingAssets += 1 }
            }
        case 0x1a5:
            // hentikan suara karakter yang sedang berbunyi [D: dipanggil tanpa argumen di sekitar `0x1a4`]
            audio.stopVoice(); voiceEndFrame = 0; voiceDuckUntil = 0
        case 0x1a6:
            // tunggu suara `0x1a4` selesai (status tunggu `0x1000000` di exe; tadinya diduga menunggu pemuatan latar) [D]
            var r = ScriptHostResult()
            if frameCount < voiceEndFrame { beginWait({ [unowned self] in self.frameCount >= self.voiceEndFrame }, &r) }
            stats.calls += 1; stats.byFunction[f, default: 0] += 1
            return r
        case 0x190:
            // hentikan suara bernama `(nama | −1)`; −1 = semua SE tanpa kanal [V `FUN_0056ec50` → `FUN_0054dd90`: hancurkan objek suara berkanal < 0]
            if a(0) < 0 { audio.stopSE() }
        default: stats.unsupported[f, default: 0] += 1
        }
        stats.calls += 1; stats.byFunction[f, default: 0] += 1
        return ScriptHostResult()
    }
}

extension PlayerEngine {
    /// Berkas gambar untuk argumen `i`: nama (dengan/tanpa `.png`) atau indeks `visual.dat`; nil bila bukan berkas yang ada.
    /// Film `.nmv` (judul tanggal, garis fokus, efek): objek baru mulai TRANSPARAN (skrip menaikkan sendiri lewat `0x13e`, mis. `0x13e(100, 0, 3, 100)` sesudah `0x127`) dan jam film dimulai sekarang [D dari pola skrip].
    /// Latar/CG yang tampil dicatat di tabel flag 0x162 (indeks `visual.dat`) untuk mode CG dan Replay [D: padanan `0xae` Majikoi 1].
    func markVisualSeen(_ file: String) {
        guard let i = assets.visualIndex(forFile: file), flagTables[0x162]?[Int32(i)] ?? 0 == 0 else { return }
        flagTables[0x162, default: [:]][Int32(i)] = 1
    }

    func startFilmIfNeeded(_ im: inout ImageState) {
        guard filmSize(im.file) != nil else { return }
        im.alpha = 0; im.alphaImplicit = false; im.animStart = frameCount
    }

    func filmSize(_ file: String) -> (width: Int, height: Int)? {
        guard file.lowercased().hasSuffix(".nmv"), let f = assets.nmv(file) else { return nil }
        return (f.width, f.height)
    }

    func sImageFile(_ args: [Int32], _ flags: [Int32], _ vm: ScriptInterpreter, _ i: Int) -> String? {
        guard i < args.count else { return nil }
        if i < flags.count, flags[i] == 1 {
            guard let nm = vm.string(handle: args[i]), !nm.isEmpty else { return nil }
            let found = [nm, nm + ".png"].first { assets.has($0) }
            if found == nil { sMissing[nm, default: 0] += 1 }
            return found
        }
        return assets.resolver.background(Int(args[i])).map { $0.entry.file }
    }

    /// Fungsi string S (`FUN_0056b1c0`/`b2a0`/`b330`/`b3a0`/`b450`), satuan = karakter (exe memperlakukan byte pemimpin DBCS sebagai satu karakter) [K]:
    /// `0x1ab(s, t)` = indeks karakter `t` pertama di `s`, −1 bila tidak ada [V]; `0x1ac(s)` = panjang; `0x1aa(s, pos, len)` = potongan; `0x1a9(s, pos, len)` = `s` tanpa potongan itu;
    /// `0x1a8(s, t, pos)` = sisip `t` di `pos` [D untuk 0x1a8/0x1a9]. Hasil string = handle dinamis milik interpreter.
    func stringFunction(_ f: Int, _ args: [Int32], _ flags: [Int32], _ vm: ScriptInterpreter) -> ScriptHostResult {
        stats.calls += 1; stats.byFunction[f, default: 0] += 1
        func text(_ i: Int) -> String { i < args.count ? (vm.string(handle: args[i]) ?? "") : "" }
        let s = Array(text(0)), n = arg(args, 2)
        var r = ScriptHostResult()
        func clamp(_ v: Int) -> Int { min(max(v, 0), s.count) }
        switch f {
        case 0x1ab:
            let t = Array(text(1))
            // pembersihan nama pembicara: skrip memanggil `0x1ab(nama, "@")` tepat sebelum `0x5d` (nama kosong = narasi) [D]
            if t == ["@"] { sSpeaker = String(s) }
            if t.isEmpty { r.value = 0 } else if s.count < t.count { r.value = -1 } else {
                r.value = -1
                for i in 0...(s.count - t.count) where Array(s[i..<(i + t.count)]) == t { r.value = Int32(i); break }
            }
        case 0x1ac: r.value = Int32(s.count)
        case 0x1aa:
            let p = clamp(arg(args, 1)); r.value = vm.newString(String(s[p..<clamp(p + max(0, n))]))
        case 0x1a9:
            let p = clamp(arg(args, 1)), out = String(s[0..<p] + s[clamp(p + max(0, n))...]); r.value = vm.newString(out)
            if String(s) == sSpeaker { sSpeaker = out }       // nama "燕@Girl" → `0x1a9(nama, 0, 2)` → "Girl": nama yang tampil = bagian sesudah '@' [V banding video]
        default:   // 0x1a8
            let t = Array(text(1)), p = clamp(n); r.value = vm.newString(String(s[0..<p] + t + s[p...]))
        }
        return r
    }
}
