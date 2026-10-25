# Status fitur player (macOS) — inventaris dari exe dan data (diperbarui setelah analisis klip: `docs/analisis-klip.md`, `docs/sistem-ui-asli.md`)

Sumber butir: `button.dat` (310 baris; 232 punya teks bantuan = daftar tombol/opsi game asli, `docs/button-dat.tsv`), `Interface.spm` (250 gerakan UI bernama dalam bahasa Jepang, `docs/interface-spm-gerakan.tsv`), `system.dat`, `configstring.dat`, `cgmode.dat`/`scene.dat`/`musicmode.dat`/`replaymode.dat`/`eventmode.dat`, objek UI di exe (`CSaveBar`, `CControlBar`, …). Rincian teknis: `docs/script-format.md` §26–§28.
Status player: **ada** / **sebagian** / **belum**. Label: **[V]** terverifikasi dari data atau kode, **[K]** dugaan-kuat, **[D]** dugaan, **[?]** belum diketahui.
Tangkapan layar tanpa isi cerita: `docs/screens/*.png` (01–21); aset asli layar: `docs/screens/aset-asli/`; tangkapan game asli (acuan tata letak): `docs/screens/original/`.
Layar sistem, transisi, efek, teks, dan suara diperiksa terhadap **klip asli** (`refs/original.mov`, rute Start ±1.000 CALL); yang belum tercakup klip tetap berlabel [K]/[D]/[?].

## 1. Menu judul [V]
Lima tombol dari `TitleMenu.spm` (layer menu `0xab`): **START**, **CONTINUE** (`0x3` → menu Muat di kanvas), **TUTORIAL** (prompt 2 pilihan lalu skrip `ACT_T`, entri 29), **CONFIG** (`0x4` → layar Konfigurasi di kanvas), **QUIT**. Status: **ada**.

## 2. Jendela pesan
| butir | sumber | status | label |
|---|---|---|---|
| jendela normal (gerakan 0) dan "simple" (gerakan 1) | `Interface.spm` 0/1, `0x157 a0` | ada | V |
| teks, nama, garis baris, ikon bunga menunggu klik | gerakan 2, 5 | ada (cocok klip asli); garis tiap baris muncul bersama teksnya, baris kosong di atas teks besar tanpa garis; nama berwarna kelompok pembicara dan hanya di jendela normal (jendela simple tanpa nama); jendela kedua `0x157` saat jendela terbuka diabaikan; garis bisa dimatikan (opsi 125/126) | V klip |
| wajah pembicara (bingkai `FaceFrame` gerakan 4) | `0x159` | ada tanpa bingkai (hanya wajah) | D |
| ikon tunggu pesan (gerakan 5 merah muda / 6 abu-abu untuk pesan sudah dibaca, 10 bingkai × 4 tik, fade 8 frame) dan **tanda sudah-dibaca** (gerakan 8, panah bulu) | `Interface.spm`, `system.dat` kolom 123–130, `CModeIcon` | **ada**: ikon di (753, 568) hanya saat menunggu klik dengan teks penuh; tanda sudah-dibaca di (751, 410) selama pesan yang tampil sudah pernah dibaca | V exe |
| tanda ENTER (gerakan 7) | `CModeIcon`: berkedip di ujung teks saat `g_ScriptWaitState & 8` (tag `@p` jeda halaman) | **tidak dipakai game ini** (`@p` nol di korpus) | V |
| mesin ketik (+ fade-in per huruf 6 frame), auto (menunggu suara selesai), jeda (rumus exe), skip, backlog | `TextTiming`, `CChar::update` | ada; "tampilkan seketika bila sudah dibaca" (opsi 127) ada | V |
| tag teks `@v @n @s @k @h @H` (ukuran font per bagian, lanjut tanpa klik + sambung `0x15a`, ganti wajah/pose) | `FUN_00469ca0` | **ada**; `@a @e @w @i @p @t @f @m @r @c @d @l @o @g` dibuang (peta lengkap `script-format.md` §35) | V kode |
| jendela nama (gerakan 3, ukuran 0×0) | | belum diperlukan (nama sebagai teks) | ? |
| warna teks per kelompok karakter (`char.dat` kolom 0 → `FontColor.dat` 11 kelompok; 33 penggeser warna di Config) | `FontColor.dat` | **ada** (isi bergradien dari warna kelompok, nama sama; rumus gradien D) | V data/klip, D rumus |
| keburaman jendela (opsi 150) | `FUN_00468a40`: alfa jendela × `DAT_0063298c`/32, bawaan 32 | **ada** (alfa panel pesan; bawaan sebelumnya 16 keliru → kunci simpan `windowOpacity2`) | V exe |
| gradasi/tebal/tepi/bayangan teks (opsi 137–149) | `FUN_00467540`: tabel offset gradasi, geser-jumlah tebal 1/2 px, radius tepi 0/1/2, bayangan 0/1/2 ke bawah | **ada** (nilai bawaan = tampilan terkalibrasi klip; lainnya dihitung relatif — rasterisasi CoreText ≠ GDI) | V algoritma, D tampilan |
| font teks pesan (panah 135/136) | `button.dat` | **ada** (font game + keluarga terpasang berbahasa Jepang; daftar beda dari exe) | D |

## 3. Bar kontrol (13 baris `button.dat` 3–13, `ControlBar.png` 605×30) [V]
| id | fungsi asli | status player |
|---|---|---|
| 3 | kunci bar kontrol | **ada** (bar meluncur saat pointer di dasar layar; tombol 3 menahan terbuka) |
| 4 | tutup jendela (sembunyikan jendela pesan untuk melihat CG) | **ada** (jendela pesan disembunyikan; klik/Escape menampilkan lagi) |
| 5 | ulang suara | ada |
| 6 | lompat ke pilihan sebelumnya (dengan konfirmasi jenis 8) | **ada** (titik kembali = pesan terakhir sebelum tiap menu pilihan; format sendiri; perilaku asli tak diamati [D]) |
| 7 | backlog | **ada** (layar kanvas bergaya asli; klik pesan bersuara = ulang suara) |
| 8 | mode auto (bar auto 30–32) | **ada** (dengan bar auto) |
| 9 | mode skip (bar skip 33–35) | **ada** (dengan bar skip) |
| 10 | lompat ke pilihan berikutnya (konfirmasi jenis 7) | **ada** (skip semua teks sampai menu pilihan berikut, lalu skip padam [D]) |
| 11 | menu simpan | **ada** (menu simpan penuh) |
| 12 | menu muat | **ada** (menu muat penuh) |
| 13 | menu konfigurasi | **ada** (layar Konfigurasi di kanvas) |
Tampil-sembunyi: bar meluncur dari bawah saat pointer di 30 px terakhir (tombol 3 menahan) [K]; bisa dimatikan lewat opsi `showToolbar`.

## 4. Bar lain (objek UI di exe; `Interface.spm` 32–41, 99–160)
| bar | tombol (button.dat) | status |
|---|---|---|
| bar sistem `CSystemBar` 295×30 (rata kanan x = 505) | 27 kembali ke judul, 28 keluar, 29 tutup | **ada** (di bawah layar menu/Config/galeri; tooltip bergaya asli) |
| bar auto/skip 370×30 di (430, 570) | 30/33 kunci, 31/34 keluar mode, 32/35 ubah kecepatan | **ada** (cocok klip asli: ikon hijau, ✕, penggeser Slow…Fast, posisi ±1 px; kunci hanya tampilan; penggeser mengubah kecepatan auto/skip 0…32) |
| **bar tab simpan/muat** 400×30 | 36–39 loncat slot 1/25/50/75, 40 data otomatis, 41 pindah, 42 hapus, 43 ubah nama | **ada** (di (0, 535)) |
| **bar tab konfigurasi** | 44 sistem, 45 pesan, 46 suara, 47 tombol, 48 kembalikan default | **ada** |
| **bar suara `CSoundBar`** 340×30 | 49 sembunyikan tombol dan thumbnail, 50 lagu sebelumnya, 51 ulang, 52 berikutnya, 53 hentikan, 54 kembali | **ada** di mode musik (49 menyembunyikan tombol dan thumbnail, hanya bar suara tersisa) |
| **bar slideshow `CSlideshowBar`** 420×30 | 55 kunci, 56 keluar, 57 CG sebelumnya, 58 berikutnya, 59 kecepatan | **ada**: viewer CG dengan 55–58 dan penggeser kecepatan 59 (0 = mati; selang `(35 − nilai) × 10` frame; tersimpan di pengaturan) |
| **bar mode ekstra `CExtraModeBar`** 320×30 | 60 gambar, 61 musik, 62 adegan, 63 peristiwa (mode karakter: berkas data tidak ada di edisi ini) | **ada** |
| **bar simpan kanan `CSaveBar`** 30×600 | 14 gulir atas, 25 gulir bawah, 26 kunci, 15–24 sepuluh slot | **ada** — lihat §4a |

### 4a. Bar kanan = daftar slot "quicksave" [V struktur, K fungsi tombol]
- 30×600 di tepi kanan: panah atas (y 0), **10 slot** (y 35 + 50·i, kotak bernomor 30×50), panah bawah (y 535), kunci (y 570) = **13 kontrol** (angka "13 kotak" dari pengguna cocok dengan hitungan ini, bila kotak = kontrol).
- (Diganti §4a-baru di `sistem-ui-asli.md` §7: lencana tidak memuai, sorotan = lencana terang + kartu thumbnail 145×109 tanpa teks.) Muncul saat pointer di 30 px terakhir kanan selama permainan, opsi quicksave menyala (bawaan menyala), kunci menahannya; baris yang disorot meluncur ke kiri menampilkan judul/tanggal; gelembung berisi thumbnail 133×100 dan petunjuk "LMB to save / RMB to load / Mouse wheel to lock" (string exe).
- Player: klik kiri = simpan ke slot (dengan konfirmasi menurut opsi, jenis "quicksave"), klik kanan = muat, klik roda = kunci/lepas kunci slot (merah muda), panah/roda = gulir 10 slot dari 100, kunci = tahan bar. Fungsi tiap tombol = [K] dari string petunjuk; **cara kerja yang akan dijelaskan pengguna** dapat mengubah ini.

## 5. Layar sistem
| layar | sumber | status | label |
|---|---|---|---|
| **Konfigurasi** (`0x4`): **satu gulungan kontinu** `ConfigMenu01–04.png` (tombol bawah = lompat ke bagian) + kontrol dari `button.dat` | `Interface.spm` 68–71, `button.dat` 44–48, 68–272 | **ada** (tata letak dari data; 46 penggeser, 77 radio, kotak centang, kolom tombol; gulir; bantuan tombol; tombol Default) | V data; sebagian opsi tanpa efek (lihat §5a) |
| **Muat/Simpan** (`0x3`, tombol bar 11/12): menu 770×50 per slot, 100 slot + 10 otomatis, tab, pindah/hapus/ubah nama, thumbnail, jendela konfirmasi | `Interface.spm` 37, 42–67, `button.dat` 36–43 | **ada** (format simpanan sendiri; thumbnail, kunci, ikon NEW, ubah nama lewat dialog) | V data, D letak teks |
| **Simpan otomatis** `0x2c` | `Func_2c_AutoSave` | **ada** (disimpan di titik klik berikutnya; 10 slot riwayat; pesan "autosave completed.") | V kode, D waktu |
| **Simpan otomatis di menu pilihan** | `Func_a9_RunChoiceMenu` memanggil `Func_2c_AutoSave` (a3 ≠ 0) | **ada** (sebelum memilih; titik klik terakhir sebelum menu) | V kode, D padanan |
| **Batas waktu menu pilihan** (`0xa9` a2; mis. "Scoop!") | `CSelectMenuManager_Update` `0x463fb0`: penghitung `gameFrames(a2)`, habis → A = −2 | **ada** (hanya mode realtime; indikator cincin digerakkan skrip) | V kode, D tampilan |
| **Backlog** (`CBackLog`, bilah gulir 26–31) | `Interface.spm` 19–31 | **ada** (kanvas, blok 3-irisan, ikon suara, kursor, bilah gulir; maks 200 baris) | V klip |
| **Tutorial** | skrip `ACT_T` entri 29 (via judul) | ada (digerakkan skrip; tidak ada layar khusus) | V |
| **Mode CG** | `cgmode.dat` 90 CG, thumbnail 144×108 + bingkai, viewer layar penuh + bar slideshow | **ada** (buka-kunci dari tabel `0x162`; 5 halaman) | V data, K buka-kunci |
| **Mode musik** | `musicmode.dat` 57, `BGMThumbnail.png` 360×35, bar suara | **ada** (buka-kunci `0x164`) | V data, K buka-kunci |
| **Mode adegan** | `replaymode.dat` 20 + `scene.dat`; `ReplayMode.bin` → `ReplaySeen.bin` | **ada** (memutar; buka-kunci = penanda `scene.dat` di `0x162` [D]) | V, D buka-kunci |
| **Mode peristiwa** | `eventmode.dat` 156 + `event.dat`; `EventMode.bin` → `0x16b` | **ada** (buka-kunci `0x168`); **playlist** (klik tengah = antre dengan balon bernomor, klik kiri = putar berantai tanpa menu, klik kanan = kosongkan; adegan, peristiwa, dan musik [sekali putar, lagu berikut 180 frame setelah selesai]) | V |
| **Mode karakter** | `CharaMode*.dat` tidak ada di edisi ini | **tidak berlaku** | V |
| **Jendela konfirmasi** (8 gambar `CheckWindow`, Ya/Tidak, "Do not ask next time") | `Interface.spm` 9–17, 161–165 | **ada** (simpan, muat, pindah, hapus, reset config); jenis "lompat pilihan", "ke judul", "keluar" menunggu fiturnya | V |
| **Layar Loading** (`Loading.png` 220×85, gerakan 97) dan pesan keluar (gerakan 98) | | tidak ada (pemuatan aset di player instan; tak ada pemanggil yang ditemukan) | ? |

### 5a. Opsi Config yang berefek / belum
- **Berefek:** kecepatan teks/auto/sprite/transisi/animasi menu, volume utama/BGM/SE/suara, quicksave, bantuan tombol, pesan informasi, garis di bawah teks, lewati semua vs sudah dibaca, "Instantly display already read text", "Disable auto/skip after choices", 10 konfirmasi, suara per karakter (29 tombol).
- **Berefek (fase 11 butir B):** mode layar 68–70 (layar penuh/jendela), kursor 71–73 (jenis 1/2/sistem), "Don't wait for voices" (132), keburaman jendela (150), tombol keyboard A/B/C + pintasan F1–F7 (dapat diganti dari layar Config: klik kolom lalu tekan tombol), aksi klik kanan/tengah, tombol B/C, ctrl/shift (176–199).
- **Berefek (12 Okt):** "Reduce BGM/SFX volume when voice is playing" (158/159, bawaan mati): selama suara karakter berbunyi pengali BGM/SE turun 256 → 128 (−6 dB) dalam 32 frame, naik lagi 32 frame sesudah suara selesai [V kode exe]; "Do not stop voices until next voice" (160) berefek sejak lebih awal (lihat docs/script-format.md).
- **Disimpan, belum berefek:** "keep running/playing when inactive", kecepatan jendela/skip (arti angka skip [?]), font/gradasi/tebal/tepi/bayangan, volume sistem, tombol gamepad (165–167; tak ada dukungan pad).

## 6. Fitur sistem lain
| butir | sumber | status | label |
|---|---|---|---|
| mode panik (`PanicMode.bmp` = Notepad palsu 800×600) | pintasan 169 (F1) | **ada** (layar palsu, jeda + bisu; tombol/klik apa pun kembali [D]) | V aset |
| mode kecepatan tinggi (170), tangkapan layar (171), layar penuh (172) | pintasan 170–172 | **ada** (F2 tahan = skip semua [D]; F3 simpan PNG 800×600 ke `<data>/screenshots`; F4 bolak-balik layar penuh ↔ jendela) | K |
| kursor mouse game (TYPE1/TYPE2, `Mouse.png`) | `Interface.spm` 95–96 (41×43) | **ada** (NSCursor; titik panas kiri-atas K; bawaan jenis 1 D) | V data |
| bantuan alat (HelpChip 3×3 + 232 teks) | gerakan 86–94 | **ada** di layar Config/galeri (gelembung HelpChip); tooltip bawaan macOS di bar kontrol | V |
| pesan informasi kiri-bawah dan nama BGM kanan-atas | opsi Config 80–83 | **ada** ("Saved into slot N", "autosave completed.", …; nama lagu dari `PlayBGMName.spm`, bawaan mati) | V |
| sandiwara pendek saat keluar (skrip keluar `act_r` entri 0) | opsi 118/119 = `DAT_00632ae0` | **ada** (opsi 119 = langsung keluar; skit itu sendiri adalah skrip biasa, `CMascot` tidak punya tampilan terpisah yang ditemukan) | V kode |
| tombol A/B/C, klik kanan/tengah, ctrl/shift | opsi 161–163, 176–199 | **ada** (`InputMap`; A = maju; ctrl/shift = fungsi selama ditahan [D]) | V label, D perilaku |
| video `0xe` (`.mpg`, 7 panggilan) | `Movie/` | **ada** (AVFoundation native; MPEG-1 800×600 30 fps; klik/Esc melewati [D]; volume dari rumus exe) — §29 | V |
| galeri: flag buka-kunci global | tabel `0x162/0x164/0x168` | **ada** (`flags.json`, tidak ikut simpanan seperti `Save\Config.dat`) | V |

## 7. Ringkasan
- **Ada (inti cerita):** judul, pesan (2 gaya), pilihan, efek/transisi/zoom, auto/skip/backlog, Tutorial, audio (rumus volume exe), **Muat/Simpan (bar kanan 10 slot + menu penuh + konfirmasi + simpan otomatis), Konfigurasi penuh dari data, galeri CG/musik/adegan/peristiwa**.
- **Sebagian:** slideshow CG (penggeser kecepatan belum), opsi Config tanpa efek (§5a).
- **Efek dan transisi (cocok klip asli):** gerak gambar `0x4f` berwaktu + pivot `0x82`, alfa awal gambar, kelas transisi non-silang mulai dari hitam (tirai 20 px, mosaik, gulir dengan kecerahan, aturan, gelombang cincin radial, putar `CTurnFade`, gulir-silang), `0xf5` getar seluruh layar, `0xf2` latar memutih, animasi efek dengan nama sel CP932 (retakan kaca), suara OGG pendek (AVAudioPlayer gagal → dekode sendiri). Tetap [?]: `0xf1/0xf3/0xf4/0xf6`, pitch SE, `@a/@e`, kecocokan `0x131`/`CTurnFade`/gulir-silang/`0xdc` (tidak ada di klip), tidak ada crossfade BGM di exe.
- **Tidak dipakai game ini:** jendela hari (`CDayWindow`; `0x1b` nol panggilan; `0x1a` hanya menyimpan tanggal).
- **Aplikasi macOS:** `scripts/make-app.sh` → `build/Majikoi.app` (pemilih folder game, mode main tanpa panel debug; `docs/aplikasi-macos.md`).
- **Belum:** port iPad, kotak kecil kanan-bawah layar menu (fungsi tak diketahui), gamepad.


## iPad (2026-10-06)
Aplikasi iPad ada di `ios/` (lihat `docs/aplikasi-ipad.md`): dibangun & dijalankan di simulator (boot, judul), tes logika sentuhan/keyboard/pencari folder (20 tes, total 554 hijau). Belum diuji di iPad nyata; sentuhan belum diuji di simulator; audio/video iOS belum diuji [?].

Suara iPad: bug senyap (iOS tak punya dekoder OGG) diperbaiki dengan dekoder Vorbis Swift `VorbisDecoder` (identik dengan AudioToolbox, 571 tes hijau). Build iPad kini Release. Belum didengar di iPad nyata [?].

| **UI sistem mati/nyala** (`0x13/0x14`, `g_UiEnabled`) | bar kontrol/bar simpan/F5–F7 mati; menu pilihan tanpa simpan otomatis | **ada** (10 Okt) | V kode |
| **Tag `@e`** (maju sendiri sesudah teks+suara) | `FUN_00469ca0` case 'e', `FUN_0043a090` state 0x20 | **ada** | V kode |
| **Tag `@wNNNN`** (jeda mesin ketik) | `+0x1e4 += N·24/5` | **ada** (2 pemakaian, tanpa dampak terlihat) | V kode |
| **`0x192(-1)`** (tunggu fade BGM) | `FUN_004429d0` state 0x4000 | **ada** | V kode |
| **Gerakan `MCSD-*` saat memilih karakter** (`0x84`) | motion 1/2 berputar selama suara | **ada** (putaran = D) | V skrip+data |

