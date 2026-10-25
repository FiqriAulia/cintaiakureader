# Pemutar adegan minimal (fase 5, diperluas di fase 6, 7 dan 8)

Target `CintaiAkuReaderPlayer` (pustaka: SwiftUI + ImageIO + CoreText + AVFoundation, tanpa AppKit, supaya bisa dipindah ke iPad) dan `cintaiakureader-player` (aplikasi macOS kecil).
Memakai `ScriptInterpreter` fase 4b apa adanya; semua aset lewat `GameAssets` → `CintaiAkuReaderLibrary(policy: .firstWins)` (urutan arsip engine) + `AssetResolver`. Tidak ada yang diekstrak ke disk.

```
swift run cintaiakureader-player [folder-game]          # env: CINTAIAKUREADER_GAME_DIR
swift test --filter CintaiAkuReaderPlayerTests           # env: CINTAIAKUREADER_RENDER_DIR=<folder> menulis PNG hasil render
```
Kontrol: klik/ketuk kanvas = maju pada pesan; klik tombol pilihan `0xa9` dan tombol layer `0xab` (judul) langsung di kanvas; **Boot** (slot script awal `system.dat`), **Step 1 CALL**, **Keluar** (jalur `act_r`), **Debug** (nilai manual, paksa kondisi), **Senyap**. Panel kanan = log CALL (fungsi, argumen terselesaikan ke aset, warna menurut dukungan). Tanpa save/load, backlog, skip, galeri, animasi transisi.

## Susunan
| berkas | isi |
|---|---|
| `GameAssets.swift` | arsip, tabel `.dat`, `system.dat` (slot boot), `event.dat` (baris untuk `0x16b`), cache script (`LoadedScript`), dekode gambar dari `Data`, font game (`MotoyaLMaruM.ttf` dari folder game) |
| `PlayerEngine.swift` | `ScriptHost`: semua fungsi script, frame panggilan (maks 16), keadaan adegan, log CALL, statistik, mode debug |
| `PlayerSupport.swift` | tabel dukungan fungsi, `RandomSource`/`LCGRandom`, penyaring tag teks pesan |
| `AudioSink.swift` | `AVAudioOutput` (AVAudioPlayer dari `Data`), `NullAudio`, `RecordingAudio` (tes) |
| `SceneRenderer.swift` | komposit 800×600: latar, sprite, gambar berkas, jendela pesan (dipakai UI dan tes PNG) |
| `PlayerModel.swift`, `PlayerView.swift` | SwiftUI: kanvas aspect-fit, banner, log, panel debug |

## Dukungan fungsi (label dari script-format.md §11–§12)
| tingkat | fungsi |
|---|---|
| didukung (terverifikasi) | `0x1` reset adegan, `0xa9` menu pilihan (A ← indeks slot / −1 / −2), `0xab` menu tombol layer (callback entri + A ← id layer), `0x6c` layer bisa diklik, `0x2e` waktu lokal → register sistem, `0x1e` suara sistem, `0x159` pesan, `0xae` latar (+ flag `0x162`), `0x120` sprite, `0x122/0x126` sembunyi sprite, `0x123` tukar layer, `0x4e` kosongkan layer gambar, `0x180/0x182` BGM, `0x174/0x175` SE, `0x16a–0x16f` lompat/call/return (frame maks 16), `0x15e/0x15f` register sistem, `0x160/162/164/166/168` setter flag, `0x33/0x34` predikat mode (0 di luar galeri), `0xa` keluar, `0xc` rand `[0,n)` |
| didukung (dugaan, ditandai di log/banner) | `0x18e` (hentikan kanal BGM A), `0x157/0x158` jendela pesan, `0x15a` teks tanpa pembicara, `0xa8` label pilihan, `0x44` gambar berkas (koordinat = sudut kiri-atas: dugaan), `0x45` bagian `.spm` (geometri terverifikasi, jangkar dugaan-kuat), `0x17e`, `0x121`, getter flag `0x161/163/165/167/169` |
| dipotong (cut; efek visual dilewati, dihitung di banner) | transisi `0xc0 0xd6 0xe0–0xe5 0xeb 0xf5 0xf0 0xf2`, `0x127` gerak sprite, `0x13a` efek sprite, `0x13c` tunggu aksi sprite, `0xf` tunggu, `0x64 0x6e 0x11 0x12 0xba–0xbf 0xb4–0xb8 0x192`; keluarga fase 7: `0xb0–0xb3`, `0xc0–0x11f` (transisi), `0x4f–0x68` (aksi layer gambar), `0x6f–0x7f`, `0x128–0x14a` (aksi sprite) |
| tanpa efek di player | `0x13 0x14 0x17b 0x25 0xaf 0x0`; fase 7: `0x84 0x6d 0x177 0x91 0x23 0x26–0x2b 0x21 0x22 0x81 0x82 0x17c 0x184` (objek yang dioperasikan tak pernah dibuat, atau hanya bendera) |
| belum didukung (fase 7: **11 id, 29 dari 224.099 panggilan** di korpus) | `0x3 0x4 0x5 0x6 0x7 0x8` (layar sistem/menu galeri), `0xe` (video `.mpg`), `0x1a 0x2c 0x2d` (UI), `0x176` (objek animasi); semua lainnya. Hasilnya **tidak ditebak**: ditandai tak diketahui; bila sebuah percabangan bersyarat bergantung padanya, eksekusi berhenti dengan pesan jelas (`.unknownValueBranch`) |
Hasil pilihan `0xa9`/`0xab` **sudah diketahui** (fase 6, [script-format.md §13.2](script-format.md)): menu menulis register A secara tak langsung; player meniru dengan `PlayerEngine.choose(slot)` (A ← indeks slot), `chooseLayer(layer)` (callback entri, A ← id layer) dan `cancelMenu()` (A ← −1). Tombol pilihan digambar sebagai tombol SwiftUI di kanvas (tata letak dari kode; gaya dan ukuran font dugaan); tombol layer = area klik transparan di atas bagian `.spm` yang digambar. Mode debug (nilai manual, "paksa kondisi") tetap ada untuk fungsi tak dikenal.

**Pelacakan nilai tak diketahui** (`ScriptInterpreter.trackUnknown`, opsional; default mati): nilai kembali fungsi tak dikenal "mencemari" register, tumpukan, dan variabel yang diturunkan darinya; hanya percabangan bersyarat (op 2, 33, 39) yang menghentikan eksekusi. Fungsi tak dikenal yang hasilnya tak dipakai tidak menghentikan apa pun.

## Render (label per butir: [V] terverifikasi, [K] dugaan-kuat, [D] dugaan; referensi = satu tangkapan layar asli dari pengguna)
- Jendela pesan: irisan atas `messagewindow.png` (System.pac, 760×165 termasuk bayangan) di x=20, atas y≈425; teks mulai x≈175, baris pertama y≈492, jarak baris ≈38, nama y≈455; teks putih bergaris tepi gelap, font game.
- Wajah (Face.pac, 260×260) diskalakan ≈190 px di kiri-bawah (0, 410); berkas wajah = `stand.dat[spriteId].faceFile` dari argumen `a1` `0x159`.
- Sprite (fase 7, [script-format.md §14.1](script-format.md)): jangkar = `standpos[layer]` + (x, y) (`0x121.a2/a3`; `0x120` = (0, 0)), skala = `0x121.a4` (%; di luar 100 = dugaan); tiap sel `.spm` digambar di jangkar + rect `dest`. Layer 57 = tengah (400, 600), 53/54 = 200/600, 29/30 = di luar layar. Arah masuk (`0x120.a2` / `0x121.a5`) hanya gerak masuk: tidak ditiru. Urutan gambar = layer naik (dugaan; kunci urut di exe naik bersama layer). Terverifikasi terhadap tangkapan layar asli: pergeseran terbaik (0, 0), MSE sprite 111.
- Sprite **variant ≠ 0** (60% pemanggilan `0x120`) kini digambar lewat geometri `.spm` (§13.4): badan + PNG bagian kecil (mata/mulut) di rect `dest`; banner menghitungnya. Hanya bila `.spm` hilang/tak valid dilewati dan dihitung (0 kali pada data uji).
- Latar: `visual.dat[index].file`; overlay (kolom 9, di 2.809 dari 7.213 `0xae`) digambar di offset kolom 10/11 sebagai sudut kiri-atas (dugaan-kuat, 578/578 baris konsisten). Argumen `a1/a2` ≠ nilai umum (cermin/skala) dihitung dan diabaikan.
- Tombol judul: `0x45` menggambar bagian `.spm` di jangkar (x, y) (a2 = indeks bagian); lima tombol `TitleMenu.spm` tampil dan bisa diklik.
- Teks pesan (fase 7, §14.3): font game 26 px, advans Latin 11 px (skala horizontal 11/13), bobot tebal, tepi gelap sebagai stroke di belakang, isi bergradasi vertikal; garis dasar 495/533, x isi 176, nama (165, 455); wajah 260 px (skala 1,0) di (−5, 382). Semua diukur dari satu tangkapan layar asli: dugaan-kuat; parameter `CreateFontA` (bobot 900, lebar = sel/2) dari exe.
- Jendela pesan: garis di bawah tiap baris teks (`messageline.png`) dan bunga di kanan-bawah (`messageicon.png`, bingkai 0, saat menunggu klik): aset nyata dari `System.pac`, posisi dan waktu tampil dugaan dari satu tangkapan layar.
- `0x4e` mengosongkan layer **gambar** (`0x44`), bukan sprite: sprite dihapus oleh `0x122/0x126` (dari kode, §11.11; berbeda dari asumsi brief).

## Audio
OGG Vorbis **terbaca native** di macOS 26.7: `AVAudioFile`, `AVAudioPlayer(contentsOf:)` dan `AVAudioPlayer(data:)` (dari memori) semua berhasil pada BGM, SE, dan voice contoh (BGM 205 s, SE 0,13 s, voice 2,7 s; 44,1 kHz stereo). **iOS belum diuji** (tidak ada simulator/perangkat di sesi ini); bila gagal di iPad, usul: libvorbis/stb_vorbis via SwiftPM sebagai `AudioSink` pengganti sebelum menambah dependensi. BGM diulang (`numberOfLoops = -1`): dugaan.

## Hasil uji bertahap
**(a) boot** (`system.bin` entri 0 = slot 1 `system.dat`): berhenti di menu `0xab` setelah **90 CALL, semuanya didukung** (12 cut, 30 dugaan; fase 5: 63 didukung, 27 tidak), 2 panggilan rand, 1 frame lokal (`0x16e`, `0x16f`, `0x16c`) benar. Layar judul tampil (lima tombol `TitleMenu.spm` bagian 0,1,2,3,5). Klik tiap tombol (40 klik otomatis): 748 CALL dan cerita jalan (fungsi tak didukung: `0x84`×103 `0x6d`×22 `0x7e`×16 `0x26`×6 `0x131`×5 …), kembali ke menu ×2 (93 CALL), pilihan `0xa9` (194 CALL), keluar (`quit`, 128 CALL). Rinci di §13.3.
**(b) jalur keluar**: `act_r` entri 0 dengan `LCGRandom` berseed tetap. Seed 1…40: 30 id segmen berbeda, jalur khusus 1060 ×5 (= hitungan manual rumus). Semua 25×106 = **2.650** pasangan `(rand25, rand106)` lewat engine → tepat 106 id (cocok dengan tes VM). Satu segmen penuh (id 40): **24 CALL, semua didukung**, 3 pesan, BGM dan voice ada di arsip, `0x168` menandai 1 event; ekor `0x34()` = 0 → `0xa(1)` → `quit`. Dengan `galleryPlayback = true` dan `eventIndex ≥ 0`: `0x34()` = 1 → `gotoScript("System.bin", 15)`; lalu `System.bin#15` berhenti di antarmuka judul yang sama (101 CALL, 78 didukung).
**(c) render** (`act_t` entri 105): latar + 2 sprite (1 sprite-bagian dilewati) + BGM + voice; 5 pesan, **21 CALL, 20 didukung**; berhenti di `0xa9` (pilihan, 2 label `0xa8`); kini kedua sprite digambar penuh (badan + bagian). Pilihan: pada 4 script cerita berbeda tiap slot menuju jalur berbeda (`ChoiceTests`). Hasil render PNG 800×600 dan tampilan SwiftUI diperiksa (tes `RenderTests`).

## Uji bertahap (fase 7, sebelum → sesudah)
Boot: 90 CALL, 90 didukung (tak berubah; berhenti di menu `0xab`). Tombol Start (40 klik): 748 CALL, 12 id tak didukung → 0; dengan 400 klik: **2.097 CALL, 401 pesan, tidak berhenti**. Tombol kembali-ke-menu: 93 CALL (`0x3`/`0x4` ×1, layar sistem). Tombol pilihan: 194 CALL (tak didukung 3 id → 0). Tombol keluar: 128 CALL, `quit`. Entri `act_t` 105: 21 CALL, 20 → 21 didukung, berhenti di `0xa9`. Rinci: [script-format.md §14.2](script-format.md).

## Fase 8: efek berwaktu, transisi, bar kontrol, kontrol dasar
Detail dan alamat Ghidra: [script-format.md §15–§16](script-format.md). Catatan bahan uji: empat tangkapan asli yang disebut di brief tidak terlampir pada sesi itu, jadi tidak ada angka selisih piksel baru; yang diverifikasi adalah keadaan menurut kode dan data (mis. keadaan di CALL 324 alur Start).
- **Jam game:** `PlayerEngine.realtime` (UI) menjalankan efek lewat `advance(frames:)` 60×/detik; fungsi tunggu menahan skrip (`.waitingEffect`); klik = lewati efek (dugaan). Tanpa `realtime` (tes, "Jalankan sampai CALL n") efek langsung mencapai keadaan akhir. Satuan waktu argumen: `frame = t·3/5` (1/100 detik bila 60 fps).
- **Transisi:** 58 id (`0xba…0xf5`) → adegan masuk/keluar-hitam/keluar-putih (`g_SceneHidden`); fade alfa (jenis wipe tidak ditiru); crossfade dari adegan lama untuk transisi masuk.
- **Gambar:** layer gambar baru beralfa 0; `0x64` tween alfa, `0x4f` gerak, `0x84` ganti bagian animasi; **sprite:** fade masuk/keluar, `0x127` tween offset, `0x131` getar (arah acak/tetap, amplitudo meluruh).
- **Jendela gaya simple:** `0x157 [1,0]` (604 panggilan) → jendela "シンプル表示" (`Interface.spm` gerakan 1), wajah tetap tampil; bukan keterangan tengah-layar (koreksi di script-format.md §18.1).
- **Bar kontrol:** `controlbar.png` + tombol `button.dat` 3–13 dari `Interface.spm` di (195, 570) (posisi dari data; tampil selalu: dugaan); backlog/auto/skip/simpan/muat/tutup berfungsi, tombol lain inert.
- **Tombol pilihan:** aset nyata `selectmenu.png` irisan-tiga (bagian 99–101, tinggi 47, jarak 50); warna teks dugaan; keadaan hover tidak ditiru.
- **UI:** tombol "Jalankan sampai CALL n" (berhenti tepat sesudah CALL ke-n selesai, efek dipercepat) dan "Salin log" (papan klip lewat closure `copyToClipboard`, diisi aplikasi macOS), Auto, Skip, Backlog, Simpan/Muat (slot 1–9).

## Siap port ke iPad (hanya daftar; target iOS belum dibuat)
**Sudah bebas macOS di kode inti:** `Package.swift` sudah mendeklarasikan `iOS(.v16)`; `CintaiAkuReader` hanya memakai Foundation, `Compression` (inflate), `CryptoKit` (hanya `cintaiakureader-cli`); `CintaiAkuReaderPlayer` hanya Foundation, CoreGraphics, CoreText, ImageIO, AVFoundation, SwiftUI. Satu-satunya `AppKit` ada di `Sources/cintaiakureader-player/PlayerApp.swift` (`#if canImport(AppKit)`, pengaturan aplikasi macOS). Tidak ada `NSImage/NSColor/NSFont/UIKit` di kode inti.
**API/perilaku yang perlu diperiksa di iPad:**
| butir | catatan | risiko |
|---|---|---|
| OGG Vorbis | `AVAudioPlayer(data:)` membaca OGG di macOS 26.7 (diuji); **iOS belum diuji**; bila gagal perlu dekoder Vorbis (libvorbis/stb_vorbis) di balik `AudioSink` (protokol sudah ada) | **tinggi** |
| Folder game 1–2 GB | `Data(contentsOf:options:.alwaysMapped)` per arsip; di iPad butuh pemilih folder/berkas + bookmark akses aman (security-scoped), tidak ada jalur tetap; sekarang `CINTAIAKUREADER_GAME_DIR` atau argumen | tinggi |
| Font | `MotoyaLMaruM.ttf` dimuat dari folder game lewat `CTFontManagerCreateFontDescriptorsFromData` (tanpa registrasi global; tersedia di iOS); jangan menyertakan font di app (lisensi) | sedang |
| Performa | komposit CoreGraphics 800×600 per kejadian (bukan per frame); teks bertepi memakai klip glyph + gradasi; `.spm` dan gambar di-cache (`NSCache`, 64 gambar); `SpmDocument` di-cache per berkas; layar judul dan jendela pesan jauh di bawah beban perangkat | rendah |
| Masukan | `onTapGesture` dan `Button` sudah berlaku di iOS; `.onHover` di `HitAreaStyle` hanya efek penunjuk (tak berbahaya di iOS); tombol Keluar/Debug dan panel log dirancang untuk jendela macOS 1180×700, perlu tata letak iPad (ukuran Dynamic) | sedang |
| Ukuran logis | kanvas selalu 800×600, `Image(...).aspectRatio(.fit)`; teks tidak bergantung ukuran layar (tes `TextStyleTests` menegaskan 800×600) | rendah |
| Utas | `PlayerModel` `@MainActor`; engine sinkron (tanpa utas latar); pemindaian korpus besar hanya di tes | rendah |
| Tes | `swift test` memakai folder game macOS; di iOS perlu skema uji terpisah atau data uji | sedang |
| Hak/legal | aset game tidak boleh dibundel; hanya pembaca | — |

## Batas yang diketahui
Tanpa animasi transisi dan gerak masuk sprite (arah masuk diabaikan); urutan gambar sprite (layer naik) dan skala `0x121` ≠ 100 dugaan; arti flag `standpos.dat`, flag `0x120.a5` (65536 dst.) dan alfa/skala `a6–a8` belum diketahui; efek cut tidak ditiru (`0x127/0x13a/0x64/0x6e`, keluarga transisi/aksi layer/aksi sprite); gerakan `.spm` (animasi) belum diputar (hanya bagian statis); a1/a2 `0xae` (cermin/skala) belum diterapkan; ikon pesan tidak beranimasi dan waktu tampilnya dugaan; ukuran dan posisi teks diukur dari satu tangkapan layar (ukuran konfigurasi pemain di exe belum ditemukan); layar sistem (`0x3`–`0x8`), video (`0xe`), UI (`0x1a 0x2c 0x2d`), objek animasi (`0x176`) belum didukung; `ImageRenderer` SwiftUI tidak menggambar `Toggle`/`List` (hanya memengaruhi tes PNG tampilan penuh). Di luar lingkup: port iOS penuh, simpan/muat, backlog, lewati, galeri.

## Fase 10 langkah 2: layar sistem digambar di kanvas
Muat/Simpan, Konfigurasi, galeri, jendela konfirmasi, dan bar simpan kanan kini digambar dari aset dan data game di kanvas 800×600 (`GameUI`, `SaveUI`, `ConfigUI`, `GalleryUI`, `DialogUI`), bukan lembar SwiftUI. Inti netral platform: `PlayerModel` menerima peristiwa penunjuk (`pointerMoved/Down/Up`, `scrollWheel`, `escape`) dalam koordinat kanvas; hanya `PointerInput.swift` (AppKit) yang menerjemahkan mouse. Rincian: `docs/script-format.md` §26–§28, `docs/status-fitur.md`.
- Data pemain (`~/Library/Application Support/MajikoiReader`): `config.json` (pengaturan), `read.json` (teks sudah dibaca), **`flags.json`** (tabel flag global galeri), `save_N.json` + `.meta.json` + `.png` (slot 1…100), `auto_N.*` (otomatis 1…10).
- Perubahan perilaku lama (disengaja, tercatat): tabel flag `0x160…0x169` kini global dan tidak ikut dipulihkan saat memuat simpanan; tombol bar kontrol 11/12 membuka menu (bukan simpan/muat langsung ke slot terpilih); `0x2c` simpan otomatis dan `0x2d` didukung.
