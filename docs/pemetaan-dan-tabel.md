# Pemetaan id → berkas dan tabel-tabel (indeks dokumentasi)

Dokumen ini menjelaskan **bagaimana id di skrip diterjemahkan menjadi berkas dan nilai**, tabel apa yang berperan, dan bagaimana Config edisi S dipetakan ke Config game pertama.
Isinya hanya struktur, aturan, dan angka tata letak. Teks, gambar, suara, dan dialog game sengaja tidak disertakan.
Label: **V** terverifikasi, **K** dugaan kuat, **D** dugaan, **?** belum diketahui.

Rincian per tabel ada di [`asset-formats.md`](asset-formats.md) (game pertama) dan [`system-dat-s.md`](system-dat-s.md) (edisi S); fungsi skrip di [`script-format.md`](script-format.md); simpanan di [`save-format-s.md`](save-format-s.md).

## 1. Rantai id → berkas

Skrip hanya memegang nomor. Mesin menerjemahkannya lewat tabel `.dat` di `Config.pac`, lalu mengambil berkas dari arsip `.pac`:

| Argumen di skrip | Tabel (nomor baris = id) | Berkas yang dibuka | Label |
|---|---|---|---|
| `0xae(visualIndex)` latar | `visual.dat` (961 baris) → `file`, `overlay`, offset overlay | `Visual.pac` (tak peka huruf) | V |
| `0x120/0x121/0x159(spriteId)` sprite | `stand.dat` → `spriteName`, `faceFile`, `spmFile`, `variant` | gambar `Stand.pac`, wajah `Face.pac`, geometri `.spm` di `Stand.pac` | V |
| `0x159(charId, …)` karakter | `char.dat` → nama, kelompok warna, id sprite awal | — | V |
| nomor layer sprite | `standpos.dat` (87 baris = 3 × 29) → `(x, y, flag)` jangkar | — | V |
| `0x180(bgmIndex)` BGM | `bgm.dat` → `BGMnn` | `Bgm.pac` `bgm_nn.ogg` | V |
| kode suara di teks pesan `@vS<nnn>_<skrip>_<nnnn>` | tidak lewat tabel | `Voice.pac` `s<nnn>_<skrip>_<nnnn>.ogg` | V |
| nama SE (`SE_<nnn>`) | tidak lewat tabel | `Se.pac` `se_<nnn>.ogg` | V |
| indeks baris `button.dat` | `button.dat` (310 baris) → posisi dan gerakan UI | gerakan di `Interface.spm` (`System.pac`) | V |
| `0x168(eventIndex, 1, 1)` | `event.dat` (156 baris) → skrip tujuan dan id entri | skrip di `Script.pac` | V |

Aturan pencarian berkas:
- Nama di tabel berhuruf besar, nama di arsip berhuruf kecil: pencocokan **tak peka huruf**, dan nama dinormalisasi (NFD vs NFC di macOS) [V].
- Arsip tambahan menimpa arsip dasar bila nama sama (`Update2…Update4.pac` pada edisi S berbahasa Inggris menimpa `System.pac`/`Script.pac`/`Effect.pac`); urutan buka ada di `system.dat` kolom 73–80 [V].

## 2. Format tabel `.dat`

```
u32 jumlahKolom
u32 tipe[jumlahKolom]     ; 1 = string CP932 diakhiri 0x00, 2 = int32 little-endian
baris...                  ; berurutan sampai akhir berkas; jumlah baris tidak disimpan
```
Nomor baris dihitung dari 0 dan itulah id yang dipakai skrip [V]. `system.dat` adalah satu baris dengan 498 kolom (game pertama). Ringkasan tiap tabel, kolom, dan contoh angka: `asset-formats.md` §3.

## 3. Tabel flag persisten

Mesin menyimpan beberapa tabel "sudah dilihat/didengar" yang tidak ikut simpanan slot (disimpan terpisah di `flags.json`; game asli di `Save\Config.dat`):

| Id tabel di mesin | Setter/getter skrip | Isi | Label |
|---|---|---|---|
| `0x162` | `0x162/0x163` | latar dan CG sudah dilihat (indeks `visual.dat`) | V |
| `0x164` | `0x164/0x165` | BGM sudah didengar (indeks `bgm.dat`) | V |
| `0x168` | `0x168/0x169` | event sudah dilihat (indeks `event.dat`) | V |
| `0x160`, `0x166` | pasangan lain | lima tabel flag persisten; peran dua ini belum dipastikan | K |
| `0x4d` | `0x4c(indeks, nilai, simpan)` / `0x4d(indeks)` (edisi S) | variabel global (mis. tanggal lahir terisi) | V |

Isi `Save\Config.dat` edisi S (urut vektor; `OriginalSaveImport.parseConfig`): (0) struktur pengaturan (721 bilangan), (1) variabel global (1000), (2) BGM didengar (56), (3) latar/CG dilihat (2243 = baris `visual.dat`), (4) 48 bilangan, (5) 103, (6) 103 (warna), (7) 36 bilangan (warna teks per kelompok), (8) event dilihat (187), (9) kosong, (10) 103 [V struktur; arti vektor 4, 5, 6, 10 belum diketahui].
`Save\Script.dat`: per skrip, nama + satu byte "sudah dibaca" per pernyataan. `Save\Save%03d.dat`: lihat `save-format-s.md`.

## 4. Config edisi S ↔ Config game pertama

Edisi S memakai nomor baris `button.dat` sendiri (88…308 untuk layar Config). Agar `ConfigStore`, `InputMap`, dan `PlayerSettings` tidak perlu ditulis dua kali, tiap baris S dipetakan ke baris game pertama yang fungsinya setara (`ConfigMapS.toG1`); yang tidak punya padanan diberi id `1000 + id S`.

- Data lengkap: [`data/config-s-ke-game1.tsv`](data/config-s-ke-game1.tsv) — kolom `id_s`, `id_aplikasi`, `setara_game1`, `tab`.
- Tab Config: 0 sistem (88–166), 1 pesan (167–210 dan 261–308), 2 suara (211–221), 3 tombol (222–260) [V dari urutan layar].
- Blok yang dipetakan lurus: konfirmasi `137…159` → `96…116` (pasangan ya/tidak); tombol keyboard `222–224` → `161–163`; gamepad `226–228` → `165–167`; pintasan `230–236` → `169–175`; fungsi klik/tombol `237–260` → `176–199`; warna teks `261–304` → `200–243` [V dari urutan baris dan label].
- Nilai awal dari exe: tiap kontrol punya variabel di exe yang diisi dari kolom `system.dat` saat boot; data: [`data/config-s-nilai-awal.tsv`](data/config-s-nilai-awal.tsv) — `jenis`, `id_s_pertama`, `nilai_per_tombol` (nilai variabel bila tombol ke-i terpilih), `kolom_system_dat`. Pemetaan deskriptor ↔ variabel: `FUN_0057e2f0` dan `FUN_0057ccc0` [V exe]; kolom 137…198 lurus, kolom 199 = nama font, kolom 200…219 dan 236…241 melanjutkan [V].
- Fungsi klik/tombol (`237…260`): empat pilihan per tombol, bit nilai 1 = tutup jendela, 2 = auto, 4 = skip yang sudah dibaca, 8 = skip semua [V].

## 5. Data tata letak UI (tanpa teks game)

- [`data/button-dat-struktur.tsv`](data/button-dat-struktur.tsv): per baris `button.dat` — `x`, `y` (pusat kontrol di gambar menu), `kol2`, `gerakan_normal`, `gerakan_sorot` (nomor gerakan di `Interface.spm`; −1 = tak ada), `kol5`, dan `ada_bantuan` (apakah baris punya teks bantuan; teksnya sendiri tidak disertakan). Kelompok baris: 3–13 bar kontrol, 26 bar simpan, 27–29 bar sistem, 30–35 bar auto/skip, 36–48 tab, 50–59 suara/slideshow, 68–272 kontrol Config (game pertama) [V].
- [`data/interface-spm-struktur.tsv`](data/interface-spm-struktur.tsv): per gerakan `Interface.spm` — nomor gerakan, indeks bagian, ukuran dan nama PNG, jumlah bingkai (nama gerakan berbahasa Jepang tidak disertakan).
- Cara baca di kode: `GameAssets.buttonRows`, `GameUI.draw(motion:)`, `ConfigLayout.controls`.

## 6. Konvensi nama

- Sprite: `S<nn>_<NAMA>_<n>_<nn>A_<nn>_<nn>_<N|L|Z>` (N normal, L besar, Z zoom [D]); wajah `F_` + nama yang sama.
- Suara karakter: `s<nnn>_<skrip>_<nnnn>.ogg`; `nnn` = nomor pembicara. Suara sistem edisi S: `s<nnn>_z1_<nnnn>` (suara logo/judul, pembicara dipilih acak oleh skrip tiap peluncuran) dan `s<nnn>_z6_<MMDD>` (suara harian menurut tanggal; varian `_n` untuk tanggal khusus) [V pencocokan gelombang dengan rekaman].
- BGM: `bgm_<nn>.ogg`; `bgm_99` = lagu judul edisi S [V].
- Skrip: `act_*` (game pertama), `a1_…`, `m1_…`, `x2_0001_0` (tutorial) dan sebagainya (edisi S); `system.bin` = skrip judul/menu asli edisi S [V].

## 7. Cara membuat ulang data dan grafik

```bash
CINTAIAKUREADER_EXPORT_MAPPING=docs/data swift test --filter MappingExportTests    # tabel Config S (tanpa game)
CINTAIAKUREADER_COVERAGE_OUT=docs/coverage.json CINTAIAKUREADER_GAME_DIR=<game 1> CINTAIAKUREADER_GAME_S_DIR=<edisi S> swift test --filter CoverageReportTests
python3 scripts/make-coverage.py                                          # docs/coverage.svg dan docs/coverage.md
```
