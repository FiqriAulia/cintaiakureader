# Prompt: porting visual novel ke macOS, lalu iPad

Dokumen ini dipakai sebagai **prompt kerja** untuk Claude Code pada proyek baru (game VN lain). Isinya dirangkum dari proyek NeXAS/Majikoi: apa yang berhasil, urutan kerja, dan jebakan yang memakan waktu.

Ganti semua `[[...]]`. Tempel **Bagian 1** sebagai pesan pertama. Bagian 2 adalah aturan yang berlaku terus. Bagian 3 adalah fase kerja, dan tiap fase punya prompt pendek yang bisa ditempel saat fasenya dimulai.

> Bukan nasihat hukum. Kamu harus memiliki salinan game yang sah. Jangan pernah mendistribusikan aset game (gambar, suara, skrip, exe, font).

---

## Bagian 1. Prompt pembuka (tempel ini dulu)

```
Kita akan membuat ulang pemutar (engine) untuk visual novel "[[NAMA_GAME]]" supaya bisa dimainkan
di macOS, lalu di-port ke iPad. Game ada di: [[/path/ke/folder/game]] (salinan sah milikku, tanpa DRM [[atau: sebutkan DRM-nya]]).
Folder proyek: [[/path/ke/proyek]]. Balas dalam bahasa Indonesia. Hindari spoiler cerita.

Tujuan akhir:
1. Aplikasi macOS yang memainkan game penuh dari folder game milikku (aset dibaca dari folder itu, tidak disalin ke proyek).
2. Port iPad (landscape, sentuh) dengan perilaku sama.
3. Tampilan dan perilaku mengikuti game asli, dibuktikan dengan data, bukan tebakan.

Alur kerja yang kuinginkan: macOS dulu sampai stabil, baru iPad. Jangan mulai iPad sebelum aku bilang macOS cukup.

Sebelum menulis kode:
- Baca dokumen ini sampai habis, lalu ringkas rencanamu per fase dalam maksimal 15 baris.
- Periksa alat yang tersedia (Xcode, Swift, ffmpeg, Ghidra MCP, python3) dan beri tahu yang kurang.
- Tanyakan hanya hal yang benar-benar hanya aku yang bisa jawab (mis. rekaman game asli, izin, nama).

Aturan kerja ada di bagian "Aturan kerja". Patuhi semuanya.
```

---

## Bagian 2. Aturan kerja (berlaku sepanjang proyek)

### 2.1 Bukti dan pelabelan
Setiap klaim teknis diberi label:

| Label | Arti |
|---|---|
| **[V]** | Terverifikasi: dari kode exe (dekompilasi), data yang konsisten penuh, atau pembandingan dengan rekaman asli |
| **[K]** | Dugaan kuat: ada bukti kuat tapi belum dibuktikan langsung |
| **[D]** | Dugaan |
| **[?]** | Belum diketahui. Jangan ditebak dan jangan dikarang |

Aturan turunan:
- Jangan menyatakan "sudah cocok dengan aslinya" tanpa pembandingan nyata (rekaman, tangkapan layar, atau angka dari exe).
- Beri **angka dan tingkat keyakinan**, bukan kata sifat ("sekitar 12 %, [D], diukur dari 2 frame").
- Bila hasil bertentangan dengan catatan lama, katakan terang-terangan dan koreksi dokumennya. Jangan diam-diam.
- Laporkan hasil negatif apa adanya (tes gagal, langkah dilewati, tidak terbukti).

### 2.2 Setiap temuan punya tes
- Satu temuan atau perbaikan = minimal satu tes otomatis.
- **Uji balik**: setelah tes lulus, matikan sementara perbaikannya dan pastikan tes itu GAGAL. Tes yang tidak pernah gagal tidak berguna.
- Jalankan seluruh suite sebelum menyatakan selesai. Laporkan jumlah tes dan kegagalan.
- Ubah tes lama hanya bila perilaku lamanya memang salah, dan sebutkan itu di laporan.

### 2.3 Jangan ubah perilaku lama diam-diam
Bila perbaikan mengubah perilaku yang sudah diterima, tulis: apa yang berubah, alasannya, dan buktinya. Jangan menambah fitur di luar game asli tanpa diminta. Contoh: autosave di pilihan sempat ditambah dan dicabut, lalu ternyata memang perilaku asli (lihat jebakan #1).

### 2.4 Keamanan data kerja
- Bila folder proyek **tidak** memakai git: buat cadangan (`tar.gz` di luar folder proyek) sebelum menulis ulang banyak berkas. Sebaiknya `git init` dan commit sering.
- Jangan menghapus folder yang sedang jadi direktori kerja. Jangan melewati pemeriksaan keamanan alat.
- Berkas sementara masuk ke folder scratchpad sesi, bukan `/tmp` sembarangan.
- Jangan commit, push, atau publikasi apa pun tanpa diminta. Jangan menaruh aset game di repo.

### 2.5 Cara melapor
- Singkat, jujur, bahasa Indonesia, tanpa spoiler cerita. Rujuk fungsi/ID, bukan kalimat cerita.
- Untuk tiap bug: gejala → penyebab (dengan label) → perbaikan → tes → yang masih belum terjawab.
- Bila sesi panjang tanpa keluaran, beri satu kalimat status lalu lanjut.
- Pesan pengguna yang masuk saat bekerja harus dijawab di giliran yang sama.

### 2.6 Memori proyek
Simpan di berkas memori (satu fakta per berkas): umpan balik pengguna (gaya pelaporan), keputusan proyek, lokasi rekaman referensi, dan temuan penting exe. Perbarui, jangan menduplikasi. Hapus yang terbukti salah.

---

## Bagian 3. Fase kerja

Urutan: **0 → 9 di macOS, lalu 10 di iPad**, lalu 11 (rilis, opsional). Setiap fase punya gerbang selesai. Jangan lompat tanpa gerbang terpenuhi.

### Fase 0. Pengenalan game dan alat
**Tujuan:** tahu engine, format, ukuran masalah.

Langkah:
1. Daftar isi folder game: arsip, exe, font, video, konfigurasi. Catat ukuran.
2. `strings` pada exe: nama engine, nama berkas aset, pesan galat, versi. Cari nama kelas (RTTI `.?AV...`), itu peta kode yang sangat berguna.
3. Cek DRM: apakah exe bisa dijalankan tanpa layanan luar? Bila ada DRM atau enkripsi yang butuh melewati perlindungan, **berhenti dan tanyakan** (itu batas hukum dan keamanan, bukan teknis).
4. Cari apakah format sudah dikenal (alat komunitas dan dokumentasi publik). Boleh dibaca sebagai referensi format, tapi implementasi tetap ditulis sendiri.
5. Siapkan alat: Ghidra dengan MCP, `ffmpeg`, `python3` + Pillow, Xcode.
6. Minta pengguna menyiapkan **rekaman layar game asli** (resolusi penuh, 60 fps). Ini oracle pembanding terpenting. Rekam juga menu utama, config, save/load, satu pilihan, satu transisi besar.

Keluaran: `docs/00-pengenalan.md` (engine, format, alat, risiko), dan memori proyek awal.
Gerbang: daftar format aset beserta bukti; keputusan DRM jelas.

Prompt:
```
Fase 0. Kenali game [[NAMA_GAME]]: inventaris folder, strings exe (nama kelas RTTI, nama berkas), cek DRM,
cari format yang dikenal. Jangan menulis engine dulu. Keluarkan docs/00-pengenalan.md dengan label V/K/D/?.
```

### Fase 1. Pembaca arsip
**Tujuan:** baca semua aset dari arsip asli tanpa menyalin.

- Tulis pembaca arsip sebagai library Swift Package sendiri (target terpisah dari UI) beserta CLI kecil: `list`, `extract`, `hash`, `verify`.
- Verifikasi dengan pemeriksaan ukuran, hash, dan dekompresi semua entri. Semua entri harus lolos.
- **Baca dengan `pread` per bagian, jangan `mmap` seluruh arsip** (agar jalan di iOS; batas memori proses ±8 GB).
- Nama berkas lama sering Shift-JIS (CP932). Tangani encoding sejak awal.
- Tes: round-trip, entri kosong, indeks korup, nama dengan karakter khusus.

Gerbang: `verify` hijau untuk semua arsip; tes lulus.

### Fase 2. Format skrip dan VM
**Tujuan:** jalankan skrip game sampai akhir tanpa berhenti.

1. Disassembler (opcode, operand, tabel string, entri/label, lompatan) dan pembongkar (`dump`, `disasm`, `text`, `funcs`).
2. Tabel fungsi: frekuensi panggilan, jumlah argumen, jenis argumen, kandidat nama. Dari statistik ini tebak fungsi, lalu **verifikasi lewat dekompilasi exe**.
3. Interpreter VM dengan model panggilan fungsi ke host (engine). Fungsi yang belum dikenal: jangan ditebak, catat sebagai `[?]` dan hentikan dengan pesan jelas, jangan diam-diam diabaikan.
4. Audit korpus: jalankan semua skrip secara headless dan hitung berhenti-tanpa-pesan, fungsi tak dikenal, aset hilang.

Jebakan: baris dump seperti `a9:29` bisa berupa nomor pernyataan (STMT), **bukan** panggilan fungsi. Selalu cek bentuk operand (argc di bit atas) atau pakai disassembler resmi proyek.

Gerbang: audit korpus 0 stall; daftar fungsi tersisa terdata.

### Fase 3. Dekompilasi exe (paralel dengan fase 2 dan seterusnya)
Gunakan Ghidra MCP untuk memverifikasi, bukan menebak.

- Sasaran awal: dispatcher fungsi skrip, parser teks pesan (tag `@x`), pembuat objek gambar/suara, penulis pesan, UI menu, rutin simpan/muat.
- Beri nama fungsi yang sudah diverifikasi di Ghidra supaya pencarian berikutnya mudah.
- Catat alamat, struktur bidang objek, dan konstanta di dokumen format (label [V]).
- Bila Ghidra tidak aktif, minta pengguna menyalakannya. Jangan menyimpulkan dari ingatan.

Pola yang terbukti berguna: cari perilaku **di dalam** fungsi host (mis. autosave ada di dalam fungsi menu pilihan), bukan hanya di skrip.

### Fase 4. Aset: gambar, animasi, audio, video
- Gambar: PNG/BMP/format sendiri; kunci warna hitam murni sebagai transparan bila exe melakukannya; overlay parsial.
- Animasi/sprite sheet: baca geometri (sel, sumber, tujuan, gerakan) dan **verifikasi nama berkas (CP932)**.
- Audio: OGG atau lainnya. **iOS tidak punya decoder OGG Vorbis**: siapkan decoder Swift murni sejak awal (lihat Fase 10), dan tes terhadap decoder sistem di macOS.
- Video (opening/ending): MPEG-1 atau lainnya, putar lewat AVFoundation bila bisa, atau konversi runtime ke format yang didukung.
- Font game: perhatikan **slot karakter yang dipakai ulang sebagai simbol** (♪, ☆ di slot Latin-1) dan karakter yang tidak ada di font (CoreText memakai font cadangan).

### Fase 5. Renderer dan engine
Arsitektur yang terbukti:
- Inti engine tanpa UI (library), UI tipis di atasnya. Semua perilaku diuji secara headless.
- Render CPU per frame ke `CGContext` 800x600 (atau resolusi asli), tampil sebagai gambar. Urutan lapisan harus mengikuti exe: latar, gambar berkas di bawah sprite, sprite, gambar di atas sprite, penutup transisi, lapisan yang tetap di atas penutup.
- Sprite = banyak sel (badan, mata, mulut). **Alfa harus dicampur sebagai grup** (transparency layer), bukan per sel.
- Teks: ikuti tata letak exe (jarak baris = tinggi font saat Enter + jarak, garis hanya di baris berisi, lebar sel `@sAABB`), mesin ketik dengan satuan waktu dari exe, tag jeda/tunggu/suara.
- Jalur teks menggambar per CTRun bila perlu (pergantian font di tengah baris merusak klip isi+gradien).
- Efek dan transisi: tiru bentuk dan **waktu** dari exe; bila belum bisa meniru bentuk, hampiri dengan fade tetapi catat sebagai [D].
- Audio: BGM, SE, SE bersaluran (**termasuk fungsi berhenti saluran**), suara karakter, volume dengan rumus exe.
- Alat pembantu yang wajib dibuat: **probe render**, yaitu tes bergerbang env var yang menjalankan engine sampai pesan/fungsi tertentu lalu menulis PNG, dan mencetak keadaan (sprite, gambar, getar, status). Dengan ini setiap laporan bug bisa direproduksi tanpa menjalankan app.

Gerbang: skrip pembuka sampai ending pertama berjalan headless; render awal cocok dengan rekaman pada titik uji.

### Fase 6. Sistem UI game (menu, save/load, config)
- Gambar semua UI dari **data dan aset game** (kanvas), bukan SwiftUI buatan sendiri, supaya identik dengan aslinya.
- Menu judul: tombol dari animasi; efek tunjuk/tekan (diukur dari rekaman).
- Save/load: slot biasa + slot otomatis, thumbnail, tanggal, judul; format simpanan sendiri tetapi **migrasi simpanan lama** saat format berubah.
- Config: layar satu gulungan dari data; semua opsi yang terbaca di data harus berefek atau dicatat belum berefek.
- Bar kontrol, backlog, auto/skip, mode galeri (CG, musik, adegan, peristiwa), tombol pintasan dan pemetaan masukan.
- Perilaku bawaan opsi dari konstruktor exe, bukan tebakan.

### Fase 7. Verifikasi terhadap rekaman asli (berjalan terus)
Metode:
1. Ambil frame rekaman (`ffmpeg -ss T -frames:v 1`), crop jendela game, skala ke resolusi game.
2. Render titik yang sama dari engine (probe), bandingkan **berdampingan**, lalu ukur selisih (posisi piksel, bbox, warna).
3. Pemetaan indeks panggilan → waktu rekaman memiliki drift beberapa detik. Cocokkan secara visual (lembar kontak 12 frame), bukan hanya angka.
4. Hasil: tabel "titik uji | asli | player | cocok/beda".
5. Hal yang tidak ada di rekaman (mis. layar pilihan) dicatat sebagai **tidak bisa dibandingkan**. Minta tangkapan dari pengguna.

### Fase 8. Aplikasi macOS
- SwiftUI/AppKit tipis, jendela 4:3, penuh layar opsional, masukan mouse/keyboard (pemetaan dari config game).
- Pencari folder game (tanpa menyalin aset), dan pemeriksaan kelengkapan folder.
- Ikon dari ikon di exe (resource), skrip build `.app`, tanda tangan ad-hoc.
- Mode mati-suara/jendela tak aktif, keluar bersih (hentikan semua audio dan video).
- Dokumen pemakaian dan daftar fitur (`docs/status-fitur.md`).

Gerbang macOS: main penuh dari judul sampai satu rute selesai tanpa crash; seluruh suite hijau; pengguna menyatakan cukup stabil.

### Fase 9. Putaran bug (macOS)
Ini fase terpanjang. Alurnya:

```
laporan pengguna (foto/video/teks)
  → reproduksi headless (probe) dan lihat keadaan internal
  → bandingkan dengan rekaman asli dan/atau dekompilasi exe (label V/K/D/?)
  → perbaiki di inti engine
  → tes baru + uji balik (matikan perbaikan → harus gagal)
  → jalankan seluruh suite
  → perbarui dokumen format + memori
  → laporkan: gejala, penyebab, perbaikan, tes, yang belum terjawab
  → pasang ke perangkat hanya bila pengguna bilang "pasang"
```

Kebiasaan yang menghemat waktu:
- Bila foto/video datang, ekstrak frame dengan `ffmpeg` dan lihat sendiri. Jangan minta pengguna menjelaskan ulang.
- Bila file lampiran tidak bisa dibaca (izin macOS), katakan jelas dan minta foto ulang.
- Satu laporan bisa berisi banyak butir. Kerjakan semuanya, dan beri status tiap butir: **diperbaiki / tidak terbukti / belum bisa**.
- Jangan menyatakan "bug" bila datanya menunjukkan perilaku asli. Jelaskan dan tunjukkan buktinya.

### Fase 10. Port iPad
Mulai hanya setelah macOS stabil.

**Struktur**
- Proyek Xcode dari `ios/project.yml` (xcodegen) memakai library engine yang sama. Tidak ada salinan kode.
- Landscape saja. Kanvas 4:3 aspect-fit, **area di luarnya hitam penuh** (termasuk safe area). Status bar dan indikator home disembunyikan.
- Tidak ada layar penuh game (opsi macOS tidak berlaku).

**Masukan sentuh (padanan mouse)**
- 1 jari = klik kiri (tahan/geser = tarik, mis. slider); ketuk 2 jari = klik kanan (**tutup jendela pesan**, batal); 3 jari = klik tengah; geser 2 jari = gulir.
- Margin hitam kiri = zona ketuk untuk memunculkan bar kontrol; margin kanan = bar simpan. Tujuannya mencegah salah ketuk di area game.
- Tombol keluar yang benar-benar keluar (hentikan semua audio, akhiri proses), karena iPadOS tidak menutup app sendiri.
- Cegah layar tidur (ScreenAwake) bila tidak disentuh lama.

**Batas platform yang sudah terbukti menggigit**
| Masalah | Penyebab | Solusi |
|---|---|---|
| Crash acak, gagal buka ulang (ENOMEM) | `mmap` arsip besar melampaui batas ruang alamat | Baca arsip dengan `pread` (`ArchiveFile`) |
| Suara karakter dan BGM diam | iOS tidak punya decoder OGG Vorbis | Decoder Vorbis Swift murni (aturan potong awal libvorbis), BGM didekode di antrean latar |
| Lambat/patah | Build Debug | Selalu **Release** untuk perangkat |
| Aplikasi tidak bisa dipasang ulang setelah 7 hari | Profil Apple ID gratis | Skrip pasang ulang otomatis (launchd tiap 6 hari); hapus profil cache bila Xcode memakai ulang yang kedaluwarsa |
| Skrip pasang gagal diam-diam | Status perangkat "connected", bukan "available" | Cocokkan keduanya saat mencari perangkat |
| Penyimpanan "tidak cukup" padahal ada | Ukuran data game + build; bukan ruang kosong biasa | Salin game sekali ke folder app, jangan duplikat |

**Pasang**
- `xcodebuild` Release untuk iphoneos lalu `xcrun devicectl device install app --device <UDID> <path.app>`.
- Data app (game, simpanan) tetap bila dipasang di atas yang lama. Periksa dari keluaran bahwa pemasangan benar-benar terjadi (bundleID, sequence number). Jangan percaya ringkasan `tail`.
- Pasang hanya bila pengguna berkata "pasang". Minta pengguna menyimpan permainan dulu bila app sedang jalan.

**Audit iPad**
- Ukur waktu per frame di adegan berat (variabel lingkungan `PERF`), jangan mengoptimasi tanpa bukti. Render CPU 800x600 umumnya cukup di iPad Air M1.
- Bangun uji unit untuk: pemetaan sentuh, zona margin, bar kontrol, decoder Vorbis, `pread`, migrasi simpanan lama.
- Catat semua perbedaan perilaku iPad vs macOS di `docs/aplikasi-ipad.md`.

### Fase 11. Dokumentasi dan rilis (opsional)
- Dokumen: format arsip, format skrip, fungsi (tabel dengan label), status fitur, cara pakai.
- Bila ingin sumber terbuka: nama netral, lisensi (mis. MIT), **tanpa aset game**, tanpa nama pribadi (akun/organisasi terpisah, email noreply, `git config` lokal). Skrip salinan publik yang membersihkan jejak pribadi.
- Jelaskan bahwa pemain wajib memakai salinan game sendiri. Jangan menyertakan alat yang melewati perlindungan salinan.

---

## Bagian 4. Jebakan umum (dari proyek sebelumnya)

Periksa daftar ini tiap kali ada bug yang "aneh".

1. **Perilaku host tersembunyi di dalam fungsi**, bukan di skrip. Autosave di menu pilihan ada di dalam fungsi pilihan di exe; pemindaian skrip saja menyesatkan. Selalu dekompilasi fungsi host untuk efek samping.
2. **Nomor pernyataan menyamar sebagai panggilan** di dump. Jangan menghitung dari baris mentah.
3. **Objek baru berflag alfa 0** menunggu fungsi tween, padahal skrip tertentu tidak memanggilnya (kartu tanggal). Pakai aturan "terlihat penuh kecuali tween menyusul".
4. **Flag argumen terakhir** menentukan lapisan (di atas/bawah penutup transisi). Teks tanggal tidak memudar bersama adegan karena semua animasi digambar di atas penutup.
5. **Alfa per sel** pada sprite multi-sel menghitung ganda area wajah. Gunakan grup transparan.
6. **Pergantian font di tengah baris** (karakter tidak ada di font game) merusak klip isi+gradien; huruf sesudahnya hitam. Gambar per CTRun.
7. **Jarak baris tidak tetap**: sama dengan tinggi font saat Enter + jarak; baris kosong berukuran kecil hanya memajukan sedikit. Garis hanya untuk baris yang berisi huruf.
8. **Fungsi "berhenti" diabaikan** (mis. hentikan SE saluran) membuat suara terus berbunyi. Setiap fungsi bertanda "tanpa efek" harus dibuktikan benar-benar tanpa efek.
9. **Efek tersisa dari objek lama**: getar atau tween terus-menerus tertinggal di layer yang kosong dan menempel ke objek baru pada layer yang sama. Bersihkan status saat layer ditukar/dikosongkan/dipakai ulang.
10. **Menu yang tampak punya kotak putih**: gaya tombol bawaan UI (stroke saat hover/tekan) berbeda dari game asli. Tombol UI di atas kanvas harus tak terlihat; sorotan digambar di kanvas sesuai rekaman.
11. **Tes yang tak pernah gagal**. Selalu uji balik.
12. **Format simpanan berubah** → simpanan lama membawa teks/ukuran lama. Tulis migrasi saat muat dan tesnya.
13. **Perbandingan rekaman memakai drift waktu**. Cocokkan visual, jangan percaya indeks panggilan.
14. **Rekaman asli tidak memuat semua layar**. Tandai "tidak bisa dibandingkan" dan minta tangkapan.
15. **Memori aplikasi iOS**: tidak ada `mmap` besar, tidak ada penahan seluruh BGM terdekode tanpa batas; cache gambar berbatas (NSCache).

---

## Bagian 5. Prompt siap tempel per situasi

**Mulai fase baru**
```
Mulai Fase [[N]]: [[judul]]. Baca bagian fase itu di docs/prompt-port-vn.md, ringkas rencana (maks 10 baris),
lalu kerjakan. Berhenti di gerbang selesai dan laporkan dengan label V/K/D/?, jumlah tes, dan hal yang belum terjawab.
```

**Laporan bug dari pengguna (foto/video terlampir)**
```
Ini laporan bug [[tanggal]]: [[butir 1..n]]. Untuk tiap butir: reproduksi headless (probe render), cari penyebab
(bandingkan rekaman asli dan/atau dekompilasi exe), perbaiki, tulis tes dan lakukan uji balik, jalankan seluruh suite,
perbarui dokumen dan memori. Laporkan per butir: diperbaiki / tidak terbukti / belum bisa, dengan label. Jangan pasang ke iPad.
```

**Cek perilaku asli**
```
Bandingkan [[fitur/layar]] dengan rekaman asli di [[path]] (waktu sekitar [[mm:ss]]). Ekstrak frame, crop jendela game,
render titik yang sama dari engine, tunjukkan keduanya, ukur selisihnya (angka). Bila rekaman tidak memuatnya, katakan
tidak bisa dibandingkan dan apa yang kamu butuhkan dariku.
```

**Verifikasi lewat exe**
```
Verifikasi [[perilaku]] lewat Ghidra: cari fungsi terkait (xrefs ke string/kelas/tabel), dekompilasi, jelaskan apa yang
dilakukannya dengan label [V], lalu bandingkan dengan implementasi kita dan sebutkan perbedaannya.
```

**Pasang ke iPad**
```
Pasang build terbaru ke iPad. Pastikan seluruh suite hijau dulu. Bangun Release, pasang lewat devicectl, tunjukkan
keluaran yang membuktikan pemasangan (bundleID, sequence number), dan sebutkan apa saja yang berubah sejak pemasangan terakhir.
```

**Audit sebelum rilis**
```
Audit akhir: jalankan seluruh suite, audit korpus (stall, fungsi tak dikenal, aset hilang), daftar semua [D]/[?] yang
tersisa dan dampaknya, dan periksa dokumen (format, fungsi, status fitur, iPad). Jangan memperbaiki apa pun tanpa
menyebutkannya dulu; susun daftar prioritas.
```

---

## Bagian 6. Struktur proyek yang disarankan

```
[[Proyek]]/
  Package.swift                     # library + CLI + app (Swift Package)
  Sources/
    [[Nama]]Kit/                    # arsip, skrip, VM, aset (tanpa UI)
    [[Nama]]Player/                 # engine, renderer, audio, UI kanvas, model
    [[nama]]-cli/                   # list/extract/dump/disasm/funcs/verify/audit
    [[nama]]-player/                # app macOS tipis
  Tests/                            # per fitur + env-gated probes
  ios/                              # project.yml (xcodegen) + shell iPad
  scripts/                          # build .app, ikon dari exe, build/pasang iPad, salinan publik
  docs/                             # format-arsip, format-skrip, fungsi, status-fitur, aplikasi-macos/ipad, analisis-klip
  refs/                             # rekaman asli (JANGAN masuk repo)
```

Dokumen yang harus selalu terbarui: `docs/format-skrip.md` (tabel fungsi dengan label V/K/D/?), `docs/status-fitur.md`, `docs/analisis-klip.md` (hasil pembandingan rekaman), `docs/aplikasi-ipad.md`.

---

## Bagian 7. Definisi selesai

**macOS selesai bila:**
- [ ] Semua arsip lolos `verify`; audit korpus 0 stall, 0 fungsi tak dikenal yang berpengaruh.
- [ ] Rute pertama sampai ending berjalan; opening/ending video berputar.
- [ ] Menu judul, save/load, config, backlog, galeri berfungsi dan cocok rekaman.
- [ ] Seluruh suite hijau; tiap bug yang diperbaiki punya tes dan uji balik.
- [ ] Daftar [D]/[?] tersisa terdokumentasi dengan dampaknya.
- [ ] Pengguna menyatakan cukup stabil untuk mulai iPad.

**iPad selesai bila:**
- [ ] Release terpasang, data tetap bertahan antar pemasangan.
- [ ] Audio (BGM, SE, suara) bekerja lewat decoder sendiri; tidak ada crash memori.
- [ ] Sentuh: klik, klik kanan, tengah, gulir, bar kontrol, bar simpan, keluar.
- [ ] Margin hitam di semua sisi; tidak ada salah ketuk.
- [ ] Pasang ulang otomatis sebelum profil 7 hari habis.
- [ ] Perbedaan iPad vs macOS terdokumentasi.
