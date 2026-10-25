import Foundation

// Efek berwaktu (fase 8; docs/script-format.md §15). Satuan waktu game: argumen waktu `t` → frame = `t == 1 ? 1 : (t & 0xffff) * 3 / 5`
// (rumus yang sama di `FUN_0044f570` (0xf), `FUN_00448940` (0x64), `FUN_0044cc30` (0x131) dan semua transisi) → `t` dalam 1/100 detik bila game 60 fps
// (60 fps: dugaan; rumus ×3/5: terverifikasi).

/// Waktu argumen script → jumlah frame (game).
public func gameFrames(_ t: Int) -> Int { t == 1 ? 1 : ((t & 0xffff) * 3) / 5 }

public enum TweenTarget: Hashable {
    case imageAlpha(Int), imageX(Int), imageY(Int)
    case spriteAlpha(Int), spriteX(Int), spriteY(Int)
    /// `SceneState.overlayAlpha` (penutup hitam/putih saat adegan "tersembunyi")
    case overlay
    /// `SceneState.crossAlpha` (bagian adegan lama yang masih terlihat saat transisi masuk)
    case crossfade
    /// `BackgroundState.brightness` (`0xb2`) dan `BackgroundState.whiten` (`0xf2`)
    case bgBrightness, bgWhite
    /// Zoom latar (`0xb0`)
    case bgScaleX, bgScaleY
    /// Fade BGM 0…1 (counter `+0x120` CBGM: fade masuk/keluar) dan volume BGM % (counter `+0x104`, `0x184`)
    case bgmFade, bgmVolume
    /// Gerak masuk/keluar/tukar layer sprite (`SpriteState.slideDX/DY`, piksel logis; §22)
    case spriteSlideX(Int), spriteSlideY(Int)
    /// Rotasi sprite (derajat): `0x12b` roll, `0x12e` yaw (a2) dan pitch (a3)
    case spriteRoll(Int), spriteYaw(Int), spritePitch(Int)
    /// Majikoi S `0xeb`: skala sprite (persen) bertahap.
    case spriteScale(Int)
    /// Majikoi S `0xfb`: peregangan horizontal tambahan sprite bayangan (1 = tanpa).
    case spriteStretchX(Int)
    /// Crossfade gambar sprite lama → baru saat `showSprite` mengganti gambar di layer yang sudah terisi (`FUN_00422440`: penghitung 0x100 → 0 selama durasi fade sprite; `SpriteState.crossAlpha`).
    case spriteCross(Int)
    /// Skala (1 = 100%) dan rotasi layer gambar: `0x53`, `0x55`, `0x58`
    case imageScaleX(Int), imageScaleY(Int), imageRoll(Int), imageYaw(Int), imagePitch(Int)
    /// Jam gerakan animasi `.spm` (`0x45` berkas `EF_*` multi-bingkai): `ImageState.animTicks` 0 → total tik; gambar dihapus saat selesai.
    case imageAnim(Int)
    /// Jenis efek `0x64` selain alfa (kind a2): `imageWhite` = mode 0x20 (kind 2: kilat putih lalu kembali normal; `ImageState.whiten`); `imageFx` = jenis lain (kind 0/1/4/5/6,
    /// tak tergambar; hanya menjaga waktu dan antrean seperti tween di exe) [V `Func_64_ImageAlphaTween`: kind → mode {0, 0x10, 0x20, 0x80, 0x100, 0x200, 0x100000}].
    case imageWhite(Int), imageFx(Int)
    /// Efek tingkat adegan (`0xff` zoom, `0x105` geser, `0x101` putar yaw/pitch, `0xf6`/`0xf8`/`0xfc` gelombang/riak) [V struktur exe, D tampilan]: `SceneState.view`.
    case viewScaleX, viewScaleY, viewPanX, viewPanY, viewYaw, viewPitch, viewWaveX, viewWaveY
    /// Gelombang/riak per objek (`0x134` sprite, `0x5c` gambar): `SpriteState.wave` / `ImageState.wave` (amplitudo x dan y).
    case spriteWaveX(Int), spriteWaveY(Int), imageWaveX(Int), imageWaveY(Int)

    /// Kelompok antrean (Majikoi S): tween sumbu X/Y satu jenis gerak (geser, skala, …) berbagi antrean; jenis gerak berbeda pada objek yang sama berjalan serentak.
    public var queueGroup: String {
        let n = String(describing: self).prefix { $0 != "(" }
        return n.hasSuffix("X") || n.hasSuffix("Y") ? String(n.dropLast()) : String(n)
    }

    /// Layer sprite yang dituju tween ini (nil bila bukan target sprite).
    public var spriteLayer: Int? {
        switch self {
        case .spriteAlpha(let l), .spriteX(let l), .spriteY(let l), .spriteSlideX(let l), .spriteSlideY(let l), .spriteRoll(let l), .spriteYaw(let l), .spritePitch(let l), .spriteScale(let l), .spriteStretchX(let l), .spriteCross(let l), .spriteWaveX(let l), .spriteWaveY(let l): return l
        default: return nil
        }
    }
    /// Target yang sama untuk sprite yang berpindah saat layer `a` dan `b` ditukar (`0x123`): gerak/efek menempel pada OBJEK sprite (exe: `FUN_0044e5d0` menukar penunjuk objek), bukan nomor layer.
    public func swappingSpriteLayers(_ a: Int, _ b: Int) -> TweenTarget {
        func m(_ l: Int) -> Int { l == a ? b : (l == b ? a : l) }
        switch self {
        case .spriteAlpha(let l): return .spriteAlpha(m(l))
        case .spriteX(let l): return .spriteX(m(l))
        case .spriteY(let l): return .spriteY(m(l))
        case .spriteSlideX(let l): return .spriteSlideX(m(l))
        case .spriteSlideY(let l): return .spriteSlideY(m(l))
        case .spriteRoll(let l): return .spriteRoll(m(l))
        case .spriteScale(let l): return .spriteScale(m(l))
        case .spriteYaw(let l): return .spriteYaw(m(l))
        case .spritePitch(let l): return .spritePitch(m(l))
        case .spriteCross(let l): return .spriteCross(m(l))
        case .spriteWaveX(let l): return .spriteWaveX(m(l))
        case .spriteWaveY(let l): return .spriteWaveY(m(l))
        default: return self
        }
    }
    /// Target yang sama tetapi untuk kunci sprite lain (`l` → `k`): dipakai memindahkan sprite yang sedang keluar ke kunci bayangan.
    public func replacingSpriteLayer(_ l: Int, with k: Int) -> TweenTarget {
        guard spriteLayer == l else { return self }
        switch self {
        case .spriteAlpha: return .spriteAlpha(k)
        case .spriteX: return .spriteX(k)
        case .spriteY: return .spriteY(k)
        case .spriteSlideX: return .spriteSlideX(k)
        case .spriteSlideY: return .spriteSlideY(k)
        case .spriteRoll: return .spriteRoll(k)
        case .spriteScale: return .spriteScale(k)
        case .spriteStretchX: return .spriteStretchX(k)
        case .spriteYaw: return .spriteYaw(k)
        case .spritePitch: return .spritePitch(k)
        case .spriteCross: return .spriteCross(k)
        case .spriteWaveX: return .spriteWaveX(k)
        case .spriteWaveY: return .spriteWaveY(k)
        default: return self
        }
    }
    /// Layer gambar yang dituju tween ini (nil bila bukan target gambar).
    public var imageLayer: Int? {
        switch self {
        case .imageAlpha(let l), .imageX(let l), .imageY(let l), .imageScaleX(let l), .imageScaleY(let l), .imageRoll(let l), .imageYaw(let l), .imagePitch(let l), .imageAnim(let l), .imageWhite(let l), .imageFx(let l), .imageWaveX(let l), .imageWaveY(let l): return l
        default: return nil
        }
    }
}

public struct Tween: Equatable {
    public var target: TweenTarget
    public var from: Double, to: Double
    public var start: Int, duration: Int
    /// Mode `a1 & 0xffff0000 == 0x10000` (`FUN_00476340`, `CActionObject_StartAlphaTween` 0x478530): `CCounter` mode 1, posisi tiap frame += ++langkah, total n(n+1)/2 → percepatan; progres tepat
    /// k(k+1)/(n(n+1)) (dulu dihampiri p²).
    public var easeIn = false
    /// Mode `0x20000` (`FUN_00436410`): `CCounter` mode 2, langkah awal n lalu berkurang 1 tiap frame → perlambatan; progres tepat k(2n−k+1)/(n(n+1)). Dulu mode ini dibaca linear.
    public var easeOut = false
    /// Sprite dihapus bila tween selesai (fade keluar `0x122`).
    public var removeAtEnd = false
    /// Tween dalam antrean (`queue` ≠ 0): nilai awal diambil saat tween mulai berjalan, bukan saat dibuat.
    public var lazyFrom = false
    /// Dibuat lewat antrean objek (`a4 ≠ 0`): tween antrean berikutnya menunggu tween ini (`FUN_004792a0` → `FUN_0047a180`).
    public var chained = false
    /// Nomor panggilan fungsi yang membuat tween ini (tween dari satu panggilan — sumbu X dan Y — tidak saling menunggu dalam antrean).
    public var serial = -1
    public func progress(at frame: Int) -> Double { min(1, max(0, Double(frame - start) / Double(max(duration, 1)))) }
    public func value(at frame: Int) -> Double {
        var p = progress(at: frame)
        if easeIn || easeOut {
            let n = Double(max(duration, 1)), k = min(n, max(0, Double(frame - start)))
            p = easeIn ? k * (k + 1) / (n * (n + 1)) : k * (2 * n - k + 1) / (n * (n + 1))
        }
        return from + (to - from) * p
    }
    public func finished(at frame: Int) -> Bool { frame - start >= duration }
}

/// Getar objek (`0x131`, `FUN_00477b90` + `FUN_00472470`): penghitung amplitudo dari `start` ke `target` selama `duration` frame (a1 > 0: amplitudo `a3` meluruh ke 0;
/// a1 = 0: amplitudo tetap `a3`); setiap `period` frame (a4) dipilih arah baru: bendera `a2` & {0x4 → 0°, 0x10 → 90°, 0x2 → 180°, 0x8 → 270°, kombinasi → diagonal};
/// tanpa bit arah → sudut acak `rand & 0x7fff` (satuan 1/65536 putaran), bergantian dengan sisi berlawanan (+0x8000). [V] struktur dari kode;
/// [D] bentuk gelombang halus antar titik, sumbu x = cos / y = sin, amplitudo dalam piksel logis.
public struct ShakeState: Equatable {
    public var flags: Int
    public var start: Double, target: Double
    public var duration: Int
    public var elapsed = 0
    public var period: Int
    public var countdown = 0
    public var prev = (x: 0.0, y: 0.0), next = (x: 0.0, y: 0.0)
    public var flip = false
    public var offset = (x: 0.0, y: 0.0)

    public static func == (a: ShakeState, b: ShakeState) -> Bool {
        a.flags == b.flags && a.start == b.start && a.target == b.target && a.duration == b.duration && a.elapsed == b.elapsed && a.period == b.period
            && a.countdown == b.countdown && a.offset == b.offset && a.flip == b.flip
    }

    public init(flags: Int, amplitude: Double, durationFrames: Int, periodFrames: Int) {
        self.flags = flags
        period = max(1, periodFrames)
        if durationFrames > 0 { start = amplitude; target = 0; duration = durationFrames } else { start = 0; target = amplitude; duration = 1 }
    }

    public var amplitude: Double {
        let p = min(1, Double(elapsed) / Double(max(duration, 1)))
        return start + (target - start) * p
    }
    /// Meluruh: berakhir setelah `duration`; tetap (a1 = 0): tidak berakhir.
    public var isDecaying: Bool { target == 0 && start > 0 }
    public var finished: Bool { isDecaying && elapsed >= duration }

    /// Arah dasar dalam satuan 1/65536 putaran untuk bendera arah; nil = acak.
    static func fixedAngle(_ f: Int) -> Int? {
        if f & 0x14 == 0x14 { return 0x2000 }
        if f & 0x12 == 0x12 { return 0x6000 }
        if f & 0x0a == 0x0a { return 0xa000 }
        if f & 0x0c == 0x0c { return 0xe000 }
        if f & 0x04 != 0 { return 0 }
        if f & 0x10 != 0 { return 0x4000 }
        if f & 0x02 != 0 { return 0x8000 }
        if f & 0x08 != 0 { return 0xc000 }
        return nil
    }

    /// Satu frame. `random` dipakai hanya bila arah acak.
    public mutating func step(random: (Int) -> Int) {
        elapsed += 1
        countdown -= 1
        if countdown < 1 {
            var angle = ShakeState.fixedAngle(flags) ?? (random(0x8000))
            if flip { angle = (angle + 0x8000) & 0xffff }
            flip.toggle()
            let rad = Double(angle) / 65536 * 2 * .pi
            prev = next
            next = (cos(rad), sin(rad))
            countdown = period
        }
        // interpolasi halus (kosinus) dari titik lama ke titik baru sepanjang satu periode
        let u = 1 - Double(countdown) / Double(period)
        let w = (1 - cos(u * .pi)) / 2
        let a = amplitude
        offset = (a * (prev.x + (next.x - prev.x) * w), a * (prev.y + (next.y - prev.y) * w))
    }
}

/// Jenis transisi adegan (dari penulis `DAT_006311b8`/`DAT_00632160` di tiap handler; `nowaitIndex` = indeks argumen bool "jangan tunggu").
public enum TransitionKind: Equatable {
    /// Adegan ditampilkan (`[0x6311b8] ← 0`).
    case enter
    /// Adegan disembunyikan (`[0x6311b8] ← 1`) di balik warna isi `[0x632160]`: 0 = hitam, 0xffffff = putih.
    case exit(white: Bool)
}

public enum TransitionTable {
    /// id fungsi → (jenis, indeks argumen bool "tanpa tunggu"). Waktu = argumen a0. Terverifikasi dari disassembly handler (`0x4444c0`…`0x445470`, `0x443240`…`0x443c00`):
    /// pola penulisan bendera dan warna; arti indeks bool dari dispatcher `0x43d620`. Jenis efek (wipe/mosaik/…) tidak ditiru: semuanya fade.
    public static let table: [Int: (kind: TransitionKind, nowait: Int)] = {
        var t: [Int: (TransitionKind, Int)] = [:]
        // (id, jenis) menurut pemindaian exe: in = tidak menulis warna; out hitam/putih = menulis 0 / 0xffffff
        let outBlack: Set<Int> = [0xbb, 0xc2, 0xc9, 0xd0, 0xd7, 0xe1, 0xe3, 0xe8, 0xea, 0xec]
        let outWhite: Set<Int> = [0xbd, 0xbf, 0xc4, 0xc6, 0xcb, 0xcd, 0xd2, 0xd4, 0xd9, 0xdb, 0xde, 0xe5, 0xee]
        func nowait(_ id: Int) -> Int {
            switch id {
            case 0xba...0xc0: return 1
            case 0xc1...0xc6: return 5
            case 0xc7: return 9
            case 0xc8...0xcd: return 6
            case 0xce: return 11
            case 0xcf...0xd5: return 1
            case 0xd6...0xdb: return 2
            case 0xdc: return 3
            case 0xdd, 0xde: return 2
            case 0xdf: return 3
            case 0xe0, 0xe1: return 1
            case 0xe2...0xea: return 2
            case 0xeb...0xef: return 3
            case 0xf1, 0xf2: return 2
            case 0xf3, 0xf4, 0xf5: return 4
            default: return 1
            }
        }
        for id in list { t[id] = (outBlack.contains(id) ? .exit(white: false) : outWhite.contains(id) ? .exit(white: true) : .enter, nowait(id)) }
        return t
    }()
    /// Id masuk yang dimulai dari putih (mode 1/4 `CFade`/`CMosaicFade`/`CScrollFade`/`CRuleFade`): penutup putih, bukan hitam.
    static let enterFromWhite: Set<Int> = [0xbc, 0xbe, 0xc3, 0xc5, 0xca, 0xcc, 0xd1, 0xd3, 0xd8, 0xda, 0xe4, 0xe9, 0xed]
    /// `0xf1…0xf6` BUKAN transisi: efek objek latar/layar (`f1` gelap, `f2` memutih, `f3/f4` tint, `f5` getar layar, `f6` ?; §40) — sebelumnya salah dimasukkan ke sini.
    static let list: [Int] = Array(0xba...0xef)
}


/// Gaya transisi adegan (fase 9 #3; docs/script-format.md §25). Kelas objek transisi di exe (vtable): `0xc0…` CCrossFade, `0xd6/0xd7` CScrollFade, `0xe0/0xe1` CCurtainFade,
/// `0xe2…0xe5` CRuleFade (`Rule%02d.fil` = peta 8-bit 800×600), `0xeb…0xef` CWaveFade (§30). Bentuk visual [D], struktur dan pemetaan kelas [V].
public enum TransitionStyle: Equatable, Codable {
    case fade
    /// Peta aturan nomor `index` (0-based; berkas `Rule(index+1).fil`).
    case rule(Int)
    case curtain
    /// Arah 0…8 (tabel `dx, dy`: `CScrollFade` ctor).
    case scroll(Int)
    /// `0xeb…0xef` = `CWaveFade` (`FUN_00498830`, vtable `0x557054`): adegan didistorsi gelombang sinus per piksel dan dipudarkan; `amp`/`freq` 0…9 = `+0x100`/`+0x104` (geser bit amplitudo dan frekuensi). §30
    case wave(amp: Int, freq: Int)
    /// `0xcf…0xd2` = `CMosaicFade` (`FUN_00496300`, draw `FUN_00496690`), mode 0 masuk · 1 masuk-putih · 2 keluar-hitam · 3 keluar-putih: adegan dipikselkan (blok 1 + 64·cakupan px) sambil menggelap/memutih [V kode, klip asli CALL 641]. §31
    case mosaic(mode: Int)
    /// `0xdc` = `CScrollCrossFade` (`FUN_00497060`, draw `FUN_00497330`): adegan lama bergeser keluar ke arah `exit` sambil menggelap, adegan baru bergeser masuk dari arah `enter` sambil memudar masuk (a1 = masuk, a2 = keluar, tabel arah `CScrollFade`). §31
    case scrollCross(enter: Int, exit: Int)
    /// `0xe7…0xea` = `CTurnFade` (`FUN_00497cb0`, draw `FUN_00497f70`): adegan diputar seperti kartu terhadap sumbu tegak (`axis` 0, yaw) atau datar (`axis` 1, pitch) hingga 90° (tepi) sambil menggelap/memutih; arah = a1 (genap: yaw, ganjil: pitch). §34
    case turn(axis: Int)

    /// Kelas yang memakai adegan LAMA (silang); sisanya (aturan, tirai, gulir, mosaik, gelombang) menutup dengan hitam/putih dan menampakkan adegan BARU saja [V klip asli: tirai CALL 769, aturan CALL 419, gulir CALL 671].
    public var usesOldScene: Bool {
        switch self { case .fade, .scrollCross: return true; default: return false }
    }

    /// Gaya menurut id fungsi transisi dan argumennya (a1 = nomor aturan / arah).
    public static func style(for id: Int, args: [Int32]) -> TransitionStyle {
        let a1 = args.count > 1 ? Int(args[1]) : 0
        switch id {
        case 0xd6...0xdb, 0xdd, 0xde: return (1...8).contains(a1) ? .scroll(a1) : .fade      // `CScrollFade` mode 0…7 (d6 masuk, d7 keluar-hitam, d8…)
        case 0xdc:
            let a2 = args.count > 2 ? Int(args[2]) : 0
            return (1...8).contains(a1) && (1...8).contains(a2) ? .scrollCross(enter: a1, exit: a2) : .fade
        case 0xe7...0xea: return .turn(axis: a1 % 2 == 0 ? 0 : 1)
        case 0xcf: return .mosaic(mode: 0)
        case 0xd0: return .mosaic(mode: 2)
        case 0xd1: return .mosaic(mode: 1)
        case 0xd2: return .mosaic(mode: 3)
        case 0xe0, 0xe1: return .curtain
        case 0xe2, 0xe3, 0xe4, 0xe5: return .rule(max(0, a1))
        case 0xeb...0xef: return .wave(amp: min(9, max(0, a1)), freq: min(9, max(0, args.count > 2 ? Int(args[2]) : 0)))
        default: return .fade
        }
    }

    /// Arah gulir (dx, dy) menurut `CScrollFade` ctor (`0x497520`): 1 (1,0) · 2 (1,1) · 3 (0,1) · 4 (−1,1) · 5 (−1,0) · 6 (−1,−1) · 7 (0,−1) · 8 (1,−1). [V]
    public static func scrollVector(_ d: Int) -> (dx: Double, dy: Double) {
        switch d {
        case 1: return (1, 0)
        case 2: return (1, 1)
        case 3: return (0, 1)
        case 4: return (-1, 1)
        case 5: return (-1, 0)
        case 6: return (-1, -1)
        case 7: return (0, -1)
        case 8: return (1, -1)
        default: return (0, 0)
        }
    }
}

/// Cakupan penutup (adegan lama atau hitam) per piksel untuk kemajuan `q` ∈ 0…1 (0 = tidak menutup, 1 = menutup penuh). Murni dan dapat diuji.
public enum TransitionMask {
    public static let ruleSoftness = 64.0      // lebar tepi lunak dalam satuan nilai peta (0…255): DUGAAN

    /// Nilai petak `CurtainFade.bmp` (20×20, gradien horizontal: 255 di kolom 0 turun ±13 per piksel sampai ±8 di kolom 19; diperiksa terhadap berkasnya di tes) sebagai 0…1.
    public static func curtainTile(_ t: Int) -> Double { max(0, min(255, 255 - 13 * Double(t))) / 255 }

    /// Tirai (`CCurtainFade`, draw `FUN_004955a0`) [V dari kode, klip asli CALL 769]: strip 20 px; tiap strip punya nilai `v` (`P − x_strip` saat menutup, `256 − (P − x_strip)` saat membuka; `P` = `q`·(W + 256) dengan `q` = kemajuan 0…1
    /// dalam arah itu) dan **penutup hitam** (adegan lama tidak ikut): `v ≤ 0` terbuka; `v ≥ 256` hitam penuh; `0 < v ≤ 128` petak × (v/128) (mode `0x200`, alfa `2v`);
    /// `128 < v < 256` petak dicerahkan (mode `0x20` dengan nilai `2v − 256`, DUGAAN: tambah, jepit) pada alfa penuh.
    /// `q` di sini = cakupan: menutup (`reveal` false) P naik dari 0; membuka (`reveal` true) cakupan 1 → 0, jadi strip kiri terbuka lebih dulu.
    public static func curtain(x: Int, q: Double, width: Int = 800, reveal: Bool = false) -> Double {
        let cover = min(1, max(0, q))
        let P = (reveal ? 1 - cover : cover) * Double(width + 256)
        let xs = Double((x / 20) * 20)
        let v = reveal ? 256 - (P - xs) : P - xs
        if v <= 0 { return 0 }
        if v >= 256 { return 1 }
        let tile = curtainTile(x % 20)
        return v <= 128 ? tile * (v / 128) : min(1, tile + (2 * v - 256) / 256)
    }

    /// Peta aturan: piksel dengan nilai kecil tertutup lebih dulu; tepi lunak `ruleSoftness` [D].
    public static func rule(value: UInt8, q: Double) -> Double {
        min(1, max(0, (q * (256 + ruleSoftness) - Double(value)) / ruleSoftness))
    }
}
