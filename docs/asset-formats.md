# Format aset Majikoi (Steam/JAST EN) — fase 3a

Sumber: `Config.pac` (19 berkas `.dat`), `Stand.pac` (6.507 `.spm` + 16.558 `.png`), `Face.pac`, `Visual.pac`, `System.pac`, `Thumbnail.pac`.
Label: **[V]** terverifikasi (konsisten di banyak berkas dan cocok dengan aset/id nyata di 27 script; diuji di `AssetTablesTests.swift`),
**[D]** dugaan, **[?]** belum diketahui. Alat: `cintaiakureader-cli tables|resolve|facedups|spmcheck|spmstats|bgstats|imagesizes <folder game>`.

## 1. Config.pac

Arsip bertipe 3 (zlib); semua entri terkompresi. 19 berkas, 18 di antaranya memakai satu format tabel umum (§2).

| berkas | tersimpan / asli (byte) | skema (S=string, I=int32) | baris | isi |
|---|---|---|---|---|
| `stand.dat` | 140.404 / 1.445.487 | I S S S I | **16.573** | id sprite → nama sprite, wajah, `.spm`, indeks bagian (§3.1) [V] |
| `visual.dat` | 4.621 / 58.875 | I×8 S S I I | **961** | indeks latar → berkas `Visual.pac` (§3.2) [V] |
| `bgm.dat` | 847 / 1.974 | S S I I | **58** | indeks BGM → id `BGMnn` + judul (§3.3) [V] |
| `char.dat` | 3.295 / 25.011 | S I×10 | **477** | id karakter → nama + id sprite awal tiap seri (§3.4) [V] |
| `standpos.dat` | 134 / 1.060 | I I I | 87 | posisi jangkar sprite per layer (x, y, flag) (§3.5) [V] |
| `system.dat` | 1.117 / 4.631 | 498 kolom, 1 baris | 1 | konfigurasi aplikasi: judul, font, **800, 600** (§3.6) |
| `event.dat` | 2.988 / 15.927 | I S S S S I×10 | 156 | galeri event: judul, subjudul, script, id entri (§3.7) [D] |
| `eventmode.dat` | 262 / 632 | I | 156 | `0..155` berurutan [D: daftar indeks] |
| `cgmode.dat` | 1.354 / 11.652 | I×32 | 90 | baris berisi sampai 32 indeks, `-1` = kosong, maks 690 [D: grup galeri CG] |
| `scene.dat` | 94 / 2.692 | I×32 | 20 | kolom pertama 102, 44, 88, 236, …; sisanya `-1` [?] |
| `button.dat` | 3.040 / 15.104 | I×6 S | 310 | tombol UI: label seperti `Scroll up`, `Toggle control bar lock` [D] |
| `musicmode.dat` | 97 / 236 | I | 57 | `0..56` [D] |
| `replaymode.dat` | 51 / 88 | I | 20 | `0..19` [D] |
| `fontcolor.dat` | 147 / 238 | S I I I | 11 | nama karakter + 3 bilangan (warna?) [D] |
| `eventtype.dat` | 50 / 78 | S I I I | 2 | dua nama tipe event + `255 255 255` (judul sengaja tidak dikutip) |
| `mascot.dat` | 23 / 197 | S I | 37 | semua `("", -1)` [?] |
| `configstring.dat` | 104 / 236 | I I | 28 | pasangan bilangan (40,219), (470,480), … [?] |
| `systemvoice.dat` | 14 / 12 | I I | **0** | hanya kepala: `02 00 00 00 02 00 00 00 02 00 00 00` |
| `tdm45.dat` | 490 / 6.484 | **bukan tabel** | — | lihat §3.8 |

## 2. Format tabel `.dat` — [V]
```
u32 jumlahKolom
u32 tipe[jumlahKolom]     ; 1 = string CP932 diakhiri 0x00, 2 = int32 little-endian
baris...                  ; berurutan sampai akhir berkas; jumlah baris TIDAK disimpan
```
Diuji pada 18 berkas: semua terurai habis tepat di akhir berkas (tanpa sisa byte), dan tipe selalu 1 atau 2. `tdm45.dat` tidak memenuhi (kolom pertama 18, tipe 0x7430A9A2…). `system.dat` memakai 498 kolom (batas penguraian dinaikkan ke 1024).
Nomor baris (mulai 0) adalah id yang dipakai script (§3). Contoh awal `visual.dat`: `0c 00 00 00` (12 kolom) lalu 12 tipe `02×8, 01, 01, 02, 02`, lalu baris pertama `ff ff ff 00 00 00 00 …`.

## 3. Tabel yang menjawab id di script

### 3.1 `stand.dat` — id sprite (`0x120.a1`, `0x159.a1`) — [V]
Baris `n` = sprite id `n`: `[kelompok, spriteName, faceFile, spmFile, variant]`. Contoh:
`13932 → [34, "S14_IKURO_0_00A_00_02_N", "F_S14_IKURO_0_00A_00_02_N.png", "S14_IKURO_0_00A_00_00_N.spm", 2]` (`0x159(14, 13932, "Ikurou", …)`),
`12175 → S07_TIKA_0_00A_00_01_N` (Chika), `14325 → S16_MITU_0_00A_01_00_N` (Mitsuru), `16572 → S44_KOSUG_0_00A_00_00_N` (Kosugi).
- Berkas gambar sprite = `<spriteName>.png` di `Stand.pac`; wajah = `faceFile` di `Face.pac`; definisi = `spmFile` di `Stand.pac`.
- `variant` = indeks bagian di dalam `.spm`: nama bagian ke-`variant` == `<spriteName>.png` pada **16.558 dari 16.573** baris; 15 sisanya adalah PNG yang memang tidak ada di `Stand.pac` (`S01_MOMO_3_00D_06_00_{N,L,Z}`, `S01_MOMO_4_00D_06_00_*`, `S02_KAZU_{0,1}_04A_06_01_*`, `S08_UME_0_02A_05_01_*`).
- Akhiran `_N`/`_L`/`_Z` = tiga ukuran sprite (Momoyo `S01_MOMO_0_00A_00_00`: N 537×544, L 750×576, Z 734×594) [D: normal/besar/zoom]. Id N, L, Z untuk pose yang sama berjarak tetap (Momoyo 0, 824, 1648).
- Kolom `kelompok` (94 nilai berbeda; 0,1,2 untuk Momoyo seri 0 N/L/Z; 4,5,6 → 1.733 baris) [?].
- 16.558 `.png` di `Stand.pac` semuanya dirujuk `stand.dat`; 6.493 dari 6.507 `.spm` dirujuk (14 tidak: `S14_IKURO_0_01A_09_01/02_{L,N}`, `S15_SUGU_0_03A_04_00/01_N`, …).

### 3.2 `visual.dat` — indeks latar (`0xae.a0`) — [V]
Baris `n` = latar `n`: `[255,255,255,0,0,100,100,100, file, overlay, 0, 0]`; delapan bilangan pertama **sama di semua 961 baris** (`255,255,255,0,0,100,100,100`; arti [?], mirip warna + offset + skala 100%); dua bilangan terakhir = **offset (x, y) overlay** (fase 6, dugaan-kuat): `(0,0)` pada 33 dari 578 baris ber-overlay, selain itu mis. `(0,61)`, `(0,53)`, `(68,20)`, … Pengujian: dibaca sebagai sudut kiri-atas, overlay + offset masuk di dalam gambar latar pada **578/578** baris (dibaca sebagai pusat: 198/578). Overlay parsial (mis. 500×459, 247×224) = gambar selisih di atas latar 800×600 (953 baris latar 800×600, 6 baris 1025×600, 2 baris 564×302). Di exe (`CVisual_ctor` `0x423600`): baris tabel berstride `0x60`, nama overlay ditandai panjang string ≠ 0 pada `+0x50`, offset di `+0x58`/`+0x5c`; `+0x0c/+0x10` dan `+0x14/+0x18/+0x1c` adalah bilangan ke-4/5 dan 6/7/8 dari delapan bilangan awal (dipakai konstruktor sebagai posisi/ukuran/alfa [D]; di data selalu `0,0` dan `100,100,100`).
`file` ada di `Visual.pac` pada **7.213/7.213** panggilan; `overlay` (nama kedua, kosong di 383 baris) ada pada **2.809/2.809** yang punya. Contoh: `715 → black.bmp` (nilai paling sering di script), `754 → BG020001.bmp`, `960 → BG830000.bmp`, `0 → HG010000.bmp`, `1 → HG010000.bmp + overlay HG010001.bmp`.
**Alasan 962 vs 0..960:** `visual.dat` punya **961** baris (indeks 0..960); `Visual.pac` punya 962 entri = 961 gambar + satu berkas sampah `.ds_store`; 961 gambar semuanya dirujuk (tes `testVisualArchiveHasOneExtraNonBackgroundEntry`).
Penamaan: `HG…` (691 berkas) dan `BG…` (246): arti `HG` vs `BG` [?]. Nama di tabel huruf besar, di arsip huruf kecil; pencocokan harus tak peka huruf.

### 3.3 `bgm.dat` — indeks BGM (`0x180.a0`) — [V]
`[id, judul, 0, 30]`: `0 → ["BGM01", <judul>]`, `1 → ["BGM02", <judul>]`, … baris 57 → `["BGM99",""]` (judul lagu sengaja tidak dikutip).

### 3.4 `char.dat` — id karakter (`0x159.a0`) — [V]
`[nama, kolom1, kolom2, id sprite awal ×8 (−1 = tidak ada)]`. `0 Yamato`, `1 Momoyo`, `2 Kazuko`, `3 Miyako`, `4 Yukie`, `5 Chris`, `10 Shouichi`, `14 Ikurou`, `25 Tesshin`, `44 Kosugi`; baris 9 kosong (`""`). Id sprite awal tiap seri kostum:
Momoyo `[0, 824, 1648]` (N, L, Z), Ikurou `[13930, 14061]`, Tesshin `[15971, 15987]` — `0x159(25, 15971, "Tesshin", …)` jatuh tepat di id awalnya.
Id karakter di script = nomor baris (`476` = narator, tidak ada di tabel; `0` = Yamato).
Pemilik id sprite menurut `char.dat` (karakter dengan id awal terbesar ≤ id) sama dengan `0x159.a0` pada 42.325/43.278 (97,8%); selisih terutama narator/figuran (mis. `a0=38` dengan sprite 16480..16485 yang menurut tabel milik Kokoro, `a0=37`) — kolom1/kolom2 [?].

### 3.5 `standpos.dat` — [V] (fase 7)
87 baris `(x, y, flag)` (3 bilangan bulat), **indeks baris = nomor layer sprite (`0x120.a0` / `0x121.a0`)**: posisi dasar jangkar sprite di kanvas 800×600; posisi akhir = baris + (x, y) argumen `0x121` (`0x120` memakai (0, 0)). Dibuktikan dari konstruktor `CStand` (`0x4216a0`, `FUN_004231e0` mengambil baris ke-ESI dari tabel 12 byte `DAT_0064b60c`) dan dari render vs. tangkapan layar asli (jangkar (400, 600) + rect `dest` `.spm` menempatkan kepala di y = 66; game: 66–68).
Isi = **3 salinan identik** dari 29 baris (baris 0–28, 29–57, 58–86; diuji): baris 0–1 `(−400,600,1) (1200,600,1)`; baris 2…27 pasangan (kiri, kanan) `x_kiri + x_kanan = 800` (`2:(−900) 3:(1700) 4:(−800) 5:(1600) … 26:(300) 27:(500)`); baris 28 `(400,600,0)` = tengah. `y` selalu 600 (alas kanvas). `flag = 1` hanya pada baris 0, 1, 29, 30, 58, 59 (di luar layar, x −400 / 1200); arti flag [?] dan beda ketiga salinan [?] (dugaan: tiga kelas ukuran N/L/Z).
Pemakaian layer di script (`0x120`, 47.275 panggilan): 57 ×17.483 (tengah), 54 ×12.054 / 53 ×12.035 (600/200), 30 ×2.287 / 29 ×1.452 (di luar layar), 56 ×387 / 55 ×298 (500/300), 51/52 (700/100), 28 ×172, 25, 82–86, … ; `0x121` (670 panggilan): 57, 53, 54, 29, 30, … Argumen `p1` (`0x120.a2`: 0 ×42.249, 2 ×2.122, 1 ×1.996, 4 ×771, 7 ×82, 8 ×54, 20 ×1) = **arah masuk** (geser awal ±W/16, ±H/4, diagonal; tidak memengaruhi posisi akhir): [script-format.md §14.1](script-format.md).

### 3.5b `button.dat` dan `Interface.spm` (UI) — [V] fase 8
`button.dat` (310 baris, tipe `2222221`): `x, y, c2, gerakan, gerakan2, c5, label bantuan` (label Inggris, mis. "Save menu"). Baris 3–13 = bar kontrol, 26 = bar simpan, 27–29 = bar sistem, 30–35 = bar auto/skip, 36–48 = tab, 50–59 = suara/slideshow, 60+ = lain. `Interface.spm` (System.pac, `system.dat[103]`): 320 bagian, ≥ 140 gerakan bernama (Shift-JIS) yang mendokumentasikan peran bagian; id di `system.dat`/`button.dat` = indeks gerakan, bingkai pertama gerakan = bagian. Posisi bar dari `system.dat` kolom 117/118 (jendela pesan 19, 428), 187 (bar kontrol 195), 190 (bar sistem 505). Rinci: [script-format.md §15.6](script-format.md).

### 3.6 `system.dat` — [V] kolom yang dikenali, sisanya [?]
1 baris × 498 kolom (432 int, 66 string). `cintaiakureader-cli systemdat <folder>` mencetak semuanya dengan indeks kolom. Dikenali (diuji di `Phase4aTests.testSystemDatRecognisedColumns`):

| kolom | tipe | nilai / arti |
|---|---|---|
| 0–8 | S | `Majikoi.exe`, `MAJIKOI`, judul game, `Ver0.9.0e`, `Disc2`, pesan "Insert Disk 2…", `Minato Soft\Majikoi`, `PanicMode.bmp`, `Untitled - Memopad` [D: nama aplikasi/jendela/folder simpan] |
| 11, 12 | I | **800, 600** (resolusi logis) |
| 13 | S | font `MotoyaLMaruM` (berkas `MotoyaLMaruM.ttf` ada di folder game) |
| 27–29 | S | tiga kalimat contoh untuk menu opsi (pesan contoh, kecepatan auto mode) |
| 62 | S | `""`; 63 = `3`; 64 = `0` [?] |
| 65, 67, 69 | S | tiga slot script: **`System.bin`**, **`System.bin`**, **`ACT_r_…bin`** (script `act_r`) |
| 64, 66, 68, 70 | I | `0` di sekitar slot script (diduga id entri awal; **entri 0 ada** di System.bin, act_r, ReplayMode.bin, EventMode.bin) |
| 71, 72 | S | `ReplayMode.bin`, `EventMode.bin` |
| 73–77 | S | `Update`, `Update2`, `Update3`, `Update4`, `Update5` |
| 78–80 | S | `Voice2`, `Voice3`, `Voice4` |
| 81–102 | S | nama berkas tabel: `Visual.dat`, `Stand.dat`, `StandPos.dat`, `BGM.dat`, `Scene.dat`, `Char.dat`, `Button.dat`, `ConfigString.dat`, `FontColor.dat`, `SystemVoice.dat`, `Mascot.dat`, `CGMode.dat`, `MusicMode.dat`, `ReplayMode.dat`, `EventMode.dat`, `CharaMode.dat`, `CharaModeBG.dat`, `Event.dat`, `EventGroup.dat`, `EventType.dat`, `WatchSystemFlg.dat`, `WatchFlg.dat` |
| 103–113 | S | `Interface.spm`, `BGMName.spm`, `PlayBGMName.spm`, `EventName.spm`, `CharIcon.spm`, `CharaModeName.spm`, `CharaModeType.spm`, `CharaModePos.spm`, `CharaModeCostume.spm`, `CharaModePose.spm`, `CharaModeBG.spm` |
| 114–497 | campur | kebanyakan bilangan (ukuran, posisi, warna?) — **belum diketahui**; tidak dipetakan |

Arti tiga slot script **[V, fase 4b]**: pasangan (nama, id entri awal) = (65, 66), (67, 68), (69, 70) → slot 1 = script awal (boot), slot 2 = kembali ke judul, slot 3 = **keluar** (`act_r`, entri 0; dimuat saat game ditutup). `act_r` tidak dirujuk `gotoScript` mana pun karena dimuat langsung oleh engine. 71/72 = `ReplayMode.bin`/`EventMode.bin` (fungsi `0x7`/`0x8`). Tata letak struct di memori Majikoi.exe: string `0x1c` byte, int 4 byte, berurutan mulai `0x64a658` (script-format.md §11.9). Kolom 114–497 belum dipetakan.
Daftar arsip `Update…Update5`, `Voice2…Voice4`: lihat urutan pembukaan di `script-format.md` §10.3. Berkas `CharaMode*.dat`, `EventGroup.dat`, `Watch*.dat` disebut di sini tetapi **tidak ada** di `Config.pac` build ini.

### 3.7 `event.dat` — [V] tautan, [D] sisanya
`[tipe, judul, subjudul, "", scriptTujuan, idEntri, -1×9]` (156 baris; judul sengaja tidak dikutip). **Koreksi:** pada fase 3a tertulis hanya 50 dari 156 baris punya (script, id entri) yang cocok; itu salah karena nama script macOS ternormalisasi
berbeda (NFD) dari nama di arsip. Dengan pencarian lewat `CintaiAkuReaderLibrary` (tak peka huruf): **156/156** baris menunjuk script yang ada dan id entri yang ada di tabel entri script itu
(`cintaiakureader-cli eventcheck`, tes `testEventDatRowsPointToRealEntries`). Tipe 0: 50 baris (script rute: 14/9/5/9/12/1 per script), tipe 1: 106 baris, **semuanya** ke `act_r` (106 dari 107 entri act_r; yang ke-107 adalah entri 0).
Fungsi `0x168(eventIndex, 1, 1)` dipanggil 156 kali dengan `eventIndex` tepat `0..155` sekali (nomor baris `event.dat`): 136 baris memiliki panggilannya di dalam entri yang ditunjuk baris itu [V]; 20 sisanya di entri lain [?].

### 3.8 `tdm45.dat` — belum diketahui
Bukan tabel bertipe. Hex dump awal:
```
00000000: 1200 0000 4267 6d2e 7478 7400 0000 0000  ....Bgm.txt.....
00000010: bcce 8c77 f773 9274 dc4f 1900 3f74 0ac5  ...w.s.t.O..?t..
00000020: f04f 1900 65f4 3875 7035 c800 0000 0000  .O..e.8up5......
00000030: 2000 0000 4605 0900 1200 0002 0100 0000   ...F...........
```
18 (0x12) rekaman berisi nama `Bgm.txt`, `Button.txt`, `CGMode.txt`, `Char.txt`, `ConfigString.txt`, `Event.txt`, `EventMode.txt`, `EventType.txt`, `FontColor.txt`, `Mascot.txt`, `MusicMode.txt`, `ReplayMode.txt`, `Scene.txt`, `Stand.txt`, … — nama sumber teks tabel di atas
beserta bilangan 8 byte yang tampak seperti cap waktu/penunjuk [D: manifest alat pembuat tabel]. Tidak diperlukan untuk renderer.

## 4. `.spm` (Stand.pac, System.pac) — definisi sprite/animasi (`CAnime`) — [V] fase 6

Tata letak penuh dibaca dari loader `CAnime_Load_Spm` (`FUN_0052d850`, ukuran tiap bacaan dari disassembly; lihat [script-format.md §13.4](script-format.md)) dan **dikonfirmasi dengan mem-parse seluruh 6.631 berkas `.spm` sampai tepat EOF** (6.507 di `Stand.pac`, 124 di `System.pac`; 0 gagal). Parser: `SpmDocument` (`CintaiAkuReader`), perintah `cintaiakureader-cli spmstats`.
```
"SPM VER-2.00\0"                        magic, string berakhiran NUL (13 byte)
u32 N                                   jumlah bagian (grup); bagian ke-i = varian ke-i (stand.dat kolom 4)
N × bagian:
    u32 K                               jumlah sel
    u32 lebar  u32 tinggi               (= ukuran rect)
    i32 kiri  i32 atas  i32 kanan  i32 bawah        rect bagian (relatif jangkar)
    u32 ×3                              0 di seluruh korpus [?]
    u32 mask                            bit i → ada 1 entri 28 byte (7 dword) untuk indeks i; mask ≠ 0 hanya di 13 bagian [?]
    popcount(mask) × 28 byte
    K × sel (56 byte):  u32 indeksNama | rect dest (4×i32) | i32 w | i32 h | rect src (4×i32) | 3×i32
u32 M ; M × string NUL                  nama PNG (indeks = indeksNama sel)
u32 P ; u32 Q                           Q gerakan, tiap bingkai berisi P nilai
Q × gerakan: string NUL | u32 F | i32 | i32 | F × (i32 + P × i32)
(ekor)                                  tidak dibaca loader; ada di 124 berkas System.pac (88.171 byte total), tidak ada di Stand.pac
```
**Arti sel (terverifikasi dengan data dan render):** gambar `names[indeksNama]` diambil irisan `src` (piksel PNG) dan digambar ke `dest` yang **relatif terhadap titik jangkar** sprite. Jangkar absolut di layar berasal dari tempat lain (`standpos.dat`/argumen `0x120`; belum dibaca).

Ukuran korpus (`cintaiakureader-cli spmstats`):
| hal | hasil |
|---|---|
| berkas terbaca penuh sampai EOF | 6.631 / 6.631 |
| jumlah bagian per berkas | 1 → 3.964 berkas, 2 → 971, 5 → 372, 4 → 356, 3 → 269, 6 → 134, … (47 nilai berbeda) |
| sel per bagian | 1 sel → 11.720 bagian, 2 sel → 10.069, 0 sel → 451 (semua di `System.pac`) |
| **`Stand.pac`**: rect sumber = seluruh PNG (`0,0,w,h`) | 26.654 / 26.654 sel |
| `Stand.pac`: ukuran sel = ukuran rect `dest` | 26.654 / 26.654 |
| `Stand.pac`: sel 0 identik di semua bagian satu berkas (= badan) | 6.507 / 6.507 berkas |
| `Stand.pac`: jumlah gerakan = jumlah bagian | 6.507 / 6.507 |
| `Stand.pac`: ukuran PNG nyata = ukuran sel | 26.638 / 26.654 (16 sel beda: dugaan PNG tak sama dengan yang dirujuk) |
| `stand.dat`: `variant` < jumlah bagian | 16.573 / 16.573 |
| `stand.dat`: `variant` = 0 → 1 sel (badan); `variant` ≠ 0 → 2 sel (badan + PNG bagian kecil) | 16.558 / 16.573 (15 baris anomali di bawah) |
| `stand.dat`: `<spriteName>.png` = PNG sel terakhir bagian[variant] | 16.558 / 16.573 |
| nama ≠ jumlah bagian | 15 berkas Stand (nama kurang dari bagian) dan 18 System |

Anomali 15 baris `stand.dat` = 5 berkas `.spm` (× tiga ukuran `_N/_L/_Z`): `.spm` punya 2 bagian tetapi hanya 1 nama; bagian 1 menggambar badan saja. Ini konsisten dengan catatan lama (§3.1) bahwa PNG yang dinamai `stand.dat` memang tidak ada di `Stand.pac`.

**Varian di script:** 47.945 panggilan `0x120/0x121` menunjuk baris `stand.dat`; **28.829 (60%)** memakai `variant ≠ 0` (= badan + bagian mata/mulut/aksesori kecil). Dipakai 2.388 `.spm` berbeda, 1.183 di antaranya dengan varian ≠ 0. Per kode sprite (35 kelompok `Sxx`): rasio `variant ≠ 0` min 0,00, median 0,57, maks 0,89.

**Pengujian render:** sprite dengan `variant ≠ 0` digambar sebagai badan + bagian di rect `dest`; mata/mulut menyambung tanpa pergeseran di render uji. Tombol judul: `0x45(layer, "TitleMenu.spm", bagian, x, y, 9)` menggambar bagian `a2` dari `TitleMenu.spm` (1 PNG lembar, 18 bagian, `src` = potongan lembar) di jangkar `(x, y)`; lima bagian (0,1,2,3,5) jatuh pada tata letak simetris 2 kolom × 2 baris + 1 di tengah (jangkar = pusat tombol: dugaan-kuat).
Contoh `S44_KOSUG_0_00A_00_00_N.spm` (178 byte): 1 bagian, 1 sel 200×302, `dest (-120,-575, 80,-273)` (potongan atas tubuh; jangkar = kaki, jadi tak bisa ditempatkan tanpa jangkar absolut); `S14_IKURO…_N`: 3 bagian (badan 231×490 + dua sel mata/mulut 42×21 dan 33×16); `S01_MOMO…_N`: 17 bagian (badan 537×544 + sel 26×10…83×66).

## 5. Ukuran gambar (header PNG/BMP, tanpa dekode piksel) — [V]
| arsip | gambar | ukuran berbeda | teratas |
|---|---|---|---|
| `Visual.pac` | 961 | 415 | **800×600 ×390**, 800×598 ×9, 791×583 ×8 |
| `Thumbnail.pac` | 971 | 4 | 144×108 ×963 (4:3) |
| `System.pac` | 5.278 | 105 | **800×600 ×1.862**, 150×150 ×706, 240×45 ×524 |
| `Stand.pac` | 16.558 | 2.272 | 190×208 ×300, 80×86 ×221 (sprite beragam) |
| `Face.pac` | 16.264 | **1** | **260×260 ×16.264** |
Kanvas logis **800×600 (4:3)**: cocok dengan `system.dat` (800, 600), `standpos.dat` (y=600, titik tengah x=400), dan thumbnail 4:3.

BMP per jenis (semua / dipakai `0x44`): 24-bit 2009 / 69; 32-bit alfa≠0 6 / 4; 32-bit alfa=0 1 / 0. Pemuat exe memperlakukan 32-bit sebagai opak dan 24-bit RGB (0,0,0) sebagai alfa 0 (docs/script-format.md §17.3–17.4).

## 6. Nama ganda di `Face.pac` — sebagian dijelaskan
- `Face.pac` punya 16.264 entri tetapi hanya **5.854 nama berbeda**; `stand.dat` merujuk tepat 5.854 nama wajah (semua ada, tak ada yang tak terpakai).
- `stand.dat` memakai nama wajah yang sama untuk sprite `_N`, `_L`, `_Z` pose yang sama (Momoyo `F_S01_MOMO_0_00A_00_00_N.png`: baris 0, 824, 1648) dan `Face.pac` menyimpan **satu entri per baris pengguna**:
  jumlah baris `stand.dat` yang merujuk sebuah nama == jumlah entri bernama sama di `Face.pac` pada **5.675 dari 5.854 nama** (97%). Yang tidak sama: 84 nama dengan 3 entri/4 baris (pola `NLZF`), 53 dengan 3/6 (`NNLLZZ`), 24 dengan 2/4, 18 dengan 2/3.
- Isi duplikat: 4.652 grup identik (pola `AAA`/`AA`), 1.117 grup berbeda (`AAB` 829, `ABA` 230, `AB` 58) — semuanya 260×260.
- **Aturan pemilihan entri belum terbukti.** Hipotesis [D]: entri ke-k (urutan arsip) untuk baris ke-k (urutan id; N, L, Z). Tidak ada data statis yang membedakannya (ukuran wajah sama di semua duplikat); pada 4.652 grup yang identik pilihan tidak berpengaruh.
  Untuk renderer: pakai entri pertama (identik atau, bila beda, kandidat terbaik) dan tandai 1.117 grup sebagai ambigu sampai ada bukti dari game.

## 7. Video (`Movie/*.mpg`, di luar `.pac`) — [V] header
7 berkas (1 opening + 6 ending, cocok dengan 7 panggilan `0xe`): 78.850.048 – 117.639.168 byte (total 734.931.968 byte ≈ 701 MiB), semuanya **MPEG-1 system stream** (pack header `0x21`), video **800×600**, kode frame-rate 5 (30 fps),
tanpa ekstensi MPEG-2, bitrate variabel (bidang bitrate di header sequence = nilai maksimum), dua stream: audio MPEG (`0xC0`) dan video (`0xE0`). `cintaiakureader-cli movies <folder game>`; tes `testMovieHeaders`.
Dukungan iOS: **belum terverifikasi**. `AVURLAsset` di macOS 26 melaporkan `isPlayable = true` dengan 2 track untuk `Opening.mpg`, tetapi iOS 16 tidak mendokumentasikan MPEG-1 program/system stream (kontainer yang didukung: MP4/MOV/M4V, TS untuk HLS, dll.); anggap **tidak didukung** sampai diuji di perangkat/simulator iOS. Konversi di luar lingkup.

## 8. `.nmv` (Effect.pac, Majikoi S) — film overlay berkanal alfa — [V] 248/248 terdekode
`Effect.pac` (758 MB, hanya ada di Majikoi S; exe S memuatnya di tabel arsip bersama Config/Voice/Thumbnail/Visual/Movie) berisi 248 berkas `.nmv`: kartu judul tanggal (`2009年5月`, `2009年初夏`), bilah letterbox (`bar_09…34`), label `future_09…36`,
garis fokus/kecepatan (`集中線*`, `スピード線*`), efek pertarungan (`打撃`, `斬撃`, `爆発`, `煙*`, `ヒット*`, `エア・*`, `オーラ*`, `ガード*`) dan video jurus khusus layar penuh (`特殊・…`). Dipanggil skrip dengan `0x127(id, "nama.nmv", x, y, flags)`.
```
u16  flag                                   0, 3 atau 4
'GraF' u32 w, u32 h, u8 bpp, u32 size, payload[size]       frame pertama (t = 0); bpp 4 = dengan alfa, 3 = tanpa alfa
'GraK' u32 time_ms, u32 size, payload[size]                frame berikutnya; SETIAP frame lengkap (bukan delta)
```
| (flag, bpp) | berkas | payload |
|---|---|---|
| (3, 4) | 150 | zlib → bidang alfa `w*h` byte + satu JPEG penuh. Alfa = **selisih horizontal** per baris (`a[x] = a[x−1] + byte[x]` mod 256, mulai 0 tiap baris), baris disimpan dari **bawah**; JPEG dari atas |
| (3, 3) | 49 | zlib → hanya JPEG (opak; `特殊・*` 800×600 = video jurus, `エア・*` abu-abu di hitam, `_a`/`_ah` = efek di latar hitam) |
| (4, 4) | 41 | TANPA zlib: `u32 n`, JPEG warna `n` byte, JPEG skala-abu alfa sampai akhir payload |
| (0, 4) | 8 | zlib → RGBA mentah `w*h*4` tak-premultiplied, baris dari bawah (`驚き23` punya ekor nol +1200 byte) |
Waktu 33/16 ms per frame (30/60 fps), durasi 100 ms (garis fokus, 3–4 frame) sampai 9 MB (video jurus). Terverifikasi visual: "2009年 5月" (tulisan kuas putih, kontur hitam), garis fokus, garis kecepatan. Kode: `NmvFile` (CintaiAkuReader), tes `NmvFileTests`
(semua 248 berkas, semua frame terdekode). **Dugaan [D]:** akhiran `_h` = disimpan setengah-resolusi 400×300 (109 berkas; skrip menskalakan sendiri `0x12d(…, 200, 200)`, mis. `日差し1左上_H`), `_a` = campur aditif.
Arah baris `flag 0` [SEDANG]: nama `集中線左上1` ("kiri-atas") cocok dengan pusat di kiri-atas hanya bila baris dibalik.
Pemutaran di pemain S: film mulai TRANSPARAN (skrip menaikkan alfa lewat `0x13e`), jam film = frame sejak dibuat (60 fps), animasi BERULANG; tanpa alfa & kecil → campur aditif (`plusLighter`), layar penuh → opak.

### 8b. Sisa format Majikoi S di `System.pac` / `Effect.pac` — [V] struktur
- `Rule01…44.fil` (System.pac, 44 berkas, 480.008 byte): format SAMA dengan game 1 (§ script-format 22: `u32 800, u32 600` + 800×600 byte); game 1 hanya punya 17. `GameAssets.ruleMap` sudah memuatnya (nomor berkas = `(a1 & 0xffff) + 1`).
- `gaiji－1621.fil` (344 B) dan `gaiji－2230.fil` (668 B): glyph karakter-luar font: `u32 w, u32 h` + `w*h` byte cakupan 8-bit. Keduanya satu garis horizontal penuh selebar glyph (16×21 dan 22×30, tinggi 1/2 baris di tengah) = tanda hubung panjang "－" (`－` ada di nama berkas); angka di nama = ukuran huruf (16/21 dan 22/30) [D]. Belum dipakai pemain (CoreText sudah punya glyph garis).
- `Effect.pac` memuat 24 `.mpg`: 20 `a1_01…20.mpg` (10–63 MB) = **MPEG-1 system stream** 800×600, kode fps 4 (29,97), dengan audio MPEG (`0xC0`); 4 berkas bernama jurus (`特殊・京vs毛利01`, `特殊・あずみ・イズナ落とし`, `特殊・クッキー２剣`, `トーナメント入れ替え`; 0,7–3 MB) = **elementary stream video MPEG-1 mentah** (diawali `00 00 01 B3`, tanpa pack header/audio) 800×600, fps kode 5 (30). Dipanggil lewat fungsi film S (belum dipetakan).
- **Bendera objek film `0x127(id, nama, x, y, bendera)` [D dari korelasi 39 nama × bendera di 187 adegan]:** bit 0x4 = campur aditif tanpa alfa (semua `エア・*`, `ヒット04*_A`), bit 0x10000 = campur aditif berkilau (`日差し1左上_H`, `打撃1/14/15_H`, `暴風2_H`, `突撃9_H`; kalau digambar alfa biasa kilau `日差し` — alfa ≈ 0,94 dengan warna gelap — menghitamkan latar), bit 0x400/0x1000/0x2000/0x4000 = kelas urutan gambar (belum dipakai), bit 0x20000 dan 0x10 belum diketahui. Skala 200 % (`0x12d`) diberikan skrip untuk berkas `_H` (400×300).
- **Klip duel `.mpg`:** `0x3("A1_01.mpg", 100, 0, 1)` memutar `Effect.pac/A1_NN.mpg` layar penuh dan menunggu selesai; AVFoundation macOS memutar kedua jenis (`A1_NN` MPEG-1 system + suara; jurus `特殊・*.mpg` ES mentah 0,9 s) — berkas diekstrak ke folder sementara `majikoi-s-movie`. Dekode `.nmv` 800×600 ≈ 44 ms/frame pada build debug (`swift run`), jadi frame berikutnya didekode di latar belakang; build release jauh lebih cepat.
- **Antrean/tunggu tween objek S:** `0x13e/0x129/0x12d/0x12f` kini menghormati argumen antre (a4; `0x12f` a3) dan tunggu (a5; `0x12f` a4).

