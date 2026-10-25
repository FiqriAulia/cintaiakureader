import Foundation
import CoreGraphics
import CintaiAkuReader

// MARK: - Keadaan adegan

/// Latar `0xae`. `overlay` = berkas kedua di `visual.dat` kolom 9 (kosong bila tidak ada), digambar di (`overlayX`, `overlayY`) = kolom 10 dan 11 sebagai
/// sudut kiri-atas (dugaan-kuat: 578/578 overlay masuk di dalam latar bila dibaca begitu, hanya 198/578 bila dibaca sebagai pusat; docs/script-format.md §13.5).
public struct BackgroundState: Equatable, Codable {
    public var index: Int; public var file: String; public var overlay: String
    public var overlayX = 0, overlayY = 0
    /// Kecerahan latar 0…1 (`0xb2`: tween ke `a1·256/100` pada objek latar `[0x64110c]` dengan mode gambar `0x10` = dest = src × nilai/256; `0xae` mengembalikan ke 0x100). §20.
    public var brightness = 1.0
    /// Pemutihan latar 0…1 (`0xf2`: mode gambar `0x20` = dest = src + (255 − src)·nilai/256 pada objek latar; `0xae` objek baru → 0) [V kode, bentuk visual K].
    public var whiten = 0.0
    /// Zoom latar (`0xb0`: `[0x632294/98] ← a·256/100`, tween skala objek latar) dan titik pusat (`[0x63229c/a0]`, bawaan = tengah layar 400×300); `0xae` mengembalikan ke 1 dan tengah. §25.
    public var scaleX = 1.0, scaleY = 1.0, pivotX = 400.0, pivotY = 300.0
    public init(index: Int, file: String, overlay: String, overlayX: Int = 0, overlayY: Int = 0, brightness: Double = 1) {
        self.index = index; self.file = file; self.overlay = overlay; self.overlayX = overlayX; self.overlayY = overlayY; self.brightness = brightness
    }
    enum CodingKeys: String, CodingKey { case index, file, overlay, overlayX, overlayY, brightness, whiten, scaleX, scaleY, pivotX, pivotY }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        index = try c.decode(Int.self, forKey: .index); file = try c.decode(String.self, forKey: .file); overlay = try c.decode(String.self, forKey: .overlay)
        overlayX = try c.decodeIfPresent(Int.self, forKey: .overlayX) ?? 0; overlayY = try c.decodeIfPresent(Int.self, forKey: .overlayY) ?? 0
        brightness = try c.decodeIfPresent(Double.self, forKey: .brightness) ?? 1; whiten = try c.decodeIfPresent(Double.self, forKey: .whiten) ?? 0
        scaleX = try c.decodeIfPresent(Double.self, forKey: .scaleX) ?? 1; scaleY = try c.decodeIfPresent(Double.self, forKey: .scaleY) ?? 1
        pivotX = try c.decodeIfPresent(Double.self, forKey: .pivotX) ?? 400; pivotY = try c.decodeIfPresent(Double.self, forKey: .pivotY) ?? 300
    }
}
/// Satu baris backlog: pembicara, teks, token suara dan kunci "sudah dibaca" (`skrip#pernyataan`).
/// Satu kejadian "berhenti tanpa alasan yang tampak" (CALL terakhir, status, sisa durasi efek).
public struct StallEvent: Equatable {
    public var callIndex: Int, function: Int, args: [Int32]
    public var status: String, reason: String
    public var remainingFrames: Int?
}

public struct BacklogEntry: Equatable, Codable {
    public var name: String, text: String, voice: String?, key: String
}

/// Salinan adegan lama untuk transisi masuk (kelas supaya tipe nilai tidak rekursif).
public final class SceneSnapshot: Equatable {
    public let scene: SceneState
    public init(_ s: SceneState) { scene = s }
    /// Gambar adegan lama yang sudah dirender (adegan beku selama transisi; dihitung sekali supaya tiap frame murah).
    var rendered: CGImage?
    public static func == (a: SceneSnapshot, b: SceneSnapshot) -> Bool { a === b }
}

public struct SpriteState: Equatable, Codable {
    public var layer: Int, spriteId: Int
    public var png: String?          // nama berkas di Stand.pac; nil bila tidak ditemukan
    public var variant: Int          // kolom 4 stand.dat
    public var positionArg: Int      // p1 (0x120.a2 / 0x121.a5): arah masuk 0..8 (§14.1); tidak memengaruhi posisi akhir
    public var spm: String? = nil    // kolom 3 stand.dat: .spm yang memuat geometri bagian (variant = indeks bagian)
    /// Offset (x, y) di atas `standpos[layer]`: `0x121.a2/a3`; `0x120` selalu 0 (§14.1, terverifikasi dari kode).
    public var offsetX = 0, offsetY = 0
    /// Skala dalam persen: `0x121.a4` (ECX di exe); `0x120` = 100.
    public var scalePercent = 100
    /// Peregangan horizontal tambahan (Majikoi S `0xfb`, sprite bayangan); 1 = tanpa; tidak disimpan.
    public var stretchX = 1.0
    /// Arah masuk (`p1`, 0..8) hanya memengaruhi gerak masuk; posisi akhir tidak bergantung padanya (tanpa animasi di player).
    public var entryDirection = 0
    /// Alfa 0…1 (fade masuk/keluar `0x120`/`0x122`; fase 8) dan offset getar `0x131` (piksel logis).
    public var alpha = 1.0
    public var shakeDX = 0.0, shakeDY = 0.0
    /// Offset gerak masuk/keluar/tukar layer (piksel logis, animasi; selalu 0 saat disimpan) dan rotasi (derajat): `0x12b` roll, `0x12e` yaw/pitch. §22.
    public var slideDX = 0.0, slideDY = 0.0
    public var roll = 0.0, yaw = 0.0, pitch = 0.0
    /// Crossfade penggantian gambar (`showSprite` di layer terisi, `FUN_00422440`): rupa lama dan bobotnya (1 → 0); bobot baru = 1 − `crossAlpha`. Tidak disimpan (hanya selama fade).
    public var crossFrom: SpriteLook? = nil
    public var crossAlpha = 0.0
    /// Gelombang per sprite (`0x134`); tidak disimpan.
    public var wave = WaveFX()
    enum CodingKeys: String, CodingKey {
        case layer, spriteId, png, variant, positionArg, spm, offsetX, offsetY, scalePercent, entryDirection, alpha, shakeDX, shakeDY, roll, yaw, pitch
    }
}
/// Gelombang/riak: bidang digeser mengikuti sinus — baris digeser horizontal sebesar `amplitudeX·sin(2π·(gelombang·y/tinggi) + fase)`, kolom digeser vertikal sebesar `amplitudeY·sin(…)`; fase bergerak
/// `kecepatan` putaran/detik. Dipakai fungsi `0xf6`/`0xf8`/`0xfc`/`0x134`/`0x5c`: naskah memakainya untuk fatamorgana panas ("wavered like in a heat haze", musim panas terik), telinga berdenging,
/// pusing dan hilang fokus [V struktur exe, D bentuk gelombang dan arti parameter]. Efek ini tidak disimpan.
public struct WaveFX: Equatable {
    public var amplitudeX = 0.0, amplitudeY = 0.0, waves = 8, speed = 1.0
    public var isActive: Bool { amplitudeX > 0.05 || amplitudeY > 0.05 }
    public init() {}
}
/// Efek tingkat adegan: zoom (`0xff`), geser (`0x105`), putar yaw/pitch (`0x101`), gaung (`0xf6`/`0xf8`/`0xfc`); mengenai latar, gambar dan sprite, bukan jendela pesan [D lingkup].
public struct ViewFX: Equatable {
    public var scaleX = 1.0, scaleY = 1.0, pivotX = 400.0, pivotY = 300.0, panX = 0.0, panY = 0.0, yaw = 0.0, pitch = 0.0
    public var wave = WaveFX()
    public var isActive: Bool { scaleX != 1 || scaleY != 1 || panX != 0 || panY != 0 || yaw != 0 || pitch != 0 || wave.isActive }
    public init() {}
}

/// Rupa gambar sprite (berkas, bagian, `.spm`) — yang berubah saat `showSprite` mengganti gambar di layer terisi.
public struct SpriteLook: Equatable {
    public var png: String?, variant: Int, spm: String?
    public init(png: String?, variant: Int, spm: String?) { self.png = png; self.variant = variant; self.spm = spm }
}
extension SpriteState {
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        layer = try c.decode(Int.self, forKey: .layer); spriteId = try c.decode(Int.self, forKey: .spriteId)
        png = try c.decodeIfPresent(String.self, forKey: .png); variant = try c.decode(Int.self, forKey: .variant)
        positionArg = try c.decode(Int.self, forKey: .positionArg); spm = try c.decodeIfPresent(String.self, forKey: .spm)
        offsetX = try c.decodeIfPresent(Int.self, forKey: .offsetX) ?? 0; offsetY = try c.decodeIfPresent(Int.self, forKey: .offsetY) ?? 0
        scalePercent = try c.decodeIfPresent(Int.self, forKey: .scalePercent) ?? 100
        entryDirection = try c.decodeIfPresent(Int.self, forKey: .entryDirection) ?? 0
        alpha = try c.decodeIfPresent(Double.self, forKey: .alpha) ?? 1
        shakeDX = try c.decodeIfPresent(Double.self, forKey: .shakeDX) ?? 0; shakeDY = try c.decodeIfPresent(Double.self, forKey: .shakeDY) ?? 0
        roll = try c.decodeIfPresent(Double.self, forKey: .roll) ?? 0; yaw = try c.decodeIfPresent(Double.self, forKey: .yaw) ?? 0; pitch = try c.decodeIfPresent(Double.self, forKey: .pitch) ?? 0
    }
}
public struct ImageState: Equatable, Codable {
    public var layer: Int, file: String, x: Int, y: Int
    /// 0x45 (animasi .spm: geometri belum diketahui, tidak digambar) vs 0x44 (gambar berkas).
    public var isAnimation = false
    /// Untuk `0x45`: indeks bagian (grup) di `.spm` = argumen a2 (terverifikasi dari data: lima tombol judul → bagian 0,1,2,3,5 dari `TitleMenu.spm`).
    /// (x, y) = jangkar; bagian digambar di jangkar + rect `dest` sel (dugaan-kuat: tata letak 2 kolom × 2 baris + 1 di tengah menjadi simetris).
    public var spmGroup = 0
    /// Alfa 0…1. Layer baru dimulai dari 0 dan dinaikkan oleh `0x64` ([K]: 582 dari 587 `0x44/0x45` diikuti efek pada layer yang sama; pemulihan state exe memakai alfa target rekaman = 0).
    public var alpha = 0.0
    /// `0x44` baru terlihat penuh tanpa efek alfa (alfa implisit 1); `0x64` pertama dengan target > 0 menjadikannya fade-in dari 0. Tidak disimpan.
    public var alphaImplicit = false
    /// Tik gerakan animasi `.spm` yang sudah berjalan (`0x45` berkas `EF_*` dengan gerakan multi-bingkai); tidak disimpan.
    public var animTicks = 0.0
    /// Gerakan multi-bingkai `.spm` yang berputar terus (pilih karakter `MCSD-*`, dipicu `0x84(layer, gerakan)`): `spmGroup` = indeks GERAKAN; bingkai dipilih dari
    /// `frameCount − animStart` modulo total tik. Tidak disimpan.
    public var loopMotion = false
    public var animStart = 0
    /// Kilat putih `0x64` kind 2 (mode 0x20): 0…1 = seberapa putih; `fx` = nilai jenis lain (tak tergambar). Tidak disimpan.
    public var whiten = 0.0, fx = 0.0
    /// Gelombang per layer gambar (`0x5c`); tidak disimpan.
    public var wave = WaveFX()
    /// Flag dari 0x6c (`layer+0x656` dan `+0xe0` di exe): layer bisa diklik oleh menu 0xab bila keduanya true.
    public var clickable = false, enabled = false
    public var isButton: Bool { clickable && enabled }
    /// a4 de `0x44` (`obj+0x150` = `param_1[0x54]` da CActionObject): bit 4 → gambar polos (`+0x30`), tanpa bit 4 → gambar sadar-alfa (`+0x54`: hitam murni 24-bit = transparan);
    /// bit 0x80/2/0x40/1 memilih kelas prioritas-z (`FUN_0047fbc0`). Korpus: 0 (94×) dan 1 (276×) → semua lewat jalur sadar-alfa. [V dari kode]
    public var flags = 0
    /// Skala (1 = 100%, `0x53`) dan rotasi (derajat: `0x55` roll, `0x58` yaw/pitch) layer gambar; pivot = tengah gambar. §22.
    public var scaleX = 1.0, scaleY = 1.0, roll = 0.0, yaw = 0.0, pitch = 0.0
    /// Offset getar (`0x5b`); tidak disimpan.
    public var shakeDX = 0.0, shakeDY = 0.0
    /// Pivot skala/rotasi dari `0x82` (`FUN_004499f0`: objek `+0x634/+0x638`) dalam piksel gambar dari sudut kiri-atas; nil = tengah (−999999 di exe = lebar/2, tinggi/2). `0x44` baru mereset ke tengah.
    public var pivotX: Int?, pivotY: Int?
    public var keysBlack: Bool { flags & 4 == 0 }
    public init(layer: Int, file: String, x: Int, y: Int, isAnimation: Bool = false, flags: Int = 0) { self.layer = layer; self.file = file; self.x = x; self.y = y; self.isAnimation = isAnimation; self.flags = flags }
    enum CodingKeys: String, CodingKey { case layer, file, x, y, isAnimation, spmGroup, alpha, clickable, enabled, flags, scaleX, scaleY, roll, yaw, pitch, pivotX, pivotY }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        layer = try c.decode(Int.self, forKey: .layer); file = try c.decode(String.self, forKey: .file)
        x = try c.decode(Int.self, forKey: .x); y = try c.decode(Int.self, forKey: .y)
        isAnimation = try c.decodeIfPresent(Bool.self, forKey: .isAnimation) ?? false
        spmGroup = try c.decodeIfPresent(Int.self, forKey: .spmGroup) ?? 0
        alpha = try c.decodeIfPresent(Double.self, forKey: .alpha) ?? 0
        clickable = try c.decodeIfPresent(Bool.self, forKey: .clickable) ?? false
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        flags = try c.decodeIfPresent(Int.self, forKey: .flags) ?? 0
        scaleX = try c.decodeIfPresent(Double.self, forKey: .scaleX) ?? 1; scaleY = try c.decodeIfPresent(Double.self, forKey: .scaleY) ?? 1
        pivotX = try c.decodeIfPresent(Int.self, forKey: .pivotX); pivotY = try c.decodeIfPresent(Int.self, forKey: .pivotY)
        roll = try c.decodeIfPresent(Double.self, forKey: .roll) ?? 0; yaw = try c.decodeIfPresent(Double.self, forKey: .yaw) ?? 0; pitch = try c.decodeIfPresent(Double.self, forKey: .pitch) ?? 0
    }
}

/// Menu pilihan `0xa9` (CSelectMenuManager): argumen dari kode (§13).
public struct ChoiceMenu: Equatable {
    public var slots: [Int: String]
    public var cancelAllowed: Bool       // a0 != 0 (di exe juga butuh UI sistem mati)
    public var defaultSlot: Int          // a1 != 0 ? 1 : 0 (kursor awal)
    public var timeLimitArg: Int         // a2; != 0 = ada batas waktu: `gameFrames(a2)` frame sejak menu dibuat, habis → A = −2 (`CSelectMenuManager_Update` 0x463fb0) [V kode exe]
    /// Sisa frame batas waktu (hanya `realtime`); nil = tanpa batas.
    public var remainingFrames: Int?
    /// a3 != 0 → `Func_a9_RunChoiceMenu` memanggil `Func_2c_AutoSave` tepat setelah menu dibuat (sebelum memilih), bila UI aktif [V kode exe; 157 dari 157 panggilan memakai a3 = 1].
    public var autoSave = true
    public var sortedSlots: [Int] { slots.keys.sorted() }
}

/// Menu layer `0xab` (CSelectButtonManager).
public struct LayerMenu: Equatable {
    public var callbackEntry: Int        // a0: entri callback di script yang sama (< 0: tanpa)
    public var initialLayer: Int         // a1
    public var cancelAllowed: Bool       // a2 != 0
    public var timeLimitArg: Int         // a3
    public var hideUI: Bool              // a4 != 0
    /// Majikoi S `0x58(teks, waktu, batal, …)`: nilai A saat klik kanan (`batal`, a2) dan saat `waktu` habis (−1); `remainingFrames` = sisa frame batas waktu (nil = tanpa).
    public var cancelValue: Int32 = -1, timeoutValue: Int32 = -1
    public var remainingFrames: Int?
}
public struct MessageState: Equatable, Codable {
    public var name: String, text: String, voice: String?
    public var characterId: Int, spriteId: Int
    public var face: String?         // berkas Face.pac dari stand.dat[spriteId] (nil bila -1/-2 atau tidak ada)
    public var approximated: Bool    // dari fungsi dugaan (0x15a)
    /// Jumlah satuan UTF-16 `displayText` yang sudah tampil (efek mesin ketik, fase 8). `Int.max` = lengkap (tanpa waktu nyata).
    public var shown = Int.max
    /// Perubahan ukuran font `@sAABB` (offset pada `text`) dan tanda `@k` (lanjut tanpa klik; `0x15a` berikutnya disambung).
    public var sizeRuns: [SizeRun] = []
    public var keep = false
    /// `@a`: maju sendiri dengan jeda AUTO tanpa klik (state 0x10).
    public var autoAdvance = false
    /// `@e`: maju sendiri setelah teks penuh dan suara selesai (state 0x20), tanpa jeda AUTO.
    public var endAdvance = false
    /// `@wNNNN`: jeda mesin ketik (offset pada `text`).
    public var pauses: [TextPause] = []
    /// `@iNN`: warna teks sejak `offset` (pada `text`) = kelompok warna karakter NN (−1 = gaya bawaan).
    public var colorRuns: [ColorRun] = []
    /// Umur fade-in per huruf (satuan UTF-16 `displayText`; 0 = belum tampil, 1…6 = frame sejak tampil; ≥ 6 = penuh). Kosong = semua penuh. `CChar::update` state 3: penghitung +1 per frame sampai `+0x148` = 6 (`+0x1b0` tabel mode jendela) [V]. Tidak disimpan.
    public var ages: [UInt8] = []
    public static let fadeFrames = 6
    /// Kelompok warna teks (`FontColor.dat`) pembicara = `char.dat` kolom pertama; −1 = bawaan (narasi/tak dikenal).
    public var colorGroup = -1
    /// Teks yang digambar: spasi di awal baris dibuang (game asli tidak menampilkannya; dugaan dari satu tangkapan).
    public var displayText: String {
        text.split(separator: "\n", omittingEmptySubsequences: false).map { String($0.drop { $0 == " " }) }.joined(separator: "\n")
    }
    public var isFullyShown: Bool { shown >= displayText.utf16.count }
    /// Peta offset `text` → offset `displayText` (spasi awal baris dibuang).
    private var displayOffsetMap: [Int] {
        var map = [Int](repeating: 0, count: text.utf16.count + 1)
        var src = 0, dst = 0, atLineStart = true
        for u in text.utf16 {
            if atLineStart, u == 0x20 { map[src] = dst; src += 1; continue }
            map[src] = dst; src += 1; dst += 1
            atLineStart = u == 0x0A
        }
        map[src] = dst
        return map
    }
    /// `colorRuns` dipetakan ke offset `displayText`.
    public var displayColorRuns: [ColorRun] {
        guard !colorRuns.isEmpty else { return [] }
        let map = displayOffsetMap
        return colorRuns.map { ColorRun(offset: map[min($0.offset, map.count - 1)], group: $0.group) }
    }
    /// `pauses` dipetakan ke offset `displayText`.
    public var displayPauses: [TextPause] {
        guard !pauses.isEmpty else { return [] }
        let map = displayOffsetMap
        return pauses.map { TextPause(offset: map[min($0.offset, map.count - 1)], units: $0.units) }
    }
    /// `sizeRuns` dipetakan ke offset `displayText` (spasi awal baris dibuang).
    public var displaySizeRuns: [SizeRun] {
        guard !sizeRuns.isEmpty else { return [] }
        let map = displayOffsetMap
        return sizeRuns.map { SizeRun(offset: map[min($0.offset, map.count - 1)], size: $0.size, cell: $0.cell) }
    }
    enum CodingKeys: String, CodingKey { case name, text, voice, characterId, spriteId, face, approximated, shown, sizeRuns, keep, autoAdvance, endAdvance, pauses, colorRuns, colorGroup }
}
extension MessageState {
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name); text = try c.decode(String.self, forKey: .text); voice = try c.decodeIfPresent(String.self, forKey: .voice)
        characterId = try c.decode(Int.self, forKey: .characterId); spriteId = try c.decode(Int.self, forKey: .spriteId)
        face = try c.decodeIfPresent(String.self, forKey: .face); approximated = try c.decode(Bool.self, forKey: .approximated)
        shown = try c.decodeIfPresent(Int.self, forKey: .shown) ?? Int.max
        sizeRuns = try c.decodeIfPresent([SizeRun].self, forKey: .sizeRuns) ?? []; keep = try c.decodeIfPresent(Bool.self, forKey: .keep) ?? false; autoAdvance = try c.decodeIfPresent(Bool.self, forKey: .autoAdvance) ?? false; endAdvance = try c.decodeIfPresent(Bool.self, forKey: .endAdvance) ?? false; pauses = try c.decodeIfPresent([TextPause].self, forKey: .pauses) ?? []; colorRuns = try c.decodeIfPresent([ColorRun].self, forKey: .colorRuns) ?? []; colorGroup = try c.decodeIfPresent(Int.self, forKey: .colorGroup) ?? -1
    }
}

public struct SceneState: Equatable, Codable {
    public var background: BackgroundState?
    public var sprites: [Int: SpriteState] = [:]
    public var images: [Int: ImageState] = [:]
    public var message: MessageState?
    public var windowOpen = false
    /// Argumen a0 `0x157`: 0 = jendela normal (4.983 panggilan), 1 = jendela "simple" (604; `Interface.spm` gerakan 1 "シンプル表示", §18.1).
    public var windowStyle = 0
    /// Adegan "tersembunyi" (`[0x6311b8]`): keluar-hitam/putih menutup adegan; `overlayAlpha` = tingkat penutup yang tampak (0…1).
    public var hidden = false, hiddenWhite = false
    public var overlayAlpha = 0.0
    /// Gaya transisi yang sedang/terakhir berjalan (menentukan bentuk penutup `overlayAlpha`/`crossAlpha`); tidak disimpan. §25.
    public var transitionStyle: TransitionStyle = .fade
    /// Getar seluruh adegan (`0x5b` pada layer yang tak ada = dugaan "layar"); tidak disimpan.
    public var screenShakeX = 0.0, screenShakeY = 0.0
    /// Zoom/geser/putar/gelombang seluruh adegan (`0xff`, `0x105`, `0x101`, `0xf6`…); tidak disimpan.
    public var view = ViewFX()
    /// Transisi masuk dari adegan lama: `crossAlpha` 1 → 0 selama transisi.
    public var crossAlpha = 0.0
    public var crossFrom: SceneSnapshot?
    public var bgm: String?
    /// Label `0xa8` per slot (`0x6308b8 + slot*0x40` di exe); dikosongkan sesudah pilihan.
    public var choiceSlots: [Int: String] = [:]
    public var choices: [String] { choiceSlots.keys.sorted().map { choiceSlots[$0]! } }
    private enum CodingKeys: String, CodingKey {
        case background, sprites, images, message, windowOpen, windowStyle, hidden, hiddenWhite, overlayAlpha, crossAlpha, bgm, choiceSlots
    }
}

/// Layar sistem yang dibuka fungsi `0x3`…`0x8` (satu panggilan tiap di `System.bin`): `0x3` = pemuatan data simpanan (`FUN_0044ec00`: menu simpan/muat, mode 4), `0x4` = konfigurasi
/// (`FUN_004395d0(ctx, 8, −1)`), `0x5`/`0x6` = menu mode galeri (`FUN_00488870` dengan 0x1000/0x2000), `0x7` replay, `0x8` event. Isi layar galeri belum diimplementasi.
public enum SystemScreen: Equatable {
    case load, config
    case gallery(Int)
}

public enum PlayerStatus: Equatable {
    case ready
    case running
    case waitingClick
    case waitingChoice       // 0xa9: menunggu `choose(slot)`
    case waitingMenu         // 0xab: menunggu `chooseLayer(layer)` / `cancelMenu()`
    case waitingEffect       // menunggu efek berwaktu (0xf, 0x7e, transisi, …); hanya bila `realtime`
    case waitingScreen(SystemScreen)   // 0x3–0x8: layar sistem terbuka; UI memanggil `closeScreen()` (§23)
    case waitingMovie(String)          // 0xe: video diputar (`g_ScriptWaitState = 0x8000`); selesai/dilewati → `finishMovie()` (§29)
    case stopped(String)     // berhenti dengan pesan jelas
    case ended               // opcode END tercapai
    case quit
}

public struct DebugOptions {
    /// Nilai kembali manual untuk fungsi tertentu (HANYA uji; dicatat dan ditandai di layar).
    public var manualValues: [Int: Int32] = [:]
    public init() {}
}

public struct CallLogEntry {
    public let index: Int
    public let script: String
    public let function: Int
    public let support: FunctionSupport
    public let args: [Int32]
    public let flags: [Int32]
    public let description: String
}

public struct EngineStats {
    public var calls = 0
    public var byFunction: [Int: Int] = [:]
    public var unsupported: [Int: Int] = [:]
    public var cut: [Int: Int] = [:]
    public var approximated: [Int: Int] = [:]
    public var unknownReturns: [Int: Int] = [:]
    public var manualValuesUsed: [Int: Int] = [:]
    public var ignoredTags: [Character: Int] = [:]
    public var missingAssets = 0
    /// `0xae` ber-overlay yang digambar (offset kiri-atas: dugaan-kuat)
    public var overlaysDrawn = 0
    /// `0xae` dengan a1 ≠ 0 (flag cermin `0x10000`/`0x20000` dan bit lain di exe) atau a2 ≠ 100: efeknya belum diterapkan di player
    public var backgroundArgsIgnored = 0
    /// Pemanggilan 0x120/0x121 dengan variant ≠ 0 yang digambar lewat geometri `.spm` (badan + bagian; §13.4).
    public var spritePartsDrawn = 0
    /// Pemanggilan 0x120/0x121 dengan variant ≠ 0 yang TIDAK bisa digambar (`.spm` hilang/tak valid atau indeks bagian di luar jangkauan).
    public var spritePartsSkipped = 0
    /// `0x13a` dengan jenis ≠ 3 (mode gambar selain campur alfa): dilewati (§22).
    public var spriteModesSkipped = 0
    /// `0x180` untuk BGM yang sudah berbunyi (tidak dimulai ulang, §24).
    public var bgmRestartsSkipped = 0
    public var choicesMade = 0, menuSelections = 0, callbacksRun = 0
    /// 0x45 (bagian `.spm`) yang digambar (geometri terverifikasi, jangkar dugaan-kuat)
    public var animationsDrawn = 0
    /// 0x45 yang tidak bisa digambar (.spm hilang/tak valid atau indeks bagian di luar jangkauan)
    public var animationsNotDrawn = 0
    public var systemVoiceDefaultSet = 0
    public var randCalls = 0
    public var messages = 0
    public var maxFrameDepth = 0
    public var supportedCalls: Int { calls - unsupported.values.reduce(0, +) }
}

// MARK: - Engine

/// Mesin player (tanpa UI). Menjalankan `ScriptInterpreter` dan mengimplementasikan fungsi script menurut
/// docs/script-format.md §11. Efek visual: cut (tanpa animasi). Nilai kembali yang belum diketahui tidak ditebak.
public final class PlayerEngine: ScriptHost {
    final class Context {
        let script: LoadedScript
        let vm: ScriptInterpreter
        init(script: LoadedScript) {
            self.script = script
            vm = ScriptInterpreter(script: script.file, code: script.code)
            vm.trackUnknown = true
        }
    }
    enum Frame { case effect(caller: Context), local(ScriptInterpreter.State) }
    enum Pending: Equatable { case waitClick, stepBreak, quit, waitChoice, waitMenu, waitEffect, waitScreen(SystemScreen), waitMovie(String) }

    public let assets: GameAssets
    public var audio: AudioSink
    public var random: any RandomSource
    public var debug = DebugOptions()

    public internal(set) var scene = SceneState() { didSet { sceneRevision &+= 1 } }
    /// Naik setiap kali `scene` ditulis (UI menggambar ulang bila berubah: efek, mesin ketik, penantian berganti).
    public internal(set) var sceneRevision = 0
    public internal(set) var status: PlayerStatus = .ready {
        didSet {
            if trackChoiceCheckpoints, status == .waitingChoice, oldValue != .waitingChoice, let p = lastClickPoint ?? entrySave {
                choiceHistory.append(p); if choiceHistory.count > 50 { choiceHistory.removeFirst() }
                if choiceMenu?.autoSave == true, !galleryPlayback { choiceAutoSave = p }
            }
        }
    }
    /// Titik kembali tombol bar kontrol "Previous choice" (`button.dat` 6): keadaan di klik terakhir sebelum tiap menu pilihan `0xa9` (pesan terakhir sebelum pilihan; muat → klik → menu muncul lagi).
    /// Nyala hanya di model (tes/audit headless tidak membayar biayanya). Format sendiri; perilaku asli tombol itu tidak diamati [D].
    public var trackChoiceCheckpoints = false
    public internal(set) var choiceHistory: [SaveFile] = []
    var lastClickPoint: SaveFile?
    /// Keadaan awal skrip yang dimulai `start(script:)`: titik kembali/autosave bila pilihan muncul sebelum ada klik (tutorial S: pilihan pertama langsung di awal; video: "オートセーブしました" tetap muncul).
    var entrySave: SaveFile?
    /// Simpanan otomatis yang menunggu ditulis model saat menu pilihan muncul: titik klik terakhir SEBELUM menu (muat → klik → menu yang sama muncul lagi; pilihan belum dibuat).
    /// Exe: `Func_a9_RunChoiceMenu` memanggil `Func_2c_AutoSave` sesudah membuat menu (a3 ≠ 0, UI aktif) — format simpanan asli menyimpan keadaan saat menu aktif, sedangkan format kita hanya titik klik [V kode; padanan D].
    public var choiceAutoSave: SaveFile?
    /// "Next choice" (tombol 10): skip semua teks sampai menu pilihan berikut, lalu skip padam.
    public var skipToChoice = false
    public internal(set) var stats = EngineStats()
    public internal(set) var log: [CallLogEntry] = []
    public var logLimit = 2000
    public internal(set) var exitScriptRunning = false
    /// Tanggal permainan `[bulan, hari, hari-dalam-pekan 0…6]` dari `0x1a` (disimpan di simpanan asli; tidak ditampilkan — `0x1b` tak pernah dipanggil).
    public internal(set) var gameDate: [Int]?
    public internal(set) var currentScriptName = ""
    /// Fungsi terakhir yang mengembalikan nilai tak diketahui (untuk pesan berhenti).
    public internal(set) var lastUnknownFunction: Int?
    public internal(set) var sysRegs: [Int32: Int32] = [:]
    /// Lima tabel flag persisten `0x160…0x169`: GLOBAL, bukan bagian simpanan (di exe disimpan `Save\Config.dat`, `SaveConfigDat`, bukan `Save%03d.dat`) [V §11.7]. Model menyimpannya ke `flags.json`
    /// (`onFlagsChanged`); `reset()` dan `load(_:)` tidak mengubahnya. 0x162 = latar/CG sudah dilihat, 0x164 = BGM sudah didengar, 0x168 = event sudah dilihat [V/K].
    public internal(set) var flagTables: [Int: [Int32: Int32]] = [:] { didSet { if flagTables != oldValue { onFlagsChanged?(flagTables) } } }
    public var onFlagsChanged: (([Int: [Int32: Int32]]) -> Void)?
    public func setFlagTables(_ t: [Int: [Int32: Int32]]) { flagTables = t }

    /// Keadaan galeri (di luar lingkup player ini; selalu "tidak sedang memutar dari galeri"). Disassembly 0x43d620:
    /// `0x33() = galleryFlag(0x57ee4a) ∧ replayIndex(0x57a754) ≥ 0`, `0x34() = galleryFlag ∧ eventIndex(0x57a758) ≥ 0` (1/0).
    public internal(set) var choiceMenu: ChoiceMenu?
    public internal(set) var layerMenu: LayerMenu?
    public var clock: () -> Date = { Date() }
    public var galleryPlayback = false
    /// Diset `0x2c`; model menyimpan ke slot otomatis saat status `.waitingClick` berikutnya lalu menurunkannya.
    public var pendingAutoSave = false
    public var replayIndex = -1
    public var eventIndex = -1
    /// Antrean putar galeri (`CPlayList`): isi = indeks entri (adegan) / baris event, mode 7 atau 8, posisi butir yang sedang diputar (−1 = tak ada).
    public internal(set) var galleryQueue: [Int] = []
    public internal(set) var galleryQueueMode = 0, galleryQueuePos = -1
    var musicEndClock = 0

    /// Mode waktu nyata (UI): efek berwaktu berjalan lewat `advance(frames:)` dan fungsi tunggu menahan skrip (`.waitingEffect`). Bila false (default, tes dan
    /// "Jalankan sampai CALL n"): setiap efek langsung mencapai keadaan akhirnya dan tidak ada penantian.
    public var realtime = false
    public internal(set) var frameCount = 0
    var tweens: [Tween] = []
    var shakes: [Int: ShakeState] = [:]
    var waitCheck: (() -> Bool)?
    var pendingFrom: SceneState?
    /// Berhenti sesudah CALL ke-n selesai (untuk "Jalankan sampai CALL n").
    public var stopAfterCall: Int?
    /// Diagnostik (fase 8, perbaikan): setiap kali eksekusi berhenti menunggu input tanpa pesan/pilihan yang menunggu, atau menunggu efek yang tak akan selesai.
    public var diagnosticsEnabled = true
    public internal(set) var stalls: [StallEvent] = []
    var waitDeadline: Int?

    // Kontrol dasar (fase 8, §16)
    public var autoMode = false, skipMode = false
    /// `0x27`/`0x26` (`DAT_006311b9`): kunci klik-maju dan nonaktifkan skip; `0x29`/`0x28` (`DAT_006311ba`): hanya nonaktifkan skip. Pesan di dalam rentang selalu `@a`/`@k` (49/49 di korpus) [V kode exe `FUN_00426ff0`, `FUN_00427240`].
    public internal(set) var inputLocked = false
    public internal(set) var skipLockedFlag = false
    /// `0x13` (nyala) / `0x14` (mati): `g_UiEnabled` (`0x57eec9`). Mati = bar kontrol/bar simpan/pintasan sistem tidak aktif, menu pilihan tidak menyimpan otomatis dan boleh dibatalkan
    /// (`Func_a9_RunChoiceMenu`, `CSelectMenuManager_ctor`, `FUN_00481a70` dkk.). Menyala lagi saat adegan dimulai/dimuat (`UpdateScriptRunner` keadaan `0x800000`) [V kode exe].
    public internal(set) var uiEnabled = true
    var skipDisabled: Bool { inputLocked || skipLockedFlag }
    var lockedWaitFrames = 0
    /// Kunci sprite bayangan berikutnya (sprite yang sedang keluar dipindah ke kunci ≥ 1000, lihat `detachLeavingSprite`).
    var nextGhostLayer = 1000
    /// AUTO menunggu suara pesan selesai sebelum maju (perilaku game desktop asli, dikonfirmasi pengguna); `voiceEndFrame` = frame game saat suara selesai (0 = tak ada).
    public var autoWaitsForVoice = true
    var voiceEndFrame = 0
    /// Kelompok warna teks pembicara: `char.dat[id]` kolom pertama (0…10 = baris `FontColor.dat`), −1 bila id di luar tabel (mis. narator 476) atau tak punya kelompok.
    func fontColorGroup(characterId cid: Int) -> Int {
        let chars = assets.resolver.tables.characters
        guard cid >= 0, cid < chars.count, let g = chars[cid].columns.first, g >= 0 else { return -1 }
        return Int(g)
    }

    /// `@h<nama>` / `@H<nama>` di teks pesan (`FUN_00469ca0`): `nama` = `spriteName` baris `stand.dat` (mis. `S01_MOMO_0_01A_02_00_L`). Wajah jendela pesan = `faceFile` baris itu; `@h` (huruf kecil) juga
    /// mengganti pose sprite di layar yang memakai **deret kostum yang sama** (`stand.dat` kolom 0 = `group`: dibandingkan dengan `FUN_0040a790`) seperti `0x120` pada layer yang ada; `@H` hanya wajah.
    /// Mengembalikan berkas wajah bila ada [V klip: "Well, sure.@k" lalu `@hS01_MOMO…_L ...sample`].
    func applyPoseTag(_ token: String, spritesToo: Bool = true) -> String? {
        let tables = assets.resolver.tables
        guard let id = tables.stand.firstIndex(where: { $0.spriteName.caseInsensitiveCompare(token) == .orderedSame }) else { return assets.has("F_\(token).png") ? "F_\(token).png" : nil }
        let ent = tables.stand[id]
        if spritesToo {
            for (layer, sp) in scene.sprites where tables.stand.indices.contains(sp.spriteId) && tables.stand[sp.spriteId].group == ent.group {
                var st = sp
                st.spriteId = id; st.png = assets.has(ent.spriteName + ".png") ? ent.spriteName + ".png" : nil
                st.variant = Int(ent.variant); st.spm = ent.spmFile
                scene.sprites[layer] = st
            }
        }
        return !ent.faceFile.isEmpty && assets.has(ent.faceFile) ? ent.faceFile : nil
    }

    /// Pesan terakhir berakhiran `@k`: `0x15a` berikutnya disambung ke jendela yang sama.
    var keepPending = false
    var voiceDurations: [String: Double] = [:]
    /// Skip melewati juga teks yang belum pernah dibaca (default: hanya yang sudah dibaca).
    public var skipUnread = false
    /// Kecepatan skip 0…8 (langkah per frame = nilai + 1); `skipHeld` = skip ditahan lewat tombol (tetap 9 langkah, `FUN_00427240`).
    public var skipSpeed = 8 { didSet { skipSpeed = min(8, max(0, skipSpeed)) } }
    public var skipHeld = false
    /// Skrip menunggu animasi buka jendela pesan sebelum teks/suara pertama (dinyalakan tampilan bersama `windowAnimationEnabled`); lama = `max(1, 32 − kecepatan jendela)` frame.
    public var waitsForWindowOpen = false
    public var windowOpenFrames = 16
    /// Opsi Config 128 "Skip already read text" (`DAT_00632900`, bawaan mati): bila pesan yang tampil sudah dibaca, game maju cepat sendiri (9 langkah/frame) sampai ketemu pesan belum dibaca;
    /// masukan pengguna apa pun membatalkannya (`FUN_0043a090` menyalakan bendera `+0x101`, `FUN_004270f0`/`FUN_00427240` membatalkan/memakainya) [V kode].
    public var skipReadAutomatically = false
    public internal(set) var readSkipActive = false
    public func cancelReadSkip() { readSkipActive = false }
    /// Opsi Config 160 "Do not stop voices until next voice": suara tidak dipotong oleh pesan berikutnya yang tanpa suara.
    public var voiceSurvivesMessages = false
    /// Opsi Config 158/159 "Reduce BGM/SFX volume when voice is playing" (`DAT_006328e0`/`DAT_006328e4`; bawaan 0 = `system.dat` kolom 25/26 = 0): selama suara karakter berbunyi
    /// pengali volume BGM/SE turun dari 256 ke 128 (−6 dB) dalam 32 frame lalu naik lagi dalam 32 frame sesudahnya (`CCounter` `+0x120`/`+0x128` milik `CBGM`/`CSE`,
    /// langkah naik `FUN_0041dea0`, turun `FUN_0041dfb0`; dipilih tiap frame di `FUN_0041c800`/`FUN_00420370` oleh `DAT_00640944 ≠ 0 && opsi ≠ 0`) [V kode exe].
    public var reduceBGMDuringVoice = false { didSet { if oldValue != reduceBGMDuringVoice { updateAudioGains() } } }
    public var reduceSEDuringVoice = false
    static let duckFrames = 32
    /// Posisi penghitung penurunan volume 0…`duckFrames` (0 = penuh, 32 = −6 dB) dan frame game saat suara karakter yang sedang berbunyi selesai.
    var duckBGMPos = 0, duckSEPos = 0
    var voiceDuckUntil = 0
    /// Pengali volume 0…256 dari posisi penghitung: `(0x80 − 0x100)·pos/32 + 0x100` (`FUN_0041e120`, mode 0).
    static func duck256(_ pos: Int) -> Int { 256 - (128 * pos) / duckFrames }
    /// Opsi Config 127: teks yang sudah dibaca langsung tampil penuh. Slot suara (`Char.dat` kolom 2) yang dimatikan (opsi Config 244…272).
    public var instantReadText = false
    public var voiceMutedSlots: Set<Int> = []
    /// Pemutar video (diisi UI); nil = video dilewati. `movieA1` = argumen volume `0xe` yang berjalan.
    public var movie: MoviePlayer?
    var movieA1 = 100
    public internal(set) var backlog: [BacklogEntry] = []
    public var backlogLimit = 200
    var readKeys: Set<String> = []
    var currentMessageRead = false
    /// Pesan yang tampil sudah pernah dibaca (ikon tunggu abu-abu).
    public var messageIsRead: Bool { currentMessageRead }
    var lastMessageKey: String?
    var textClock = 0.0, autoClock = 0
    /// Konfigurasi kecepatan (`DAT_0063297c` teks, `DAT_00632980` auto; nilai awal 0x10 = 16 di `FUN_00407fd0`, rentang 0…32 [K]). Rumus: `TextTiming` (§23). [V]
    public var textSpeed = 16 { didSet { textSpeed = min(32, max(0, textSpeed)) } }
    public var autoSpeed = 16 { didSet { autoSpeed = min(32, max(0, autoSpeed)) } }
    /// Kecepatan gerak sprite (`DAT_00632ac0`, bawaan 16): durasi × (0x20 − S)/16 pada masuk/keluar/tukar dan efek sprite (`Func123`, `Func13a`, …) [V]; S = 32 → seketika.
    public var spriteSpeed = 16 { didSet { spriteSpeed = min(32, max(0, spriteSpeed)) } }
    /// Kecepatan transisi adegan (`DAT_00632abc`, bawaan 16): durasi × (0x20 − S)/16 di ctor semua kelas transisi (`FUN_00494730` dst.) [V].
    public var transitionSpeed = 16 { didSet { transitionSpeed = min(32, max(0, transitionSpeed)) } }
    /// Volume (0…32, bawaan 16): `0x632960` utama, `0x632964` BGM, `0x632968` SE, `0x63296c` suara. Rumus: `AudioMix` (§24).
    public var masterVolume = 16 { didSet { masterVolume = min(32, max(0, masterVolume)); updateAudioGains() } }
    public var bgmVolume = 16 { didSet { bgmVolume = min(32, max(0, bgmVolume)); updateAudioGains() } }
    public var seVolume = 16 { didSet { seVolume = min(32, max(0, seVolume)) } }
    /// Volume suara sistem (`0x632974`, bawaan 16): `0x1e` (`FUN_004095d0`) memakai rumus SE dengan nilai ini.
    public var systemVolume = 16 { didSet { systemVolume = min(32, max(0, systemVolume)) } }
    public var voiceVolume = 16 { didSet { voiceVolume = min(32, max(0, voiceVolume)); updateAudioGains() } }
    /// BGM yang sedang diputar (`[0x6322bc]` indeks, `[0x6322c0]` volume %): nil bila tidak ada. `bgmFade` 0…1 (counter fade CBGM), `bgmVolumePercent` 0…200.
    var bgmId: Int?
    /// Bertambah tiap objek BGM baru dimulai (`0x180`/`0x17e` yang benar-benar memulai lagu, bukan yang dilewati karena lagu sama masih berbunyi); pemicu popup nama BGM (opsi Config 82).
    var bgmStarts = 0
    var bgmFade = 1.0, bgmVolumePercent = 100.0
    /// Faktor volume per lagu = kolom 3 `bgm.dat` (30 di semua baris) [V: `FUN_0041ce60` memakai `[tabel + id·0x40 + 0x3c]`].
    var bgmTrack = 30
    /// Dipanggil saat kunci "sudah dibaca" bertambah (UI menyimpannya ke berkas aplikasi).
    public var onReadKeysChanged: ((Set<String>) -> Void)?

    var ctx: Context?
    var frames: [Frame] = []
    var pending: Pending?
    var stepOnce = false
    var sysRegsUnknown = Set<Int32>()
    var flagUnknown: [Int: Set<Int32>] = [:]

    public init(assets: GameAssets, audio: AudioSink = NullAudio(), random: any RandomSource = LCGRandom(seed: 1)) {
        self.assets = assets; self.audio = audio; self.random = random
        profile = assets.isMajikoiS ? .majikoiS : .majikoi1
    }

    /// Keluarga skrip: Majikoi 1 (id fungsi `CScript_CallFunction` 0x43d620) atau Majikoi S (id diberi nomor ulang, `FUN_00570b70`; lihat `PlayerEngine+MajikoiS.swift`).
    public enum ScriptProfile { case majikoi1, majikoiS }
    public var profile: ScriptProfile = .majikoi1
    /// Majikoi S: nama pembicara dari pembantu string `0x1a9` dan nama yang menimpa argumen nama `0x159`.
    var sSpeaker = "", sNameOverride: String?
    /// Majikoi S: jejak panggilan fungsi S terakhir (diagnostik; "0xid(arg, …)").
    var sCallLog: [String] = []
    /// Nomor panggilan fungsi skrip terakhir (membedakan tween satu panggilan dari panggilan sebelumnya dalam antrean S).
    var callSerial = 0
    /// Variabel global skrip S (`0x4c(nilai, indeks, simpan)` / `0x4d(indeks)`; `DAT_0083a5e0[]` di exe) — dipakai `system.bin` untuk keadaan menu.
    var sGlobals: [Int: Int32] = [:]
    /// Variabel pengguna S (`0x4a(indeks, nilai)` / `0x4b(indeks)`; sama dengan yang diisi `0x9` = waktu setempat) — hanya selama proses.
    var sUser: [Int: Int32] = [:]
    /// Adegan yang tampil pada frame sebelumnya (tanpa silang): sumber "layar lama" transisi aturan `0xa5` Majikoi S, yang dipanggil SESUDAH skrip menyusun adegan baru.
    var prevFrameScene: SceneState?
    /// Nama gambar/film S yang dirujuk skrip tetapi tak ada di arsip (nama → jumlah); untuk audit (objek tidak dibuat → area hitam).
    public internal(set) var sMissing: [String: Int] = [:]

    // MARK: kontrol

    public func reset() {
        scene = SceneState(); status = .ready; stats = EngineStats(); log = []
        ctx = nil; frames = []; pending = nil; exitScriptRunning = false
        tweens = []; shakes = [:]; waitCheck = nil; pendingFrom = nil; frameCount = 0; voiceEndFrame = 0; voiceDuckUntil = 0; duckBGMPos = 0; duckSEPos = 0; backlog = []; lastMessageKey = nil; textClock = 0; autoClock = 0; inputLocked = false; skipLockedFlag = false; uiEnabled = true; nextGhostLayer = 1000
        sysRegs = [:]; sysRegsUnknown = []; flagUnknown = [:]; lastUnknownFunction = nil
    }

    /// Mulai dari slot script `system.dat` (0 = boot, 1 = kembali ke judul, 2 = keluar) dan jalankan sampai berhenti.
    public func boot(slot: Int = 0, run: Bool = true) {
        reset()
        let s = assets.bootSlots[slot]
        _ = start(script: s.name, entry: s.entry)
        if run { resume() }
    }

    @discardableResult
    public func start(script name: String, entry: Int32, args: [Int32] = []) -> Bool {
        guard let ls = assets.script(named: name) else { status = .stopped("script tidak ditemukan di arsip"); return false }
        let c = Context(script: ls)
        guard c.vm.enter(entryId: entry, args: args) else { status = .stopped("entri \(entry) tidak ada di script"); return false }
        ctx = c; currentScriptName = ls.name; choiceHistory = []; lastClickPoint = nil
        if case .stopped = status { status = .ready }
        entrySave = trackChoiceCheckpoints ? makeSave(includeReadKeys: false, force: true) : nil
        return true
    }

    /// Jalankan sampai berhenti (menunggu klik, kesalahan, END, atau batas langkah).
    public func resume(maxSteps: Int = 20_000_000) {
        resumeCore(maxSteps: maxSteps)
        diagnoseStop()
    }

    func resumeCore(maxSteps: Int) {
        guard ctx != nil else { return }
        if status == .quit || status == .ended { return }
        status = .running
        var budget = maxSteps
        while let c = ctx {
            pending = nil
            let before = c.vm.stepsExecuted
            let r = c.vm.run(host: self, maxSteps: max(budget, 1))
            budget -= c.vm.stepsExecuted - before
            switch r {
            case .yielded:
                switch pending {
                case .waitClick: status = .waitingClick; return
                case .waitChoice: status = .waitingChoice; return
                case .waitMenu: status = .waitingMenu; return
                case .waitEffect: status = .waitingEffect; return
                case .waitScreen(let sc):
                    if case .gallery(let f) = sc, advanceQueue(for: f) { return }
                    status = .waitingScreen(sc); return
                case .waitMovie(let n): status = .waitingMovie(n); return
                case .stepBreak: status = .waitingClick; return
                case .quit: status = .quit; return
                case nil:
                    if budget <= 0 { status = .stopped("batas langkah VM tercapai"); return }
                }
            case .end: status = .ended; return
            case .stepLimit: status = .stopped("batas langkah VM tercapai"); return
            case .unknownValueBranch(let pc):
                let src = lastUnknownFunction.map { "0x" + String($0, radix: 16) } ?? "?"
                status = .stopped("percabangan di \(currentScriptName) @\(pc) bergantung pada nilai kembali yang belum diketahui (fungsi tak dikenal terakhir: \(src)). Mode debug: tetapkan nilai manual atau paksa kondisi.")
                return
            case .hostAbort(let m): status = .stopped(m); return
            case .unresolvedJump(let pc): status = .stopped("lompatan tak terselesaikan @\(pc)"); return
            case .stackUnderflow(let pc): status = .stopped("tumpukan argumen kurang @\(pc)"); return
            case .pcOutOfRange(let pc): status = .stopped("pc di luar program @\(pc)"); return
            }
        }
    }

    /// Klik/ketuk: maju dari menunggu klik.
    public func click() {
        if status == .waitingEffect { skipEffects(); return }      // klik melewati efek yang sedang berjalan (dugaan)
        guard status == .waitingClick else { return }
        if var m = scene.message, !m.isFullyShown { m.shown = Int.max; scene.message = m; return }   // klik pertama menyelesaikan teks (dugaan)
        if let k = lastMessageKey, scene.message != nil, !readKeys.contains(k) { readKeys.insert(k); onReadKeysChanged?(readKeys) }
        autoClock = 0
        if trackChoiceCheckpoints { lastClickPoint = settledSave(includeReadKeys: false) }
        resume()
    }

    /// Kunci "pilihan sudah pernah dipilih" (Majikoi S: teks tombol pilihan menjadi abu-abu): disimpan bersama kunci baca (`read.json`).
    static func choiceKey(script: String, label: String) -> String { "choice:\(script.lowercased())#\(label)" }
    public func isChoiceChosen(_ label: String) -> Bool { assets.isMajikoiS && readKeys.contains(Self.choiceKey(script: currentScriptName, label: label)) }

    /// Pilih tombol menu `0xa9`: `A ← slot` (indeks slot label 0xa8, 0-based; `-1` = batal bila diizinkan). Terverifikasi (§13).
    public func choose(_ slot: Int) {
        guard status == .waitingChoice, let m = choiceMenu, let c = ctx else { return }
        guard m.slots[slot] != nil || (slot == -1 && m.cancelAllowed) else { return }
        c.vm.forceA(Int32(slot))
        if assets.isMajikoiS, let label = m.slots[slot] { let k = Self.choiceKey(script: currentScriptName, label: label); if !readKeys.contains(k) { readKeys.insert(k); onReadKeysChanged?(readKeys) } }
        logEvent("0xa9: A ← \(slot) (hasil pilihan; CSelectMenuManager menulis CScript+0x1f8)")
        scene.choiceSlots = [:]; choiceMenu = nil; stats.choicesMade += 1
        resume()
    }

    /// Batas waktu menu `0xa9` habis: `A ← −2` (`CSelectMenuManager_Update` 0x463fb0: penghitung `+0x1d4` dikurangi tiap Update, ≤ 0 → register A = 0xfffffffe) [V kode exe].
    func timeoutChoice() {
        guard status == .waitingChoice, choiceMenu != nil, let c = ctx else { return }
        c.vm.forceA(-2)
        logEvent("0xa9: A ← -2 (batas waktu pilihan habis)")
        scene.choiceSlots = [:]; choiceMenu = nil
        resume()
    }

    /// Klik layer pada menu `0xab`: jalankan entri callback (jenis 2, id layer) lalu `A ← id layer` (terverifikasi, §13).
    public func chooseLayer(_ layer: Int) {
        guard status == .waitingMenu, let m = layerMenu, let c = ctx else { return }
        guard scene.images[layer]?.isButton == true else { return }
        if let msg = runCallback(m, kind: 2, layer: layer, in: c) { status = .stopped(msg); return }
        c.vm.forceA(Int32(layer))
        logEvent("0xab: A ← \(layer) (id layer terpilih; CSelectButtonManager menulis CScript+0x1f8)")
        layerMenu = nil; stats.menuSelections += 1
        resume()
    }

    /// Batal (klik kanan) pada menu `0xab` bila diizinkan (a2 ≠ 0): callback jenis 3, lalu `A ← -1`.
    public func cancelMenu() {
        guard status == .waitingMenu, let m = layerMenu, m.cancelAllowed, let c = ctx else { return }
        if let msg = runCallback(m, kind: 3, layer: 0, in: c) { status = .stopped(msg); return }
        c.vm.forceA(m.cancelValue)
        logEvent("0xab: A ← \(m.cancelValue) (batal)")
        layerMenu = nil
        resume()
    }

    /// `FUN_00454ba0`: ikat (jenis, id) ke parameter entri callback dan jalankan sampai END, lalu pulihkan posisi
    /// (engine: `SeekStatement` + `FUN_0041fd90`; di sini cukup `restore(snapshot)`). Nil = sukses, selain itu pesan henti.
    private func runCallback(_ m: LayerMenu, kind: Int, layer: Int, in c: Context) -> String? {
        guard m.callbackEntry >= 0 else { return nil }
        let saved = c.vm.snapshot()
        let savedFrames = frames
        guard c.vm.enter(entryId: Int32(m.callbackEntry), args: [Int32(kind), Int32(layer)]) else { return "callback 0xab: entri \(m.callbackEntry) tidak ada" }
        stats.callbacksRun += 1
        var guardSteps = 200
        while guardSteps > 0 {
            guardSteps -= 1
            pending = nil
            switch c.vm.run(host: self, maxSteps: 2_000_000) {
            case .end:
                c.vm.restore(saved); frames = savedFrames; return nil
            case .yielded:
                if let p = pending, p == .waitClick { continue }   // pesan dalam callback: dilewati
                if ctx !== c { return "callback 0xab berpindah script (tidak didukung)" }
                continue
            case .hostAbort(let msg): return msg
            case .unknownValueBranch(let pc): return "callback 0xab: percabangan @\(pc) bergantung pada nilai tak diketahui"
            default: return "callback 0xab berhenti tak terduga"
            }
        }
        return "callback 0xab: batas langkah"
    }

    func logEvent(_ text: String) {
        log.append(CallLogEntry(index: stats.calls, script: currentScriptName, function: -1, support: .verified, args: [], flags: [], description: text))
        if log.count > logLimit { log.removeFirst(log.count - logLimit) }
    }

    /// Debug: jalankan tepat satu CALL lalu berhenti (status `.waitingClick`).
    public func stepCall() {
        guard ctx != nil else { return }
        switch status { case .ready, .waitingClick: break; default: return }
        stepOnce = true
        resume()
        stepOnce = false
    }

    /// Debug: berhenti di percabangan bernilai tak diketahui — paksa nilai kondisi (A) lalu lanjut. Hanya untuk uji.
    public func forceBranch(_ value: Int32) {
        guard case .stopped = status, let c = ctx else { return }
        c.vm.forceA(value)
        resume()
    }

    /// Tombol keluar / `0xa(≠0)`: jalankan script keluar (slot 3) sekali; bila sudah berjalan, selesai.
    /// Opsi Config 118/119 "Play a character skit when exiting" = `DAT_00632ae0` (0 = skrip keluar jalan — bawaan, `UpdateAppMode` mode `0x100`/2; 1 = langsung keluar) [V kode; pemetaan radio → variabel K].
    public var exitSkit = true
    public func requestExit() {
        if exitScriptRunning || !exitSkit || assets.bootSlots[2].name.isEmpty { status = .quit; pending = .quit; return }  // sudah di jalur keluar / skit dimatikan: selesai
        exitScriptRunning = true
        scene = SceneState(); frames = []; tweens = []; shakes = [:]; waitCheck = nil; pendingFrom = nil
        let s = assets.bootSlots[2]
        _ = start(script: s.name, entry: s.entry)
    }

    /// Untuk tes dan mode otomatis: klik terus sampai tidak menunggu klik lagi atau `maxClicks` habis. Mengembalikan jumlah klik.
    @discardableResult
    public func runAutoClicking(maxClicks: Int = 10_000) -> Int {
        var n = 0
        while status == .waitingClick, n < maxClicks { click(); n += 1 }
        return n
    }

    // MARK: fungsi script

    func str(_ vm: ScriptInterpreter, _ args: [Int32], _ flags: [Int32], _ i: Int) -> String? {
        if i < args.count, i < flags.count, flags[i] == 1, args[i] >= ScriptInterpreter.dynamicStringBase || args[i] < 0 { return vm.string(handle: args[i]) }      // string dinamis atau variabel string S (`0x80000000…`: nama berkas yang dirakit skrip)
        guard i < args.count, i < flags.count, flags[i] == 1, args[i] >= 0 else { return nil }
        if vm.inUserFunction { return vm.string(handle: args[i]) }                     // fungsi pengguna S: pool string miliknya
        guard Int(args[i]) < vm.script.rawStrings.count else { return nil }
        return vm.script.string(Int(args[i]))
    }

    func arg(_ args: [Int32], _ i: Int) -> Int { i < args.count ? Int(args[i]) : 0 }

    /// Pindahkan sprite di `layer` yang sedang keluar ke kunci bayangan (≥ 1000); gerak/getarnya ikut; sprite tetap digambar di jangkar layer aslinya (`SpriteState.layer`) sampai hilang.
    func detachLeavingSprite(_ layer: Int) {
        guard let sp = scene.sprites[layer] else { return }
        let key = nextGhostLayer; nextGhostLayer += 1
        scene.sprites[key] = sp; scene.sprites[layer] = nil
        for i in tweens.indices where tweens[i].target.spriteLayer == layer { tweens[i].target = tweens[i].target.replacingSpriteLayer(layer, with: key) }
        if let sh = shakes[layer] { shakes[key] = sh; shakes[layer] = nil }
    }

    /// Berkas video yang dipakai untuk `url` (`Movie/Nama.mpg`): di iOS `Nama.mp4` (H.264, hasil `scripts/transcode-movies-for-ipad.sh`) didahulukan karena iPadOS tidak memutar MPEG-1 (opening/ending
    /// dilewati diam-diam); di macOS `.mpg` asli didahulukan. Bila hanya salah satunya ada, itu yang dipakai; nil bila tak ada.
    static func resolveMovie(_ url: URL) -> URL? {
        let fm = FileManager.default
        let mp4 = url.deletingPathExtension().appendingPathExtension("mp4")
        #if os(iOS)
        if fm.fileExists(atPath: mp4.path) { return mp4 }
        #endif
        if fm.fileExists(atPath: url.path) { return url }
        if fm.fileExists(atPath: mp4.path) { return mp4 }
        return nil
    }

    /// Total tik gerakan `group` di `file` bila diputar sebagai animasi sekali jalan (berkas `EF_*`, gerakan > 1 bingkai); nil bila statis.
    static func animationTotalTicks(file: String, group: Int, assets: GameAssets) -> Int? {
        let up = file.uppercased()
        guard up.hasPrefix("EF_") || up.hasPrefix("CHARSELECTPERSONALACTION"), let doc = assets.spmDocument(file), group >= 0, group < doc.motions.count, doc.motions[group].frames.count > 1 else { return nil }
        return doc.motions[group].frames.reduce(0) { $0 + max(1, Int($1.first)) }
    }

    public func call(function f: Int, args: [Int32], flags: [Int32], interpreter vm: ScriptInterpreter) -> ScriptHostResult {
        callSerial &+= 1
        return profile == .majikoiS ? callS(f, args, flags, vm) : callCore(function: f, args: args, flags: flags, interpreter: vm)
    }

    func callCore(function f: Int, args: [Int32], flags: [Int32], interpreter vm: ScriptInterpreter) -> ScriptHostResult {
        stats.calls += 1
        stats.byFunction[f, default: 0] += 1
        let support = PlayerFunctions.support(f)
        switch support {
        case .cut: stats.cut[f, default: 0] += 1
        case .approximated: stats.approximated[f, default: 0] += 1
        case .unsupported: stats.unsupported[f, default: 0] += 1
        default: break
        }
        appendLog(f, support, args, flags, vm)

        var r = ScriptHostResult()
        if PlayerFunctions.unknownReturn.contains(f) || support == .unsupported {
            if let m = debug.manualValues[f] {
                r.value = m; stats.manualValuesUsed[f, default: 0] += 1
            } else {
                r.unknown = true; lastUnknownFunction = f; stats.unknownReturns[f, default: 0] += 1
            }
        }
        if support != .unsupported, let abort = handle(f, args, flags, vm, &r) { r.abort = abort }
        if stepOnce, pending == nil, r.abort == nil { pending = .stepBreak; r.yield = true }
        if let n = stopAfterCall, stats.calls >= n, pending == nil, r.abort == nil { pending = .stepBreak; r.yield = true; stopAfterCall = nil }
        return r
    }

    private func appendLog(_ f: Int, _ s: FunctionSupport, _ args: [Int32], _ flags: [Int32], _ vm: ScriptInterpreter) {
        var parts: [String] = []
        for i in 0..<args.count {
            if let t = str(vm, args, flags, i) { parts.append("\"" + (t.count > 40 ? String(t.prefix(40)) + "…" : t).replacingOccurrences(of: "\n", with: "⏎") + "\"") }
            else if args[i] == 99999 { parts.append("_") } else { parts.append(String(args[i])) }
        }
        var d = "\(PlayerFunctions.name(f))(" + parts.joined(separator: ", ") + ")"
        switch f {
        case 0xae: if let b = assets.resolver.background(arg(args, 0)) { d += " → \(b.entry.file)" }
        case 0x180: if let b = assets.resolver.bgm(arg(args, 0)) { d += " → \(b.entry.id).ogg" }
        case 0x120, 0x121: if let sp = assets.resolver.sprite(arg(args, 1)) { d += " → \(sp.entry.spriteName).png" }
        default: break
        }
        log.append(CallLogEntry(index: stats.calls, script: currentScriptName, function: f, support: s, args: args, flags: flags, description: d))
        if log.count > logLimit { log.removeFirst(log.count - logLimit) }
    }

    /// Penguatan BGM sekarang (rumus exe `AudioMix`); 0 bila tidak ada BGM.
    func currentBGMGain() -> Double {
        guard bgmId != nil || tweens.contains(where: { $0.target == .bgmFade }) else { return 0 }
        let v = AudioMix.bgmTerm(volumePercent: Int(bgmVolumePercent), cfg: bgmVolume, fade256: Int((bgmFade * 256).rounded()) * Self.duck256(duckBGMPos) / 256, track: bgmTrack)
        return AudioMix.gain(masterConfig: masterVolume, v: v)
    }

    func updateAudioGains() {
        audio.setBGMGain(Float(currentBGMGain()))
        audio.setVoiceGain(Float(AudioMix.gain(masterConfig: masterVolume, v: AudioMix.voiceTerm(cfg: voiceVolume))))
    }

    func stopBGMNow() {
        bgmId = nil; bgmFade = 1; tweens.removeAll { $0.target == .bgmFade || $0.target == .bgmVolume }
        audio.stopBGM()
    }

    /// Suara karakter ini dimatikan di Config? Slot = `Char.dat` kolom 2 (kolom 1 = kelompok warna) [V dari urutan nama]; -1 = tidak ada pengalih (mis. tokoh utama).
    func voiceIsMuted(characterId cid: Int) -> Bool {
        let chars = assets.resolver.tables.characters
        guard cid >= 0, cid < chars.count, chars[cid].columns.count > 1, chars[cid].columns[1] >= 0 else { return false }
        return voiceMutedSlots.contains(Int(chars[cid].columns[1]))
    }

    /// Video selesai atau dilewati: hentikan pemutar dan lanjutkan skrip.
    public func finishMovie() {
        guard case .waitingMovie = status else { return }
        movie?.stop()
        status = .running
        resume()
    }

    /// Menutup layar sistem (`status == .waitingScreen`) dan melanjutkan skrip (`g_ScriptWaitState = 0x100000` selesai).
    public func closeScreen() {
        guard case .waitingScreen = status else { return }
        status = .running
        resume()
    }

    /// Mengembalikan pesan abort bila eksekusi harus berhenti.
    private func handle(_ f: Int, _ args: [Int32], _ flags: [Int32], _ vm: ScriptInterpreter, _ r: inout ScriptHostResult) -> String? {
        let au = vm.lastCallArgsUnknown
        func unknownArg(_ i: Int) -> Bool { i < au.count && au[i] }
        if handleEffect(f, args, &r) { return nil }
        switch f {
        // --- pesan
        case 0x159, 0x15a:
            let isFull = f == 0x159
            let name = isFull ? (sNameOverride ?? str(vm, args, flags, 2) ?? "") : ""
            sNameOverride = nil
            let raw = (isFull ? str(vm, args, flags, 3) : str(vm, args, flags, 0)) ?? ""
            let p = parseMessageText(raw)
            for (k, v) in p.ignoredTags { stats.ignoredTags[k, default: 0] += v }
            stats.messages += 1
            let sid = isFull ? arg(args, 1) : -1
            var face: String? = nil
            if sid >= 0, let sp = assets.resolver.sprite(sid), sp.face != nil { face = sp.entry.faceFile }
            var msg = MessageState(name: name, text: p.text, voice: p.voice, characterId: isFull ? arg(args, 0) : -1,
                                   spriteId: sid, face: face, approximated: !isFull)
            msg.sizeRuns = p.sizeRuns; msg.keep = p.keep; msg.autoAdvance = p.autoAdvance; msg.endAdvance = p.endAdvance; msg.pauses = p.pauses
            msg.colorRuns = p.inkRuns.map { ColorRun(offset: $0.offset, group: fontColorGroup(characterId: $0.characterId)) }
            msg.colorGroup = fontColorGroup(characterId: msg.characterId)
            if let t = p.faceToken, let f = applyPoseTag(t, spritesToo: !p.faceOnly) { msg.face = f }          // `@h`/`@H`: pose sprite pembicara dan wajah jendela pesan diganti
            // `@k` sebelumnya (lanjut tanpa klik): `0x15a` berikutnya disambung ke teks yang masih tampil, mesin ketik melanjutkan dari situ [V klip: "Stand tall…@k" lalu "BEGIN!!!"]
            var carry = 0
            if !isFull, keepPending, scene.windowOpen, let prev = scene.message {
                let prefix = prev.text
                msg.text = prefix + p.text
                msg.sizeRuns = prev.sizeRuns + p.sizeRuns.map { SizeRun(offset: $0.offset + prefix.utf16.count, size: $0.size, cell: $0.cell) }
                msg.pauses = prev.pauses + p.pauses.map { TextPause(offset: $0.offset + prefix.utf16.count, units: $0.units) }
                msg.colorRuns = prev.colorRuns + msg.colorRuns.map { ColorRun(offset: $0.offset + prefix.utf16.count, group: $0.group) }
                msg.name = prev.name; msg.characterId = prev.characterId; msg.colorGroup = prev.colorGroup; msg.spriteId = prev.spriteId; if p.faceToken == nil || msg.face == nil { msg.face = prev.face }
                carry = prev.displayText.utf16.count
            }
            keepPending = p.keep
            scene.message = msg
            scene.windowOpen = true
            let key = "\(currentScriptName)#\(ctx?.vm.statement ?? -1)"
            lastMessageKey = key; currentMessageRead = readKeys.contains(key); textClock = 0; autoClock = 0
            if skipReadAutomatically { readSkipActive = currentMessageRead }
            backlog.append(BacklogEntry(name: name, text: p.text, voice: p.voice, key: key))
            if backlog.count > backlogLimit { backlog.removeFirst(backlog.count - backlogLimit) }
            if !realtime || (skipMode && (currentMessageRead || skipUnread)) || (readSkipActive && currentMessageRead) || (instantReadText && currentMessageRead) { scene.message?.shown = Int.max }
            else {
                scene.message?.shown = carry
                if carry > 0 { var f = 0; while f < 100_000, TextTiming.visibleUnits(of: String((scene.message?.displayText ?? "").prefix(carry)), afterFrames: f, speed: textSpeed, pauses: scene.message?.displayPauses ?? []) < carry { f += 1 }; textClock = Double(f) }
            }
            if let v = p.voice, !voiceIsMuted(characterId: isFull ? arg(args, 0) : -1) {
                let file = v + ".ogg"
                if !assets.has(file) { stats.missingAssets += 1 }
                audio.setVoiceGain(Float(AudioMix.gain(masterConfig: masterVolume, v: AudioMix.voiceTerm(cfg: voiceVolume))))
                audio.playVoice(name: file) { [assets] in assets.data(file) }
                voiceEndFrame = frameCount + voiceFrames(file); voiceDuckUntil = voiceEndFrame
            } else if carry == 0 { if !voiceSurvivesMessages { audio.stopVoice(); voiceDuckUntil = 0 }; voiceEndFrame = 0 }          // sambungan `@k` (`carry` > 0): suara pesan sebelumnya terus berbunyi
            if p.keep { beginWait({ [unowned self] in self.scene.message?.isFullyShown ?? true }, &r) }       // `@k`: tanpa klik — lanjut begitu teks selesai tampil
            else { pending = .waitClick; r.yield = true }
        case 0xe:
            // `FUN_0044f440(file, a1 = 100, a2 = 0)`: bila bukan replay senyap dan mode video ≠ 2 → objek `CMovie` + tunggu 0x8000 [V]. Tanpa pemutar (tes/CLI) dilewati seperti sebelum fase 10.
            guard let name = str(vm, args, flags, 0) else { return "playMovie: nama berkas bukan string" }
            let url = assets.folder.appendingPathComponent("Movie").appendingPathComponent(name)
            if let mv = movie, let playable = Self.resolveMovie(url) {
                mv.play(url: playable, gain: MovieMix.gain(bgmVolume: bgmVolume, masterVolume: masterVolume, a1: arg(args, 1)))
                movieA1 = arg(args, 1)
                pending = .waitMovie(name); r.yield = true
            } else if movie != nil { stats.missingAssets += 1 }
        case 0x3: pending = .waitScreen(.load); r.yield = true
        case 0x4: pending = .waitScreen(.config); r.yield = true
        case 0x5, 0x6, 0x7, 0x8: pending = .waitScreen(.gallery(f)); r.yield = true
        case 0x157:
            // `FUN_0043ad90`: objek jendela baru hanya dibuat bila belum ada (`DAT_0064a424 == 0`); `0x157` kedua saat jendela masih terbuka diabaikan — gaya tetap gaya pembuka pertama [V exe; klip asli CALL 302 (0,0) lalu 304 (1,0): pesan Tesshin tampil dengan jendela normal dan nama]
            if !scene.windowOpen {
                scene.windowOpen = true; scene.windowStyle = arg(args, 0)
                // teks (dan suara) baru dibuat setelah jendela terbuka penuh (`FUN_0043a090`: baris pesan dibuat hanya bila status jendela = 2): skrip menunggu animasi buka `(0x20 − DAT_00632ac4)` frame [V kode]
                if waitsForWindowOpen, !skipMode {
                    let until = frameCount + windowOpenFrames
                    beginWait({ [unowned self] in self.frameCount >= until }, &r)
                }
            }
        case 0x158: scene.windowOpen = false; scene.message = nil; keepPending = false
        // 0xaf = FUN_00450310: g_SceneHidden ← 0 [V]; lalu memanggil metode slot +0x2c objek global 0x64110c (tidak diidentifikasi) [?]
        case 0xaf:
            // `FUN_00450310`: `g_SceneHidden = 0`, `DAT_00632280` (indeks latar saat ini) = −1 lalu metode objek latar `0x64110c` slot +0x2c → latar DIHAPUS (adegan tanpa latar = hitam).
            // `Func_ba_TransitionIn` hanya membuka tutup bila indeks latar > −1, jadi fade-masuk sesudah `0xaf` tidak menampilkan latar lama. Dulu hanya `hidden = false`, sehingga latar bulan
            // ("May") muncul lagi tanpa tanggal setelah fade hitam kartu tanggal [V kode exe + laporan].
            scene.hidden = false; scene.background = nil
        case 0xa8:
            scene.choiceSlots[arg(args, 0)] = str(vm, args, flags, 1) ?? ""
        case 0xa9:
            guard !scene.choiceSlots.isEmpty else { return "0xa9: tidak ada label (0xa8) — menu kosong" }
            choiceMenu = ChoiceMenu(slots: scene.choiceSlots, cancelAllowed: arg(args, 0) != 0 && !uiEnabled, defaultSlot: arg(args, 1) != 0 ? 1 : 0,
                                    timeLimitArg: arg(args, 2), remainingFrames: arg(args, 2) != 0 ? gameFrames(arg(args, 2)) : nil, autoSave: arg(args, 3) != 0 && uiEnabled)
            pending = .waitChoice; r.yield = true
        case 0xab:
            layerMenu = LayerMenu(callbackEntry: Int(args.first ?? -1), initialLayer: arg(args, 1), cancelAllowed: arg(args, 2) != 0,
                                  timeLimitArg: arg(args, 3), hideUI: arg(args, 4) != 0)
            pending = .waitMenu; r.yield = true
        case 0x45:
            if let file = str(vm, args, flags, 1) {
                if !assets.has(file) { stats.missingAssets += 1 }
                let group = arg(args, 2)
                if let doc = assets.spmDocument(file), group >= 0, group < doc.parts.count, !doc.parts[group].cells.isEmpty { stats.animationsDrawn += 1 }
                else { stats.animationsNotDrawn += 1 }
                var im = ImageState(layer: arg(args, 0), file: file, x: arg(args, 3), y: arg(args, 4), isAnimation: true, flags: arg(args, 5))
                im.spmGroup = group
                im.alpha = 1; im.alphaImplicit = true      // sama seperti 0x44: tanpa 0x64 sesudahnya tetap terlihat (kartu tanggal Effect.bin entri 31 tidak memanggil 0x64) [V footage + korpus]
                if let old = scene.images[im.layer] { im.clickable = false; im.enabled = false; _ = old }   // exe: memset layer lalu isi ulang
                tweens.removeAll { $0.target.imageLayer == im.layer }      // objek baru: efek objek lama pada layer ini hilang bersamanya
                scene.images[im.layer] = im
                // Gerakan multi-bingkai (`EF_12.spm` percikan air kecil/besar 39 bingkai × 2 tik, `EF_13.spm`, `EF_14_*`): grup = indeks GERAKAN; bingkainya = `frames[i].values[0]` (bagian) dengan
                // durasi `first` tik (60/dtk); diputar sekali lalu objek hilang, dan `0x7e` menunggu selesai. Dulu hanya bagian ke-`grup` (satu bingkai diam, salah untuk grup 1) yang tergambar terus-menerus
                // [V data .spm + kode `0x7e`; durasi 0 diperlakukan 1 tik = D; hanya berkas `EF_*`, menu dan pilih karakter tidak diubah].
                if let total = Self.animationTotalTicks(file: file, group: group, assets: assets) {
                    startTween(.imageAnim(im.layer), to: Double(total), frames: total, removeAtEnd: file.uppercased().hasPrefix("EF_"))
                }
            }
        case 0x6c:
            let l = arg(args, 0)
            if var im = scene.images[l] { im.clickable = arg(args, 1) != 0; im.enabled = arg(args, 2) != 0; scene.images[l] = im }
        case 0x2c:
            // Func_2c_AutoSave (`FUN_004540f0`): bila bukan mode ulang/peristiwa — geser slot otomatis (10 riwayat) lalu simpan, pesan "autosave completed." [V].
            // Di player simpan dilakukan pada pesan berikutnya yang menunggu klik (titik simpan yang sah); jam tepat pemanggilan = DUGAAN.
            if !galleryPlayback { pendingAutoSave = true }
        case 0x1a:
            // tanggal permainan (`CScript_CallFunction` kasus 0x1a): bulan/hari disimpan, hari-dalam-pekan dihitung `FUN_004542e0`; objek jendela hari tak digambar (slot kosong), 0x1b tak dipanggil di korpus [V]
            gameDate = GameCalendar.date(month: arg(args, 0), day: arg(args, 1), baseWeekday: assets.sysInt(63), leapYear: assets.sysInt(64) != 0)
        case 0x2d:
            break       // `DAT_006324ac ← a0` bila bukan mode ulang: penanda yang dibaca menu simpan (`FUN_004543f0` menulis `Save\Script.dat`); tanpa efek di player [V]
        case 0x2e:
            let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute, .second], from: clock())
            let vals = [c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0, c.second ?? 0]
            for (i, v) in vals.enumerated() where i < args.count && args[i] >= 0 { sysRegs[args[i]] = Int32(v); sysRegsUnknown.remove(args[i]) }
        case 0x1e:
            // SystemVoice<set:02d><index+1:02d>.ogg dari System.pac; set < 0 → set bawaan config (0x6329b8, nilai belum diketahui) → dilewati.
            let set = arg(args, 1), idx = arg(args, 0)
            if set >= 0 {
                let file = String(format: "SystemVoice%02d%02d.ogg", set, idx + 1)
                if !assets.has(file) { stats.missingAssets += 1 }
                let g = AudioMix.gain(masterConfig: masterVolume, v: AudioMix.seTerm(volumePercent: 100, cfg: systemVolume))
                audio.playSE(name: file, volume: Float(g)) { [assets] in assets.data(file) }
            } else { stats.systemVoiceDefaultSet += 1 }
        // --- latar, sprite, imagem
        case 0xae:
            let i = arg(args, 0)
            if let b = assets.resolver.background(i), b.file != nil {
                var bg = BackgroundState(index: i, file: b.entry.file, overlay: b.entry.overlay)
                if !b.entry.overlay.isEmpty, b.overlay != nil {
                    bg.overlayX = Int(b.entry.extra.first ?? 0); bg.overlayY = Int(b.entry.extra.dropFirst().first ?? 0)
                    stats.overlaysDrawn += 1
                } else if !b.entry.overlay.isEmpty { stats.missingAssets += 1; bg.overlay = "" }
                if pendingFrom == nil, scene.overlayAlpha < 1, scene.background != nil {
                    var snap = scene; snap.message = nil; snap.windowOpen = false; snap.crossFrom = nil; snap.crossAlpha = 0
                    pendingFrom = snap
                }
                scene.background = bg
                scene.hidden = false
                if arg(args, 1) != 0 || (args.count > 2 && args[2] != 100) { stats.backgroundArgsIgnored += 1 }
                // exe (0x4500d0): tabel flag 0x162 (latar sudah dilihat) ← 1, seperti 0x164 untuk BGM
                if i >= 0, flagTables[0x162]?[Int32(i)] ?? 0 == 0 { flagTables[0x162, default: [:]][Int32(i)] = 1 }
            } else { stats.missingAssets += 1 }
        case 0x120, 0x121:
            let layer = arg(args, 0), id = arg(args, 1)
            let sp = assets.resolver.sprite(id)
            if sp?.png == nil { stats.missingAssets += 1 }
            if let sp, sp.entry.variant != 0 {
                if let doc = assets.spmDocument(sp.entry.spmFile), Int(sp.entry.variant) < doc.parts.count, !doc.parts[Int(sp.entry.variant)].cells.isEmpty {
                    stats.spritePartsDrawn += 1
                } else { stats.spritePartsSkipped += 1 }
            }
            var st = SpriteState(layer: layer, spriteId: id, png: sp?.png != nil ? sp!.entry.spriteName + ".png" : nil,
                                 variant: Int(sp?.entry.variant ?? 0), positionArg: f == 0x120 ? arg(args, 2) : arg(args, 5), spm: sp?.entry.spmFile)
            st.entryDirection = st.positionArg
            if f == 0x121 { st.offsetX = arg(args, 2); st.offsetY = arg(args, 3); st.scalePercent = args.count > 4 ? Int(args[4]) : 100 }
            // exe: `hideSprite` mengosongkan catatan layer SEKETIKA (objeknya tinggal memudar lalu dihancurkan); `showSprite` di layer itu membuat objek BARU yang memudar masuk. Sprite lama yang masih
            // keluar (tween hapus-di-akhir) dipindah ke kunci bayangan; tanpa ini tween hapus lama menghapus sprite baru begitu selesai (Kazuko hilang saat Shouichi datang, rute Mayo) [V kode exe + laporan pemain].
            if scene.sprites[layer] != nil, tweens.contains(where: { $0.removeAtEnd && $0.target.spriteLayer == layer }) { detachLeavingSprite(layer) }
            let existed = scene.sprites[layer] != nil
            var crossStarted = false
            if var cur = scene.sprites[layer] {
                // exe (`Func_120_121_ShowSprite` → `FUN_00422440`): objek yang ada TIDAK dibuat ulang — hanya gambarnya diganti (id, bagian, `.spm`); posisi, skala, getar, alfa dan gerak berjalan tetap milik objek.
                // Penggantian itu CROSSFADE (penghitung 0x100 → 0, linear) selama fade sprite `a3·3/5·(0x20 − kecepatan)/16` frame; di layer berbendera standpos ≠ 0 atau saat skip/senyap seketika [V kode exe].
                let old = SpriteLook(png: cur.png, variant: cur.variant, spm: cur.spm), new = SpriteLook(png: st.png, variant: st.variant, spm: st.spm)
                cur.spriteId = st.spriteId; cur.png = st.png; cur.variant = st.variant; cur.spm = st.spm
                let table = assets.resolver.tables.standPos
                let flagged = layer >= 0 && layer < table.count && table[layer].flag != 0
                let frames = spriteFrames(f == 0x120 ? arg(args, 3) : arg(args, 6))
                tweens.removeAll { $0.target == .spriteCross(layer) }
                if !effectsInstant, !flagged, frames > 0, old != new {
                    cur.crossFrom = old; cur.crossAlpha = 1; crossStarted = true
                    scene.sprites[layer] = cur
                    startTween(.spriteCross(layer), to: 0, frames: frames)
                } else { cur.crossFrom = nil; cur.crossAlpha = 0; scene.sprites[layer] = cur }
            } else {
                shakes[layer] = nil      // objek baru tidak mewarisi getar layer itu (getar terus-menerus `0x131` durasi 0 milik objek sebelumnya)
                scene.sprites[layer] = st
            }
            // exe (0x44b1e0): objek baru memudar masuk selama `a3 × 3/5` frame; objek yang ada hanya berganti gambar. a4 = 0 → tunggu selesai.
            if !existed {
                let fade = spriteFrames(f == 0x120 ? arg(args, 3) : arg(args, 6))
                st.alpha = 1; scene.sprites[layer]?.alpha = !effectsInstant && fade > 0 ? 0 : 1
                startTween(.spriteAlpha(layer), to: 1, frames: fade)
                // gerak masuk: posisi awal digeser menurut arah p1 (1…8), lalu bergerak linear ke posisi dasar selama `fade` frame (CStand ctor 0x4216a0 + FUN_00476340) [V]
                if !effectsInstant, fade > 0, let off = directionOffset(st.positionArg) {
                    scene.sprites[layer]?.slideDX = off.x; scene.sprites[layer]?.slideDY = off.y
                    startTween(.spriteSlideX(layer), to: 0, frames: fade); startTween(.spriteSlideY(layer), to: 0, frames: fade)
                }
            }
            if (f == 0x120 ? arg(args, 4) : arg(args, 7)) == 0, !existed || crossStarted { beginWait({ [unowned self] in !self.tweens.contains { $0.target.spriteLayer == layer } }, &r) }
        case 0x122, 0x126:
            let layer = arg(args, 0)
            if f == 0x126, !effectsInstant {
                // `Func126_RemoveSpriteNow` 0x44be50 (layer, a1): catatan layer dikosongkan SEKETIKA (`R[layer] = −1`); a1 = 0 → objek dihancurkan sekarang (`vtable+0x2c`); a1 ≠ 0 → objek dibuang dari slotnya
                // dan perintah "hancurkan" (kode 0x37) diantrekan SESUDAH gerak/efek yang sedang jalan selesai (`FUN_00479420`, `FUN_0047a180`) [V kode exe]. Adegan Mayo (Chika pergi, Angel masuk):
                // `0x13a(53, alfa→0)`, `0x127(53, −400)`, `0x126(53, 1)`, `0x123(54, 53)` — Chika harus memudar dan bergeser keluar, dan geser −400 tidak boleh ikut ke sprite baru di layer itu.
                let targets = layer < 0 ? scene.sprites.keys.filter { $0 < 1000 }.sorted() : (scene.sprites[layer] != nil ? [layer] : [])
                for l in targets {
                    if arg(args, 1) != 0, tweens.contains(where: { $0.target.spriteLayer == l }) {
                        detachLeavingSprite(l)
                        let key = nextGhostLayer - 1
                        if let i = tweens.indices.filter({ tweens[$0].target.spriteLayer == key }).max(by: { tweens[$0].start + tweens[$0].duration < tweens[$1].start + tweens[$1].duration }) { tweens[i].removeAtEnd = true }
                    } else {
                        scene.sprites[l] = nil; shakes[l] = nil
                        tweens.removeAll { $0.target.spriteLayer == l }
                    }
                }
            } else if f == 0x122, !effectsInstant, !scene.hidden, spriteFrames(arg(args, 2)) > 0 {
                // fade keluar: alfa 1 → 0 lalu sprite dihapus; a3 = 0 → tunggu
                let fade = spriteFrames(arg(args, 2))
                let targets = layer < 0 ? Array(scene.sprites.keys) : (scene.sprites[layer] != nil ? [layer] : [])
                for l in targets {
                    startTween(.spriteAlpha(l), to: 0, frames: fade, removeAtEnd: true)
                    // gerak keluar: menuju posisi dasar + offset arah a1 (1…8) selama fade (FUN_004220b0) [V]
                    if let off = directionOffset(arg(args, 1)) {
                        startTween(.spriteSlideX(l), to: off.x, frames: fade); startTween(.spriteSlideY(l), to: off.y, frames: fade)
                    }
                }
                if arg(args, 3) == 0, !targets.isEmpty { beginWait({ [unowned self] in !self.tweens.contains { $0.target.spriteLayer != nil && (layer < 0 || $0.target.spriteLayer == layer) } }, &r) }
            } else {
                if layer < 0 { scene.sprites.removeAll(); shakes = [:] } else { scene.sprites[layer] = nil; shakes[layer] = nil }
                tweens.removeAll { if case .spriteAlpha(let l) = $0.target { return layer < 0 || l == layer } else { return false } }
            }
        case 0x123:
            // Func123_SwapSpriteLayers 0x44b920 (a, b, waktu, tunggu): blok layer ditukar; tiap sprite bergerak linear dari posisi dasar layer asalnya ke posisi dasar layer barunya selama
            // `waktu`·3/5 frame (FUN_00422310 → FUN_00476340) [V]; sprite di layer berbendera standpos ≠ 0 (di luar layar) dibuang sesudah tiba; a3 = 0 → tunggu (jenis 1).
            let a = arg(args, 0), b = arg(args, 1)
            // exe: catatan sprite kedua layer ditukar, tetapi objeknya (dan geraknya) hanya ditukar bila objek di layer `a` ADA (`FUN_0044e5d0` hanya di cabang itu; cabang objek-`a`-kosong =
            // `FUN_004846f0` = fungsi kosong). Jadi bila layer `a` kosong, sprite di `b` tetap di tempatnya (adegan sungai Gakuto–Yukie: `0x123(57, 54)` dengan 57 kosong tidak memindahkan
            // Yukie; `showSprite(54)` berikutnya cuma mengganti gambarnya, dulu muncul dua Yukie) [V kode exe `Func123_SwapSpriteLayers`].
            // Sprite yang sedang MENINGGALKAN layar (gerak keluar/fade keluar dengan hapus-di-akhir) sudah dikosongkan dari catatan layarnya di exe (`R[layer] = −1` bila layer berflag standpos ≠ 0,
            // atau `0x122`), sedangkan objeknya meneruskan gerak sendiri lalu hilang. Di sini ia dipindah ke kunci bayangan (layer asli tetap untuk jangkar) supaya penukaran berikutnya
            // menganggap slotnya kosong (adegan Momoyo+Koyuki pergi: `0x123(57,30)` lalu `0x123(52,30)`; dulu Koyuki ditukar kembali masuk ke layar) [V kode exe + jejak].
            if a != b { for l in [a, b] where scene.sprites[l] != nil && tweens.contains(where: { $0.removeAtEnd && $0.target.spriteLayer == l }) { detachLeavingSprite(l) } }
            if a != b, scene.sprites[a] == nil { return nil }
            let sa = scene.sprites[a], sb = scene.sprites[b]
            // gerak/efek yang masih berjalan ikut sprite-nya (adegan perkenalan heroine: `0x127(57, …, +800)` untuk Yukie masih berjalan saat Chris ditukar ke layer 57; dulu menggeser Chris keluar layar)
            if a != b { for i in tweens.indices where tweens[i].target.spriteLayer == a || tweens[i].target.spriteLayer == b { tweens[i].target = tweens[i].target.swappingSpriteLayers(a, b) } }
            scene.sprites[a] = sb.map { var s = $0; s.layer = a; return s }
            scene.sprites[b] = sa.map { var s = $0; s.layer = b; return s }
            let table = assets.resolver.tables.standPos
            let frames = spriteFrames(arg(args, 2))
            let slide = !effectsInstant && frames > 0
            for (l, other) in [(a, b), (b, a)] {
                shakes[l] = nil      // juga untuk layer yang menjadi kosong: getar terus-menerus yang tertinggal menempel ke sprite berikutnya di layer itu (adegan Yamato–Momoyo malam hari) [V render + tes]
                guard scene.sprites[l] != nil else { continue }
                tweens.removeAll { switch $0.target { case .spriteSlideX(let x), .spriteSlideY(let x): return x == l; default: return false } }
                let offscreen = l >= 0 && l < table.count && table[l].flag != 0
                // Objek `b` (sprite yang tadinya di `b`, kini di `a`) hanya digerakkan bila `R[b]` sesudah penukaran ≥ 0: catatan itu = catatan `a` lama dan DIKOSONGKAN bila `b` berflag standpos ≠ 0
                // (`Func123_SwapSpriteLayers`: `if (flag[b]) R[b] = −1` lalu `if (-1 < R[b] && obj[b])` baru `FUN_00422310`). Tanpa gerak ia tetap di posisi fisik lamanya (jangkar `b`, di luar layar)
                // walau terdaftar di layer `a`: adegan Chris menangis (`showSprite(30, Chris)` sebagai wajah saja, lalu `0x123(54|57|53, 30)`) tidak boleh memunculkan Chris kedua di layar [V kode exe + laporan foto].
                let bFlagged = b >= 0 && b < table.count && table[b].flag != 0
                if l == a, a != b, bFlagged, let phys = standPosition(b), let to = standPosition(l) {
                    let old = sb
                    scene.sprites[l]?.slideDX = phys.x + (old?.slideDX ?? 0) - to.x; scene.sprites[l]?.slideDY = phys.y + (old?.slideDY ?? 0) - to.y
                    continue
                }
                let oldSlide = l == a ? (sb?.slideDX ?? 0, sb?.slideDY ?? 0) : (sa?.slideDX ?? 0, sa?.slideDY ?? 0)
                if slide, a != b, let from = standPosition(other), let to = standPosition(l) {
                    // gerak `0x127` yang masih berjalan DIGANTI oleh gerak tukar: `FUN_00476340` memulai penghitung baru dari posisi sekarang ke posisi dasar layer baru + offset TERSIMPAN di objek
                    // (`+0x698/+0x69c` = (x, y) `0x127` terakhir, diisi seketika oleh `FUN_00422f50`, BUKAN offset yang sedang berjalan) selama waktu tukar. Objek `a` (kini di `b`) juga dikosongkan
                    // antreannya (`CActionObject_FlushQueue`); objek `b` hanya gerak yang sudah berjalan [V kode exe]. Adegan voli: `0x127(29|30, 50, 0, 400)` lalu `0x123(30, 0)`, `0x123(29, 1)` —
                    // sprite wajah-saja turun 400 px selama waktu tukar (12 frame), bukan 30 frame (dulu keduanya jalan bersamaan: sprite melintas layar jauh lebih tinggi lalu terus turun di luar layar).
                    let movedA = l == b
                    let curOff = (x: Double(scene.sprites[l]?.offsetX ?? 0), y: Double(scene.sprites[l]?.offsetY ?? 0))
                    var finalOff = curOff
                    for t in tweens { if t.target == .spriteX(l) { finalOff.x = t.to } else if t.target == .spriteY(l) { finalOff.y = t.to } }
                    tweens.removeAll { ($0.target == .spriteX(l) || $0.target == .spriteY(l)) && (movedA || $0.start <= frameCount) }
                    scene.sprites[l]?.offsetX = Int(finalOff.x.rounded()); scene.sprites[l]?.offsetY = Int(finalOff.y.rounded())
                    scene.sprites[l]?.slideDX = from.x + oldSlide.0 + curOff.x - to.x - finalOff.x; scene.sprites[l]?.slideDY = from.y + oldSlide.1 + curOff.y - to.y - finalOff.y
                    startTween(.spriteSlideX(l), to: 0, frames: frames, removeAtEnd: offscreen); startTween(.spriteSlideY(l), to: 0, frames: frames)
                } else if offscreen { scene.sprites[l] = nil }
            }
            if arg(args, 3) == 0, slide { beginWait({ [unowned self] in !self.tweens.contains { $0.target.spriteLayer == a || $0.target.spriteLayer == b } }, &r) }
        case 0x4e:
            let layer = arg(args, 0)
            if layer < 0 { scene.images.removeAll() } else { scene.images[layer] = nil }
            tweens.removeAll { if case .imageAnim(let l) = $0.target { return layer < 0 || l == layer } else { return false } }      // objek dihancurkan: jam animasinya ikut berhenti
        case 0x44:
            if let file = str(vm, args, flags, 1) {
                if !assets.has(file) { stats.missingAssets += 1 }
                var img = ImageState(layer: arg(args, 0), file: file, x: arg(args, 2), y: arg(args, 3), flags: arg(args, 4))
                img.alpha = 1; img.alphaImplicit = true
                tweens.removeAll { $0.target.imageLayer == img.layer }      // objek baru: efek objek lama pada layer ini hilang bersamanya
                scene.images[arg(args, 0)] = img
            }
        // --- audio
        case 0x180, 0x17e:
            // exe `FUN_00442500` (a0 = indeks bgm, a1 = waktu fade-masuk, a2 = volume %): bila BGM yang sama masih berbunyi (volume > 0) tidak ada yang terjadi (tanpa mulai ulang);
            // lainnya objek CBGM baru (`FUN_0041c1d0`) dengan fade-masuk `a1·3/5` frame; tabel 0x164/0x165 ("sudah didengar") ← 1 [V]
            if let b = assets.resolver.bgm(arg(args, 0)) {
                let file = b.entry.id + ".ogg"
                scene.bgm = file
                let vol = Double(arg(args, 2))
                if bgmId == arg(args, 0), bgmVolumePercent > 0 { stats.bgmRestartsSkipped += 1 }
                else {
                    bgmId = arg(args, 0); bgmVolumePercent = vol; bgmTrack = Int(b.entry.b); bgmStarts += 1
                    tweens.removeAll { $0.target == .bgmFade || $0.target == .bgmVolume }
                    let fadeFrames = gameFrames(arg(args, 1))
                    bgmFade = (effectsInstant || fadeFrames <= 0) ? 1 : 0
                    audio.setBGMGain(Float(currentBGMGain()))
                    audio.playBGM(name: file) { [assets] in assets.data(file) }
                    if bgmFade < 1 { startTween(.bgmFade, to: 1, frames: fadeFrames) }
                }
                if flagTables[0x164]?[args[0]] ?? 0 == 0 { flagTables[0x164, default: [:]][args[0]] = 1 }   // exe: tabel 0x164/0x165 = BGM sudah didengar
            } else { stats.missingAssets += 1 }
        case 0x182:
            // `FUN_00442700` (a0 = waktu, a1 ≠ 0 → tunggu): [0x6322bc] ← −1; BGM berhenti (fade-keluar `a0·3/5` frame, DUGAAN: kode objek CBGM `FUN_0041c8d0` tidak dibaca); a1 ≠ 0 → tunggu 0x4000
            scene.bgm = nil
            let fadeFrames = gameFrames(arg(args, 0))
            if bgmId != nil, !effectsInstant, fadeFrames > 0 {
                bgmId = nil
                startTween(.bgmFade, to: 0, frames: fadeFrames, removeAtEnd: true)
                if arg(args, 1) != 0 { beginWait({ [unowned self] in !self.tweens.contains { $0.target == .bgmFade } }, &r) }
            } else { stopBGMNow() }
        case 0x192:
            // `FUN_004429d0` (a0, a1): `ctx+0xd8` = a0 (< 0 → −1), `g_ScriptWaitState = 0x4000`; `UpdateScriptRunner`: a0 < 1 → tunggu objek BGM (`DAT_0064b73c`) hilang = fade-keluar `0x182` selesai;
            // a0 ≥ 1 → tunggu posisi BGM ≥ a0 (tak dipakai korpus: 8 panggilan, semuanya `(−1, 0)` sesudah `0x182`) [V kode exe]
            if arg(args, 0) < 1 { beginWait({ [unowned self] in !self.tweens.contains { $0.target == .bgmFade } }, &r) }
        case 0x18e: scene.bgm = nil; stopBGMNow()   // 0x18e: `[0x6322bc] ← a0?, [0x6322c0] ← 0` dan objek BGM dilepas seketika
        case 0x184:
            // (a0 = waktu, a1 = volume %): `[0x6322c0] ← a1` dan counter volume objek BGM → a1 selama a0·3/5 frame (`FUN_0041c940`) [K]
            if bgmId != nil { startTween(.bgmVolume, to: Double(arg(args, 1)), frames: gameFrames(arg(args, 0))) }
        case 0x1:
            // exe FUN_00438430: simpan flag baca, memset tabel adegan (sprite, layer gambar, teks), indeks latar −1, kedalaman call −1, mode galeri 0
            let bgm = scene.bgm
            scene = SceneState(); scene.bgm = bgm
            tweens = []; shakes = [:]; waitCheck = nil; pendingFrom = nil
            frames.removeAll(); galleryPlayback = false; choiceMenu = nil; layerMenu = nil
        case 0x177:
            // `FUN_0044ac80(a0 = saluran, a1, a2)`: kosongkan nama saluran SE lalu hancurkan objek suaranya (`FUN_0044aa00` menyimpannya di tabel yang sama); a0 < 0 = semua saluran.
            // a1 (100/0/20 …) tidak dibaca fungsi itu (berhenti seketika); a2 ≠ 0 akan menunggu (0x1000), selalu 0 di korpus [V kode exe]. Dulu diabaikan: nada dering terus berbunyi sampai habis.
            audio.stopSEChannel(arg(args, 0))
        case 0x13: uiEnabled = true
        case 0x14: uiEnabled = false
        case 0x26: inputLocked = false
        case 0x27: inputLocked = true; lockedWaitFrames = 0
        case 0x28: skipLockedFlag = false
        case 0x29: skipLockedFlag = true
        case 0x17c:
            // `FUN_0044adc0`: `g_ScriptWaitState = 0x1000` (menunggu objek SE selesai; `ctx+0xd0` = a0 = saluran, −1 = semua). Dulu tanpa efek: skrip lanjut sementara SE masih berbunyi
            // (mis. `playSE` lalu `0x17c(-1)` sebelum pesan/adegan berikut). 26 panggilan di korpus [V kode exe; syarat selesai = padanan D].
            let ch = arg(args, 0)
            beginWait({ [unowned self] in !self.audio.isSEPlaying(ch) }, &r)
        case 0x17b:
            // `Func17b_ClearAnimObject` (`0x44ad80`, nama lama keliru): a0 ≥ 0 = kosongkan nama saluran lalu hancurkan objek SE saluran itu (seperti `0x177`); a0 < 0 → `FUN_004208a0` =
            // hancurkan semua objek SE berkanal < 0, yaitu semua `playSE`/`0x174`. 602 dari 617 panggilan memakai −1. Dulu diabaikan sehingga dering telepon (SE048, 29 dtk) terus berbunyi
            // setelah skrip menghentikannya ("My phone rang … I'll call him back later") [V kode exe].
            if arg(args, 0) < 0 { audio.stopSE() } else { audio.stopSEChannel(arg(args, 0)) }
        case 0x174, 0x175, 0x176:
            // `0x176` (1× di korpus, `(2, id, 100, 100, 0, 0, 100, 0)`): bentuk panjang `FUN_0044ab40` dengan saluran = a0 — dimainkan seperti `0x175` [D]
            let isChannel = f != 0x174
            if let id = str(vm, args, flags, isChannel ? 1 : 0) {
                let file = assets.resolveSE(id + ".ogg")
                if !assets.has(file) { stats.missingAssets += 1 }
                // volume SE: `AudioMix.seTerm` (a1 di 0x174, a2 di 0x175 = persen; 0x175 a4 = laju/pitch % belum diterapkan)
                let g = AudioMix.gain(masterConfig: masterVolume, v: AudioMix.seTerm(volumePercent: arg(args, isChannel ? 2 : 1), cfg: seVolume))
                if isChannel { audio.playSEChannel(arg(args, 0), name: file, volume: Float(g)) { [assets] in assets.data(file) } }
                else { audio.playSE(name: file, volume: Float(g)) { [assets] in assets.data(file) } }
            }
        // --- fungsi sistem
        case 0xa:
            if arg(args, 0) == 0 { pending = .quit; r.yield = true } else {
                requestExit(); r.yield = true
            }
        case 0xc:
            stats.randCalls += 1
            r.value = Int32(random.next(below: arg(args, 0)))     // (seed>>16 & 0x7fff) % a0: [0, a0) terverifikasi (disassembly)
        case 0x33: r.value = (galleryPlayback && replayIndex >= 0) ? 1 : 0
        case 0x34: r.value = (galleryPlayback && eventIndex >= 0) ? 1 : 0
        // pembaca properti layer gambar `[0x57f1a8/0x57f1e0/0x57f1e4 + layer·0x1c4]`: terisi? (`Func_44` menulis a4 ke +0x1a8, x ke +0x1e0, y ke +0x1e4; `0x4f` memperbarui x, y) [V kode; dipakai `charselect.bin`]
        case 0x8e: r.value = scene.images[arg(args, 0)] != nil ? 1 : 0
        case 0x86: r.value = Int32(truncatingIfNeeded: scene.images[arg(args, 0)]?.x ?? 0)
        case 0x87: r.value = Int32(truncatingIfNeeded: scene.images[arg(args, 0)]?.y ?? 0)
        case 0x15f:
            let i = args.first ?? 0
            r.value = sysRegs[i] ?? 0                              // g_SysRegs[a0] (nilai awal 0: .bss, dugaan)
            r.unknown = sysRegsUnknown.contains(i)
        case 0x15e:
            let i = args.first ?? 0
            sysRegs[i] = args.count > 1 ? args[1] : 0
            if unknownArg(1) { sysRegsUnknown.insert(i) } else { sysRegsUnknown.remove(i) }
        case 0x160, 0x162, 0x164, 0x166, 0x168:
            let i = args.first ?? 0
            flagTables[f, default: [:]][i] = args.count > 1 ? args[1] : 0
            if unknownArg(1) { flagUnknown[f, default: []].insert(i) } else { flagUnknown[f]?.remove(i) }
        case 0x161, 0x163, 0x165, 0x167, 0x169:
            let setter = f - 1, i = args.first ?? 0
            r.value = flagTables[setter]?[i] ?? 0
            r.unknown = flagUnknown[setter]?.contains(i) ?? false
        // --- lompat dan panggilan entri/script
        case 0x16a:
            guard let name = str(vm, args, flags, 0) else { return "gotoScript: nama script bukan string" }
            if unknownArg(1) { return "gotoScript: id entri bergantung pada nilai tak diketahui" }
            return switchScript(name, entry: Int32(arg(args, 1)), params: Array(args.dropFirst(2)), &r)
        case 0x16b:
            let row = arg(args, 0)
            guard row >= 0, row < assets.eventRows.count else { return "gotoEventRow: baris \(row) di luar event.dat" }
            let e = assets.eventRows[row]
            return switchScript(e.script, entry: e.entry, params: Array(args.dropFirst(1)), &r)
        case 0x16c:
            if unknownArg(0) { return "gotoEntry: id entri bergantung pada nilai tak diketahui" }
            // exe: `LoadScriptEntry` → `CDecode_FindEntry()` gagal → `FUN_004846f0` (fungsi kosong): TIDAK melompat dan skrip terus ke instruksi berikut (satu rujukan di korpus: `act_b` entri 10 sesudah
            // pilihan "Things weren't bad…", hanya terjangkau bila hasil pilihan di luar 0…2). Dulu berhenti dengan galat [V kode exe].
            if !vm.enter(entryId: args[0], args: Array(args.dropFirst())) { logEvent("gotoEntry: entri \(args[0]) tidak ada — diabaikan seperti exe (`FindEntry` gagal)") }
        case 0x16d:
            guard let name = str(vm, args, flags, 0) else { return "callEffect: nama script bukan string" }
            guard frames.count < 16 else { return "callEffect: tumpukan frame penuh (16)" }
            guard let c = ctx else { return "tak ada konteks" }
            frames.append(.effect(caller: c)); stats.maxFrameDepth = max(stats.maxFrameDepth, frames.count)
            return switchScript(name, entry: Int32(arg(args, 1)), params: Array(args.dropFirst(2)), &r, keepFrames: true)
        case 0x16e:
            guard frames.count < 16 else { return "callEntry: tumpukan frame penuh (16)" }
            if unknownArg(0) { return "callEntry: id entri bergantung pada nilai tak diketahui" }
            frames.append(.local(vm.snapshot())); stats.maxFrameDepth = max(stats.maxFrameDepth, frames.count)
            guard vm.enter(entryId: args[0], args: Array(args.dropFirst())) else { return "callEntry: entri \(args[0]) tidak ada" }
        case 0x16f:
            guard let fr = frames.popLast() else { return "return tanpa frame" }
            switch fr {
            case .local(let st): vm.restore(st)
            case .effect(let caller): ctx = caller; currentScriptName = caller.script.name; r.yield = true
            }
        default: break
        }
        return nil
    }

    private func switchScript(_ name: String, entry: Int32, params: [Int32], _ r: inout ScriptHostResult, keepFrames: Bool = true) -> String? {
        guard let ls = assets.script(named: name) else { return "script tidak ditemukan di arsip: \(name)" }
        let c = Context(script: ls)
        guard c.vm.enter(entryId: entry, args: params) else { return "entri \(entry) tidak ada di \(name)" }
        ctx = c; currentScriptName = ls.name; r.yield = true
        return nil
    }
}
