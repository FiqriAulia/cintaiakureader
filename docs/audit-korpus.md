# Audit korpus (fase 11 butir A)

Alat: `Tests/CintaiAkuReaderPlayerTests/CorpusAuditTests.swift` (bukan uji regresi; jalan hanya bila `CINTAIAKUREADER_AUDIT=<folder>`). Menjalankan **setiap entri setiap script** secara headless (klik otomatis, pilihan pertama, menu: batal / layer pertama, efek dipercepat), batas `CINTAIAKUREADER_AUDIT_CALLS` panggilan per entri. Ringkasan mentah: `audit-korpus-ringkasan.md`.

**Cakupan:** 1.097 entri dari 27 script, batas 12.000 panggilan/entri, 1.087 dtk. [V jumlah]

| temuan | angka | arti | tindakan |
|---|---|---|---|
| berhenti `batas panggilan` | 712 entri | cerita panjang / lingkaran Tutorial (pilihan pertama selalu mengulang) — bukan galat | tidak ada |
| `quit` / `ended` | 213 / 132 | selesai normal | — |
| `stopped("return tanpa frame")` | 40 entri: `charselect` #2–5, `effect` #31–61, `system` #8–13 | **rutin yang dipanggil** (callback `0xab`, `0x16d` efek, bantu), bukan titik masuk; dijalankan sendirian `return` tanpa pemanggil | benar adanya; bukan bug |
| stall (efek tak selesai) | 0 | | — |
| fungsi tak didukung | `0x1a` 35 eksekusi (satu skrip rute, bukan pembuka) | **tanggal permainan** (lihat bawah) | **didukung**: disimpan di `PlayerEngine.gameDate` (dan simpanan); tidak digambar |
| `0x176` | didukung (dugaan) sejak pilot `act_t` | pengembalian 0/1 | selesai |
| `0x86/0x87/0x8e` | pengembalian nyata (posisi/ada layer) | `charselect` sebelumnya berhenti | selesai |
| aset hilang: `SE78.ogg`, `SE0208.ogg` | 344 + 2 | **nama tidak persis**: arsip `SE078.ogg`, `SE208.ogg` | `GameAssets.resolveSE` (angka sama, nol dinormalkan) [D: exe asli mungkin senyap] |
| aset hilang: `CI000001.png` | 14 | arsip hanya `ci000001.bmp` (hermit crab); satu-satunya rujukan = `act_e` entri 150, baris pembicara Matsukaze sesudah `CI000012.bmp` | **11 Okt: dipetakan ke `CI000012.bmp` (Matsukaze)** atas permintaan pemain (`GameAssets.imageOverrides`); sebelumnya `.png` → `.bmp` saudaranya [D] |
| aset hilang: `SE137`, `SE190`, `MOB01320037/38`, `MOB02070001`, `109.ogg`, `F_S20_AZUMI_…_N.png` | 230, 54, 24+24, 1, 1, 31 | **memang tidak ada di arsip** (SE136/138 ada, MOB…36 terakhir, dll.) | tidak ada yang bisa diputar |
| aset hilang: `Y00110001.ogg`, `Y0171000{1–4}.ogg` | 39, 36×4 | tidak ada satu pun berkas `Y*` di arsip (suara protagonis tidak disertakan) [V daftar arsip] | wajar |
| tag teks dibuang | `@s` 122.343 (ditangani), `@i` 11.015, `@k` 5.538 (ditangani), `@h` 3.282, `@H` 1.757, `@e` 905, `@a` 352, `@w` 209 | `@a/@e` (keadaan tunggu `0x10/0x20`), `@i/@w` + angka: tetap [?] | tercatat di §40 |

## `0x1a` (bulan, hari) — tanggal permainan, bukan jendela yang langsung tampil [V kode]
- `0x1a` menyimpan `DAT_006323cc` = bulan dan `DAT_006323d0` = hari, menghitung hari-dalam-pekan dengan `FUN_004542e0` (tabel panjang bulan, basis tahun `DAT_0064a934` dan kabisat `DAT_0064a938` dari `system.dat`) → `DAT_006323d4`, lalu memanggil `vtable+0x1c` objek `DAT_0064a4cc` — **slot itu fungsi kosong** (`FUN_004846f0`), jadi pemanggilan ini sendiri tidak menggambar apa pun.
- Bulan/hari **ikut disimpan di struct simpanan** (`FUN_00450a80` = `0x38`, menulis `Save\Save%03d.dat`: `local_150` = bulan, `local_14c` = hari) — kemungkinan dipakai tampilan slot simpan asli; player kita memakai format simpan sendiri dan belum memuat tanggal ini.
- `CDayWindow` (`0x1b` membuat, `0x1c` menyembunyikan): objek overlay dengan alfa `[+0xd4]` naik/turun **0x20 per frame (8 frame; langsung penuh bila skip aktif)**, posisi dari `system.dat` kolom 150/151 = **(8, 8)**, status `[+0x160]` 0 masuk → 1 tampil → 2/3 keluar; kelas ini tidak punya rutin gambar sendiri (slot gambar kosong), jadi pemilihan gambar `dayN.png` + `weekNN.png` dan susunannya ada di pengelola objek bersama yang belum dibongkar [?].
- Aset: `day1…31.png` (356×107, "1st…31st"), `week01…07.png` dan `week11…17.png` (120×100, "(Mon)…(Sun)"; varian 11–17 merah = libur [K]); `day.spm` merujuk `Day01…22.png` yang tidak ada di arsip.
- **Jendela hari tidak pernah tampil di game ini [V statis, seluruh korpus]:** hanya ada **satu** panggilan `0x1a(8, 3)` di satu skrip rute (bukan di pembuka maupun alur awal), dan **nol** panggilan `0x1b` (tampilkan), `0x1c` (sembunyikan), `0x1d`. `CDayWindow` hanya dibuat oleh `0x1b`, jadi overlay tanggal (`dayN`/`weekNN`) adalah sisa engine yang tidak dipakai judul ini. Pemindaian dinamis dari boot (120.000 panggilan, pilihan/menu pertama) tidak memanggil `0x1a` sama sekali.
- **Diimplementasikan:** `0x1a` menyimpan `[bulan, hari, hari-dalam-pekan]` (`GameCalendar`, rumus `FUN_004542e0`: basis `system.dat` kolom 63 = 3, kabisat kolom 64 = 0) di `gameDate`, ikut JSON simpanan (opsional; simpanan lama tetap termuat). Tidak ditampilkan di mana pun (menu Muat/Simpan asli menampilkan tanggal-jam nyata). Footage tidak diperlukan untuk ini.
