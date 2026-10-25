# `system.dat` Majikoi S — peta kolom (24 Okt 2026)

Metode: (1) dump 740 kolom S dan 498 kolom Majikoi 1 berdampingan (`CINTAIAKUREADER_PROBE_SYSFULL`); (2) alamat memori S ditemukan dengan mencocokkan urutan `320,240,640,480,800,600,…` (kolom 26…) di dump proses →
**kolom 26 = `0x83a8c8`**, string 0x1c byte, bilangan 4 byte (kolom 0 = `0x83a680`); (3) xref Ghidra ke alamat kolom → fungsi pembacanya. Status: [V exe] terbaca dari kode, [V data] nilai cocok dengan rekaman,
[D] disimpulkan dari urutan/nilai.

| Kolom S | Isi | Padanan Majikoi 1 | Status / dipakai kode |
|---|---|---|---|
| 0–6 | nama exe, id, judul, versi, disk, pesan, jalur perusahaan | 0–6 | [D] tak dipakai |
| 16–18 | teks gagal-update, `PanicMode.bmp`, judul jendela samaran | 7–8 | [D] mode panik pakai tetap |
| 22–23 | ukuran dasar 800 × 600 | 11–12 | [V exe] |
| 24–37 | daftar ukuran jendela: 1024², 320×240, 640×480, 800×600, 1024×768, 1280×960, 1600×1200 | — | [D] |
| 43–53 | bawaan zoom/geser latar: 150, 600, 100, 100, 400, 300, 100, 400, 150 | 46–56 (geser −3) | [D] |
| 57–68 | enam slot `System.bin` (nama, entri): 0 boot, 1 keluar, 2, 3, 4, 11 (kembali ke judul) | 65–70 (tiga slot) | **dipakai** (`bootSlots`) |
| 69 / 71 | `ReplayMode.bin` / `EventMode.bin` | 71 / 72 | **dipakai** (galeri Replay/Event) |
| 73–88 | arsip patch `Update8…Update` | 73–80 | dipakai (`engineBaseOrder`) |
| 89–112 | tabel arsip: Config, System, Script, Voice, Stand, Face, Thumbnail, Bgm, Visual, Se, Movie, Effect + jenis | — | [D] |
| 137–220 | **nilai awal Config** → disalin `FUN_0057ccc0` ke variabel `0x82a0d0…0x82a238` (setara `FUN_00407fd0` Majikoi 1) | 14–26 | [V exe] disalin; pemetaan variabel→kontrol Config **belum** selesai (lihat bawah) |
| 164 → `_DAT_0082a13c` | kecepatan sprite (bawaan 16; rumus waktu `(0x20 − nilai) × frame / 16`) | — | [V exe] sama dengan bawaan player |
| 165 → `_DAT_0082a140` | kecepatan animasi jendela (24; `FUN_0053f400` jendela pesan, `FUN_005023d0` objek teks, `FUN_00502d70` baris pesan) | 94 "Change the speed of window animation" | [V exe] **dipakai**: bawaan S windowSpeed = 24 → jendela terbuka 8 frame (dulu 16); konfigurasi lama S dimigrasi sekali (penanda `options["sdef1"]`) |
| 199 | font pesan `ＭＳ ゴシック` | 13 | [V data] (Osaka-Mono sebagai pengganti) |
| 221–235 | label tombol: Ｚ Ｘ Ｃ Ｖ, Ｆ１…Ｆ７ | — | [D] |
| 242–276 | nama berkas data (`Visual.dat` … `CharaModeBG.spm`) | 81–113 | [V] urutan beda (S menambah `ButtonEx.dat`, `SystemVoiceFileName.dat`, `Key.dat`, `Effect…`) |
| 278–285 | gerakan/indeks muka pembicara (3 slot) | 114–116 | [D] |
| **286–287** | **asal jendela pesan (0, 425)** | 117–118 = (19, 428) | **[V exe] `FUN_0053f400` → dipakai** |
| **288 / 289 / 290** | **kotak teks: x = 170, y = 425 + 40, lebar 600** | (tetap di exe) | **[V exe] `FUN_0056a000`/`FUN_00558f30` → dipakai** |
| 292–294 | gerakan `Interface.spm` ikon tunggu (10, 11, 12) | 123–125 = 5, 6, 7 | [V] sama dengan `InterfaceMapS` (5→10, 6→11, 7→12) |
| **295 / 296** | **posisi ikon tunggu relatif jendela (760, 140) → (760, 565)** | 126–127 = (734, 140) | **dipakai**; rekaman: ikon di ≈ (760, 561) |
| 297 | gerakan tanda sudah-dibaca (13) | 128 = 8 | [V] `InterfaceMapS` 8→13 |
| **298 / 299** | **posisi tanda sudah-dibaca (750, −10) → (750, 415)** | 129–130 = (732, −18) | **dipakai** |
| 302–305 | batas geser muka: −30, 50, −58, 0 | — | [D] (`FUN_0053f400`) |
| 314–317, 320–323 | (120, 425, 120, 425), (108, 24, 108, 24) | 140–143 | [D] |
| 347 / 348 | tanda kurung nama `【` `】` | — | [D] |
| 378 | x bar kontrol (195) | 187 | **dipakai** (`uiSysInt(187)`) |
| 378 / 381 / 383 / 385 / 388 / 390 / 392 | **x tetap tiap bar UI**: kontrol 195 · sistem 505 · auto 430 · skip 430 · mode tambahan (galeri) 368 · suara (galeri) 480 · slideshow 380; kolom ganjil-sebelumnya (377, 380, 382, 384, 387, 389, 391) = nomor gerakan `Interface.spm` bar (46, 48, 49, 50, 55, 53, 54), 386 = gerakan panel pengaturan cepat (275) | 187, 190 | **[V exe]** konstruktor `FUN_005688d0` (kontrol), `00566db0` (sistem), `00568ca0` (auto), `00568560` (mode tambahan), `005670e0` (suara), `00567410` (slideshow) mengisi x (`+0x1b8`) dari kolom itu; **dipakai** lewat `GameAssets.barX` (galeri S dulu 372/482/0 dari ukuran klip → kini 368/480/380 dari data) |
| 393–396 | gerakan bar tab simpan/config (51, 52), x 535, menu simpan (56) | — | [D] |
| 443–444 | pesan contoh Config | 27–29 | dipakai |
| 537–579 | **7 baris × 3 pasang (x, y)** posisi objek: x 650/540/760, y 140, 220, 270, 350, 400, 450, 530; kolom 579 = 192, 580 = 128 | 319–361 (nilai sama) | [V exe] dibaca `FUN_0053bfb0` (menggambar 7×3 objek di keadaan tunggu menu `0x10000`, langkah 6 bilangan); peran visual belum teridentifikasi [?] — nilainya identik dengan Majikoi 1 sehingga tata letak kita tidak berubah |
| 580–640 | tabel warna (0…255) | 364–… | [D] |
| **642–663** | **tabel ukuran huruf pesan: (lebar sel, tinggi) = (18,24) (20,27) (22,30)=normal (25,36) (28,42) (32,48); jarak antarbaris 4 (kolom 649)** | 420–… (14/18/22/28/…) | **[V rekaman + data] dipakai**; `@s000N` memilih baris ke-N |
| 665–739 | tabel tripel/pasangan ukuran + **738 = 76, 739 = 102** | — | [?] 738/739 = jumlah baris dua tabel yang dipakai `FUN_0057e2f0`/`FUN_00527060`/`FUN_00543850` (modulus daftar tombol); 665–737 tak punya pembaca langsung (diakses berindeks) — tidak dipakai kode |

## Yang belum dipetakan (dan akibatnya)
- Variabel Config `0x82a0d0…0x82a238` ← `system.dat`: **sudah dipetakan penuh dan diterapkan** (`ConfigMapS.applyExeDefaults`, uji `testSConfigDefaultsComeFromSystemDat`). Cara [V exe]: `FUN_0057e2f0` membuat deskriptor kontrol (stride 0x48: jenis, alamat variabel `0x82a0d0 + 4n`, nilai tombol) **berurutan menurut id `button.dat`**; tombol tanpa variabel (reset 130/264…, contoh pesan 178, nama font + panah 188–190) tidak punya deskriptor — dicocokkan dengan teks bantuan tiap id (mis. 111–117 = tujuh kotak centang, 118–122 = lima kursor, 133–136 = empat penggeser kecepatan, 237–260 = enam kelompok × bit 1/2/4/8). `FUN_0057ccc0` menyalin kolom 137…198 lurus ke `0x82a0d0…0x82a1c4`, kolom 199 (nama font, string 0x1c) ke `0x82a1c8`, lalu 200…219 ke `0x82a1e8…0x82a234` dan 236…241 ke `0x82a25c…0x82a270`.
  Nilai awal S yang **berbeda** dari bawaan lama player: volume utama/musik/SFX/suara/sistem = **32/24/32/32/32** (kolom 209–215; Majikoi 1 = 16 — gain `AudioMix` jadi ≈ 0,75–1,0, bukan 0,25), kursor = sistem (kolom 155 = 4, id S 122), mulai dari judul (kolom 138 = 0), pengukur suara dan pengukur auto mati (144/145 = 0), kotak centang 111/112/116/117/126/185/209/210/218/219/221 menyala, warna latar menu R/G/B = 0, simpan otomatis saat muat dan saat menimpa = tidak (kolom 180/181 = 0), kecepatan jendela 24 (kolom 165). Sama dengan bawaan lama: kecepatan lain 16, skip 8, opasitas jendela 32, gradasi huruf "Apply", tepi/bayangan "slightly", fungsi klik (kanan tutup, tengah skip-baca, B tutup, C skip-baca, ctrl skip-baca, shift auto), semua konfirmasi menyala.
  Berkas Config lama S dimigrasi sekali (`options["sdef2"]`): kunci yang belum ada diisi, volume yang masih 16 diganti nilai S.
- Kolom 381–396 (bar) sudah dibaca dari data (`GameAssets.barX`); 537–579 sama dengan Majikoi 1 (peran visual belum jelas).
- **Latar menu** (`FUN_0050a180`): warna R/G/B = penggeser Config S 127–129 × 16 (kolom 158–160 = 0), alfa = penggeser 131 × 8/256, alfa garis `Interlace.png` = penggeser 132 × 8/256 (kolom 161/162 = 16 → 0,5); kolom 19–23 TIDAK dipakai di S. Diterapkan lewat `GameUI.menuBG` (diperbarui tiap `settings` berubah); tombol reset (S 130) memulihkan RGB dari kolom 158–160 [V exe `FUN_00527060` kasus `0x82`].

## Audit layar menu S terhadap rekaman Windows (24 Okt 2026, malam)
Dibandingkan: judul, Config (seluruh gulungan: SYSTEM / MESSAGE / SOUND / KEYCONFIG), Load/Save. Tata letak Config sudah cocok (posisi dari `button.dat` S + `ConfigMenu01–04.png`). Selisih yang ditemukan dan diperbaiki:
- **Baris "Play end-game skits" (Yes/No)** ada di rekaman (tambalan Inggris menambahkan opsi) tetapi TIDAK ada di `button.dat` S → dibuat dari baris Yes/No terakhir (S 109/110) 20 px di bawahnya, terikat opsi `exitSkit` (id 118/119). Teks bantuan [D].
- **Pesan contoh Config** (kotak "Displaying and clearing sample messages"): S = `system.dat` kolom 443 `This is a sample message.` dan 444 `Thank us, the almighty lords that translated this awesome game.` (Majikoi 1: kolom 27) — ditampilkan bergantian tiap kotak dinyalakan.
- **Font Type** menampilkan nama font game: S = kolom 199 `ＭＳ ゴシック` → `MS ゴシック` (dulu "Default"); label tombol gamepad S = `BUTTON1…4` (Majikoi 1 tetap `Button 1…`).
- Tombol pengembang `EFFECT LAB` tidak digambar/diklik di S.
- **Load/Save**: baris slot kosong S sama terang dengan baris terisi (alfa 1; Majikoi 1 = 0,62); label `≪ NO DATA ≫` S lebih besar dan berjarak (ukuran ±22, jarak huruf ≈ 3,4, jingga-merah bertepi cokelat tua).
- **Waktu boot**: logo 2 dtk (`0x7f(100)` + `0x5(100)`), peringatan 18+: `0x7f(100)`, `0x1a4(nama)` memutar suara bernama (suara harian `z6_MMDD`, lihat `docs/script-format.md` "suara intro"), lalu `0x1a6` = tunggu suara itu selesai (status `0x1000000`; dulu keliru diduga menunggu pemuatan latar; di rekaman ±5 dtk). `0x7f` ternyata efek zoom/transformasi layar (`FUN_00521de0`, 100 % → 100 % pusat 400,300) dengan tunggu — bukan jeda murni.
