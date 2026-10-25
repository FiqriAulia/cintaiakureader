# Format simpanan asli Majikoi S (`Save\Save%03d.dat`)

Dibongkar dari 7 slot buatan pengguna (prolog 1–4, tutorial 5–7) + `Save100/101.dat` (simpanan di menu pilihan) pada 25 Okt 2026. Label: [V] terverifikasi pada sampel, [D] dugaan.

## Berkas
`Save001…099` slot biasa, `Save100` (simpanan cepat? [D], tidak diimpor), `Save101…` riwayat simpanan otomatis (di S: pilihan = simpanan otomatis, identik dengan 100 pada sampel).
Dekode: `OriginalSaveImport.parseSave` (`Sources/CintaiAkuReaderPlayer/OriginalSaveImport.swift`).

## Tata letak [V]
Lima blok `u32 mentah, u32 termampat, zlib`, lalu `u32 n` + n blok (n = 1, atau 2 setelah pilihan), lalu ekor (`u32 0` + blok kecil 4/8 bita).

| # | isi | ukuran |
|---|---|---|
| 0 | metadata slot: `u32 0, u32 nBil`, `nBil × (nama CP932 NUL, i32)` — キャラクター番号 (pembicara), セーブ時/分/秒/日/月/年 (waktu simpan), イベント番号; lalu `u32 nStr`, `nStr × (nama NUL, nilai NUL)` — イベント名, セーブタグ, メッセージ (teks saat disimpan) | 180–250 |
| 1 | gambar kecil 48 × 36 BGRA | 6912 |
| 2 | gambar slot 144 × 108 BGRA (tangkapan layar, terverifikasi visual) | 62208 |
| 3 | tabel variabel sistem bernama `u32 0, u32 n`, `n × (nama NUL, i32)` (66…105 entri), disusul tabel string/bilangan skrip [struktur sebagian] | 3–6 KB |
| 4 | riwayat pesan: entri 1040 bita `i32 pembicara, i32 ekspresi (−1), i32 jenis (1 = pesan, 2 = sesudah pilihan), i32 hitungan-panggilan, teks CP932 NUL, sisa memori mentah` | k × 1040 |
| vec | tabel nama→nilai: `システムファイル名` = System.dat, `スクリプトファイル名` = skrip aktif | 2.6 KB |

## Posisi [V]
* `スクリプトラベル` = operand opcode **29** `(29, N)` terakhir yang dijalankan (label 828/1692/10620 di `A1_0500_0.bin` = `(29, N)` tepat sebelum pesan yang sama di mesin kita).
* `スクリプト行数` = operand opcode **44** `(44, N)` terakhir (baris sumber; 41/93/429 cocok).
* `クイックジャンプカウンター` = jumlah panggilan yang sudah dijalankan **sejak awal segmen**; segmen baru dimulai tiap pilihan (pesan 1/3/4 di prolog: 27/91/593 = `stats.calls` mesin kita; sesudah pilihan di tutorial: 12). Entri backlog ke-4 menyimpan nilai ini per pesan.
* Pilihan tercatat di backlog sebagai entri pembicara −1 berteks `【選択肢】` + opsi; opsi terpilih diawali `＞`, lainnya `　` (`SSave.choices`).
* Registri lain yang terlihat: ボイス音量/BGM音量 (100), BGM速度, 表情番号, キャラクター番号, 選択肢オートセーブ (1 pada simpanan di pilihan), バンク番号 (0 = skrip utama; 2 / 99 pada tutorial/pilihan, arti [D]).

## Cara game asli memuat [V percobaan pada game asli, 25 Okt 2026]
Diuji dengan save buatan (`exp-saves/`, dimuat di game asli):
* **Layar saat dimuat** (pesan, nama, latar, sprite) dipulihkan LANGSUNG dari tabel variabel di blok 3 (nama berkas latar, nama pembicara, pesan `メッセージ`, …), tanpa memainkan skrip. Mengubah hanya `メッセージ`/`名前` di blok 3 mengubah pesan yang tampil (slot 22/23); mengubah label/baris/hitungan/backlog/metadata saja tidak mengubah tampilan awal (slot 21 tetap menampilkan pesan template).
* **Lanjutan sesudah klik** mengikuti label registri `スクリプトラベル` di skrip `スクリプトファイル名`: slot 21 (label pesan ke-38) menampilkan pesan ke-39 saat diklik; `Save031` (skrip `m1_0613_0.bin`, label awal) menjalankan skrip asrama dari awal dengan sprite barunya, latar lama tetap sampai skrip menggantinya. Nama skrip lintas-skrip diterima (tabel variabel 297 bilangan sama untuk keluarga skrip `a1/g1/m1/…`; `X2_*` = 298).
* Jadi: save yang dibuat dengan label di awal adegan membuat skrip membangun adegannya sendiri saat dilanjutkan (dasar `exp-saves/Save040…060` untuk menguji efek di game asli).

Impor ke player kita tetap memakai pemutaran ulang (`PlayerEngine.replayToLabel(script:entry:label:choices:)`, `PlayerModel.importOriginalSave`), karena player kita menyimpan keadaan penuh sendiri; pada 8 sampel pengguna semua slot mendarat tepat di pesan yang tersimpan (`OriginalSlotReplayTests`).

## Yang belum
* Arti tiap variabel di blok 3 (latar/sprite/BGM yang dipulihkan saat dimuat) belum dipetakan; menulis save dengan adegan penuh (bukan hanya pesan) butuh itu. Penulis save sederhana (label + pesan + nama skrip) sudah terbukti dimuat game asli.
* `Script.dat` baru bisa berisi kurang dari `u32 jumlah` skrip (jumlah = 100, hanya yang pernah dimainkan ditulis); parser berhenti di akhir berkas.
