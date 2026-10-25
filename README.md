# CintaiAkuReader

**Bahasa Indonesia** · [English](README.en.md)

**Engine tak resmi untuk macOS dan iPad** bagi game visual novel berbasis engine **NeXAS** (arsip `.pac`): pembaca arsip, mesin virtual skrip, dan pemutar ditulis ulang dari nol dalam Swift,
sehingga game yang aslinya hanya untuk Windows bisa dimainkan di Mac dan iPad dengan satu basis kode. Platform: macOS 13+ dan iPadOS 16+.
Proyek ini dibuat sebagai studi *reverse engineering* dibantu AI (agen LLM) dan diverifikasi dengan tes otomatis serta perbandingan dengan rekaman game asli.

> **Bukan produk resmi.** Tidak berafiliasi dengan, didukung, atau disetujui oleh pembuat maupun penerbit game apa pun. Nama game/merek adalah milik pemegang haknya
> dan disebut hanya untuk menunjukkan kompatibilitas. Aplikasi contoh memakai nama "Cintai Aku dengan Serius" (terjemahan harfiah judul bahasa Inggrisnya) hanya sebagai nama kerja.
>
> **DUKUNG DAN BELI GAME ASLINYA** melalui [JAST USA](https://jaststore.com/games/jast023/majikoi-love-me-seriously).

## Yang TIDAK ada di repo ini
**Hanya engine.** Tidak ada aset game: tidak ada gambar, suara, video, font, teks cerita, arsip `.pac`, simpanan, maupun exe, dan tidak ada tangkapan layar game. Anda harus memiliki salinan game yang sah.
Dokumen menjelaskan format dan perilaku berdasarkan analisis; kutipan dari game sengaja tidak disertakan.

## Isi
| Bagian | Fungsi |
|---|---|
| `Sources/CintaiAkuReader` | pembaca arsip `.pac` (tanpa ekstraksi, dibaca per entri), parser skrip, mesin virtual skrip, tabel data |
| `Sources/CintaiAkuReaderPlayer` | mesin pemutar: renderer 800×600 (CoreGraphics), UI sistem (Config, Save/Load, galeri), audio, dekoder Ogg Vorbis murni Swift, masukan sentuh/keyboard/gamepad |
| `Sources/cintaiakureader-player`, `Sources/cintaiakureader-player-s`, `Sources/cintaiakureader-cli` | aplikasi macOS dan alat baris perintah (daftar entri, disassembler, audit korpus) |
| `ios/` | cangkang aplikasi iPad (XcodeGen) |
| `docs/` | catatan format, hasil analisis, status fitur, dan label keyakinan; mulai dari [`docs/pemetaan-dan-tabel.md`](docs/pemetaan-dan-tabel.md) (pemetaan id → berkas, tabel, Config S ↔ game pertama, data di `docs/data/`) dan [`docs/panduan-melanjutkan.md`](docs/panduan-melanjutkan.md) (cara melanjutkan edisi S atau memperbaiki bug game pertama) |
| `scripts/` | pembuat `.app`, pembangun iPad, penyalin game ke iPad, pembuat grafik coverage |
| `tools/` | alat analisis: pembaca/pembuat simpanan asli S, pencocok suara rekaman, registrasi bingkai, pemeriksa hak cipta |

## Memulai
```bash
export CINTAIAKUREADER_GAME_DIR="/jalur/ke/folder-game-anda"      # folder berisi Script.pac, System.pac, dst.
swift build
swift test                                               # sebagian besar tes membutuhkan folder game di atas; tanpa itu dilewati
./scripts/make-app.sh                                    # macOS: hasil di build/CintaiAku.app (aset game tidak ikut)
./scripts/build-ipad.sh sim                              # iPad simulator (butuh xcodegen)
```
Untuk iPad nyata lihat `docs/aplikasi-ipad.md` (tanda tangan Apple ID gratis berlaku 7 hari; ganti `<TEAM_ID>` dengan milik Anda).

## Coverage terjemahan fungsi skrip
Seberapa banyak fungsi skrip game yang sudah diterjemahkan ke Swift dan seberapa banyak yang belum (dihitung dari seluruh skrip kedua game; hanya nomor fungsi dan jumlah panggilan, tanpa isi game):

![Coverage terjemahan fungsi skrip](docs/coverage.svg)

| Game | Fungsi berbeda | Sudah diterjemahkan | Panggilan tertimbang pemakaian |
|---|---|---|---|
| Game 1 | 158 | 158 (100.0%) | 100.0% |
| Edisi S | 169 | 101 (59.8%) | 92.4% |

Daftar fungsi yang belum diterjemahkan dan cara membuat ulang grafik: [`docs/coverage.md`](docs/coverage.md), `scripts/make-coverage.py`.

## Status dan keterbatasan
- Dikembangkan dan diuji pada **dua game** dari seri yang sama; game lain dengan engine yang sama belum diuji. Dukungan edisi "S" tidak lengkap (beberapa efek layar belum digambar).
- Setiap temuan diberi label: **V** terverifikasi, **K** dugaan kuat, **D** dugaan, **?** belum diketahui. Jangan menganggap dugaan sebagai fakta.
- Kode ini ditulis dengan bantuan AI dan tidak datang dengan jaminan apa pun.

## Etika dan hukum
Gunakan hanya dengan salinan game milik sendiri dan hanya untuk keperluan pribadi/pembelajaran. Periksa syarat lisensi (EULA) game Anda dan hukum setempat tentang *reverse engineering*.
Laporan masalah hak cipta atau permintaan penghapusan: buka *issue* atau hubungi pemilik repo.

## Kredit dan proyek terkait
Repo ini tidak menyertakan kode pihak ketiga; yang berikut dipakai sebagai alat atau acuan, dan hak ciptanya milik masing-masing.

**Alat dan acuan yang dipakai**
- [Ghidra](https://ghidra-sre.org/) (NSA, Apache-2.0): analisis statis exe game untuk memahami perilaku mesin asli.
- [Spesifikasi Vorbis I](https://xiph.org/vorbis/doc/Vorbis_I_spec.html) dan [libvorbis](https://github.com/xiph/vorbis) (Xiph.Org): acuan untuk dekoder Ogg Vorbis murni Swift; keluarannya dibandingkan dengan dekoder sistem dan nilai tabel libvorbis di tes.
- Framework Apple (CoreGraphics, ImageIO, AVFoundation, SwiftUI) dan bahasa [Swift](https://www.swift.org/).
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) untuk proyek iPad.
- Alat analisis di `tools/` (hanya dijalankan terpisah, tidak ikut dalam aplikasi): [FFmpeg](https://ffmpeg.org/), [NumPy](https://numpy.org/), [OpenCV](https://opencv.org/), [Pillow](https://python-pillow.org/).
- Bantuan AI (agen LLM) untuk penulisan kode dan analisis, diverifikasi dengan tes dan perbandingan ke game asli.

**Pemilik hak game**
Game, nama, dan mereknya milik pemegang haknya (pengembang Minato Soft; rilis bahasa Inggris oleh [JAST USA](https://jaststore.com/games/jast023/majikoi-love-me-seriously)). Mohon beli game aslinya.

**Proyek terkait (bukan sumber kode repo ini)**
- [uyjulian/zbspac](https://github.com/uyjulian/zbspac): utilitas arsip dan skrip untuk game NeXAS (varian PAC yang berbeda; repo sudah diarsipkan).
- [morkt/GARbro](https://github.com/morkt/GARbro): penampil/ekstraktor aset VN yang dapat membuka arsip NeXAS PAC.

## Lisensi
MIT, lihat `LICENSE`.
