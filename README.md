# CintaiAkuReader

**Engine tak resmi untuk macOS dan iPad** bagi game visual novel berbasis engine **NeXAS** (arsip `.pac`): pembaca arsip, mesin virtual skrip, dan pemutar ditulis ulang dari nol dalam Swift,
sehingga game yang aslinya hanya untuk Windows bisa dimainkan di Mac dan iPad dengan satu basis kode. Platform: macOS 13+ dan iPadOS 16+.
Proyek ini dibuat sebagai studi *reverse engineering* dibantu AI (agen LLM) dan diverifikasi dengan tes otomatis serta perbandingan dengan rekaman game asli.

> **Bukan produk resmi.** Tidak berafiliasi dengan, didukung, atau disetujui oleh pembuat maupun penerbit game apa pun. Nama game/merek adalah milik pemegang haknya
> dan disebut hanya untuk menunjukkan kompatibilitas. Aplikasi contoh memakai nama "Cintai Aku dengan Serius" (terjemahan harfiah judul bahasa Inggrisnya) hanya sebagai nama kerja.
>
> **DUKUNG DAN BELI GAME ASLINYA** melalui [JAST USA](https://jaststore.com/games/jast023/majikoi-love-me-seriously).

## English summary

An **unofficial, AI-assisted reverse-engineering study**: a from-scratch Swift reimplementation of the **NeXAS** visual-novel engine (`.pac` archives) for **macOS 13+ and iPadOS 16+**, so games that were Windows-only can run on a Mac or iPad from one codebase.
It contains an archive reader, a script virtual machine, an 800×600 renderer (CoreGraphics), the system UI (config, save/load, gallery, backlog), audio (including a pure-Swift Ogg Vorbis decoder) and a macOS app plus an iPad app shell (XcodeGen).
It was developed against two games of the same series: the first is playable from start to finish; the "S" edition is only partially supported (see the coverage chart below).

**This repository contains the engine only.** No game assets, text, saves or screenshots are included, and you need your own legitimate copy of the game. **Support the creators and buy the original game before even trying to do this:** [JAST USA](https://jaststore.com/games/jast023/majikoi-love-me-seriously).

```bash
export CINTAIAKUREADER_GAME_DIR="/path/to/your/game"      # folder containing Script.pac, System.pac, ...
swift build
swift test                                                # tests that need the game are skipped automatically without it
./scripts/make-app.sh                                     # macOS app (no game assets are bundled)
```

- **Documentation is written in Indonesian** (the code comments too). Good starting points: [`docs/pemetaan-dan-tabel.md`](docs/pemetaan-dan-tabel.md) (how script ids map to files and tables), [`docs/panduan-melanjutkan.md`](docs/panduan-melanjutkan.md) (contributor guide: setup, code map, open work on the "S" edition, analysis recipes), [`docs/save-format-s.md`](docs/save-format-s.md) (original save format), [`docs/asset-formats.md`](docs/asset-formats.md) and [`docs/script-format.md`](docs/script-format.md).
- Findings are labelled **V** (verified), **K** (strong guess), **D** (guess), **?** (unknown). Do not treat guesses as facts.
- Script-function coverage: the first game handles all 158 functions its scripts call (61 verified, 81 approximated, 16 intentionally no-op); the "S" edition handles 101 of 169 (59.8% of functions, 92.4% weighted by call count). Details in [`docs/coverage.md`](docs/coverage.md).
- `tools/` has Python helpers: read/write original "S" save files, match recorded audio against archive audio, measure rotation between two frames, and a copyright scanner that checks the repo for game text before you commit.
- License: MIT. No warranty; written with AI assistance. Check your game's EULA and your local law on reverse engineering. Copyright concerns or takedown requests: open an issue or contact the repo owner.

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

## Lisensi
MIT, lihat `LICENSE`.
