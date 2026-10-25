# Format script `.bin` NeXAS (Majikoi, Steam/JAST EN) — hasil fase 2

Sumber data: 27 script di `Script.pac` (hasil `CintaiAkuReaderLibrary.read`, sudah dibandingkan dengan GARbro untuk
satu sampel `act_t`, lihat `verifikasi-gharbro.md`). Build: Steam/JAST berbahasa Inggris; versi Jepang bisa berbeda.

> **Catatan fase 4b (Ghidra).** Bagian ini dan §2–§3 ditulis sebelum interpreter `Majikoi.exe` dibaca. Tiga koreksi struktural,
> semuanya dibuktikan di §11: (1) berkas bukan deretan "slot (value, tag)" mulai byte 0, melainkan `u32 jumlah` lalu instruksi
> `(opcode, operand)` mulai byte 4, sehingga **opcode instruksi k = `tag` slot k dan operandnya = `value` slot k+1**; (2) panggilan fungsi
> adalah **opcode 7** (operand = `argc<<16|func`), bukan opcode 29; opcode 29/44 adalah penanda pernyataan/baris; (3) 1.370 instruksi
> pertama adalah `LOAD` tanpa efek, bukan "tabel deklarasi fungsi". Seluruh opcode 0–59 kini terpetakan (§11.4). Hasil ekstraksi data
> (string, argumen, id aset) di bagian lama tetap benar; yang berubah hanya tafsir "opcode" dan "slot tambahan".

Legenda: **[V]** terverifikasi (konsisten lintas script, diuji di `Tests/CintaiAkuReaderTests/ScriptFileTests.swift`
atau dihitung ulang dengan skrip analisis). **[D]** dugaan, belum diuji, jangan dijadikan asumsi. **[?]** belum diketahui.

Semua bilangan little-endian. "Slot" = 8 byte = dua kata u32: `value` (kata bawah, offset +0) dan `tag` (kata atas, +4).
Notasi `v:t` di dump berarti `value:tag` (hex untuk value, desimal untuk tag).

## 1. Kontainer (tata letak file) — [V] pada 27/27 script

```
0x0000  slot[0 ... slotCount-1]          slotCount * 8 byte; slot[0] = (slotCount, 0)
S=slotCount*8
S+0     u32 0
S+4     u32 stringCount
S+8     stringCount string, masing-masing diakhiri 0x00      (string pool)
        u32 nameCount; nameCount string diakhiri 0x00         (nama di tabel ekor)
        u32 entryCount; entryCount * 68 byte                  (tabel entri)
EOF     (tepat di sini, tanpa sisa byte)
```

Contoh `act_t_チュートリアル.bin` (58.239 byte): `slotCount=6362` (0x18DA), `S=0xC6D0`, `stringCount=173` (0xAD) di `0xC6D4`,
string pool `0xC6D8..0xDF29`, `nameCount=2` (`count`, `choices`), `entryCount=16`, 16×68 = 1088 byte sampai akhir file.

- Ini menjelaskan "selisih 8 byte" di brief: `S+0..S+7` adalah pasangan `(0, stringCount)`, bukan data kode.
- String: CP932; di build EN hampir semuanya ASCII. String kosong ada (nama pembicara kosong untuk narasi). Satu string bisa
  dirujuk berkali-kali dari kode.
- `nameCount` dan nama: `act_t` = `count`, `choices`; script lain = `choices`, `i`, `nSelect`, `nTimeLimit`, `nSeq`, `Limit`, `point`,
  `rand`, `JOKERPoint`, `OpPoint`; script sistem punya belasan (`system.bin`: `nSelect`, `i`, `num`, `nAction`, `nObjectNo`, … `nFadeSpeed`).
  Kelihatan seperti nama variabel [D]; hubungan ke kode [?].

### Tabel entri (record 68 byte) — [V] bentuknya, [D] artinya

```
i32 id
i32 w[16]
```
- **[V]** Pada semua 24 script `act_*`, `eventmode`, `replaymode`, `replayseen`: `w[0..7] = -1` dan `w[8..15] = 0` di setiap record (hanya `id` yang berbeda).
- **[V]** Urutan `id` di tabel == urutan operand opcode 27 di kode (lihat §3) untuk 24 script tersebut.
- Pada `charselect.bin`, `effect.bin`, `system.bin` record-nya berisi angka kecil di `w[0..7]`, mis. `effect.bin` id 53: `6 8 1 2 4 5 -1 -1`;
  `charselect.bin` id 1: `6 7 -1 …`. **[D]** itu parameter/variabel milik entri (maks 8), indeks ke daftar nama; `-1` = tidak dipakai. Belum diuji.
- **[D]** `id` = nomor entry point (label) yang dipanggil engine/script lain. `act_t`: 29, 101..106, 108..110, 113, 120, 200, 300, 301, 400.
  Id 6001.. di `act_g` dst. mengikuti nomor rute. Belum dicocokkan dengan perilaku game.

## 2. Bagian kode: slot

### 2.1 Awal file: 1370 slot tetap — [V]
Slot `1..1369` **identik di seluruh 27 script** (hanya slot 0 yang berbeda, karena itu jumlah slot). Jadi ini tabel milik engine, bukan milik script.
Isi (dari `act_t`, offset byte): `0x08..0x30` = 400, 200, 100, 50, 20, 10; `0x40..` konstanta 0x10000/0x20000/0x40000/0x100000; lalu deret
1,2,4,…,0x2000 / 1..0x400 / 1..0x10 (tampak seperti definisi flag bit); lalu 99999, -99999, -100, 150; lalu bilangan berurutan
(`1,2,-1,3,4,5,-1,6,…`) yang bergantian dengan nilai bawaan 100/99999/8/50.
Seluruhnya `tag = 0`; di ujungnya ada penghitung naik `0x15e..0x16e+` bergantian dengan rangkaian `0x1869f` (=99999).
**[D]** ini tabel deklarasi fungsi bawaan engine (nomor fungsi + nilai default argumen, 99999 = "tidak diisi"). **[DIKOREKSI 4b, §11.3]** Bukan tabel: itu 1.370–1.372 instruksi `LOAD imm` berurutan (opcode 0, tanpa efek; hasil kompilasi konstanta), diakhiri `STMT 0`.
Alasannya: indeks fungsi di operand CALL (§3) sebagian besar jatuh di 0x120..0x180, rentang yang sama dengan penghitung itu.
Tidak ada nama fungsi di data; cara membacanya penuh [?].

### 2.2 Wilayah instruksi: dari slot 1370 sampai akhir — [V] bentuk, [D] arti
Instruksi = satu slot: `tag` = opcode, `value` = operand (bukan variabel-lebar; satu slot = satu instruksi). Slot terakhir selalu opcode 28 [V, 27/27].
Frekuensi opcode (gabungan 27 script, slot ≥ 1370):

| opcode | jumlah | catatan |
|---|---|---|
| 0 | 1.170.392 | operand sering 0/1; muncul berselang-seling dengan opcode 5 |
| 5 | 1.156.568 | operand: 99999 (sangat sering), 100, 0, bilangan kecil |
| 29 | 452.515 | (1) CALL: `(argc<<16 \| func):29` tepat sesudah opcode 7 (224.099 kali); (2) lainnya: penghitung urutan, lihat §3.3 (koreksi) |
| 7 | 224.863 | selalu tepat sebelum CALL; **jumlahnya == jumlah opcode 44 di setiap script (27/27)** [V] |
| 44 | 224.863 | penghitung urutan (0,2,4,… per pernyataan), lihat §3.3 (koreksi); sekali dipakai sebagai flag argumen |
| 4 / 6 | 10.928 / 10.928 | jumlah opcode 4 == jumlah opcode 6 di setiap script (27/27) [V]; artinya [?] |
| 17 | 8.638 | |
| 43 | 3.749 | |
| 3 | 3.595 | operand 65535 sering |
| 25 | 1.343 | |
| 27 / 28 | 1.097 / 1.098 | penanda awal / akhir entri, §3 |
| lainnya | kecil | 1, 2, 8–16, 21–24, 26, 30–34, 36–42, 57–59 |

## 3. Struktur yang terverifikasi di dalam kode

### 3.1 Batas entri: opcode 27 dan 28 — [V]
- Opcode 27 = awal entri, operand = `id`. Urutan dan nilainya sama dengan tabel entri (24/24 script yang record-nya bentuk standar; total 1.097 penanda di 27 file).
- Bentuk umum: `END(28)  0:0  ENTRY(27, id)  (id):29  ...` — `ENTRY` didahului `0:0` dan `END`, dan diikuti slot `(id, 29)` yang mengulang id
  (1.030/1.097 dan 1.063/1.097 kasus; sisanya entri pertama dan beberapa variasi, belum dirinci).
- Operand opcode 28: `0xFFFF`, atau bilangan kecil yang naik (mis. 103, 125, 151, 173, 207, … di `act_t`). Artinya [?].
- Contoh `act_t`: entri 29 dimulai di slot 1379 (offset `0x2B18`), `END` di slot 2072 (offset `0x40C0`); entri 101 dimulai di slot 2074 (`0x40D0`).
- Wilayah antara slot 1370 dan entri pertama (di `act_t`: slot 1370..1378) berisi opcode 29 dengan operand kecil (0,1,2,3..) dan 0: dugaan inisialisasi global [?].

### 3.2 Panggilan fungsi — [V] polanya, [D] kata "CALL" — **[DIKOREKSI 4b: CALL = opcode 7, lihat §11.6]**
```
[ (v):5  (k):0 ] * argc        ; argumen: slot opcode 5 (dengan slot opcode 0 berselang)
0:7                            ; penanda
(argc << 16 | func):29         ; operand >= 0x10000 (kecuali argc=0)
```
- Jumlah slot opcode 5 sebelum `0:7` sama dengan `argc = operand >> 16`: 303/304 di `act_t`, 6160/6160 di `act_g`, 27353/27356 di `act_a_op` (selisih 1 di tempat pembatas hitungnya salah, bukan di data).
- `func = operand & 0xFFFF`. Fungsi tersering: `0x159` (85× di act_t, 2548× di act_g, argc 4), `0x120` (argc 9), `0x16c` (argc 9), `0x127`, `0x122`, `0x180` (argc 7), `0x157`, `0xae`.
- Nama dan arti tiap `func` [?]. Nilai argumen berupa 99999 = "tidak diisi" [D] (selaras dengan tabel §2.1).
- Contoh: `act_t` slot 2060..2068 (offset `0x4060`): 9× `(1869f:5, 0:0)`, `0:7`, `9016c:29` → func 0x16c dengan 9 argumen.

### 3.3 Rujukan string — **DIKOREKSI di fase 2c** [V]
**Retraksi.** Fase 2 dan 2b menyimpulkan bahwa opcode 29 dan 44 dengan operand `< stringCount` adalah indeks string pool (cakupan 98–99,7%, pasangan `(k):29 (k+1):44`
pada 98% kasus). **Itu keliru.** Rujukan string yang sebenarnya adalah **argumen panggilan berflag 1** (§8.1): setiap string pool dirujuk **tepat satu kali** oleh sebuah
argumen panggilan (196.774 dari 196.774 string, 27 script, tanpa pengecualian), dan urutan pool == urutan rujukan itu di kode (0 pelanggaran dari 196.748 pasang).
Operand kecil opcode 29/44 adalah **penghitung urutan**: di `act_g` opcode 44 bernilai `0,2,4,6,…` (selisih 2 pada 6.160 dari 6.165 langkah) dan opcode 29 `1,3,5,7,…`; di `act_t` opcode 44
terus naik genap melewati `stringCount` (`174, 176, …`). Nilainya hanya kebetulan sama dengan indeks string selama setiap pernyataan memakai tepat dua string (dua penghitung per pesan),
sehingga "cakupan" tinggi itu artefak. Uji yang membongkarnya: operand 29 hanya sama dengan indeks teks sebuah pesan pada ~45% kasus, dan bila sama jaraknya > 200 slot dari panggilan pesannya.
Arti penghitung [?] (dugaan: nomor pernyataan/baris untuk simpan-muat atau lewati). Dumper tidak lagi memberi anotasi `STR?` pada opcode 29/44.

Tag inline dalam teks (string, bukan kode): `@v<token>` suara, `@n` baris baru [V]; `@s`, `@h`, `@k`, `@w`, `@a`, `@e`, `@i` belum dipetakan (§7.3).

## 4. Yang BELUM diketahui (jangan diasumsikan)
1. ~~Arti opcode 0, 1–26, 30–43, 57–59~~ — **terjawab di fase 4b (§11.4)**.
2. Nama dan arti fungsi `func` (0x159 dkk.) — tidak ada tabel nama di file; kemungkinan hanya di exe (`Majikoi.exe`).
3. Cara pilihan (`choices`) dikodekan: nama variabel `choices` ada di tabel nama; string pilihan (mis. `act_a_op` string 1 ` Skip the prologue?`) dirujuk dengan opcode 29 di awal kode, tetapi struktur menu/jawaban belum dipetakan.
4. Lompatan antar-script dan antar-entri: **ditemukan di fase 2c** (§8: `0x16a` gotoScript, `0x16c` callEntry, `0x16d` callEffect). Yang belum diketahui: kondisi/percabangan setelah pilihan, dan beda `0x16b`/`0x16c`/`0x16e`.
5. ~~Flag dan variabel~~ — **terjawab di fase 4b (§11.7)**: `names[i]` = nama variabel ke-i; operand STOREVAR/VAR++ = indeks.
6. ~~Artinya opcode 4 vs 6 dan 7 vs 44~~ — **terjawab (§11.4)**: PUSHREG/POPREG berpasangan; CALL dan SETLINE keluar sepasang per panggilan.

## 5. Alat
- `cintaiakureader-cli dump <folder|file.pac> <script.bin> [dari-slot] [jumlah-slot]` — cetak header, lalu satu baris per slot dengan anotasi `ENTRY`/`END_ENTRY`/`CALL?`/`STR?`.
  Anotasi dengan `?` adalah dugaan.
- `ScriptFile(data:)` dan `ScriptDumper` di `CintaiAkuReader`; test di `ScriptFileTests.swift` (8 tes, memeriksa klaim [V] di §1–§3).
- `cintaiakureader-cli text <folder|pac> <script.bin>` dan `ScriptTextReader.read(_:)` — pembaca teks linear (§7); `cintaiakureader-cli textstats` — statistik klasifikasi string.
- `cintaiakureader-cli funcs` / `funcpairs` / `assetcheck`, `ScriptFile.calls()`, `ScriptFunctions` (nama kandidat), `FunctionTable` — fase 2c (§8). `dump` menampilkan `nama?[keyakinan](argumen)` di samping `CALL?`.

## 6. Langkah lanjut yang disarankan
- Ghidra pada `Majikoi.exe` (1,5 MB, ada di folder game) untuk tabel fungsi bawaan dan dispatcher opcode — satu-satunya sumber nama `func`.
- Cari dokumentasi komunitas format script NeXAS (belum dicari).
- Sementara itu bisa dibangun **pembaca teks linear** tanpa mengerti semua opcode: ambil string pool + urutan rujukan 29/44, dengan risiko salah memisah pembicara/teks.

## 7. Fase 2b — rujukan komunitas dan pembaca teks linear

### 7.1 Apa yang dilakukan tool komunitas (dibaca dari source, bukan disalin)
- **`OkiYuu/MajiKoi-A-Script-Tool`** (Python 2.7, Majikoi A). **Tidak mem-parse opcode sama sekali.** Ia mencari byte `\x00\x00\x00NAME`,
  mundur ke dua run `\x00\x00\x00` sebelumnya, lalu mengambil byte di antaranya sebagai "badan teks", memecahnya di `\x00`, dan menulis tiap
  potongan sebagai satu baris `script.txt`. Packing menyambung ulang `head.bin + teks baru + tail.bin` (tanpa memperbarui offset karena tidak ada).
  Pembicara/narasi/pilihan **tidak dibedakan**; hanya tanda kutip `「」` dan kurung `（）` (SJIS `0x8175/0x8176`, `0x8169/0x816A`) dipakai untuk word-wrap.
  Satu-satunya fakta format yang bisa dipakai: string pool Majikoi A juga berupa teks NUL-terpisah dengan `@n` sebagai baris baru.
  Contoh `IN/m1_1007_0.bin` di repo **bukan script cerita** dan tata letaknya berbeda dari script kita (w0=168, jumlah string 122.661 di `0x540`, marker `NAME`,
  isi berupa string debug `str : bank(819) blockNo.35`); tidak bisa dipakai sebagai pembanding langsung. Tidak ada marker `NAME` di 27 script kita [V].
- **`SakuraSymphonyReTranslation/DC3PS-NeXAS-Script-Tool`** (Python 3, Da Capo III Plus Story, Switch). Format beda: header `VER-1.00`, daftar int, blok
  "init code", `code_count` pasangan u32 `(opcode, operand)` (opcode di kata pertama), lalu string UTF-8 berprefiks panjang. Ia memakai **satu pola kode** untuk
  pembicara: `(0,nama) (5,1) (0,pesan)` — dua rujukan string dengan opcode 0 yang dipisah satu instruksi `(5,1)`. Sisanya heuristik pada ISI string:
  buang aset (ekstensi file, `se\d+`/`bgm\d+`, kata kunci sistem seperti `System`, `ReplayMode`), anggap `@v...` sebagai tag suara, `「`/`『`/spasi penuh sebagai
  pembuka dialog/narasi, dan lacak "pembicara aktif" untuk kalimat yang disambung `@k`. Tag inline yang dikenalnya: `@v` suara, `@r..@..@` ruby, `@h` wajah/sprite, `@t` waktu, `@k`, `@g`, `@d`.
  Tool itu juga mengakui banyak kasus yang tidak bisa diputuskan dari kode dan memakai heuristik teks.

### 7.2 Uji hipotesis pemisah `(operand 1, opcode 5)` pada script kita — **GAGAL** [V]
Ukuran pada 21 script `act_*` (slot ≥ 1370):
- Slot `1:5` ada 33.517 kali di `act_*` (35.817 di semua script), sedangkan string suara+narasi ada 85.540 (56.203 suara + 29.337 narasi): jumlahnya tidak sama dan slot itu tidak selalu berada di antara rujukan string, jadi bukan pemisah dialog.
- Pola `(x:0)(1:5)(y:0)` dengan `x`, `y` indeks string valid ≠ 0: **1 kali** di seluruh 21 script. (Dengan `x=y=0` yang dihitung, pola itu "ditemukan" 28.437 kali, tetapi itu hanya
  nol, bukan rujukan string — hasil semu.)
- Pola literal DC3PS `(0,nama)(5,1)(0,pesan)` dalam urutan kata aslinya (`lo=0, hi=nama`): 0 kali.
- Dua penghitung yang bersebelahan di kode (`(k):29` lalu `(k+1):44`, 88.538 pasang di `act_*`) **tidak punya slot apa pun di antaranya** (catatan fase 2c: itu penghitung, bukan rujukan string).
- Opcode 29 dan 44 **tidak membedakan nama dan teks** (karena sebenarnya penghitung, §3.3): distribusi isi string yang kebetulan sama dengan operandnya hampir identik (nama-like 39%/38%, voice 30%/32%, narasi 16%/16%, kosong 8%/8%, id aset 4%/4%).
  Pasangan `(k, k+1)` muncul dengan kedua orientasi: nama→suara 31%, suara→nama 24%, narasi→nama 11%, nama→narasi 8%, kosong→narasi 8%, dst.
  Itu menjelaskan temuan fase 2 (separuh opcode 44 berisi nama): 29 dan 44 sekadar dua jalur rujukan string yang berselang-seling di sepanjang aliran string, dan pembicara/teks berpasangan di pool, bukan di opcode.
- Kesimpulan: untuk build ini peran string **tidak** dikodekan di opcode rujukannya (setidaknya tidak lewat 29/44). Pembedaan nama/teks harus datang dari isi string dan urutan pool (§7.3).

### 7.3 Urutan pool dan klasifikasi isi string
- **[V, DIKOREKSI]** Urutan string pool = urutan rujukan oleh argumen panggilan berflag 1 (§8.1): **100%** (0 pelanggaran dari 196.748 pasang, 27 script). Versi lama (opcode 29/44, ≥ 99,9%) dicabut, lihat §3.3. Angka lama: (`act_c`: 22.127/22.127, `act_g`: 5.167/5.167, `act_a_op`: 21.699/21.704).
  (Angka lama dari operand 29/44: `act_c` 22.127/22.127, `act_g` 5.167/5.167, `act_t` 144/151 — dicabut karena operand itu penghitung.)
- **[V]** Tag suara `@v<token>`: token = huruf/angka/`_` sampai spasi atau `@` berikutnya. Bentuk yang ada: `@vT00440001` (huruf skrip + 4 digit karakter + 4 digit nomor), `@v00250001` (8 digit),
  `@vMOB01320002`, `@vB00011164@a ...` (token langsung diikuti tag lain). 4 digit karakter ⇒ nama pembicara: 52.457 dari 52.723 baris suara (99,5%) di `act_*` jatuh ke nama modal yang sama untuk id karakter yang sama.
- Tag inline lain yang terlihat di 21 script `act_*` + `replayseen` (jumlah kemunculan `@x`): `@v` 59.827, `@n` 34.873 (baris baru [V]), `@s<digit>` 3.275, `@k` 134, `@h<NAMA_SPRITE>` 72, `@H` 68, `@a` 49, `@e` 11, `@i<digit>` 2, `@w<digit>` 2.
  Artinya selain `@v`/`@n`: **[?]**. Hanya kesamaan nama: `@hS25_TETSU_0_00A_05_00_N` mirip nama sprite di `Stand.pac` (`S29_RYU_1_00A_00_00_N.spm`) [D]; `@k` kerap di akhir kalimat (mungkin tunggu tombol) [D]; `@w0500` [D: tunggu].
- Klasifikasi isi (`ScriptTextReader.classify`, semuanya [D] kecuali bahwa polanya konsisten):
  `voiced` = diawali `@v`; `narration` = diawali spasi (narasi/pikiran tanpa suara); `taggedText` = diawali tag lain; `empty`;
  `assetFile` = berakhiran ekstensi file (`Effect.bin`, `System.bin`, `CI000012.bmp`, `MOB001.png`, `SelectMenuTimeLimit.spm`); `assetID` = `SE\d+`/`BGM\d+`; `plain` = sisanya.
- Hasil per script (`cintaiakureader-cli textstats`), persen dari seluruh string pool: voiced 22–34% di script cerita (`act_r` 44%, `act_t` 49%, `act_s`/`act_u` ≈ 0%), narasi 13–27% (`act_s` 54%, `act_u` 41%), kosong 6–14%, assetFile 0,3–2% (`act_r` 10%, `act_u` 7,5%), assetID 0,5–5,5% (`act_u` 8,9%), taggedText ≤ 0,3%, plain 30–50%.
  `plain` = nama pembicara (±separuh) + label pilihan dan lainnya.
- Yang tidak masuk pola (dicatat di `cintaiakureader-cli text`, jenis `~plain`): **label pilihan** — rangkaian string polos berurutan tanpa teks sesudahnya, mis. `act_a_op` [2] `Yes`, [3] `No`;
  (contoh dua deretan label pilihan di `act_a_op` dan `act_b` tidak dikutip di sini; lihat `cintaiakureader-cli text`).
  Pilihan terkodekan di pool sebagai string polos berurutan (tanpa pembicara) [V sebagai pola data]; cara kode memilih/melompat [?].

### 7.4 Pembaca teks linear — `ScriptTextReader.read(_:)`
**Diperbarui di fase 2c:** peran string kini ditentukan oleh STRUKTUR KODE, bukan isi string (§8.4). Versi fase 2b (heuristik isi) menghasilkan pasangan yang identik pada semua 93.400 pesan,
tetapi melewatkan 6 pesan yang isinya tak dikenali (`act_d`: satu narasi yang diawali `--`; 5 narasi Jepang di `effect.bin` tanpa spasi depan).
1. Teks = argumen `a3` panggilan `0x159` dan nama pembicara = `a2` (string kosong ⇒ tanpa pembicara); `a0` panggilan `0x15a` = teks tanpa pembicara.
2. Item dikeluarkan menurut urutan string pool (== urutan rujukan di kode). String lain menjadi `.other(index, kind, text)`: id aset, label pilihan (`0xa8`), judul, dll.
   Setiap indeks pool muncul tepat sekali (sebagai teks, nama pembicara, atau `.other`).
3. `voice` = token `@v...` tanpa `@v`; `text` = teks tanpa token suara dengan `@n` → baris baru, tag lain dibiarkan; `rawText` = string asli;
   `entryId` = id entri (tabel entri) tempat string dirujuk; `kind` dari isi string (`narration` bila tak dikenali).
Contoh format keluaran: `[1] <pembicara> | <token suara> | <teks>`; narasi tak bersuara: `[n] <pembicara/kosong> | - | <teks diawali spasi>`.
Batasan: urutan pool adalah urutan di kode, belum tentu urutan pemutaran (lompatan dan percabangan belum dipahami, §8.6).

### 7.5 Pengujian (`ScriptTextReaderTests.swift`, 7 tes)
- Setiap indeks pool muncul tepat sekali dan berurutan di semua 27 script.
- Baris = tepat argumen `a3` dari `0x159` (+ `a0` dari `0x15a`), `rawText` identik dengan pool; jumlah pesan 93.400. Pembaca dan struktur panggilan memberi pasangan nama/teks yang sama (`ScriptCallsTests`).
- `act_t`: 85 baris; baris 0..2 dan baris dengan `@n` dicocokkan dengan pembacaan manual pool; item terakhir = `System.bin` (aset).
- Id karakter di tag suara ⇒ pembicara tunggal pada ≥ 99% baris (validasi independen).
- Urutan pool == urutan rujukan di kode (tanpa pelanggaran, 27 script).
- Narasi yang lolos dari heuristik isi (diawali `--`) kini menjadi baris.

## 8. Fase 2c — inferensi arti fungsi dari data script

Semua nama di bagian ini adalah **nama kandidat** hasil inferensi dari data (bukan nama asli engine). Label keyakinan:
**terverifikasi** = tipe argumen cocok dengan aset/entri nyata di semua script (efek fungsi tetap berupa nama kandidat);
**dugaan-kuat** = pola data sangat konsisten tetapi belum dicocokkan dengan aset atau perilaku game; **dugaan** = konsisten, bukti tipis; **belum diketahui**.
Tabel dibuat ulang dengan `cintaiakureader-cli funcs <folder|Script.pac>`, `funcpairs`, dan `assetcheck <folder game>`; pemeriksaan yang ditandai (T) diuji di `ScriptCallsTests.swift` (11 tes; total 32 tes lolos).

### 8.1 Bentuk panggilan dan argumen — [V]
```
[ (v0):5  (f0):0 ]  [ (v1):5  (f1):0 ] ... [ (vN):5  (fN):7 ]  (argc<<16 | func):29
```
- Tiap argumen = satu slot opcode 5 (`value`) diikuti slot `flag`: opcode 0 untuk argumen biasa, opcode 7 untuk argumen terakhir (jadi opcode 7 = flag argumen terakhir, atau penanda tepat sebelum CALL bila `argc` = 0; 224.863 opcode 7 vs 224.099 panggilan, selisih 764 belum dijelaskan). Slot tambahan setelah flag
  (`4,0,6,17`, `43`, `8`, …; 494+94+27 di `act_g`) menempel pada argumen itu: kemungkinan ekspresi/variabel [?].
- **`flag == 1` ⇔ `value` adalah indeks string pool** (196.773 argumen; 100% `value < stringCount`); `flag == 0` ⇔ bilangan bulat (958.701 argumen); `99999` (0x1869F) = "tidak diisi" [D].
  Satu kasus langka memakai `(1:44)` sebagai flag (`charselect.bin`, `0x45`).
- 224.099 panggilan, **145 fungsi berbeda, setiap fungsi punya `argc` tetap** (T). Opcode 29/44 non-panggilan = penghitung (§3.3).
- **Setiap string pool dirujuk tepat satu kali** oleh sebuah argumen flag 1 (T), dan **urutan pool == urutan rujukan di kode** tanpa pelanggaran (T). Jadi urutan baca script = urutan panggilan.

### 8.2 Pencocokan dengan aset dan entri nyata (`cintaiakureader-cli assetcheck`)
| pemeriksaan | cocok / total | % | contoh gagal |
|---|---|---|---|
| 0x159 a2 string tepat sebelum a3 (nama = teks-1) | 93400/93400 | 100.00 |  |
| 0x159 a3 adalah string teks (suara/narasi/tag) | 93394/93400 | 99.99 | ["effect.bin", "effect.bin", "effect.bin", "effect.bin", "effect.bin"] |
| 0x159 token suara = nama file di Voice*.pac | 59819/59827 | 99.99 | ["Y00110001", "Y01710001", "Y01710002", "Y01710003", "Y01710004"] |
| 0x16a a0 adalah script di Script.pac | 377/378 | 99.74 | ["ACT_S_スタッフルーム.src"] |
| 0x16a a1 adalah id entri script tujuan | 377/377 | 100.00 |  |
| 0x16b a0 adalah id entri di script yang sama | 156/156 | 100.00 |  |
| 0x16c a0 adalah id entri di script yang sama | 991/992 | 99.90 | ["act_b_百代シナリオ.bin:10"] |
| 0x16d a0 selalu Effect.bin | 1425/1425 | 100.00 |  |
| 0x16d a1 adalah id entri effect.bin | 1425/1425 | 100.00 |  |
| 0x16e a0 adalah id entri di script yang sama | 62/62 | 100.00 |  |
| 0x174 a0 id SE ada di Se.pac | 6186/6282 | 98.47 | ["select_momo_01", "select_momo_02", "select_momo_03", "select_momo_04", "select_momo_01"] |
| 0x175 a1 id SE ada di Se.pac | 669/673 | 99.41 | ["SE137", "SE137", "SE0208", "SE137"] |
| 0x180 a0 < jumlah file Bgm.pac | 2547/2547 | 100.00 |  |
| 0x44 a1 file ada di salah satu .pac | 369/370 | 99.73 | ["CI000001.png"] |
| 0x45 a1 file ada di salah satu .pac | 216/217 | 99.54 | ["Character Select May 8th"] |
| 0xe a0 file ada di folder Movie/ | 7/7 | 100.00 |  |

Catatan: id SE yang gagal di `0x174` (`select_momo_01`, `action_*`, dst.) ternyata ada di `System.pac` (75 buah); gabungan `Se.pac`+`System.pac` mencocokkan 6.930 dari 6.955 id (99,6%). Yang benar-benar tidak ada:
`SE78` (12×; kemungkinan salah ketik `SE078`), `SE137` (9×), `SE190` (2×), `SE0208`, `109`. Token suara tak ditemukan: 8 dari 59.827 (`Y00110001`, `Y01710001`–`Y01710004`, `MOB0207…`).
`0x159` dengan `a3` bukan teks: 6 panggilan di `effect.bin`.

### 8.3 Tabel fungsi (≥ 100 panggilan; urut frekuensi)
| func | panggilan | script | argc | nama kandidat | keyakinan | argumen (ringkas: `=v` konstan, `{v×n}` himpunan kecil, `i(Nd;top)` N nilai berbeda, `S[jenis]` string, `_`=99999) |
|---|---|---|---|---|---|---|
| `0x159` | 93400 | 23 | 4 | message | terverifikasi | a0: int(470d; top 476,0) · a1: int(5314d; top -1,-2) · a2: S[plain 82%,empty 17%] · a3: S[voiced 64%,narration 35%] |
| `0x120` | 47275 | 20 | 9 | showSprite | dugaan-kuat | a0: int(30d; top 57,54) · a1: int(5788d; top 14444,12659) · a2: int(7d; top 0,2) · a3: int(10d; top 20,0) · a4: int(6d; top 0,1) · a5: int(7d; top 0,65536) · a6: {100×47182 30×92 40×1} · a7: =100 · a8: =100 |
| `0x127` | 12821 | 20 | 6 | moveLayer | dugaan | a0: int(28d; top 57,53) · a1: int(7d; top 0,10) · a2: int(87d; top 0,100) · a3: int(48d; top 0,8) · a4: {1×8887 0×3924 2×8 3×2} · a5: {0×12790 1×31} |
| `0x122` | 11081 | 21 | 4 | hideSprite | dugaan | a0: int(23d; top -1,57) · a1: int(7d; top 0,2) · a2: int(7d; top 20,0) · a3: {0×10276 1×805} |
| `0xae` | 7213 | 25 | 5 | setBackground | dugaan-kuat | a0: int(928d; top 715,892) · a1: int(8d; top 0,2) · a2: int(6d; top 100,30) · a3: =100 · a4: =100 |
| `0x174` | 6282 | 22 | 5 | playSE | terverifikasi | a0: S[assetID 98%,plain 1%] · a1: {100×6205 0×76 30×1} · a2: =0 · a3: {100×6281 50×1} · a4: =0 |
| `0x123` | 5967 | 19 | 4 | — | belum-diketahui | a0: int(30d; top 57,30) · a1: int(30d; top 30,57) · a2: int(7d; top 50,20) · a3: {0×4860 1×1103 3×2 2×2} |
| `0x157` | 5587 | 23 | 2 | messageWindowBegin | dugaan-kuat | a0: {0×4983 1×604} · a1: =0 |
| `0x158` | 5288 | 23 | 1 | messageWindowEnd | dugaan-kuat | a0: =0 |
| `0x13c` | 2670 | 19 | 2 | — | belum-diketahui | a0: int(24d; top 57,53) · a1: {0×2633 1×37} |
| `0x180` | 2547 | 24 | 7 | playBGM | dugaan-kuat | a0: int(57d; top 5,1) · a1: int(5d; top 200,50) · a2: {100×2546 30×1} · a3: =0 · a4: =0 · a5: =100 · a6: =0 |
| `0x182` | 2303 | 25 | 2 | stopBGM | dugaan-kuat | a0: int(6d; top 100,200) · a1: {0×2301 1×2} |
| `0xf` | 1829 | 25 | 2 | wait | dugaan | a0: int(35d; top 1,300) · a1: =0 |
| `0x16d` | 1425 | 20 | 10 | callEffect | terverifikasi | a0: S[assetFile 100%] · a1: int(27d; top 31,38) · a2: int(18d; top 101,0) · a3: int(35d; top _,1) · a4: int(18d; top _,57) · a5: {_×1234 0×183 150×5 -100×3} · a6: int(22d; top _,100) · a7: int(24d; top _,0) · a8: =_ · a9: =_ |
| `0xc0` | 1264 | 22 | 2 | transitionAfterBackground | dugaan | a0: int(7d; top 50,20) · a1: {0×1263 1×1} |
| `0x131` | 1187 | 20 | 7 | — | belum-diketahui | a0: int(24d; top 57,54) · a1: int(7d; top 50,0) · a2: int(5d; top 1,16) · a3: int(13d; top 8,4) · a4: int(11d; top 1,0) · a5: {0×1175 1×8 2×2 20×2} · a6: {0×1174 1×13} |
| `0x84` | 1155 | 2 | 3 | — | belum-diketahui | a0: {100×681 200×393 0×81} · a1: int(71d; top 2,1) · a2: {-1×1152 0×3} |
| `0x16c` | 992 | 18 | 9 | callEntry | terverifikasi | a0: int(305d; top 110,200) · a1: =_ · a2: =_ · a3: =_ · a4: =_ · a5: =_ · a6: =_ · a7: =_ · a8: =_ |
| `0xd6` | 882 | 17 | 3 | — | belum-diketahui | a0: {50×745 20×80 10×42 100×15} · a1: int(8d; top 5,3) · a2: =0 |
| `0xe3` | 792 | 21 | 3 | — | belum-diketahui | a0: int(5d; top 100,50) · a1: int(15d; top 0,3) · a2: =0 |
| `0xe2` | 771 | 21 | 3 | — | belum-diketahui | a0: int(7d; top 100,50) · a1: int(15d; top 0,3) · a2: =0 |
| `0x64` | 700 | 19 | 6 | — | belum-diketahui | a0: int(16d; top 100,0) · a1: int(7d; top 50,20) · a2: {3×690 2×6 4×4} · a3: int(8d; top 100,0) · a4: {0×673 1×27} · a5: {0×698 1×2} |
| `0x175` | 673 | 19 | 6 | playSE(channel) | terverifikasi | a0: int(10d; top 0,1) · a1: S[assetID 100%] · a2: int(18d; top 100,50) · a3: =0 · a4: int(15d; top 100,200) · a5: int(5d; top 1,0) |
| `0x121` | 670 | 17 | 12 | — | belum-diketahui | a0: int(23d; top 57,53) · a1: int(511d; top 14214,4633) · a2: int(19d; top 0,-50) · a3: int(18d; top 100,150) · a4: {100×668 150×1 75×1} · a5: int(8d; top 0,4) · a6: {20×650 100×11 0×7 1×2} · a7: {0×504 1×166} · a8: {0×651 1×10 65536×9} · a9: {100×660 30×10} · a10: =100 · a11: =100 |
| `0xe0` | 648 | 20 | 2 | — | belum-diketahui | a0: int(6d; top 50,100) · a1: =0 |
| `0x17b` | 617 | 20 | 1 | — | belum-diketahui | a0: {-1×602 0×12 1×2 2×1} |
| `0xf5` | 557 | 15 | 5 | — | belum-diketahui | a0: int(5d; top 50,100) · a1: int(5d; top 1,16) · a2: int(14d; top 8,10) · a3: int(6d; top 1,10) · a4: =0 |
| `0x4e` | 509 | 22 | 2 | — | belum-diketahui | a0: int(8d; top -1,100) · a1: {0×499 1×10} |
| `0x4f` | 467 | 17 | 6 | — | belum-diketahui | a0: int(13d; top 100,0) · a1: int(10d; top 50,100) · a2: int(52d; top 250,0) · a3: int(46d; top 175,0) · a4: {0×425 1×42} · a5: {0×461 1×6} |
| `0xa8` | 452 | 12 | 3 | addChoice | dugaan-kuat | a0: int(9d; top 0,1) · a1: S[plain 95%,narration 4%] · a2: =0 |
| `0x177` | 441 | 17 | 3 | — | belum-diketahui | a0: int(11d; top 0,1) · a1: int(7d; top 100,0) · a2: =0 |
| `0x13a` | 397 | 8 | 6 | — | belum-diketahui | a0: int(13d; top 54,53) · a1: {20×230 50×161 0×3 100×3} · a2: {3×390 6×7} · a3: {0×394 30×3} · a4: {1×387 0×10} · a5: {0×391 1×6} |
| `0x126` | 384 | 3 | 2 | — | belum-diketahui | a0: int(13d; top 54,53) · a1: =1 |
| `0x16a` | 378 | 25 | 10 | gotoScript | terverifikasi | a0: S[assetFile 99%,plain 0%] · a1: int(82d; top 15,0) · a2: =_ · a3: =_ · a4: =_ · a5: =_ · a6: =_ · a7: =_ · a8: =_ · a9: =_ |
| `0x44` | 370 | 18 | 9 | showImageFile | terverifikasi | a0: int(13d; top 100,101) · a1: S[assetFile 100%] · a2: int(33d; top 0,250) · a3: int(37d; top 0,300) · a4: {1×276 0×94} · a5: {0×368 1×2} · a6: =100 · a7: =100 · a8: =100 |
| `0xe1` | 308 | 19 | 2 | — | belum-diketahui | a0: int(7d; top 50,100) · a1: =0 |
| `0xeb` | 241 | 15 | 4 | — | belum-diketahui | a0: {100×209 50×21 20×8 200×3} · a1: {5×233 10×6 9×2} · a2: {5×233 10×6 9×2} · a3: =0 |
| `0x15e` | 232 | 7 | 2 | — | belum-diketahui | a0: int(23d; top 4,8) · a1: int(15d; top 0,4) |
| `0x45` | 217 | 7 | 6 | showAnimationFile | terverifikasi | a0: S 0%[assetFile 100%] + int(7d; top 0,100) · a1: S 99%[assetFile 100%] + =3 · a2: int(32d; top 0,1) · a3: int(5d; top 0,400) · a4: int(7d; top 0,55) · a5: {1×119 0×71 1024×27} |
| `0xe5` | 208 | 19 | 3 | — | belum-diketahui | a0: int(5d; top 100,200) · a1: {3×202 10×5 15×1} · a2: =0 |
| `0x12e` | 207 | 12 | 6 | — | belum-diketahui | a0: int(15d; top 57,54) · a1: int(5d; top 20,50) · a2: int(10d; top 180,360) · a3: {0×206 45×1} · a4: {0×205 1×2} · a5: =0 |
| `0x12b` | 198 | 9 | 5 | — | belum-diketahui | a0: int(21d; top 57,30) · a1: int(6d; top 50,20) · a2: int(14d; top 0,30) · a3: {0×192 1×4 20×2} · a4: {0×193 1×5} |
| `0xe4` | 193 | 16 | 3 | — | belum-diketahui | a0: int(5d; top 100,50) · a1: int(6d; top 3,10) · a2: =0 |
| `0x168` | 156 | 7 | 3 | — | belum-diketahui | a0: int(156d; top 7,149) · a1: =1 · a2: =1 |
| `0x16b` | 156 | 1 | 9 | callEntry(16b) | terverifikasi | a0: int(156d; top 7,149) · a1: =_ · a2: =_ · a3: =_ · a4: =_ · a5: =_ · a6: =_ · a7: =_ · a8: =_ |
| `0x18e` | 152 | 15 | 0 | — | belum-diketahui |  |
| `0x15a` | 140 | 12 | 1 | textOnly | dugaan | a0: S[taggedText 50%,narration 45%] |
| `0x6f` | 127 | 11 | 2 | — | belum-diketahui | a0: {100×110 0×13 101×3 102×1} · a1: =0 |
| `0xf0` | 120 | 20 | 0 | — | belum-diketahui |  |
| `0xa` | 107 | 2 | 1 | — | belum-diketahui | a0: =1 |

Semua 145 fungsi: jalankan `cintaiakureader-cli funcs`. 95 fungsi dengan < 100 panggilan tidak dimasukkan; seluruhnya belum diketahui kecuali yang tercantum di §8.4.

### 8.4 Bukti per kandidat
**Pesan — `0x159 message(speakerId, spriteId, name$, text$)` — terverifikasi.** 93.400 panggilan di 23 script: `a2` selalu string `plain` (76.589) atau kosong (16.811), `a3` selalu string teks, dan `a2` = `a3 − 1` pada 100%.
Urutan `a3` di kode naik ketat (T). 93.394 dari 93.554 string teks dipakai sebagai `a3` (sisanya 134 oleh `0x15a`). Token suara di `a3` = nama berkas di `Voice*.pac` pada 59.819 dari 59.827 (99,99%).
`a0` = id karakter: sama dengan 4 digit karakter di token suara pada 55.968 dari 59.827 baris bersuara (93,5%); `476` = narator, `0` = Yamato tak bersuara [D].
`a1` = id sprite pembicara (`-1`/`-2` = tanpa sprite: 50.122 panggilan); pada 36.997 dari 43.278 yang punya sprite (85,5%) ada `0x120` dengan id sprite sama dalam 8 panggilan sebelumnya. Dengan ini pasangan nama/teks
**ditetapkan oleh struktur kode, bukan heuristik isi** — dan heuristik `ScriptTextReader` cocok 100% dengan struktur ini (nama = teks − 1 di semua 93.400 panggilan). Dari 71.423 string `plain` di `act_*`,
70.983 adalah nama di `0x159`, 432 adalah label di `0xa8`, hanya 8 tak terjelaskan.

**Jendela pesan — `0x157`/`0x158` — dugaan-kuat.** 93.356 dari 93.400 pesan (99,95%) terjadi di antara `0x157` terakhir dan `0x158` berikutnya; `0x157` mendahului `0x159` pada 94% (P(0x159|0x157)=0,94). `a0` ∈ {0 (4.983), 1 (604)}.

**Pilihan — `0xa8 addChoice(index, label$, 0)` — dugaan-kuat.** `a1` selalu string `plain` (95%) atau narasi (4%); `a0` = 0,1,2,3… (nomor opsi); 432 string `plain` di `act_*` dipakai sebagai label di sini (selain 70.983 sebagai nama di `0x159`; hanya 8 dari 71.423 string `plain` tak terjelaskan), sehingga "label pilihan" di §7.3 kini punya penjelasan struktural.
Urutan di `act_a_op`: `0x159(…" Skip the prologue?")`, `0xa8(0,"Yes",0)`, `0xa8(1,"No",0)`, lalu `0x16c(9999)` / `0x16c(10000)` — pemilihan cabang dilakukan oleh opcode yang belum dipetakan [?].

**Lompatan dan panggilan entri — terverifikasi (struktur).** `0x16a gotoScript(script$, entryId, …)`: `a0` adalah nama script di `Script.pac` (377/378; yang gagal bernama `ACT_S_…スタッフルーム.src`, salah ketik di game) dan `a1` adalah id entri di tabel script tujuan **377/377** (T).
Target terbanyak: `System.bin` (206), `CharSelect.bin` (66), `ACT_U_家へ帰る.bin` (23), `ReplaySeen.bin` (20). `0x16c/0x16b/0x16e callEntry(entryId, 8×_)`: `a0` ada di tabel entri script yang sama 991/992, 156/156, 62/62 (T); beda ketiganya [?].
`0x16d callEffect("Effect.bin", entryId, …)`: `a0` selalu `Effect.bin` (1.425×) dan `a1` selalu id entri di `effect.bin` (1.425/1.425) (T). Catatan: pada `effect.bin`, `charselect.bin`, `system.bin` operand opcode 27 **bukan** id entri; id entri adalah id di tabel
entri menurut urutan (`ScriptFile.entryId(atSlot:)`, T).

**Suara efek — `0x174 playSE(se$, volume=100, 0, 100, 0)`, `0x175 (channel, se$, …)` — terverifikasi (argumen).** `a0` adalah id yang ada sebagai `<id>.ogg` di `Se.pac`: 6.186/6.282; dengan `System.pac` 99,6%. `volume` 100 pada 98,8%.

**Musik — `0x180 playBGM(index, fade, 100, …)` — terverifikasi (argumen, §9); `0x182 stopBGM(fade)` — dugaan-kuat.** `0x180 a0` ∈ [0,57] = 58 nilai, tepat sama dengan jumlah file `Bgm.pac` (58; `BGM01.ogg`..`BGM58.ogg`), 57 nilai berbeda terpakai.
Urutan panggilan: `0x180`/`0x182` bergantian — 180→182: 2.248, 182→180: 2.224, 180→180: 299, 182→182: 54; `0x180` mendahului pesan pertama pada 22 dari 23 script yang punya keduanya.
Indeks 0-based terbukti lewat `bgm.dat` (§9).

**Latar — `0xae setBackground(visualIndex, 0, 100, 100, 100)` — terverifikasi (argumen; lihat §9).** `a0` ∈ [0,960], 928 nilai berbeda, ukuran daftar `Visual.pac` = 962 entri (`bg*.bmp` 246, `hg*.bmp` 691, lainnya 25). Nilai teratas 715 (di setiap script) → entri ke-715 terurut = `hg040930.bmp`;
`0xc0 transition(frames)` mengikuti `0xae` pada 98% kemunculan `0xc0`. Pemetaan id → berkas lewat `visual.dat` (§9); nilai 715 = `black.bmp`, bukan `hg040930.bmp` seperti dugaan.

**Sprite — `0x120 showSprite(layer, spriteId, position, fadeFrames=20, …, 100,100,100)` — terverifikasi (argumen, §9).** `a0` ∈ {57, 54, 53, 30, …} (layer; 57 = tengah?), `a1` = id sprite (5.788 nilai berbeda; nilai tertinggi yang terlihat di `0x159` 16.572), `a3` = 20 pada 99,5%, tiga argumen terakhir 100.
Id ini sama dengan `a1` pada `0x159` berikutnya. Pencocokan ke `Stand.pac`: dengan daftar `.png` terurut (16.558 entri), awalan karakter `Snn_` cocok dengan `a0` pesan pada 88,8% (offset 0) dan 94,1% (offset −11), tetapi offset berubah menurut rentang id (+40 … −15),
jadi id **bukan** indeks sederhana ke daftar itu; tabel id→berkas ada di `stand.dat` (§9). Id ≥ 16.559 (16.569 463×, 16.572 275×) tampak khusus (sprite kosong?) [?].

**Berkas gambar/animasi — `0x44 showImageFile(layer, file$, x, y, …, 100,100,100)`, `0x45 showAnimationFile(…, file$.spm, …)` — terverifikasi (argumen).** `a1` adalah nama berkas yang ada di salah satu `.pac`: 369/370 dan 216/217
(contoh: `hujin01.bmp`, `CI000012.bmp`, `MOB001.png`, `EF_07C_01.bmp`, `SelectMenuTimeLimit.spm`). Efek "tampilkan" adalah dugaan.

**Video — `0xe playMovie(file$)` — terverifikasi (argumen).** 7 panggilan, 7 berkas ada di folder `Movie/` (`Opening.mpg`, `Ending_01..06.mpg`).

**Lain-lain.** `0x21 (text$)`: argumen = judul seperti `Character Select May 7th` / ` [ Timed Selection ]` [dugaan]. `0x15a (text$)`: teks tanpa pembicara (134 string teks, banyak diawali `@h`/spasi) [dugaan lemah].
`0xf wait(time, 0)` (nilai 1, 300, 200, 500, 120): dugaan lemah; `0x84` hanya di 2 script (1.155×, `a1` = 1,2,3… naik, selalu sesudah `0xf`: 0xf→0x84: P(0x84|0xf)=0,61, P(0xf|0x84)=0,97; 0x84→0xf: 0,93).
Keluarga transisi layar `0xc0, 0xd6, 0xe0–0xe5, 0xeb, 0xf5` (argumen pertama 20/50/100/200 = durasi): belum diketahui. Keluarga layer `0x122, 0x123, 0x126, 0x127, 0x12b, 0x12e, 0x131, 0x13a, 0x13c`: argumen pertama selalu id layer
(53/54/57/29/30/52/56/82/83); `0x122(-1, 0, 20, 1)` (77% `a0=-1`, didahului pesan pada 86%) kemungkinan "sembunyikan sprite"; `0x127(layer, frames, dx, dy, …)` dengan dx=±100 atau dy=8 → geser/loncat; `0x13c`, `0x13a`, `0x126` pendamping `0x127`.

#### Pasangan panggilan berurutan yang sering (`funcpairs`)
| a lalu b | jumlah | P(b\|a) | P(a\|b) |
|---|---|---|---|
| `0x159` → `0x159` | 35573 | 0.38 | 0.38 |
| `0x159` → `0x120` | 32565 | 0.35 | 0.69 |
| `0x120` → `0x159` | 32505 | 0.69 | 0.35 |
| `0x159` → `0x122` | 9535 | 0.10 | 0.86 |
| `0x157` → `0x159` | 5230 | 0.94 | 0.06 |
| `0x127` → `0x127` | 4870 | 0.38 | 0.38 |
| `0x127` → `0x159` | 4392 | 0.34 | 0.05 |
| `0x122` → `0x120` | 4378 | 0.40 | 0.09 |
| `0x120` → `0x127` | 4018 | 0.08 | 0.31 |
| `0x123` → `0x159` | 3788 | 0.63 | 0.04 |
| `0x120` → `0x120` | 3696 | 0.08 | 0.08 |
| `0x120` → `0x123` | 3459 | 0.07 | 0.58 |
| `0x159` → `0x158` | 3374 | 0.04 | 0.64 |
| `0x122` → `0x159` | 3045 | 0.27 | 0.03 |
| `0x159` → `0x174` | 2814 | 0.03 | 0.45 |

### 8.5 Fungsi paling berdampak untuk renderer pertama
| kebutuhan | func | status | catatan |
|---|---|---|---|
| teks + nama + suara | `0x159` | terverifikasi | `a2` nama, `a3` teks (+ `@v` token = berkas `Voice*.pac`), `a0` id karakter, `a1` id sprite |
| jendela pesan | `0x157` / `0x158` | dugaan-kuat | membungkus rangkaian `0x159` |
| musik | `0x180` / `0x182` | terverifikasi (argumen) / dugaan-kuat | indeks 0-based → `bgm.dat` → `Bgm.pac` |
| efek suara | `0x174`, `0x175` | terverifikasi (argumen) | `<id>.ogg` di `Se.pac` / `System.pac` |
| latar | `0xae` (+ `0xc0`) | terverifikasi (argumen) | indeks → `visual.dat` → `Visual.pac` |
| sprite karakter | `0x120` (+ `0x122` hapus?) | terverifikasi (argumen) | id → `stand.dat` → `Stand.pac`/`Face.pac` |
| gambar/animasi berkas | `0x44`, `0x45` | terverifikasi (argumen) | nama berkas langsung |
| video | `0xe` | terverifikasi (argumen) | berkas di `Movie/` |
| pilihan | `0xa8` | dugaan-kuat | label + nomor opsi; cabang setelahnya belum dipahami |
| lompatan | `0x16a`, `0x16c`, `0x16d` | terverifikasi (struktur) | script+entri, entri lokal, entri `Effect.bin` |
| gerak/transisi layar | `0x127`, `0xe0–0xe5`, … | belum diketahui | tidak perlu untuk pembaca teks; perlu untuk tampilan setara game |

### 8.6 Pertanyaan terbuka (tidak bisa dijawab dari data script saja)
1. ~~Id sprite/wajah/latar → berkas~~ — **terjawab di fase 3a (§9)**: tabel di `Config.pac`.
2. **Kondisi dan percabangan.** Setelah `0xa8`, apa yang memilih `0x16c(9999)` vs `0x16c(10000)`? Hanya ada panggilan di data yang diuji; opcode non-panggilan (0–26, 30–43, 57–59 dan slot tambahan `4/6/17/43`) belum dipetakan [?]. Variabel (`choices`, `point`, `count`, …) dan flag belum ketemu hubungannya dengan operand.
3. **Penghitung opcode 29/44** dan arti opcode 7 vs 44 yang jumlahnya selalu sama (§2.2).
4. **Beda `callEntry` 0x16b/0x16c/0x16e**, dan arti argumen `a1..a8` (selalu 99999 di script cerita).
5. **Argumen waktu/transisi:** satuan (frame atau 10 ms) dan efeknya (fade/wipe).
6. ~~Indeks BGM dan pemetaan `0xae`~~ — **terjawab (§9)**.
7. **Id `476`/`0` di `0x159.a0`** (narator vs Yamato), `a1 = -2`, dan arti `@s`, `@h`, `@k`, `@w`, `@a`, `@e`, `@i` dalam teks.
8. **Perilaku nyata game** untuk menaikkan kandidat `dugaan-kuat` menjadi terverifikasi (mis. tangkapan layar dengan Frida pada `0x180`, `0xae`, `0x120`).

## 9. Fase 3a — id sprite, wajah, latar, dan BGM terselesaikan

Tabel pemetaan **ada di `Config.pac`** (bukan di script atau `Majikoi.exe`): lihat [asset-formats.md](asset-formats.md). Format umum `.dat`: `[u32 kolom][tipe per kolom][baris…]`; id di script = nomor baris. Ringkas:

| id di script | tabel | hasil |
|---|---|---|
| `0x120.a1`, `0x159.a1` (id sprite) | `stand.dat` (16.573 baris) → `[kelompok, spriteName, faceFile, spmFile, variant]` | PNG = `<spriteName>.png` di `Stand.pac`, wajah = `faceFile` di `Face.pac` |
| `0xae.a0` (latar) | `visual.dat` (961 baris) → `file`, `overlay` | berkas di `Visual.pac` (962 entri = 961 + `.ds_store`) |
| `0x180.a0` (BGM) | `bgm.dat` (58 baris) → `BGMnn` + judul | `BGMnn.ogg` di `Bgm.pac`; **indeks 0-based** |
| `0x159.a0` (id karakter) | `char.dat` (477 baris) → nama + id sprite awal | `476` = narator (tidak di tabel) |

Hasil `cintaiakureader-cli resolve <folder game>` terhadap seluruh 27 script (tes `AssetTablesTests.testScriptIdsResolveToRealFiles`):

| pemeriksaan | terselesaikan / total | % | contoh gagal |
|---|---|---|---|
| 0x120 -> berkas .spm ada di Stand.pac | 47275/47275 | 100.00 |  |
| 0x120 -> berkas PNG sprite ada di Stand.pac | 47273/47275 | 100.00 | ["S02_KAZU_0_04A_06_01_N", "S08_UME_0_02A_05_01_N"] |
| 0x120 -> berkas wajah ada di Face.pac | 47275/47275 | 100.00 |  |
| 0x120 a1: id sprite < jumlah baris stand.dat (16573) | 47275/47275 | 100.00 |  |
| 0x159 -> berkas PNG sprite ada di Stand.pac | 43277/43278 | 100.00 | ["S02_KAZU_0_04A_06_01_N"] |
| 0x159 -> berkas wajah ada di Face.pac | 43278/43278 | 100.00 |  |
| 0x159 a0 (id karakter) == pemilik id sprite menurut char.dat | 42325/43278 | 97.80 | ["act_a_op.bin: char 476 sprite 16005 -> 26", "act_a_op.bin: char 38 sprite 16485 -> 37", "act_a_op.bin: char 38 sprite 16480 -> 37", "act_a_op.bin: char 38 sprite 16481 -> 37"] |
| 0x159 a1: id sprite < jumlah baris stand.dat | 43278/43278 | 100.00 |  |
| 0x180 -> berkas BGMnn.ogg ada di Bgm.pac | 2547/2547 | 100.00 |  |
| 0x180 a0: indeks BGM < jumlah baris bgm.dat (58) | 2547/2547 | 100.00 |  |
| 0xae -> berkas kedua (overlay) ada di Visual.pac | 2809/2809 | 100.00 |  |
| 0xae -> berkas latar ada di Visual.pac | 7213/7213 | 100.00 |  |
| 0xae a0: indeks latar < jumlah baris visual.dat (961) | 7213/7213 | 100.00 |  |

Koreksi/penutupan atas §8: pemetaan `0xae`, `0x120`, `0x180` yang sebelumnya "dugaan" kini **terverifikasi** (argumen terselesaikan ke berkas nyata pada 100% panggilan; efek fungsi tetap berupa nama kandidat).
Dugaan fase 2c bahwa id sprite adalah "indeks daftar `.png` terurut" **keliru**: id adalah nomor baris `stand.dat`; daftar terurut hanya kebetulan mirip (88,8% awalan karakter cocok) karena baris `stand.dat` memang tersusun per karakter. Pada `0x159`, id `0xFFFFFFFF`/`0xFFFFFFFE` (−1/−2) = tanpa sprite (50.122 panggilan).
`0x120.a2` (posisi 0..4) dan hubungannya dengan `standpos.dat` belum diuji [?]. Kanvas logis **800×600** (§5 asset-formats).
Nama ganda `Face.pac`: lihat asset-formats §6 — jumlah entri duplikat sama dengan jumlah baris `stand.dat` pengguna pada 97% nama; aturan pemilihan belum terbukti.

## 10. Fase 4a (bagian A) — struktur `act_r`, skrip hub, `system.dat`, urutan arsip, video

Semua tanpa mengutip cerita; hanya jumlah, id, dan struktur. Alat: `cintaiakureader-cli scriptinfo`, `eventcheck`, `systemdat`, `movies`; tes `Phase4aTests` (8 tes; total 49 tes lolos).

### 10.1 `act_r` (script yang memuat percakapan "game end")
- 107 entri, 38.156 slot, 1.109 string, 2.365 panggilan dari 35 fungsi berbeda. **Entri 0** (107 slot) + **106 segmen** dengan id 10, 20, …, 1060 .
- **Segmen = entri event "tipe 1" di `event.dat`**: 106/106 baris tipe 1 menunjuk persis ke 106 segmen ini (§3.7 asset-formats). Jadi sebagian besar `act_r` adalah scene pendek yang juga muncul di galeri event.
- Setiap segmen berukuran 171–801 slot (median 331) dan 2–11 pesan (median 5); id segmen tepat 10, 20, …, 1060 (kelipatan 10 tanpa lompat). Kerangkanya seragam: kepala `0x180`(BGM) / `0xae`(latar) / `0xe2`(fadeIn?) / `0x157`(jendela) … dan **ekor yang sama pada 105 dari 106 segmen**:
  `0x158 → 0x182 → 0xe3 → 0x168 → 0xa → 0x16a` (satu segmen memakai `0x177` di tempat `0xe3`). Rinci: `0xe3(100,3,0)` pada 106/106; `0xe2` `(100,3,0)` 71× dan `(50,3,0)` 35×; `0xa(1)` 106/106; latar: `0xae(922,…)` pada 107 panggilan dan `0xae(715,…)` (layar hitam) pada 1 — hampir semua segmen memakai latar yang sama.
- **`System.bin` dirujuk 106 kali, semuanya sebagai `0x16a gotoScript("System.bin", 15, …)` dan selalu panggilan terakhir segmen (106/106), selalu entri 15.** Pola setelah rujukan seragam (tidak ada panggilan lain sesudahnya). Jadi jumlah "sekitar 106" dari perkiraan awal tepat, dan bukan daftar nama di ekor file.
- `0x168(n, 1, 1)`: tepat satu per segmen (106), `n` = 50, 51, …, 155 naik menurut id segmen (monoton); = `eventIndex` (§10.2). Indeks 0..49 dipakai script rute (tipe 0). Segmen **berurutan atau alternatif?** — di dalam `act_r` tidak ada percabangan antar segmen: yang ada hanya entri 0, dan tiap segmen berdiri sendiri (mulai dari entri id itu, berakhir kembali ke `System.bin` #15). Dengan kata lain mereka **alternatif yang dipilih dari luar** (galeri event memanggil lewat `eventmode.bin`/`event.dat`; untuk percakapan acak saat keluar, pemilihnya belum ditemukan, [?]).
- **Entri 0** berisi `0x14()` lalu `0x16c callEntry(1060)` lalu `0x16c callEntry(0)`, diselingi opcode non-panggilan (`3`, `4`, `6`, `8`, `14`, `1`, `2`, `21`, `24` dengan operand seperti `0xFFFF`, `0x1000C`, `0x10000`, `0x10001`, `0x1FFFF`); `callEntry(0)` memanggil entri 0 sendiri (rekursi/loop?). Kemungkinan pemilihan/loop ada di opcode-opcode itu [?] → target Ghidra. Entri 0 tidak berisi pesan.
- Opcode di luar bingkai panggilan (selain 0,5,7,27,28,29,44): `1:214, 2:214, 3:748, 4:284, 6:284, 8:3, 11:2, 14:3, 17:68, 21:1, 24:1, 25:212, 43:33` — yaitu `act_r` **memang memakai** opcode kontrol (214 pasang 1/2, 748 opcode 3). Awalan suara pada teks: `Z` 149 string; `MOB` 26; `J` 2; sisanya (310) tanpa huruf.
- Kesimpulan A4: dugaan pengguna "act_r = percakapan keluar acak" **belum terbukti dan belum terbantah**: struktur cocok dengan "kumpulan segmen pendek yang dipanggil dari luar"; `system.dat` menunjuk `act_r` pada slot ke-3 (dengan entri 0 diduga) dan entri 0 hanya memanggil entri 1060 lalu dirinya sendiri.

### 10.2 `0x168` dan kandidat baru
- `0x168(eventIndex, 1, 1)`: 156 panggilan di 7 script; `eventIndex` tepat `0,1,…,155` masing-masing sekali (T). Kandidat **`markEventSeen`** (dugaan-kuat): menandai event sudah dilihat; `WatchFlg.dat`/`WatchSystemFlg.dat` disebut di `system.dat` tetapi tidak ada di `Config.pac`.
- `0xe2`/`0xe3`: pasangan di kepala/ekor scene (106/106 di `act_r`; 771/792 di seluruh script) → kandidat fadeIn/fadeOut (dugaan lemah). `0xa(1)`: 106/106 di ekor segmen `act_r`, arti [?].

### 10.3 Urutan arsip: `system.dat` vs `CintaiAkuReaderLibrary.openFolder`
- `system.dat` [73..80] mendaftar `Update, Update2, Update3, Update4, Update5, Voice2, Voice3, Voice4` (tanpa `Voice` dan arsip dasar lain; kemungkinan arsip dasar tertanam di exe).
- Folder game ini **tidak punya `Update*.pac`**. `openFolder` membuka arsip dasar terurut nama lalu patch menurut nomor: urutan relatif `Voice < Voice2 < Voice3 < Voice4` sama dengan daftar di `system.dat` (T). **Tidak ada selisih yang berpengaruh pada folder ini**; `Update*` akan dimuat belakangan (menimpa), yang masuk akal tetapi tidak dibuktikan oleh `system.dat`.
- Tabrakan nama antar arsip dasar yang nyata: `black.bmp` ada di `System.pac` **dan** `Visual.pac` dengan isi **berbeda** (1.440.056 vs 1.440.054 byte; sha256 beda), plus `.ds_store` ×3. `openFolder` memenangkan `Visual.pac` (terurut belakangan); `visual.dat` memang menunjuk berkas Visual, jadi hasil benar secara kebetulan. Disarankan resolver mencari di arsip yang tepat per tabel; **perilaku `CintaiAkuReaderLibrary` belum diubah**.

### 10.4 Skrip hub dan skrip daftar (A5)
| script | entri | panggilan | fungsi berbeda | catatan |
|---|---|---|---|---|
| `system.bin` | 12 | 213 | 44 | didominasi fungsi belum diketahui (`0x15e` 39×, `0x1e`, `0x11`, `0x14`) dan `callEntry(16e)` 35×; 7 `gotoScript` ke skrip pembuka/tutorial/after (entri 0 atau 29); aset: 3 gambar `System.pac`, 2 latar, tanpa BGM/SE; opcode kontrol banyak (`29/44` 435/238 + `4/6` 133, `3` 112, `8` 103, …) |
| `charselect.bin` | 6 | 480 | 33 | `0x15e` 150×, `gotoScript` 79× (ke rute, entri 1001+ dan `act_u` entri 99), `playSE` 75× (semua dari `System.pac`), `showAnimFile` 31× (30 dari `System.pac`, 1 tidak ditemukan), `setCaption` 22×, `callEffect` 22×; 4 latar, 1 BGM; banyak opcode kontrol (`4/6` 724, `3` 536, `8` 432) |
| `eventmode.bin` | 156 | 156 | 1 | tiap entri tepat satu `0x16b callEntry` (tabel dispatch); tanpa string |
| `replaymode.bin` | 20 | 20 | 1 | 20 × `gotoScript("ReplaySeen.bin", i)` untuk i = 0..19 |
| `replayseen.bin` | 20 | 10.886 | 42 | 7.914 pesan, 1.340 latar (73 berbeda), 328 sprite, 10 BGM; tiap entri berakhir `gotoScript("System.bin", 14)` (20/20); opcode kontrol sedikit (`4/6` 116, `17` 115) |
| `act_u` | 23 | 536 | 27 | **linear**: hanya opcode `29/44` di luar panggilan (tanpa percabangan); 21× `gotoScript("CharSelect.bin", 0)` dan 2× `gotoScript("System.bin", 30)`; 179 pesan, 25 latar/BGM/stopBGM, 37 SE (dari `Se.pac`) |
Untuk `act_u`: **tidak ada kondisi** di dalam script; pilihan antara dua tujuan (21 vs 2) harus ditentukan di luar script atau oleh entri pemanggil (di `charselect.bin`, `gotoScript` entri 99 ke `act_u`) [?]. Konsisten dengan dugaan "bagian loop hub".

### 10.5 Video splash (A6)
Lihat asset-formats §7: 7 berkas MPEG-1, 800×600, ~701 MiB total; dukungan iOS belum terverifikasi (macOS: playable).

### 10.6 Ghidra (B)
Dikerjakan di fase 4b: lihat §11 dan `docs/ghidra-targets.md`. Hipotesis "act_r = percakapan keluar acak" **terbukti** (§11.9).

## 11. Fase 4b — Ghidra terarah: mesin virtual script

Sumber: `Majikoi.exe` di Ghidra (basis `0x400000`; `.text` `0x401000–0x53d5ff`). Semua alamat adalah VA. Label: **[V]** terverifikasi (kode dibaca **dan** diuji
terhadap data; tes di `ScriptVMTests.swift` / `Phase4bPackTests.swift`), **[K]** terverifikasi di kode saja (belum bisa diuji pada data),
**[D]** dugaan, **[?]** belum diketahui. Nama fungsi/variabel adalah nama buatan kita (daftar perubahan di Ghidra: §11.14). Tanpa mengutip cerita.

### 11.1 Ringkasan hasil
| target | hasil |
|---|---|
| 1. interpreter | `CDecode` (kelas dasar VM) + `CScript` (turunan; menyediakan dispatcher fungsi). Satu langkah = `CDecode_Step` `0x0051fa10`; tabel opcode lengkap 0–59 (§11.4). Dispatcher `func` = `CScript_CallFunction` `0x0043d620`, 405 id (0..0x194), 4 id tanpa case (`0xb`, `0x37`, `0xb9`, `0x119`) [V/K] |
| 2. variabel/flag/penghitung | variabel = `vector<int>` per script, `names[i]` = nama variabel i; parameter entri; penanda pernyataan opcode 29 = titik pulih + bendera "sudah dibaca" (`Save\Script.dat`); lima tabel flag persisten `0x160–0x169` (`Save\Config.dat`); register sistem `0x15e/0x15f`. `CCounter` **tidak** terkait variabel script [?] (§11.7) |
| 3. `CRandom` | skrip tidak punya opcode acak; acak lewat fungsi `0xc` (LCG gaya MSVC `rand`, benih dari waktu). `act_r` entri 0 memakainya persis seperti dugaan; **`act_t` entri 29 BUKAN acak** (pencacah persisten) (§11.9–§11.10) |
| 4. `system.dat` | tata letak struct di memori ditemukan; kolom 65–70 berpasangan (nama script, id entri); kolom 69/70 = skrip keluar (`act_r`, entri 0) (§11.9) |
| 5. `CPack` | nama ganda: **entri pertama menang**, kunci tak peka huruf; urutan arsip engine diketahui (§11.12) |
| 6. fungsi berdampak | `0x15e`, `0x122/123/126/127/13a/13c`, `0xe0–e5/c0/d6/eb/f5`, `0x14`, `0xa`, `0x17b`, `0x4e`: arti dari kode (§11.11) |

### 11.2 Kelas dan objek
- **`CDecode`** (vtable `0x00557bf4`, 1 slot `__purecall`): VM murni. Konstruktor `CDecode_ctor` `0x005204c0`, pemuat berkas `CDecode_LoadScript` `0x005205d0`.
- **`CScript`** (vtable `0x00551ad8`): turunan `CDecode`; slot 0 = `CScript_vCallFunction` `0x0041fd70` → `CScript_CallFunction`. Bila `CScript+0x218 != 0` panggilan **tidak** diteruskan dan menghasilkan 0 (dipakai saat memulihkan posisi, §11.8). Ukuran objek `0x21c`; dibuat di `CNeXAS_Init` (`0x004366b0`) dan disimpan di `g_Ctx+4`.
- **`CCallObject`** (vtable dibuat di `0x0047ad90`) memegang `CScript*` di `+0x664`: objek lain yang menjalankan script sendiri (salinan `vars` ke `0x6176f0 + idx*0x128` oleh `0x0047afa0`). **`CScriptObject`/`CScriptObjectGroup`** tidak dibedah (hanya terlihat sebagai induk `CCallObject`) [?].
- Tata letak `CDecode` [K]: `+0x20` `vector<int>` variabel (data di `+0x2c..+0x30`); `+0x38/0x50/0x68` tiga `vector<string>` (nama; **string pool** di `+0x74..+0x78`, elemen `0x1c` byte); `+0x50` bendera "dibaca" (`+0x5c`); `+0x80` kode (`+0x8c..+0x90`, 8 byte/instruksi); `+0x98` peta entri (record 68 byte); `+0xb8` tumpukan pasangan (flag,nilai); `+0xd8` tumpukan int; `+0xf8` nilai argumen[32]; `+0x178` flag argumen[32]; `+0x1f8` **A**; `+0x1fc` **B**; `+0x200` jumlah instruksi; `+0x204` jumlah pernyataan; `+0x208` **pc**; `+0x20c` pernyataan terakhir; `+0x210` nilai opcode 44; `+0x214` "enabled" (1).

### 11.3 Format berkas — koreksi [V, 27/27]
```
u32 N                         ; jumlah instruksi
N × { u32 opcode, u32 operand }   ; instruksi k pada byte 4+8k (opcode) dan 8+8k (operand)
(sesudah itu: u32 jumlahString … seperti §1; operand instruksi terakhir adalah kata "0" di S+0 pada §1)
```
- `ScriptFile.slot(i)` (value, tag) tetap benar secara fisik; hubungannya: `opcode(k) = slot(k).tag`, `operand(k) = slot(k+1).value` (instruksi terakhir: operand 0). Diuji: 27/27 berkas habis tepat di EOF; instruksi terakhir = `(END, 0)`.
- Instruksi 0..1369 (1370–1372 pada 27 script) adalah `LOAD` berurutan tanpa efek, lalu `STMT 0`. `A` ditimpa terus; tak ada tabel fungsi di sana.
- Pemuat membuktikan formatnya: pencarian entri (`CDecode_FindEntry` `0x0051f4b0`) membandingkan dword pertama setiap pasangan dengan `0x1b` (27) dan dword kedua dengan id entri; operand opcode 27 = id di tabel entri pada **27/27** script (koreksi: dokumen lama mengira ini tak berlaku di `charselect`/`effect`/`system`; itu akibat pergeseran 4 byte).

### 11.4 Tabel opcode [V = ditemukan di `CDecode_Step` dan konsisten dengan data; jumlah = seluruh 27 script]
`A`,`B` = register (`+0x1f8`, `+0x1fc`). "enabled" selalu 1. Operasi dua operand memakai A dan B; pola umum `ekspresi1; PUSHREG A; ekspresi2; POPREG B; OP`.

| op | nama | arti | jumlah |
|---|---|---|---|
| 0 | LOAD | `A = operand` | 1.207.404 |
| 1 | JMP | lompat ke label lokal (aturan §11.5) | 1.490 |
| 2 | JZ | bila `A == 0` lompat (op 3) | 1.390 |
| 3 | LABEL | penanda label lokal (NOP) | 3.595 |
| 4 | PUSHREG | dorong register[operand] (0=A, 1=B) ke tumpukan int | 10.928 |
| 5 | PUSHARG | dorong pasangan (**flag = operand**, **nilai = A**) ke tumpukan argumen | 1.156.568 |
| 6 | POPREG | register[operand] = pop tumpukan int | 10.928 |
| 7 | **CALL** | operand = `argc<<16 \| func`; ambil argc pasangan; **hasil → A**; selesai CALL = titik "yield" | 224.863 |
| 8 | LOADVAR | `register[operand] = vars[register[operand]]` (variabel tak langsung; indeks lewat `LOAD` dulu) | 2.056 |
| 9–13 | ADD SUB MUL DIV MOD | `A=A+B`, `A=B−A`, `A=B*A`, `A=B/A`, `A=B%A` | 389 / 44 / 139 / 19 / 5 |
| 14 | STOREVAR | `vars[operand] = A` | 396 |
| 15 / 16 | LOR / LAND | `A = (A≠0 ∨/∧ B≠0)` | 220 / 15 |
| 17 | OR | `A = A \| B` (bitwise; dipakai menggabung bendera) | 8.638 |
| 18 / 19 / 20 | AND XOR NOT~ | bitwise | 0 / 0 / 0 |
| 21–26 | LE GE LT GT EQ NE | `A = (A op B)` | 22 / 8 / 3 / 70 / 1.343 / 13 |
| 27 | ENTRY | awal entri; NOP | 1.097 |
| 28 | END | akhir entri; berhenti | 1.098 |
| 29 | **STMT** | tandai pernyataan sebelumnya "dibaca"; `statement = operand` | 452.515 |
| 30 / 31 | LABEL30 / GOTO31 | label global / lompat ke label itu (cari dari awal program) | 7 / 7 |
| 32 / 33 | LABEL32 / JZFWD33 | label maju / bila A==0 lompat maju | 7 / 13 |
| 34 / 35 | VAR++ / VAR-- | `vars[operand] ±= 1` | 44 / 0 |
| 36 / 37 | LABEL36 / GOTO37 | label global / lompat (cari dari awal) | 37 / 37 |
| 38 / 39 / 59 | LABEL38 / JZFWD39 / JMPFWD59 | label maju / bila A==0 lompat maju / lompat maju tanpa syarat | 37 / 37 / 2 |
| 40 | OP40 | **tidak ada di `switch` (NOP)**; 37× di 6 script | 37 |
| 41 / 42 | LABEL41 / GOTO42 | label global / lompat | 1 / 1 |
| 43 | LNOT | `A = (A == 0)` | 3.749 |
| 44 | SETLINE | simpan operand di `CDecode+0x210`; **arti belum diketahui** [?] (dugaan: nomor baris sumber untuk debug) | 224.863 |
| 45 / 46 | SHR / SHL | `A = B >> A`, `A = B << A` | 0 / 0 |
| 47–56 | VAR+= … VAR<<= | `vars[operand] op= A` | 0 |
| 57 / 58 | LABEL57 / JMPFWD58 | label maju / lompat maju | 37 / 6 |

Opcode di luar tabel (60+) tidak ada di data. Opcode yang di brief "belum dipetakan" (1,2,3,4,6,8,14,17,21,24,25,43) **semuanya terjawab**. CALL dan SETLINE sama jumlahnya (224.863) karena tiap pernyataan-panggilan memuat satu SETLINE; PUSHREG dan POPREG berpasangan (10.928).
Pembagian dengan nol di engine tidak ditangani (crash); `ScriptInterpreter` mengembalikan 0.

### 11.5 Lompatan dan label [V]
2.983 lompatan di data (op 1: 1.490, 2: 1.390, 31: 7, 33: 13, 37: 37, 39: 37, 42: 1, 58: 6, 59: 2); **semuanya** menemukan label dengan aturan di bawah (2.913 maju, 70 mundur). Sesudah lompatan eksekusi lanjut di label itu.
- **op 1/2** (`CDecode_JumpLocalLabel_op1_op2` `0x0051f040`), operand `L`: cari **mundur** op 3 dengan operand `= L` (lanjut di label itu); pencarian mundur **berhenti** di op 3 beroperand `L & 0xFFFF0000` (label dasar); lalu cari **maju**: op 3 dengan operand `= L` (lanjut di label) atau `= L | 0xFFFF` (lanjut **sesudah** label).
  Kompilator memakai id berbentuk `(n<<16) | k`: label dasar `n<<16` = kepala konstruksi, `(n<<16)|0xFFFF` = ujungnya. Contoh `act_r` entri 0: `JZ 1` → melompat maju ke label `0xFFFF` (lewati badan `if`); `JMP 0xFFFF` di ujung badan.
- **op 31 / 37 / 42**: cari dari awal program op 30 / 36 / 41 beroperand sama. **op 33 / 39 / 59 / 58**: cari maju dari pc+1 op 32 / 38 / 38 / 57 beroperand sama (`CDecode_*` di `0x0051f170–0x0051f3a0`). Label tidak ditemukan: engine mengembalikan gagal (pc tak berubah).

### 11.6 Panggilan fungsi [V]
- Argumen: untuk tiap argumen kompilator memuat nilai ke A lalu `PUSHARG flag`. **Flag = operand opcode 5**: hanya dua nilai di data, 0 (959.794; bilangan) dan 1 (196.774 = jumlah string seluruh script; indeks string pool). Satu kasus yang dulu dianggap langka (`(1:44)` di `charselect`) hanyalah flag 1 yang diikuti SETLINE. Argumen berupa ekspresi (variabel, `|`, hasil panggilan) menyusun nilainya **sebelum** PUSHARG: dokumen lama (§8.1) menempelkan "slot tambahan" ke argumen sebelumnya; yang benar: slot tambahan = kode ekspresi argumen **berikutnya**. Ekstraktor lama mengambil operand instruksi tepat sebelum PUSHARG: benar untuk `LOAD`, 0 untuk ekspresi (diuji: 287.450 argumen literal cocok antara VM dan ekstraktor lama; flag cocok semua).
- CALL (op 7): `func = operand & 0xFFFF`, `argc = operand >> 16` (≤ 32). Pop `argc` pasangan: argumen i = pasangan ke-i dari bawah. Nilai ke `+0xf8[i]`, flag ke `+0x178[i]`, lalu `vtable[0](func, args)`; hasil → **A**. Dispatcher menyalin tiap argumen berflag 1 ke larik 16 string (`strings[i] = pool[args[i]]`): handler mengambil string menurut **posisi argumen**.
- **224.863 CALL** (bukan 224.099): `ScriptFile.calls()` hanya melihat CALL yang langsung diikuti opcode 29; 764 CALL lain (hasilnya dipakai) tidak terlihat. Itu menambah **13 fungsi** → **158 fungsi** berbeda, `argc` tetap per fungsi (diuji): `0xc` (26×), `0x34` (158×, argc 0), `0x86`, `0x87`, `0x8e`, `0xa9` (157×, argc 4), `0xab`, `0x15f` (143×), getter `0x161` (89×), `0x163`, `0x165`, `0x167`, `0x169` (156×). 747 CALL ber-argc 0.
- `CALL` selalu menghentikan "irisan" eksekusi (`CDecode_Step` mengembalikan 2): `UpdateScriptRunner` memeriksa `g_ScriptWaitState`; bila 2 ia lanjut.

### 11.7 Variabel, flag, penghitung
- **Variabel script** [V]: `vars` = `vector<int>`; `names[i]` = nama variabel i (indeks operand STOREVAR/VAR++/…: 440 operan, semuanya `< names.count`; 1.102 `LOAD konstan → LOADVAR` juga). Nilai awal 0 [D]. Contoh: `act_r` `names = ["rand"]`, `STOREVAR 0` menyimpan hasil `0xc`.
- **Parameter entri** [V]: tabel entri (`id` + 16 kata) = `w[0..7]` indeks variabel parameter (berhenti di −1) dan `w[8..15]` nilai bawaan. `CDecode_BindEntryArgs` `0x0051f6b0`: untuk parameter i: bila argumen = **99999** pakai `w[8+i]`, selain itu argumen itu. 34 dari 1.097 entri punya parameter (`charselect`, `effect.bin`, `system.bin`; maks 6; nilai bawaan 0 ×64, 100 ×1); 991 `0x16c`, 62 `0x16e`, 1.425 `0x16d` tidak pernah memberi lebih banyak argumen (≠ 99999) daripada parameter (diuji untuk argumen literal: 990/62/1.425).
- **Penanda pernyataan (op 29)** [V/K]: operand padat `0..N-1`, terurut, unik di **27/27** script; `N = max+1` = `CDecode+0x204` (pemuat menghitungnya). `CDecode_Step` menandai pernyataan sebelumnya "dibaca" (`+0x5c[stmt]=1`) lalu `statement = operand`. Bendera ini disimpan: `SaveScriptReadFlags` `0x0043c220` / `LoadScriptReadFlags` `0x0043c520` ↔ `Save\Script.dat` (string `0x5531cc`) — itulah dasar fitur "berhenti di teks belum dibaca" [D]. Penanda ini juga **titik pulih**: `CDecode_SeekStatement` `0x0051f410`.
- **Register sistem** [K]: `0x15e(i, v)` → `g_SysRegs[i] = v` (`0x6311bc`); pasangan pembaca **`0x15f(i)`** [D: pola `0x15f; +1; 0x15e` di `act_a_op`, 105× di `charselect`]. Dibaca engine oleh `0x2e`, `0x38`, `0x2` (menu/tombol).
- **Lima tabel flag persisten** [K, + jumlah di data]: pasangan setter/getter `0x160/0x161`, `0x162/0x163`, `0x164/0x165`, `0x166/0x167`, `0x168/0x169`; tabel di `0x64b45c`, `0x64b474`, `0x64b4a4`, `0x64b48c`, `0x64b51c` (`vector<int>`). Setter `(indeks, nilai, simpanSekarang)`: tulis bila nilai berubah; `simpanSekarang ≠ 0` → `SaveConfigDat` `0x00408930` (berkas `Save\Config.dat`). Tabel `0x168/0x169` = "event dilihat" (156 setter dari `0x168` dan 156 getter `0x169`, satu per baris `event.dat`; ekor tiap segmen `act_r`: `if (tab[n]==0) tab[n]=1`). `act_t` entri 29: tabel `0x160/0x161` indeks 13 = pencacah (§11.10).
- **`CCounter`**: tidak ditemukan hubungan dengan variabel/penghitung script [?] (kemungkinan penghitung animasi/efek).

### 11.8 Alur eksekusi
**Pemanggilan dan lompat antar-skrip** (`0x16a–0x16f`) [V untuk perilaku; K untuk rinciannya]. Bingkai panggilan: `g_CallFrames` `0x62dfb8`, `g_CallDepth` `0x632270`, maks 16, 0x148 byte/bingkai (`+0x00` nama script 0x40 byte, kosong = skrip yang sama; `+0x40` id entri; `+0x44` pernyataan; `+0x48` salinan `vars`).
| func | nama | perilaku |
|---|---|---|
| `0x16a` | goto script | simpan bendera dibaca; muat script `name`, `enter(entry)`; ikat argumen. **Tanpa bingkai (tak kembali).** 378× |
| `0x16b` | goto baris event | `a0` = nomor baris tabel event (`event.dat`, 156 baris, record `0x9c`; id entri di `+0x74`); muat script/entri baris itu. Tanpa bingkai. 156× (`eventmode.bin`) |
| `0x16c` | goto entri lokal | `enter(entry)` di script yang sama. **Bukan "call": tanpa bingkai.** 992× |
| `0x16d` | call efek | dorong bingkai (nama script saat ini, entri, pernyataan, salinan vars); muat script (`Effect.bin`) entri `a1`; ikat argumen. **Kembali lewat `0x16f`.** 1.425× |
| `0x16e` | call lokal | dorong bingkai (nama kosong), `enter(entry)` lokal. Kembali lewat `0x16f`. 62× |
| `0x16f` | return | pop bingkai; pulihkan script/entri; `SeekStatement(saved)`; salin `vars` kembali (hanya jalur skrip lain); lalu `CScript+0x218=1` dan **jalankan ulang pernyataan pemanggil sampai CALL pertama** (`0x0041fd90`: CALL ditekan, hanya merekonstruksi tumpukan/register). 56× (47 di `effect.bin`, 5 `system.bin`, 4 `charselect`); setiap entri `effect.bin` (31) berakhir dengan `0x16f` [diuji] |
`0x0041fd90` juga dipakai saat memuat posisi tersimpan (`UpdateAppMode`).

**Penjadwal** `UpdateScriptRunner` `0x0043cb80` (dipanggil tiap frame). `g_ScriptWaitState` (`0x57eeec`) bitmask [K]:
| nilai | arti |
|---|---|
| `2` | jalan: eksekusi VM berulang; tiap CALL yield; lanjut selama masih 2. Saat VM berhenti (END): bila `DAT_0064b428 == 0` → `1`, selain itu muat ulang script awal (`SysDat_c65/66`) |
| `1` | berhenti (script selesai / menunggu mode aplikasi) |
| `4` | tunggu jendela pesan selesai (di-set `0x159`, `0x15c`) |
| `0x80` | tunggu objek efek tipe `ctx+0xb8` (0..0x15) selesai; objek di offset `ctx+0x150,0x10c,0x370,0x3b0,0x3f0,0x430,0x470,0x4a8,0x4e4,0x1a4,0x1c0,0x204,0x284,0x2a0,0x2d8,0x330,0x538,0x554,0x5c4` (kelas `CFade` dan turunan: `CCrossFade`, `CCurtainFade`, `CMosaic*`, `CRule*`, `CScroll*`, `CTurnFade`, `CWave*`) [D untuk pemetaan tipe→kelas] |
| `0x100` | tunggu objek `DAT_0064110c` jenis `ctx+0xbc` (0–4; di-set `0xb4–0xb8`) |
| `0x200` | tunggu aksi layer sprite: jenis `ctx+0xc0`, layer `ctx+0xc4` (di-set `0x122/0x123/0x127/0x13a/0x13c`) |
| `0x400` | tunggu jendela pesan siap (di-set `0x157`) |
| `0x4000` | tunggu suara/pemutar (di-set `0x183`) |
| `0x10000` | hitung mundur frame `ctx+0xb4` (fungsi tunggu `0xf` [D]); klik/tombol melewati bila `ctx+0xb8 == 0` |
| `0x800000` | tunggu antarmuka pilih mode (di-set `0x7`/`0x8`) |
| lain | `0x800/0x1000/0x2000/0x8000/0x20000/0x40000/0x80000/0x100000/0x200000/0x400000/0x1000000`: menunggu objek tertentu (kondisi ada di `0x43cb80`; peran objek [?]) |
**Bool "tunggu"**: keluarga transisi dan layer memakai argumen bool yang bila `== 0` berarti **tunggu sampai selesai** (`0xc0`, `0xd6`, `0xe0–0xe5`, `0xeb`, `0x122`, `0x123`, `0x13c`: `if (flag == 0) { state = 0x80/0x200 }`); sebagian lain (`0xfa`, `0xfb`, `0xfe`, `0x103`, `0x105`, `0x106`, `0x10a`, `0x127`, `0x13a`, `0xf5`) berlawanan: `flag != 0` berarti tunggu. Mode `g_SilentReplay` (`0x57eedc`): bila ≠ 0 tak ada efek visual/suara yang dijalankan (pemulihan posisi/lewati); `0x25` mengakhirinya.
**Waktu**: durasi `t` dikonversi `frame = ((t & 0xFFFF) * 3) / 5` (`t == 1` → 1 frame), lalu dikali `(0x20 − kecepatanEfek)/16` [K]: satuan `t` ≈ 10 ms pada 60 fps [D]. 16 bit atas `t` membawa bendera tambahan (`0x120 a5`: 0 / 65536) [?].

### 11.9 Mode aplikasi, `system.dat`, `CExit`, dan `act_r` — **terbukti**
**Struct `system.dat`** [K+V]: satu baris dimuat saat `LoadConfigPacTables` (`0x00401fe0`) ke struct mulai `0x0064a658`; urut kolom; **string = `0x1c` byte, int = 4 byte**, tanpa padding. Bukti alamat: kolom 1 (`MAJIKOI`) `0x64a674`, kolom 5 (pesan disk) `0x64a6e4`, kolom 9 (int 0) `0x64a754` (dipakai WinMain sebagai "cek disk"), kolom 11/12 (800, 600) `0x64a75c/0x64a760`, kolom 73–80 `0x64a9d4…0x64aa98` (loop pembuka arsip). Maka kolom **65 → `0x64a93c`, 66 → `0x64a958`, 67 → `0x64a95c`, 68 → `0x64a978`, 69 → `0x64a97c`, 70 → `0x64a998`, 71 → `0x64a99c`, 72 → `0x64a9b8`**.
| kolom | isi | dipakai oleh |
|---|---|---|
| 65 / 66 | `System.bin` / `0` | script awal + entri awal (`CNeXAS_Init` `0x004366b0`; muat ulang di `UpdateScriptRunner`) |
| 67 / 68 | `System.bin` / `0` | `UpdateAppMode` mode `0x100` submode 1 (kembali ke judul) |
| 69 / 70 | `act_r…` / `0` | `UpdateAppMode` mode `0x100` submode 2 (**keluar**) |
| 71 / 72 | `ReplayMode.bin` / `EventMode.bin` | fungsi `0x7` / `0x8` (menu mode ulang/event) |
(Pasangan (nama, id entri) diuji pada data: ketiga script ada, entri ada.)
**Alur keluar** [K, perilaku script V]: (1) tutup jendela → `CExit_OnClose` `0x0041b540` (vtable `0x5515d4`), atau fungsi `0xa(≠0)` → `RequestExitSequence` `0x0044f3b0`. Bila konfirmasi aktif (`DAT_00632940`): `MessageBox` Ya/Tidak "Do you want to exit?" (string `0x55159c`); Tidak → batal. (2) Bila `g_ExitScriptRunning` (`0x57ee48`) == 0: `g_AppMode = 0x100`, `g_AppModeSub = 2`, `g_ScriptWaitState = 1`, objek `CExit` (`0x55382c`, ctor `0x45d0f0`) diantrikan. (3) `UpdateAppMode` (`0x00425fb0`) di mode `0x100` submode 2: bila `DAT_00632ae0 == 0` dan `g_ExitScriptRunning == 0` dan nama kolom 69 tidak kosong → reset keadaan (`0x438430`), **muat script kolom 69 entri kolom 70**, `g_ScriptWaitState = 2`, `g_ExitScriptRunning = 1`; selain itu → `g_AppMode = 0x40000` → `PostQuitMessage`. (4) Selama exit-script berjalan, menutup jendela langsung `PostQuitMessage`. Jadi `CExit` = objek layar penutup + penjadwal; teks perpisahan dari **`act_r`**.
**`act_r` entri 0 (terdekode; tak ada teks)**:
```
0x14();                           // g_UiEnabled = 0 (matikan kontrol/menu sistem)
rand = 0xc(25);                   // fungsi 0xc: lihat §11.10
if (22 <= rand) callEntry(1060);  // 0x16c: lompat (tak kembali)
rand = 0xc(106) * 10;
if (rand < 10) rand = 10;
callEntry(rand);                  // 0x16c, argumen = ekspresi
```
Diuji (`testActREntryZeroReachesEverySegmentOnlyIfRandomRangeIsHalfOpen`): bila `0xc(n)` ∈ `[0, n)`, entri ini mencapai **tepat 106 id** `{10, 20, …, 1060}` = seluruh segmen `act_r`; 3/25 jalur khusus `1060`; `10` berbobot 2/106, `20…1050` masing-masing 1/106 × 22/25. Bila rentang `[0, n]`, jalur khusus akan mubazir ⇒ rentang setengah-terbuka [D-kuat].
Ekor tiap segmen: `if (tab_168[n] == 0) tab_168[n] = 1 /*tandai dilihat*/; if (0x34() == 0) 0xa(1); else gotoScript("System.bin", 15);` — `0x34()` **[V, disassembly fase 5, §12]** = `(DAT_0057ee4a ≠ 0 ∧ DAT_0057a758 ≥ 0) ? 1 : 0` ("sedang memutar dari mode event"): 0 pada alur keluar (→ `0xa(1)` → `PostQuitMessage` karena `g_ExitScriptRunning == 1`), 1 pada galeri (→ kembali ke menu). **Prediksi lama "segmen hanya dicapai dari luar (`event.dat` tipe 1)": tidak lengkap** — ada jalur kedua, entri 0 acak di dalam `act_r`.
**`System.bin` entri 15** (tujuan balik galeri): `0x122(layer 0x39, …)`, `0xaf()`, `0x182(100,0)`, `0x192(−1,0)`, `0x17b(−1)`, `0x25()`, `0x14()`, `0x11()`, `0x8(−1)` (menu mode event), `0x16c(30)`.

### 11.10 `CRandom`, fungsi `0xc`, dan `act_t` entri 29
- `g_RandSeed` `0x57a7e0` diinisialisasi dengan `time()` di `CNeXAS_Init`. Rumus MSVC `rand`: `seed = seed*0x343fd + 0x269ec3; (seed >> 16) & 0x7fff` [K].
- **Fungsi `0xc`** (`CScript_CallFunction` case `0xc`) memajukan seed; nilai kembalinya terbaca script (26/26 CALL `0xc` memakai hasilnya: `act_r` ×2, `charselect` ×22, `system.bin` ×2). Dekompiler tidak memulihkan nilai kembali, tetapi disassembly (§12) menunjukkan `seed = seed*0x343fd + 0x269ec3; return ((seed >> 16) & 0x7fff) % a0` (IDIV bertanda): rentang **`[0, a0)` terverifikasi**.
- **`CRandom`** (`CRandom_Next` `0x00481350`): metode objek efek (rentang `[+0x15c, +0x160]`), terpisah dari script; seed global sama. Pengguna lain seed: 11 fungsi di `0x41e930…0x485bc0` (efek/animasi) [K].
- **`act_t` entri 29 BUKAN acak** (prediksi lama **tidak cocok**): `count = tab_160[13]` setelah `tab_160[13] = tab_160[13] + 1` (simpan langsung ke `Save\Config.dat`), lalu `if (count == k) callEntry(id_k)` untuk `k = 0, 1, 2, …` (id 101, 102, 103, 104, 105, 106, 106, 108, …) — variasi sapaan menurut **pencacah persisten**, jenuh pada nilai besar. `0xc` hanya dipakai di `act_r`, `charselect` (entri 0 dan 3), `system.bin` (entri 0 dan 1).

### 11.11 Fungsi bernomor (target 6) — dari kode
| func | handler | arti | label |
|---|---|---|---|
| `0x14` | `g_UiEnabled = 0` | matikan kontrol/menu sistem (UI interaktif); `0x13` menyalakan bila `DAT_0064a358 ≠ 0` | K; arti "UI" [D] (dibaca ±40 fungsi UI) |
| `0xa` | `0x0043d620` case 10 | `g_ScriptWaitState=1`; `a0==0` → `PostQuitMessage`; `a0≠0` → `RequestExitSequence` | K |
| `0x4e` | `Func4e_ClearImageLayer` `0x446d80` | `(layer, segera)`: kosongkan layer gambar (tabel `0x57f148`, stride `0x1c4`, objek `0x641178`); `layer = −1` = semua | K |
| `0x17b` | `Func17b_ClearAnimObject` `0x44ad80` | `(id)`: hapus objek animasi tabel `0x640950` (stride 12; properti `0x62f438`, stride `0x140`); `−1` = semua | K |
| `0x15e` | `0x43d620` case `0x15e` | `g_SysRegs[a0] = a1` | K |
| `0x122` | `Func122_HideSprite` `0x44b610` | sembunyikan sprite `layer` (−1 = semua) dengan fade; `a3 == 0` → tunggu (`0x200`, jenis `0xf`) | K |
| `0x123` | `Func123_SwapSpriteLayers` `0x44b920` | **tukar** dua blok properti layer (`0x39` dword) `a0↔a1`, lalu pudarkan keduanya dalam `a2`; `a3 == 0` → tunggu (jenis 1) | K |
| `0x126` | `Func126_RemoveSpriteNow` `0x44be50` | buang sprite `layer` (−1 = semua) segera (`a1` selalu 1 di data) | K |
| `0x127` | `Func127_MoveSprite` `0x44bfe0` | simpan `(dx,dy)` di properti layer lalu gerakkan dalam waktu `a1`; `a5 ≠ 0` → tunggu (jenis 1) | K |
| `0x13a` | `Func13a_SpriteEffect` `0x44d970` | efek pada layer: `kind` (0..6) → bendera `{0,0x10,0x20,0x80,0x100,0x200,0x100000}`, nilai `a0*256/100`; `a5 ≠ 0` → tunggu (jenis 0xe). `a2` = kind: 390× kind 3 | K; arti visual [?] |
| `0x13c` | `Func13c_WaitSpriteAction` `0x44dc10` | `(layer, selesaikanSekarang)`: `a1 == 0` → tunggu aksi layer (jenis 0); `a1 ≠ 0` → kirim pesan `0x1e` ke objek | K |
| `0xc0` | `0x4446c0` | transisi (dissolve layar penuh `800×600`: parameter `(0,100,100,400,300)`); `a1 == 0` → tunggu (`0x80` tipe 0) | K |
| `0xd6`,`0xe0–0xe5`,`0xeb` | `0x444df0`, `0x445090`… | transisi lain; semuanya `if (!wait) {state=0x80, tipe=0}` | K; wujud efek [?] |
| `0xf5` | `0x443f70` | kecepatan `(a1==1 ? 1 : (a1&0xffff)*3/5)` + tunggu (`0x80` tipe 2) bila `a4 ≠ 0` | K |
| `0x16a…0x16f` | §11.8 | | V |
| `0x160–0x169` | §11.7 | | K+V |
| `0x7` / `0x8` | `0x44f070` / `0x44f1a0` | menu mode ulang (`ReplayMode.bin`) / event (`EventMode.bin`): 5 bendera dari bit `a0` | K |
| `0x159` | `0x445600` | pesan: nama = `strings[2]` (→ `0x631178`), teks = `strings[3]` (→ `0x630d78`), `a0` = id karakter (`0x632278`), `a1` = id sprite (`0x63227c`); `g_ScriptWaitState = 4`. Prediksi lama **cocok** | K |
Fungsi stub (`goto` saja di dispatcher) tidak dibahas; sebagian (mis. `0x15f`, `0x34`) mengembalikan nilai lewat EAX yang tidak dipulihkan dekompiler [?].

### 11.12 `CPack` (opsional) [K]
- Arsip `.pac`: `CPack_Open` `0x00528960`: magic `PAC`, jumlah entri, ukuran indeks; indeks di-**NOT** per byte lalu dekompres (`0x4ff500`); record `0x4c` byte (nama `0x40`, lalu 3 dword); tipe pak 4 = per-ekstensi (ekstensi audio/video: tipe 0 mentah; selain itu tipe 3) [D].
- Semua entri masuk satu peta nama (`std::map<string,…>`, pembanding **`lstrcmpiA`**) lewat `insert` yang **tidak menimpa** (`0x004992d0`) ⇒ **entri yang didaftarkan lebih dulu menang**, juga untuk nama ganda dalam satu arsip. Perilaku lama `CintaiAkuReaderLibrary` ("terakhir menang") berbeda.
- Urutan pembukaan (`FUN_00436d00`, 20 slot): 8 slot patch dari `system.dat` kolom 73–80 (urutan antar-patch [?]), lalu `Voice, Stand, Face, Thumbnail, System, Script, Bgm, Visual, Movie, Se, Config`. Bila arsip gagal dibuka dan slot bertanda "boleh folder", `CPack_ScanDir` `0x00529020` memindai folder bernama sama (berkas lepas).
- Dampak pada data ini (diuji, `Phase4bPackTests`): `Face.pac` 5.769 grup nama ganda (4.652 identik, **1.117 beda isi**: engine memakai entri pertama, perilaku lama yang terakhir); `Bgm.pac` 58 grup dan `Voice4.pac` 7 grup (semua identik, tak berpengaruh); `black.bmp` ada di `System.pac` dan `Visual.pac` (beda isi): **engine memakai `System.pac`** (urutan engine), perilaku lama `Visual.pac`. API baru `CintaiAkuReaderLibrary(policy: .firstWins)` / `openFolderEngineOrder`; **default tidak diubah**.

### 11.13 Silang-uji prediksi (`ghidra-targets.md`)
| prediksi | hasil |
|---|---|
| ≥ 145 handler; `argc` per handler = tabel `funcs` | **cocok sebagian**: dispatcher 405 id; script memakai **158** fungsi (bukan 145; 13 tersembunyi), `argc` tetap per fungsi (diuji). `argc` tidak tersimpan di handler (handler membaca larik argumen); angka `argc` hanya dari operand CALL |
| `0x159`: 4 argumen, nama = a2, teks = a3 | **cocok** (string menurut posisi argumen; a0, a1 = int) |
| `0x16a`: nama script + id entri, id ada di tabel | **cocok** (`CDecode_FindEntry` pada id) |
| `0x180` ↔ `bgm.dat`, `0xae` ↔ `visual.dat`, `0x120` ↔ `stand.dat` | **tidak diverifikasi di kode** (a0 dilewatkan lewat register tersembunyi di dekompilasi); tetap terverifikasi di data (§9) |
| opcode 7 dan 44 selalu sama jumlahnya; 4 dan 6 juga | **cocok**, dijelaskan: CALL+SETLINE per panggilan; PUSHREG/POPREG berpasangan |
| `act_r` hanya dicapai dari luar (`event.dat` tipe 1) | **tidak lengkap**: ada jalur kedua, entri 0 acak saat keluar; hipotesis "percakapan keluar acak" **terbukti** |
| `act_t` entri 29 acak (CRandom) | **tidak cocok**: pencacah persisten (tabel flag 160[13]) |
| `system.dat` kolom 65/67/69 = tiga slot script | **terbukti**: pasangan (nama, entri) dengan 66/68/70; slot 1 = boot, 2 = kembali ke judul, 3 = keluar (`act_r`) |
| entri 27/28 | **cocok**; 27 (ENTRY) NOP + operand = id entri; 28 (END) hentikan |

### 11.14 Perubahan di Ghidra (anotasi; berkas `Majikoi.exe` tidak diubah/dijalankan)
Fungsi (rename): `WinMain_Entry 0x41bd80`, `CNeXAS_Init 0x4366b0`, `LoadConfigPacTables 0x401fe0`, `ParseDatTable 0x411ad0`, `LoadScriptEntry 0x43c080`, `SaveScriptReadFlags 0x43c220`, `LoadScriptReadFlags 0x43c520`, `UpdateScriptRunner 0x43cb80`, `UpdateAppMode 0x425fb0`, `CExit_OnClose 0x41b540`, `RequestExitSequence 0x44f3b0`, `CExit_ctor 0x45d0f0`, `CScript_CallFunction 0x43d620` (prototype `int (void*, int, uint*)`), `CScript_vCallFunction 0x41fd70`, `CScript_ctor 0x41fd50`, `CDecode_ctor 0x5204c0`, `CDecode_LoadScript 0x5205d0`, `CDecode_Step 0x51fa10`, `CDecode_RunUntilYield 0x5202f0`, `CDecode_FindEntry 0x51f4b0`, `CDecode_JumpLocalLabel_op1_op2 0x51f040`, `CDecode_GotoLabel30_op31 0x51f1e0`, `CDecode_FwdLabel32_op33 0x51f170`, `CDecode_FwdLabel57_op58 0x51f250`, `CDecode_FwdLabel38_op39_op59 0x51f2c0`, `CDecode_GotoLabel36_op37 0x51f330`, `CDecode_GotoLabel41_op42 0x51f3a0`, `CDecode_SeekStatement 0x51f410`, `CDecode_BindEntryArgs 0x51f6b0`, `CDecode_SnapshotVars 0x51f660`, `Func16a_GotoScript 0x44a390`, `Func16b_GotoEventRow 0x44a400`, `Func16c_GotoEntryLocal 0x44a520`, `Func16d_CallEffectScript 0x44a590`, `Func16e_CallEntryLocal 0x44a690`, `Func16f_Return 0x44a770`, `CRandom_Next 0x481350`, `SaveConfigDat 0x408930`, `LoadConfigDat 0x4083f0`, `Func07_ReplayModeMenu 0x44f070`, `Func08_EventModeMenu 0x44f1a0`, `Func4e_ClearImageLayer 0x446d80`, `Func122_HideSprite 0x44b610`, `Func123_SwapSpriteLayers 0x44b920`, `Func126_RemoveSpriteNow 0x44be50`, `Func127_MoveSprite 0x44bfe0`, `Func13a_SpriteEffect 0x44d970`, `Func13c_WaitSpriteAction 0x44dc10`, `Func17b_ClearAnimObject 0x44ad80`.
Data (rename): `g_ScriptWaitState 0x57eeec`, `g_AppMode 0x632cec`, `g_AppModeSub 0x57eee8`, `g_ExitScriptRunning 0x57ee48`, `g_SilentReplay 0x57eedc`, `g_UiEnabled 0x57eec9`, `g_RandSeed 0x57a7e0`, `g_SysRegs 0x6311bc`, `g_CallDepth 0x632270`, `g_CallFrames 0x62dfb8`, `g_CurScriptName 0x630878`, `g_CurEntryId 0x632164`, `g_Ctx 0x632ce8`, `SysDat_c0_Row 0x64a658`, `SysDat_c65_Script1Name 0x64a93c` … `SysDat_c73_ArchiveNames 0x64a9d4`, `g_FlagTab_160_161 0x64b45c`, `g_FlagTab_162_163 0x64b474`, `g_FlagTab_164_165 0x64b4a4`, `g_FlagTab_166_167 0x64b48c`, `g_FlagTab_168_169 0x64b51c`. (Pemanggilan `rename_data` melaporkan "attempted"; beberapa nama data mungkin tidak tampil bila alamat tak berlabel.) Tidak ada komentar/tipe lain yang diubah.

### 11.15 Yang belum diketahui
1. Arti opcode 44 (`SETLINE`, `CDecode+0x210`): hanya disimpan di jalur yang diperiksa [?].
2. ~~Nilai kembali `0x34`, `0x15f`, `0xc`, `0x86`, `0x87`, `0x8e`~~ — **terjawab di fase 5 (§12)**. Masih terbuka: jalur hasil pilihan `0xa9` (nilai kembali CALL = 0), nilai kembali `0xab`.
3. Wujud visual tiap efek `0xc0…0xf9`, `0x13a kind`, arti `0x120 a5` bit 16; pemetaan tipe 0..0x15 → kelas `CFade`.
4. `CCounter`, `CScriptObject`, `CScriptObjectGroup`; peran bit tunggu `0x800…0x1000000`; arti `DAT_00632ae0`; urutan antar-patch (8 slot) di `CPack`.
5. Arti `act_t` kolom dan hubungan pencacah 160[13] dengan menu lain.

### 11.16 Alat dan tes baru
- `ScriptVM.swift`: `VMInstruction`, `VMOpcode` (nama + jenis), `ScriptFile.instruction(_:)`/`instructions()`/`statementCount()`, `ScriptEntry.parameterVariables/Defaults`, `ScriptInterpreter` (+ `ScriptHost`), `VMDisassembler`; `CintaiAkuReaderLibrary(policy:)` dan `openFolderEngineOrder`.
- `cintaiakureader-cli disasm <folder|pac> <script.bin> [idEntri | @dari] [jumlah]`.
- Tes: `ScriptVMTests` (13) dan `Phase4bPackTests` (3). Total 65 tes lolos (49 lama tidak diubah). Tes mencakup: tampilan instruksi (3.314.178 instruksi), histogram opcode, tumpukan argumen (224.863 CALL, 158 fungsi), lompatan (2.983), penanda pernyataan, indeks variabel, parameter entri, argumen vs parameter, `0x16f` di `effect.bin`, eksekusi 713 entri lurus (56.794 CALL dibandingkan dengan ekstraktor lama), eksekusi `act_r` entri 0 (2.650 skenario), pasangan kolom `system.dat`.

## 12. Fase 5 — nilai kembali dispatcher (disassembly `0x43d620`) [V]

Dekompilasi `CScript_CallFunction` kehilangan nilai kembali karena pembersihan cookie. Disassembly lengkap (4.128 instruksi) menunjukkan: **nilai kembali = register ESI**, disalin ke EAX di epilog bersama; ada empat epilog:
| epilog | isi | nilai kembali |
|---|---|---|
| `0x43d8b4` (dipakai hampir semua case `break`) | `... CALL eh_vector_destructor; XOR EAX,EAX` | **0** |
| `0x43d843` | `XOR ESI,ESI` | 0 |
| `0x43d74d`, `0x43d875`, `0x43d99a` | `MOV EAX,ESI` | **nilai ESI yang diset case** |
Tabel lompat: `JMP [func*4 + 0x440cf0]`, 405 entri (`CMP func,0x194`). Di prolog `ESI = this (CScript*)`, `EBX = g_Ctx`, `EDI = -1`, `EDX = 1`, `EBP = args`.
Fungsi yang dipakai script dan kini terbaca:
| func | nilai kembali (dari instruksi) | label |
|---|---|---|
| `0xc(n)` | `seed = seed*0x343fd + 0x269ec3; ((seed>>16) & 0x7fff) % n` (`IDIV` bertanda) → `[0, n)` | V |
| `0x15f(i)` | `g_SysRegs[i]` (`MOV ESI,[i*4 + 0x6311bc]`); pembaca `0x15e` | V |
| `0x33()` | `(0x57ee4a ≠ 0 ∧ 0x57a754 ≥ 0) ? 1 : 0` (mode ulang) | V |
| `0x34()` | `(0x57ee4a ≠ 0 ∧ 0x57a758 ≥ 0) ? 1 : 0` (mode event); 158× di data, 106× di `act_r` | V |
| `0x161/163/165/167/169(i)` | `tabel[i]` dengan pemeriksaan batas (`tabel` = `0x64b45c` dst., §11.7) | V |
| `0x86(layer)` / `0x87(layer)` | properti layer gambar `[0x57f1e0 + layer*0x1c4]` / `[0x57f1e4 + …]` (pembaca `0x84`-keluarga) | V (arti properti [?]) |
| `0x8e(layer)` | `(layer[0x57f1a8] ≠ −1) ? 1 : 0` ("layer gambar terisi") | V |
| `0xa9(a0..a3)` | **CALL = 0** (epilog `XOR EAX,EAX`); `a0&0xff`→`0x632460`, `a1≠0`→`0x632458` (kursor awal), `a2`→`0x63245c` (batas waktu, frame = `(a2&0xffff)*3/5`), `a3`→`0x632464`; membuat `CSelectMenuManager` (`SelectMenu.spm`; label dari `0x6308b8`, 16 × 0x40 byte, diisi `0xa8`), `g_ScriptWaitState = 0x20000` | V untuk argumen dan nilai CALL; jalur hasil pilihan [?] |
`0xa9`: karena CALL mengembalikan 0 padahal script menyimpannya ke variabel lalu membandingkan 0,1,2…, hasil pilihan harus masuk lewat jalur tak langsung (dugaan: menu menulis A/variabel sebelum VM melanjutkan; penulisnya tidak ditemukan). `0xab` (`FUN_0044afe0`) belum dibaca.
`0x34` dan `0x33` tidak dipakai state galeri di player; keduanya mengembalikan 0 di luar galeri (`DAT_0057ee4a` = 0 setelah reset, `FUN_00438430`).

## 13. Fase 6 — hasil pilihan, fungsi UI judul, geometri `.spm`, overlay `0xae`, jendela pesan

Label: **[V]** terverifikasi (kode exe dan/atau data konsisten, diuji), **[K]** dugaan-kuat, **[D]** dugaan, **[?]** belum diketahui. Angka dari `cintaiakureader-cli spmstats|bgstats` dan tes.

### 13.1 Ringkasan
| bagian | hasil |
|---|---|
| A. penulis hasil `0xa9` | ditemukan: `CSelectMenuManager_Update` `0x463fb0` menulis register A (`CScript+0x1f8`) [V] |
| A. `0xab` | `CSelectButtonManager`: callback entri dijalankan dengan (jenis, id layer), lalu A ← id layer [V] |
| B. fungsi UI judul | boot dari slot pertama `system.dat`: **90 CALL, 90 didukung** (sebelumnya 63/90); berhenti di menu `0xab`; layar judul tampil (5 tombol, digambar dari `TitleMenu.spm`) |
| C. `.spm` | tata letak penuh [V]; 6.631/6.631 berkas habis tepat di EOF; sprite varian ≠ 0 = badan + bagian di rect `dest` [V] |
| D. `0xae` | overlay = `visual.dat` kolom 9 di offset kolom 10/11 (sudut kiri-atas) [K]; efek samping flag `0x162` [V] |
| E. jendela pesan | aset nyata: `messageline.png`, `messageicon.png`; posisi/waktu tampil [D] |

### 13.2 Hasil pilihan `0xa9` dan `0xab` — [V]
CALL `0xa9`/`0xab` mengembalikan 0 (§12) karena hasil ditulis **tak langsung ke register A** (`*(g_Ctx+4) + 0x1f8`, objek `CDecode`) saat objek menu berjalan (`g_ScriptWaitState` = `0x20000` untuk `0xa9`, `0x40000` untuk `0xab`; `g_AppMode = 1`). Sesudah menu selesai, VM melanjutkan dengan A terisi; `FUN_0041fd90` menjalankan ulang pernyataan dengan panggilan ditekan supaya `pc` kembali tepat di sesudah CALL (script menyimpan A ke variabel lalu membandingkannya).
| item | alamat | isi |
|---|---|---|
| `Func_a9_RunChoiceMenu` | `0x44ae40` | a0&0xff → `0x632460` (batal diizinkan), a1 → `0x632458` (kursor awal), a2 → `0x63245c` (batas waktu; `a2==1` → 1, selain itu `(a2&0xffff)*3/5` frame), a3 → `0x632464`; membuat `CSelectMenuManager` (0x1d8 byte) |
| `CSelectMenuManager_ctor` | `0x463bc0` | vftable `0x5544e4`; memuat `SelectMenu.spm`; satu tombol per label non-kosong di `0x6308b8` (16 × 0x40 byte, diisi `0xa8`); lebar tombol `max(300, panjang·ukuranFont/2 + 20)`, jarak 50, terpusat x=400 |
| **`CSelectMenuManager_Update`** | **`0x463fb0`** (vtable slot 0) | **penulis A**: `−1` (batal), `−2` (waktu habis), atau hasil tombol terpilih (`vtable+0x38`) = **indeks slot** (urutan label `0xa8`, 0-based) |
| `Func_ab_RunLayerMenu` | `0x44afe0` | a0 → `0x632274` (entri callback), a1 → `0x6323dc` (layer awal), a2 (byte) → `0x6323e9` (batal diizinkan), a3 → `0x6323e0` (batas waktu), a4 → `0x632468` (matikan UI); membuat `CSelectButtonManager` |
| `CSelectButtonManager_ctor` | `0x462100` | `CSelectButtonManager::vftable`; layer awal harus punya `+0x656 ≠ 0` (dari `0x6c`); mencatat `g_CurEntryId` dan posisi pernyataan untuk dipulihkan |
Klik tombol layer: entri callback dijalankan dengan parameter (jenis 2, id layer) sampai END, posisi dipulihkan, lalu **A ← id layer**; batal (klik kanan) → callback jenis 3 dan **A ← −1**.
Pengujian (`ChoiceTests`): 4 script cerita berbeda yang mencapai `0xa9` (entri `act_t` 105, `act_b` 1008, `act_e` 4002, `act_p` 10): setiap slot menghasilkan lompatan pertama **berbeda** (jumlah jalur berbeda = jumlah slot). Menu judul: 5 tombol → 3 hasil berbeda (2 tombol kembali ke menu `0xab`).

### 13.3 Fungsi UI judul (boot) — handler di `0x43d620`
| id | handler | arti | label |
|---|---|---|---|
| `0x45` | `FUN_00445c20` | gambar bagian `.spm`: a0 layer, a1 nama berkas (string), **a2 indeks bagian**, a3 x, a4 y, a5 (=9 pada kelima panggilan; arti [?]) | indeks bagian dan (x, y) [V data]; jangkar = pusat tombol [K] |
| `0x6c` | `FUN_00448e10` | a0 layer; a1 → `layer+0x656` (bisa diklik), a2 → `+0xe0` (aktif); a3 [?] | [V] |
| `0xab` | `Func_ab_RunLayerMenu` `0x44afe0` | menu tombol layer (§13.2) | [V] |
| `0x64` | `FUN_00448940` | menerima (layer, a4 ≠ 0, a5 ≠ 0); nama "efek layer gambar" dan arti flag tunggu adalah dugaan; efek tidak ditiru | cut [D] |
| `0x6e` | `FUN_00448ea0` | menerima (a1 ≠ 0); nama "tunggu aksi layer" dugaan; tidak ditiru | cut [D] |
| `0x11`, `0x12` | metode vtable objek `DAT_00640920` (`+0xc` / `+0x10`) | kontrol objek (nama "audio" dugaan); tidak ditiru | cut [D] |
| `0xaf` | `FUN_00450310` | tanpa argumen; arti [?] | tanpa efek di player [D] |
| `0x2e` | `FUN_0044f700` | isi register sistem dengan waktu lokal (tahun, bulan, hari, jam, menit, detik pada indeks a0..a5) | [V] |
| `0x1e` | `FUN_004095d0` | suara sistem `SystemVoice<set:02d><idx+1:02d>.ogg` (System.pac) | [V] |
| `0x0` | `FUN_0044e700` | menerima daftar argumen string; arti [?] | tanpa efek di player [D] |
| `0x17e` | `FUN_00442320` | BGM (varian), argumen a1, a2, a4 | dugaan |
Hasil uji (a) boot (`system.bin` entri 0): **90 CALL, 90 didukung (12 cut, 30 dugaan)**, 2 `rand`, berhenti di menu `0xab`; layar judul tampil: lima animasi `TitleMenu.spm` bagian 0,1,2,3,5 di (294,464), (294,509), (510,464), (510,509), (400,554), lima tombol yang bisa diklik.
Alur sesudah klik tiap tombol (dijalankan otomatis 40 klik; fungsi yang belum didukung, jumlah panggilan): tombol 14 → menunggu klik cerita, **748 CALL**, tidak didukung `0x84`×103 `0x6d`×22 `0x7e`×16 `0x26`×6 `0x131`×5 `0xb2`×3 `0x177`×3 dan 11 id ×1 (`0xb0 0xd7 0xc3 0x1 0x4f 0x27 0x91 0x18e 0x23 0xd0 0xcf`); tombol 15 → kembali ke menu (93 CALL, `0x3`×1); tombol 16 → pilihan `0xa9` (194 CALL; `0x6d`×22 `0x91` `0x177`); tombol 17 → kembali ke menu (93 CALL, `0x4`×1); tombol 19 → keluar (`quit`, 128 CALL; `0x91` `0x177`).

### 13.4 `.spm` — `CAnime::Load` `FUN_0052d850` [V]
Rantai pemanggil: `FUN_0041f250` → `FUN_0052f2f0` (cache `CAnimeManager`) → `FUN_0052f1a0` → **`CAnime_Load_Spm` `0x52d850`**; pembaca berkas: `CFile_ReadN_EAXsize` `0x5243a0` (ukuran di EAX, tujuan di tumpukan) dan `CFile_ReadCString` `0x5244a0` (baca byte sampai NUL). Rekaman di memori: bagian 0x58 byte (vektor di `this+0xc`), sel 0x38 byte (di `bagian+0x10`), nama 0x28 byte (di `this+0x3c`), gerakan 0x40 byte (di `this+0x24`).
| bagian | bacaan (urut) | tujuan di memori |
|---|---|---|
| magic | string NUL "SPM VER-2.00" (dibanding `0x49aab0`) | — |
| jumlah bagian | u32 N | vektor 0x58 byte |
| bagian (N×) | u32 K → `+0x00`; u32 → `+0x1c` (lebar); u32 → `+0x20` (tinggi); 16 byte → `+0x24` (rect); u32 → `+0x34`; `+0x38`; `+0x3c`; u32 mask → lokal | `0x52db64…0x52dcf0` |
| entri mask | tiap bit i di mask: 28 byte → `bagian+0x4c + i*0x1c` (array 32 entri, loop sampai `0x380`) | `0x52dd80…0x52de02` |
| sel (K×) | u32 → `+0x00`; 16 byte → `+0x04` (dest); u32 → `+0x24`; u32 → `+0x28`; 16 byte → `+0x14` (src); u32 → `+0x2c`; `+0x30`; `+0x34` | `0x52de9a…0x52e210` (stride 0x38) |
| nama | u32 M; M × string NUL (elemen 0x28 byte, 3 dword awal 0) | `this+0x3c` |
| gerakan | u32 P (→ `this+0x74`); u32 Q; Q × {string NUL (+4), u32 F (+0), u32 (+0x20), u32 (+0x24); F × {u32 (+0x18 elemen) + P × u32}} | `this+0x24` |
Hasil: `SpmDocument` mem-parse seluruh 6.631 berkas sampai EOF (124 berkas `System.pac` punya ekor 88.171 byte total yang tidak dibaca loader ini). Angka dan keseragaman: [asset-formats.md §4](asset-formats.md). Hipotesis "geometri per bagian + PNG" dibuktikan: `stand.dat` kolom 4 = indeks bagian; bagian variant 0 = 1 sel (badan), variant ≠ 0 = 2 sel (badan + PNG kecil di `dest`); render uji menunjukkan mata/mulut menyambung. **Belum diketahui [?]:** arti 3 dword sesudah rect dan 3 dword akhir sel (0,0,0 / 0,256,0 / 128,256,0), entri mask 28 byte (hanya 13 bagian), isi gerakan (waktu/nilai), ekor System.pac, jangkar absolut di layar (`standpos.dat`, argumen `0x120`), kelas `CStand` yang memakai bagian.

### 13.5 `0xae` dan overlay — handler `Func_ae_SetBackground` `0x4500d0`
Argumen (register: ESI = a0, EBX = a2, EAX = a4): `a0` = indeks `visual.dat`; efek samping **`flag162[a0] ← 1`** (bila 0, lalu `SaveConfigDat`) = tabel "latar sudah dilihat" (pola yang sama dengan `0x164` untuk BGM) [V]; lalu `FUN_00431810` membuat `CVisual` (`CVisual_ctor` `0x423600`): gambar utama = `visual.dat` kolom 8, overlay = kolom 9, dengan flag `a1` (`& 0x10000` cermin horizontal dan `& 0x20000` cermin vertikal pada posisi; bit `0x100000` [?]). Nilai a1 di data (7.213 panggilan): 0 ×7.157, 2 ×28, 11 ×10, 1 ×6, 5 ×5, 7 ×3, 131072 ×1; a2: 100 ×7.179, 30 ×27, 50 ×4, 0/10/60 ×1; a3 = a4 = 100 pada semua panggilan. Arti a1 (selain cermin) dan a2 belum diketahui: player menghitung ("argumen diabaikan") tetapi tidak menerapkannya.
Overlay [K]: 578 dari 961 baris `visual.dat` punya overlay (2.809 dari 7.213 panggilan). Offset (x, y) = kolom 10 dan 11; dibaca sebagai sudut kiri-atas, overlay + offset masuk di dalam gambar utama pada 578/578 baris (sebagai pusat: 198/578). Player menggambar overlay di (x, y) (diskalakan sama dengan latar bila latar bukan 800×600).

### 13.6 Jendela pesan
Aset yang dicari di `System.pac` dan **ditemukan** (semua di `System.pac`): `messagewindow.png` (jendela, sudah dipakai), `messagebox.png` (410×90), `messageicon.png` (245×40: 10 bingkai bunga 20×20 baris atas + 10 baris bawah + ikon panah balik + anak panah), `messageline.png` (586×2), `faceframe.png` (102×102). Dari tangkapan layar game asli (jendela game 666×500 px → kanvas 800×600): garis tipis di bawah **tiap baris teks** (kiri ≈ 161, ≈ baseline+6, jarak = jarak baris 38) dan ikon bunga putih di kanan-bawah jendela (pusat ≈ (753, 567)). Player menggambar `messageline.png` per baris teks dan bingkai 0 `messageicon.png` saat menunggu klik; **posisi (±3 px) dan waktu tampil adalah dugaan [D]** dari satu tangkapan (di tangkapan, pesan penuh sedang menunggu klik dan bunga tampak; apakah selalu tampil belum diketahui). Animasi bingkai tidak ditiru. `messagebox.png` dan `faceframe.png` belum dipakai (tidak terlihat di tangkapan).

### 13.7 Alat dan tes baru
`cintaiakureader-cli spmstats`, `cintaiakureader-cli bgstats`; `SpmDocument` (`Sources/CintaiAkuReader/SpmDocument.swift`); tes: `SpmDocumentTests` (7), `EngineUnitTests` (sprite varian, sel bagian, overlay ×4, hiasan jendela pesan ×3, layar judul), `ChoiceTests`. Perubahan perilaku terhadap fase 5: sprite varian ≠ 0 kini digambar (sebelumnya dilewati); latar ber-overlay kini menggambar overlay (sebelumnya diabaikan); `0x45` kini menggambar bagian `.spm` dengan argumen yang dikoreksi (a2 bagian, a3/a4 = x/y; sebelumnya x/y dibaca dari a2/a3); `0xae` menandai `flag162`.

## 14. Fase 7 — jangkar sprite, fungsi tersisa, rendering teks

Label: **[V]** terverifikasi (kode exe + data/render konsisten), **[K]** dugaan-kuat, **[D]** dugaan, **[?]** belum diketahui. Catatan: dari lima gambar di transkrip fase 6, hanya `ref_3` (tangkapan layar asli, jendela game ~666×500 px) adalah referensi game asli; yang lain adalah render player sendiri.

### 14.1 Posisi sprite `0x120`/`0x121` — [V] (kode) dan [V] (render vs. tangkapan asli)
Signatur handler (disassembly `0x43fd00` dan `0x43fd54`): `Func_120_121 = FUN_0044b1e0(ctx, layer, id, x, y, p1, fade, bool, f1, f2, f3, f4)` (stdcall, **ECX = skala %**):
| argumen script | `0x120` | `0x121` |
|---|---|---|
| a0 | layer (indeks slot `0x6286a8`, stride `0xe4`, **dan indeks baris `standpos.dat`**) | sama |
| a1 | id `stand.dat` | sama |
| a2 | **p1** (arah masuk, 0..8) | **x** (offset) |
| a3 | fade (frame) — 20 pada 47.029 dari 47.275 panggilan | **y** (offset) |
| a4 | bool (tunggu selesai?) 0/1 | **skala %** (ECX) |
| a5 | f1 (flag: 0, 65536, 1, 2, 131072) | **p1** |
| a6 | f2 (100; 30 ×92) | fade |
| a7, a8 | f3, f4 (selalu 100) | bool |
| a9–a11 | — | f1..f3 (100, 30 …) |
`0x120` selalu memanggil dengan x = y = 0 dan skala 100.
Konstruktor `CStand` `FUN_004216a0` (vftable `0x551bb4`; `CCounter` di `+0x668`): **posisi dasar = `standpos[layer]` (baris 12 byte `(x, y, flag)` di `DAT_0064b60c`, 87 baris) + (x, y)**; bila `layer` di luar 0..86, hanya (x, y). Pencari baris `FUN_004231e0` (ESI = indeks). Lalu `p1` ∈ 1..8 = **arah masuk**: posisi awal digeser (1: x−W/16, 2: x+W/16, 3: y−H/4, 4: y+H/4, 5: (x−W/8, y−H/4), 6: (x+W/8, y−H/4), 7: (x−W/8, y+H/4), 8: (x+W/8, y+H/4); W,H = `0x64a75c/0x64a760` = 800×600), kemudian `FUN_00476340` menggerakkan ke posisi dasar selama `fade` frame (`fade==1` → 1, selain itu `(fade&0xffff)*3/5`, dikalikan `(0x20 − DAT_00632ac0)/16`). `p1` = 0 atau ≥ 9: langsung di posisi dasar. **Jadi posisi akhir tidak bergantung pada `p1`.** Kunci urutan gambar: `[+0x98] = (999 − CCounter)·100 + 0x3ea + layer` (naik bersama layer; apakah lebih besar = lebih depan belum diverifikasi [D]).
Data: `standpos.dat` 87 baris = 3 salinan 29 baris; salinan pertama (baris 0–28): `0:(−400,600,1) 1:(1200,600,1)`, lalu pasangan (kiri,kanan) `2:(−900) 3:(1700) 4:(−800) 5:(1600) … 26:(300) 27:(500)`, `28:(400,600,0)` (tengah). Layer terpakai di script (`0x120`): 57 ×17.483 (= tengah, baris 57 = salinan ke-2 indeks 28), 54 ×12.054 dan 53 ×12.035 (pasangan 600/200), 30 ×2.287 dan 29 ×1.452 (di luar layar: x = 1200 / −400, flag 1), 56 ×387 dan 55 ×298 (500/300), 51/52 (700/100), 28 ×172 (tengah salinan 1), … 82–86 (salinan 3). Arti kolom flag [?] dan perbedaan antara tiga salinan [?] (dugaan: tiga kelas ukuran N/L/Z).
Uji terhadap tangkapan asli (adegan `act_r` entri 400, layer 57, `S01_MOMO_0_04A_00_00_N.spm` varian 7): jangkar (400, 600) + rect `dest` badan `(−261,−534,276,10)` menempatkan kepala di y = 66; di tangkapan asli kepala berada di y ≈ 66–68. Penempatan fase 5 (alas gambar rata dengan y=600) 10 px terlalu tinggi dan mengabaikan offset x (+7,5 px).

### 14.2 Fungsi yang tersisa sesudah judul — dari handler `0x43d620` (alamat = handler)
Nilai kembali: **semua id di bawah memakai epilog `break` (`XOR EAX,EAX`) → 0** (dispatcher `0x43d620`, §12). Kolom "wait" = nilai `g_ScriptWaitState` yang diset handler (menunggu efek selesai); player tidak menunggu (efek dipotong), jadi eksekusi lanjut langsung.
| id | handler | argumen script → efek di exe | label | di player |
|---|---|---|---|---|
| `0x1` | `FUN_0044eb70` → `FUN_00438430` | tanpa argumen: simpan flag baca, `memset(0x57f148, 0, 0xb34bc)` (tabel adegan), indeks slot sprite/layer/teks ← −1, `g_CallDepth` ← −1 (frame call dikosongkan), latar `0x632280` ← −1, `0x57ee4a` (mode galeri) ← 0; lalu antrean `0x632dc0` dan 16 antrean `0x638bd0…` dibebaskan | [V] | adegan dikosongkan (BGM tetap), frame dikosongkan, mode galeri 0; antrean (backlog) di luar lingkup |
| `0x3`, `0x4` | `FUN_0044ec00`, `FUN_0044ee70` | membuka layar sistem: `g_AppMode = 0x20`, wait `0x100000`; `0x3` membangun banyak objek UI | [V] struktur, [?] layar mana | **belum didukung** (UI berat); eksekusi lanjut (dalam alur judul kembali ke menu) |
| `0x5`, `0x6`, `0x7`, `0x8` | `FUN_0044eeb0`, `FUN_0044ef90`, `Func07_ReplayModeMenu`, `Func08_EventModeMenu` | layar sistem/menu galeri | [?] | belum didukung |
| `0xe` | `FUN_0044f440` | `(berkas .mpg, 100, 0)`: membuat objek `FUN_0041f590` (kecuali `0x63281c == 2`), wait `0x8000`; 7 panggilan, semua `.mpg` → **video** | [K] | belum didukung (video di luar lingkup) |
| `0x21`, `0x22` | inline | salin string a1 ke buffer global `0x630cb8` / `0x630d38` | [V] salinan, [?] pemakai | noop (dugaan: tak ada pembaca di player) |
| `0x23` | inline | `if (g_AppMode & 0x400) g_AppMode = 1` | [V] | noop |
| `0x26`, `0x27` | inline | `0x6311b9 ← 0`; `0x27(a0, a1)`: `0x6323e4 ← a0`, `0x6323eb ← (a1 ≠ 0)`, `0x6311b9 ← 1` | [V] penulisan, [?] pembaca | noop |
| `0x28`, `0x29`, `0x2a`, `0x2b` | inline | `0x6311ba ← 0/1`; `0x632454 ← 0/1` | [V] penulisan, [?] pembaca | noop |
| `0x6d` | inline | `(layer a0, a1)`: `rekaman[0x57f1a8 + layer·0x1c4] ← a1` (flag; bit `0x100` = frame acak) dan `objek+0x150 ← a1` bila objek layer ada | [V] | noop (objek layer 100 tak pernah dibuat; di data `a0` = 10…17 dan 100) |
| `0x84` | inline + `FUN_00449630` | `(layer, a1, a2)`: `rekaman+0x30 ← a1`; `FUN_00449630`: bila objek layer ada → `objek.vtable+0x7c(a2)`; `a2 < 0` dan bit `0x100` → frame acak `rand % n` (memakai `g_RandSeed`) | [V] | noop (objek tak ada) |
| `0x81`, `0x82` | `FUN_004499b0`, `FUN_004499f0` | tulis rekaman layer (`+0x10/+0x14` skala? / `+0x134/+0x138` pivot, −999999 = tengah) dan objek (`+0x158/0x15c`, `+0x634/0x638`) | [V] penulisan, [D] arti | noop |
| `0x91` | `FUN_00449c90` | bersihkan rekaman dan objek layer teks (`0x5ed6e8…`, `0x644058…`); `a0 < 0` = semua | [V] | noop (layer teks `0x9e` tak didukung) |
| `0x177` | `FUN_0044ac80` | `(layer, a1, a2)`: hapus objek animasi layer (`a0 < 0` = semua; rekaman `0x62f438`, objek `0x640950`), wait `0x1000` bila `a2 ≠ 0` | [V] | noop (objek animasi tak dibuat) |
| `0x17c` | `FUN_0044adc0` | `(a0)`: wait `0x1000` (tunggu objek animasi) | [K] | noop |
| `0x184` | inline | `0x6322c0 ← a1`; volume kanal A (`FUN_0041c940`) | [K] | noop (volume tidak ditiru) |
| `0x18e` | inline | `0x6322bc ← −1`, `0x6322c0 ← 0`; kanal A (`0x64092c`, BGM; `0x18f` = kanal B) dihentikan dan `FUN_0047ef40` | [K] | BGM dihentikan (dugaan) |
| `0xb0`, `0xb2` | `FUN_00450340`, `FUN_00450510` | zoom latar: `0x632294 ← a0·256/100`, `0x632298 ← a1·256/100`, titik pusat, waktu; wait `0x100` bila diminta | [V] penulisan, [D] arti | cut |
| `0x4f`…`0x68` (termasuk `0x4f`, `0x53`, `0x54`, `0x55`, `0x56`, `0x57`, `0x58`, `0x5b`, `0x5c`, `0x65`) | `FUN_00447000` dst. | aksi layer gambar: tulis rekaman target (`+0x38/+0x3c/+0x70/…`), gerakkan objek (`FUN_00476340`) atau efek berwaktu; wait `0x200000` bila bendera terakhir ≠ 0 | [V] pola, [D] jenis efek | cut (keluarga) |
| `0x6f`…`0x7f` (`0x6f`, `0x73`, `0x74`, `0x7e`) | `FUN_00448f00` dst. | `(layer, bool)`: bool = 0 → wait `0x200000` (`ctx+0xc8 = 0x10`); selain itu kirim pesan `0x35` ke objek layer | [V] untuk `0x7e`, [D] keluarga | cut |
| `0xc0`…`0x11f` (a.l. `0xc3 0xc4 0xcf 0xd0 0xd7 0xdc 0xec 0xed 0xee 0xf6 0xf8 0xfc 0xff 0x101 0x102 0x105 0x10b 0x10d 0x116 0x11a`) | `FUN_004447d0`, `FUN_00444c10`, `FUN_00444c50`, `FUN_00444e30`, … | transisi adegan: sebagian menulis `0x6311b8`/`0x632160` dan memanggil `FUN_004321c0`, `FUN_00432260`, `FUN_004327b0`, `FUN_00431e40`; wait `0x80` (`ctx+0xb8` = jenis) bila bendera = 0; `0x10b`–`0x11f` tanpa argumen hanya menunggu jenis tertentu | [V] pola, [D] jenis efek | cut (keluarga) |
| `0x128`…`0x14a` (`0x12b 0x12e 0x130 0x131 0x134 0x139 0x13b 0x140 0x142 0x144`) | `FUN_0044cc30` (`0x131`), `FUN_0044c480` (`0x12b`), … | aksi sprite berwaktu pada layer a0 (`0x131`: tulis `slot+0x88/0x8c/0x90`, mulai efek `FUN_00477b90`/`FUN_00478f40`), wait `0x200` (jenis 8) bila bendera; `0x13b…0x14a` = tunggu aksi sprite jenis tertentu | [V] pola, [D] jenis efek | cut (keluarga) |
Argumen contoh dari alur Start: `0x131(57, 0, 1, 8, 1, 0, 0)` dan `0x131(57, 50, 1, {2,4,8,16}, 1, 0, 0)` (layer sprite 57); `0x84(100, 1…8, −1)`, `0x7e(100, 0)`, `0x6d(10…17, 73)`, `0xb2(100, 0, 0)`, `0x177(−1, 200, 0)`, `0x27(−1, 1)`.
**Cakupan korpus (224.099 panggilan, 145 id berbeda):** sebelum fase 7: terverifikasi 181.267, dugaan 12.739, cut 24.593, tanpa efek 707, **belum didukung 4.793 (77 id)**; sesudah: terverifikasi 181.273 (+`0x1`), dugaan 12.891, cut 27.418, tanpa efek 2.450, **belum didukung 29 panggilan (11 id: `0x3 0x4 0x5 0x6 0x7 0x8 0xe 0x1a 0x2c 0x2d 0x176`)**.
**Uji bertahap (sebelum → sesudah):** boot 90 CALL, 90 didukung (tak berubah; berhenti di menu `0xab`); tombol Start (40 klik): 748 CALL, 12 id tak didukung (dengan `0x84`×103, `0x6d`×22, `0x7e`×16, `0x26`×6, `0x131`×5) → **0 id**; dengan 400 klik: **2.097 CALL, 401 pesan, tidak berhenti**; tombol 15/17: 93 CALL, kembali ke menu, `0x3`/`0x4` ×1 (tak berubah, layar sistem); tombol 16: 194 CALL, pilihan `0xa9`, `0x6d`×22 + `0x91` + `0x177` → 0 id; tombol 19: 128 CALL, `quit`, `0x91 0x177` → 0 id; entri `act_t` 105: 21 CALL, 20 → **21 didukung**, berhenti di `0xa9` (pilihan).

### 14.3 Rendering teks pesan
**Dari exe (`FUN_00467540`, pembuat teks per objek teks; `CreateFontA` di `0x46781c`, `GetGlyphOutlineA` di `0x467874/0x467917`) — [V] dari disassembly:**
| item | nilai |
|---|---|
| `CreateFontA` | tinggi = `[obj+0xbc]`; **lebar = `[obj+0xb8] / 2`**; escapement/orientation 0; **bobot `0x384` = 900**; italic/underline/strikeout 0; charset 0; out-precision 7 (`OUT_TT_ONLY_PRECIS`); clip-precision 0; **quality 2**; pitch/family 0; nama font = buffer global `0x6328b8` (= `system.dat` kolom 13, `MotoyaLMaruM`) |
| glyph | `GetGlyphOutlineA(format 6 = GGO_GRAY8_BITMAP)`: 65 level abu; nilai dibagi 4 (`SHR DL,2`) lalu digabung ke peta alfa; ada penyesuaian untuk bitmap yang tidak sepadan |
| tepi dan penebalan | kode game sendiri (bukan GDI), [V] pola, [D] arti: bila `[0x632994]` = 1 atau 2, peta alfa glyph ditebalkan dengan menjumlahkan piksel tetangga (1 atau 2 kolom), dijepit ke `0x40`; lalu gelombang pemuaian (maks) sejauh `[0x63299c]` dan `[0x632998]` piksel membentuk tepi; warna tepi = `obj+0x134..0x136`; warna isi dicampur per baris dari dua warna (gradasi vertikal: `0x467f26…0x467fe0`) |
| tata letak | objek teks punya `+0xb8` (lebar sel) dan `+0xbc` (tinggi sel); posisi `+0x124…0x130`, offset `+0x13c/0x140` |
`[obj+0xb8]` dan `[obj+0xbc]` datang dari konfigurasi pemain (ukuran teks); nilainya tidak ditemukan di exe (tidak dicari lebih jauh).
**Diukur dari tangkapan layar asli (`ref_3`; jendela game ≈ 666×500 px → kanvas 800×600; pemetaan jendela (667, 454) skala 0,834 dipilih dengan MSE terkecil) — [K] (dugaan-kuat, satu tangkapan):**
| parameter | nilai terukur | dipakai di player |
|---|---|---|
| tinggi sel font | huruf besar 19,5 px (`MotoyaLMaruM`: tinggi huruf besar = 0,7627 em) → **26 px** | `TextStyle.size = 26` |
| advans karakter setengah-lebar | 48 karakter ≈ 528–531 px → **11 px/karakter**; font game monospace (advans Latin tepat 0,5 em = 13 px di ukuran 26) → skala horizontal 11/13 ≈ 0,846 (cocok dengan `lebar = sel/2`, sel = 22) | `TextStyle.cellHalf = 11` |
| garis dasar baris 1 / baris 2 | ≈ 495 / ≈ 533 (jarak 38) | `firstBaseline = 495`, `lineHeight = 38` |
| x awal isi, x awal nama, garis dasar nama | ≈ 176, ≈ 165, ≈ 455 | `textX`, `nameX`, `nameBaseline` |
| isi huruf | gradasi vertikal dari krem-putih (≈ (248,250,243)) di atas huruf ke abu-krem (≈ (160,156,146)) di garis dasar | `gradientTop/Bottom` |
| tepi | gelap ≈ (11,15,5), tebal ≈ 2 px (sebagai bayangan penuh di belakang isi) | stroke di belakang, jari-jari 1,8 px |
| ketebalan | huruf sangat tebal (bobot 900; GDI menebalkan sintetis bila tak ada muka tebal) | isi digambar dengan stroke tambahan 0,9 px |
| spasi di awal baris | tidak digambar (di data ada spasi sesudah `@n`) | dipangkas saat menggambar |
Pengukuran piksel akhir (adegan `act_r` entri 400, layer 57, terhadap tangkapan asli; tes `CINTAIAKUREADER_SPRITE_ENTRY=400`): ekstensi tepi gelap baris 1 = x 175–705 (game) vs 175–704 (player), y 473–500 vs 473–500; pergeseran terbaik baris 1 = (0, 0). MSE rata-rata per piksel (kelabu 0–255²): **sprite 111** (sebelum fase 7: setara pergeseran (−7,−10) = 3.422), latar 65, wajah 295 (potret 190 px lama: tak diukur; ukurannya jelas salah), **teks 2 baris 1.828** dan nama 1.784 (selisih tepi glyph sub-piksel dan gradasi; tak ada ukuran numerik 'sebelum' untuk teks: gaya lama = font 29 putih tipis lebar penuh, baris pertama membungkus jadi 3 baris), panel 1.222, seluruh kanvas 346.

### 14.4 Wajah pada jendela pesan — [K]
Potret wajah (`Face.pac`, 260×260) digambar **ukuran asli (skala 1,0)**, sudut kiri-atas ≈ **(−5, 382)** (±1 px; pencarian skala 0,8–1,2 dan posisi; MSE 853 pada skala 1,0, ≥ 1.100 pada skala lain), terpotong oleh tepi bawah layar, di atas jendela pesan. Fase 5 menggambar 190 px di (0, 410) — salah ukuran.

## 15. Fase 8 — efek berwaktu, transisi, getar, keterangan, bar kontrol

Label: **[V]** terverifikasi (kode exe, dan/atau data konsisten), **[K]** dugaan-kuat, **[D]** dugaan, **[?]** belum diketahui. **Catatan bahan uji:** keempat tangkapan asli (Asli-A…D) yang disebut di brief **tidak terlampir** pada sesi ini (transkrip hanya memuat gambar lama dan keluaran render sendiri), jadi tidak ada ukuran piksel baru; semua yang di bawah berasal dari kode exe dan data, dan butir yang butuh pengukuran piksel (posisi/ukuran teks keterangan, warna teks tombol pilihan, posisi toolbar yang terlihat) ditandai belum terkalibrasi.

### 15.1 Dugaan di konteks butir 2 — terbukti (dari kode), dengan satu koreksi
Pada `CALL 324` alur Start (`message` sesudah `0xbb [0,0]` dan `0x64 [100,50,3,0]`) **keadaan benar menurut exe**: adegan **tersembunyi** (`[0x6311b8] = 1`, warna isi `[0x632160] = 0` = hitam), layer kartu (layer 100) **alfa 0** (fade-out selesai), dan teks tampil sebagai **keterangan tengah-layar** (`0x157 [1,0]` = gaya jendela 1; **koreksi §18.1:** jendela "simple", bukan keterangan tengah-layar) — Asli-A tidak pernah ada. Player lama melewatkan `0xbb` (cut), `0x64` (cut) dan menggambar jendela normal: terlihat latar, kartu yang tak memudar, dan jendela pesan. Koreksi: "fungsi di daftar dipotong" yang relevan bukan `0xb7/0xba/…/0xf/imageLayerEffect` secara umum, melainkan: (1) keluarga transisi `0xba…0xf5` (keadaan tersembunyi + warna), (2) `0x64` (tween alfa layer gambar), (3) `0x157 a0 = 1` (gaya keterangan). `0xb7` hanya menunggu efek zoom latar `0xb2` (kind 3, tak berpengaruh pada hitam). Layer kartu baru dibuat dengan **alfa 0** dan baru terlihat lewat `0x64` [K]: 582 dari 587 `0x44/0x45` diikuti efek pada layer yang sama dalam 8 panggilan; fungsi pemulihan keadaan `RestoreSceneState` (`0x451f40`) memulihkan alfa objek dari alfa target rekaman yang awalnya 0.
Uji: `testStartFlowAtCall324ShowsBlackScreenWithSimpleWindowAndNoCard` (jalankan alur Start sampai CALL 324: overlay penuh, kartu alfa 0, `windowStyle == 1`, piksel hitam di enam titik, keterangan tengah-layar tampil) dan `testCardFadesInThenOutInStartFlow`.

### 15.2 Satuan waktu dan fungsi tunggu — [V]
Semua fungsi berwaktu memakai `frame = (t == 1) ? 1 : (t & 0xffff) · 3 / 5` (`IMUL 0x66666667; SAR 1`): di `Func_0f_Wait` `0x44f570`, `Func_64_ImageAlphaTween` `0x448940`, `Func_131_SpriteShake` `0x44cc30`, `Func_127` `0x44bfe0`, semua transisi. Berarti `t` dalam **1/100 detik bila game 60 fps** (rumus ×3/5 terverifikasi; 60 fps dugaan; ada `timeBeginPeriod`/`timeGetTime` di impor). Bit tinggi `t & 0xffff0000` = mode (`0x10000` = tween berakselerasi, `n(n+1)/2` di `CActionObject_StartAlphaTween` `0x478530`; `0x20000` = jalur lain `FUN_00436410`).
| fungsi | semantik (argumen script) | label |
|---|---|---|
| `0xf(t, a1)` | `[ctx+0xb4] ← frame(t)`, `g_ScriptWaitState = 0x10000` bila frame > 0 (tunggu waktu) | [V] |
| `0x64(layer, t, jenis, alfa%, antre, tunggu)` | tabel jenis `{0,0x10,0x20,0x80,0x100,0x200,0x100000}[a2]` → `rekaman+0xb8`; target alfa `a3·256/100` → `rekaman+0xb0`; `antre = 0` → alfa objek (`CCounter +0x544`) bergerak dari nilai sekarang ke target selama `frame(a1)` (`CActionObject_StartAlphaTween`); `antre ≠ 0` → `FUN_004792a0` (diantrekan; player: mulai setelah tween sebelumnya); `tunggu ≠ 0` → `g_ScriptWaitState = 0x200000` | [V] struktur, [K] bahwa penghitung = alfa |
| `0x7e(layer, nowait)`, `0x6e(layer, nowait)` | `nowait = 0` → `g_ScriptWaitState = 0x200000` (tunggu aksi layer; −1 = semua) | [V] |
| `0x4f(layer, t, x, y, berwaktu, tunggu)` | `rekaman+0x38/0x3c ← (x,y)`; berwaktu = 0: `FUN_00476340` pindah seketika; selain itu `FUN_00478940` tween posisi | [V] struktur, [D] arti (x,y) = sudut kiri-atas |
| `0x84(layer, bingkai, acak)` | `objek.vtable+0x7c(a1)`: ganti bagian/gerakan animasi layer (flipbook di `Effect.bin`); a1 < 0 dan bit `0x100` flag layer = bingkai acak (`g_RandSeed`) | [V] struktur, [K] a1 = indeks gerakan→bagian |
| `0x127(layer, t, x, y, antre, tunggu)` | `slot+4/+8 ← (x, y)` = **offset sprite di atas `standpos[layer]`** (sama dengan x,y `0x121`), bergerak selama `frame(t)·(0x20 − DAT_00632ac0)/16` (konfigurasi kecepatan; player: faktor 1) lewat `FUN_00422f50`; `tunggu ≠ 0` → `g_ScriptWaitState = 0x200` | [V] |
| `0x13c(layer, nowait)` | tunggu aksi sprite | [V] |
| `0x120(…, fade = a3, tunggu = a4)` | sprite baru memudar masuk (`frame(a3)`); a4 = 0 → tunggu `0x200` | [V] |
| `0x122(layer, a1, fade = a2, nowait = a3)` | fade keluar lalu hapus | [K] |
Player: `realtime` (UI) menjalankan efek lewat `advance(frames:)` 60×/detik dan menahan skrip (`.waitingEffect`); klik saat menunggu = lewati efek (dugaan). Tanpa `realtime` (tes, "Jalankan sampai CALL n"): setiap efek langsung ke keadaan akhir dan tidak ada penantian.

### 15.3 Transisi adegan dan keadaan tersembunyi — [V]
Semua handler `0xba…0xef`, `0xf1…0xf4` menulis `DAT_006311b8` (`g_SceneHidden`): **0 = masuk** (adegan terlihat; handler membuat objek transisi `CCrossFade`/`CFade`/`CCurtainFade`/`CMosaicFade`/`CRuleFade`/`CScrollFade`/`CTurnFade`/`CWaveFade`) atau **1 = keluar** (adegan disembunyikan, diisi warna `DAT_00632160` = `0` hitam atau `0xffffff` putih). `0xae` juga menulis 0 (`FUN_004500d0`). Pembaca: `RestoreSceneState` `0x451f40` (pemulihan, `FUN_00431ce0` masuk / `FUN_00431d90` keluar-hitam / `FUN_00431ef0` keluar-putih) dan `DAT_0057ee49` (cermin untuk renderer). Pemindaian exe (penulisan `C6 05 b8 11 63 00 imm8` dan `C7 05 60 21 63 00 imm32` per handler):
| jenis | id fungsi |
|---|---|
| keluar-hitam (10) | `0xbb 0xc2 0xc9 0xd0 0xd7 0xe1 0xe3 0xe8 0xea 0xec` |
| keluar-putih (13) | `0xbd 0xbf 0xc4 0xc6 0xcb 0xcd 0xd2 0xd4 0xd9 0xdb 0xde 0xe5 0xee` |
| masuk (sisanya dari `0xba…0xef`, `0xf1…0xf4`) | `0xba 0xbc 0xbe 0xc0 0xc1 0xc3 0xc5 0xc7 0xc8 0xca 0xcc 0xce 0xcf 0xd1 0xd3 0xd5 0xd6 0xd8 0xda 0xdc 0xdd 0xdf 0xe0 0xe2 0xe4 0xe6 0xe7 0xe9 0xeb 0xed 0xef 0xf1…0xf4` (daftar tepat di tes `testTransitionTableMatchesExeScan`) |
Argumen: waktu = `a0` (frame = rumus 15.2); bool "jangan tunggu" pada indeks per id (`0xba…0xc0, 0xcf…0xd5, 0xe0, 0xe1`: a1; `0xc1…0xc6`: a5; `0xc7`: a9; `0xc8…0xcd`: a6; `0xce`: a11; `0xd6…0xdb, 0xdd, 0xde, 0xe2…0xea, 0xf1, 0xf2`: a2; `0xdc, 0xdf, 0xeb…0xef`: a3; `0xf3…0xf5`: a4). `0xf0` dan `0x10b…0x11f` = tunggu transisi (`g_ScriptWaitState = 0x80`, `ctx+0xb8` = jenis). `0xf5` tidak menulis bendera (dugaan: transisi silang, diperlakukan sebagai masuk).
Jenis efek (wipe/mosaik/gulung/gelombang/aturan) **tidak ditiru**: semua dihampiri fade; keadaan akhir dan waktu benar. Player: keluar → `scene.hidden = true`, `overlayAlpha` 0 → 1 selama waktu; masuk → bila ada adegan lama (disalin saat `0xae` ketika adegan terlihat) crossfade `crossAlpha` 1 → 0, selain itu `overlayAlpha` → 0. Urutan gambar: latar, sprite, **penutup**, gambar berkas (kartu di atas penutup), pesan/keterangan.

### 15.4 Getar — `0x131` [V] struktur, [D] bentuk gelombang
`Func_131_SpriteShake` `0x44cc30` (layer a0, durasi a1, bendera a2, amplitudo a3, periode a4, antre a5, tunggu a6; urutan register dari disassembly case `0x43fffb`) memanggil `CActionObject_StartShake` `0x477b90` pada objek sprite: penghitung amplitudo `+0x57c` dari `start` ke `target` selama durasi: **a1 > 0 → amplitudo a3 meluruh linear ke 0**; **a1 = 0 → amplitudo tetap a3**; `+0x59c ← a2` (bendera), `+0x5a0 ← frame(a4)` (periode, ≥ 1), `+0x5a4 ← 0` (sudut tetap). Pembaruan per frame `CActionObject_UpdateEffects` `0x472470` (fungsi dasar semua objek 0x660-an byte: sprite, gambar, latar): tiap `periode` frame memilih arah baru: bit bendera `0x4` → 0°, `0x10` → 90°, `0x2` → 180°, `0x8` → 270°, `0x14/0x12/0x0a/0x0c` → diagonal, bit `0x80` → sudut tetap `+0x5a4`, **tanpa bit arah → sudut acak `g_RandSeed >> 16 & 0x7fff`** (satuan 1/65536 putaran, tabel sin/cos `0x68b808`/`0x64b808` berskala 1024 = 1,0, diisi saat jalan), bergantian dengan sisi berlawanan (`+0x8000`); offset = penghitung × arah / 256 (piksel). Di korpus: **1.187 panggilan**, durasi 50 (892) dan 0 (238), bendera 1 = arah acak (1.142), 16 (21), 2 (16), 4 (7), 8 (1), amplitudo 8 (700) / 4 (328) / 2 (63) / 0 (27) …, periode 1 frame (1.107). Target: **sprite** (objek `+0x640c50`); getar layer gambar/latar memakai mekanisme dasar yang sama tetapi id fungsinya belum diidentifikasi [?]. Player: `ShakeState` (offset sprite `shakeDX/DY`; benih acak dari `RandomSource`; interpolasi kosinus antar titik: dugaan).
**`Effect.bin`** (`callEffect("Effect.bin", id)`, `0x16d`): 31 entri (id 31–61), 2.818 panggilan, 22 fungsi berbeda: `wait` ×1.166, `0x84` ×1.152, `0x45` ×141, `playSE` ×76, `0x64` ×60, `0x7e` ×58, `return` ×47, `0x4e` ×35, `0xae` ×19, `0xba/0xbb/0xaf` ×7, `stopBGM` ×5, `0x18e` ×5 — **tidak ada fungsi getar di `Effect.bin`**: ia berisi animasi bingkai-demi-bingkai (84 berkas `.spm` berbeda dengan 14–170 bagian; `0x84` a1 maksimum 70) berpasangan dengan SE. `callEffect` dipanggil 1.425× di korpus (id entri: 31 ×378, 38 ×186, 39 ×160, 48 ×101, 49 ×94, 34/35 ×67, 40/41 ×44, 36/50 ×41, 37 ×38, 43 ×29, 42 ×25, 44 ×22, 59 ×18, 55 ×17, 33 ×13, 32 ×9, 57 ×8, 58/47 ×6, 53 ×5, 45/46 ×2, 51/60 ×1).

### 15.5 Cakupan setelah fase 8 (korpus 224.099 panggilan, 145 id)
| tingkat | sebelum fase 8 (akhir fase 7) | sesudah |
|---|---|---|
| terverifikasi | 181.273 | 185.985 |
| dugaan (efek berwaktu: bentuk visual dugaan) | 12.891 | 35.407 |
| dipotong (cut) | 27.418 (≈ 37 id) | **1.345 (36 id)** |
| tanpa efek | 2.450 | 1.333 (`0x84` kini efektif) |
| belum didukung | 29 (11 id) | 29 (11 id) |
Terbesar di antara yang kini dipotong: `0x13a` ×397, `0x12e` ×207, `0x12b` ×198, `0x6f` ×127, `0x53` ×96, `0x55` ×58, `0xb0` ×46, `0x5b` ×28, `0xb5` ×23, `0x58` ×23, `0x54` ×20, `0x140` ×18, `0x11` ×17, `0xf6` ×16 (sisanya ≤ 8). Fungsi yang efeknya **belum jelas**: aksi sprite `0x13a/0x12e/0x12b/0x140`, aksi layer gambar `0x53/0x55/0x5b/0x58/0x54/0x6f` (skala/rotasi/…?), zoom latar `0xb0/0xb2`, `0x11/0x12`, `0xf6…0x105` (tidak menulis bendera adegan). Yang paling sering dipotong dulu (`0x127` ×12.821) kini diterapkan sebagai tween offset sprite.

### 15.6 Aset dan data UI — [V]
**`Interface.spm`** (System.pac; `system.dat` kolom 103) adalah definisi UI berdokumentasi sendiri: 320 bagian dan gerakan bernama (Shift-JIS) yang menjelaskan peran tiap bagian, mis. gerakan 0 jendela pesan (tampilan normal), 1 (tampilan sederhana), 2 garis pesan, 3 jendela nama, 4 bingkai wajah, 5/6 ikon pesan (normal/sudah dibaca; bingkai bagian 300…, 310…), 7 tanda ENTER, 8 tanda sudah dibaca, 9–17 jendela konfirmasi, 18 kotak pesan, 19–31 backlog dan bilah gulir, **32 bar kontrol, 33 bar simpan, 34 bar sistem, 35/36 bar auto/skip, 37/38 tab, 39 bar suara**, 99–110 tombol bar kontrol, 111–123 tombol bar lain, 124–… tab. Id di `system.dat`/`button.dat` = **indeks gerakan**; bingkai pertama gerakan menunjuk bagian (`FUN_0041afb0`).
**`button.dat`** (Config.pac, 310 baris, tipe `2222221`: `x, y, c2, gerakan, gerakan2, c5, label bantuan`): baris 3–13 = bar kontrol (`x` = 25, 55, 95, 135, 175, 215, 255, 295, 335, 415, 495; `y` = 0): kunci bar (99/100), tutup (101), ulang suara (102), pilihan sebelumnya (103), backlog (104), auto (105), skip (106), pilihan berikutnya (107), **simpan (108), muat (109), konfigurasi (110)**; 26 = bar simpan, 27–29 = bar sistem (kembali ke judul, keluar, tutup), 30–32 bar auto (32 = penggeser kecepatan), 33–35 bar skip, 36–43 tab simpan, 44–48 tab konfigurasi, 50–54 suara, 55–59 slideshow, … `CControlBar_ctor` `0x481d50`: **x = `system.dat[187]` = 195**, y awal 600 (bar naik; **y akhir = 600 − tinggi bar = 570**: dugaan), latar `controlbar.png` (605 × 30, **195 + 605 = 800**: rata kanan), tombol = baris 3…13 relatif ke bar, gambar dari `controlbarbutton.png` (580 × 30). `CSystemBar_ctor` `0x484080` (x = `system.dat[190]` = 505). Kapan bar tampil (hover/kunci) belum diketahui [?]; `+0x100 = 0` (tidak terkunci) saat dibuat. Player menggambar bar dari data (posisi dari data, tampil selalu: dugaan), tombol inert.
**Jendela pesan dari data**: `system.dat[117,118] = (19, 428)` = posisi jendela (terukur dulu (20, 425–428)), `[114] = 0` gerakan jendela normal, `[115] = 1` gerakan "sederhana" (dipakai bila mode ≠ 0 dan konfigurasi `0x63294c` ≠ 0); kolom 119–137 = offset nama (145, 30), lebar teks 620, … (arti sisanya belum dicatat). `CMessageWindow_ctor` `0x468730` (mode = `0x157.a0`).
**Tombol pilihan**: bukan `SelectMenu.spm` (berkas itu tidak ada; nama dipakai konstruktor) melainkan bagian 99–101 `Interface.spm` (`selectmenu.png` 55 × 50: kotak tosca terang, tepi terang, bayangan gelap; tutup kiri 8 + tengah 32 diulang + tutup kanan 8; tinggi 47) = persis gaya yang dilaporkan pengguna. Jarak antar tombol 50 (47 + 3), lebar `max(300, panjang·ukuranFont/2 + 20)`. Bagian 102–104 (tinggi 40) adalah keadaan lain (hover/dipilih: belum dicek di kode) [?]. Warna isi/tepi teks tombol belum terkalibrasi.
**Kelas UI/efek di exe (RTTI → vftable → ctor)**: `CSystemBar` `0x5557bc`/`0x484080`, `CControlBar` `0x5551ec`/`0x481d50`, `CSaveBar` `0x55538c`, `CAutoModeBar` `0x55511c`, `CSkipModeBar` `0x55554c`, `CTabBar` `0x55588c`, `CTitleBar` `0x55595c`, `CSoundBar` `0x5556ec`, `CMessageLine` `0x554a14`, `CMessageBox` `0x554944`, `CMascot` `0x55182c` (ikon bunga; `mascot.dat` 37 baris kosong), `CNameWindow` `0x553dec`, `CBackLog` `0x5546a4`, `CCurtainFade` `0x556754`, `CFade` `0x556824`, `CCrossFade` `0x556674`, `CMosaicFade` `0x5569c4`, `CRuleFade` `0x556b74`, `CScrollFade` `0x556d14`, `CTurnFade` `0x556eb4`, `CWaveFade` `0x557054`, `CRadialLine` `0x555a2c`, `CSpeedLine` `0x555bdc`. `Func_2c_AutoSave` `0x4540f0` (`0x2c`) menyimpan otomatis ke `Save\Save%03d.dat` (menggeser slot 100…).

### 15.7 Keterangan tengah-layar — [V] pemicu, [D] ukuran
`0x157(a0, a1)`: a0 = gaya jendela (`DAT_006323c8`; ctor `CMessageWindow` `0x468730` menerima mode): **0 = jendela normal** (4.983 panggilan di korpus), **1 = jendela "simple" (koreksi §18.1; sebelumnya salah dibaca "tanpa jendela, teks keterangan")** (604 panggilan; di alur Start dipanggil sebelum `0x159` pada layar hitam). Player menggambar teks gaya yang sama dengan pesan (font game, tepi gelap, gradasi), **lebih besar (36 px, dugaan) dan rata tengah** di (400, ~300), tanpa jendela, garis, wajah, atau ikon. Ukuran, posisi vertikal, dan lebar bungkus belum terkalibrasi (Asli-A tidak terlampir).

## 16. Fase 8 (D) — kontrol dasar (format sendiri)

Tidak ada yang di sini meniru format game asli (`Save\Script.dat`, `Save%03d.dat`): semuanya format sendiri, disimpan di `Application Support/MajikoiReader` (`PlayerModel.dataDirectory`). Kecepatan dan jeda adalah **dugaan** (konfigurasi teks di exe tidak ditemukan dalam batas waktu: `0x632abc` = kecepatan transisi, `0x632ac0` = sprite, `0x632ac4` = jendela, `0x632ac8` = bar; tak ada pembaca kecepatan teks yang teridentifikasi).
| fitur | perilaku | label |
|---|---|---|
| teks per huruf | **diganti §23.2**: `TextTiming` (1 frame per huruf ASCII, 2 per lebar-penuh pada kecepatan 16); `MessageState.shown` (satuan UTF-16 `displayText`); klik pertama = teks lengkap, klik berikut = maju; tanpa `realtime` teks langsung lengkap; ikon bunga hanya saat lengkap | kecepatan [D], urutan klik [D] |
| auto | **diganti §23.3**: `((2·huruf + 100)·(32 − A))/20 + 1` frame sesudah teks lengkap | [V] |
| skip | tiap frame (≤ 8 klik) melewati efek dan pesan yang sudah dibaca; `skipUnread` melewati semuanya; berhenti di pesan belum dibaca, pilihan, atau menu | [D] |
| sudah dibaca | kunci `skrip#pernyataan` (pernyataan VM saat `0x159/0x15a`); dicatat saat klik maju; disimpan `read.json` | format sendiri |
| backlog | `BacklogEntry(name, text, voice, key)`, maks 200; lembar UI | — |
| simpan/muat | `SaveFile` JSON: skrip, `State` VM (+ variabel dan bendera baca), frame call (efek: skrip + state + variabel; lokal: state), adegan (Codable), `sysRegs`, tabel flag, backlog, kunci terbaca, mode galeri; hanya saat menunggu klik; efek berjalan diselesaikan dulu; muat → `.waitingClick` | format sendiri |
| tombol bar kontrol | backlog (id 7), auto (8), skip (9), simpan (11), muat (12), tutup bar (4) berfungsi; ulang suara, pilihan sebelumnya/berikutnya, konfigurasi, kunci bar **inert** | ditandai |
Uji bolak-balik: `testSaveLoadRoundTripContinuesIdentically` (segmen `act_r` 400: simpan di pesan ke-3, lanjutkan mesin asli dan mesin yang memuat, urutan CALL dan adegan akhir identik; JSON encode/decode sama), `testScriptStateCodableRoundTripKeepsTheSnapshot`.
Struktur simpanan di exe (untuk referensi): `RestoreSceneState` `0x451f40` membangun ulang objek dari tabel rekaman (latar, sprite `0x6286a8`, layer gambar `0x57f1a8`, teks `0x5ed6e8`, animasi `0x62f438`, `0x61ea88`, `0x6176e8`), memanggil `LoadScriptEntry` untuk skrip dan entri saat ini, mengisi ulang BGM kanal A/B (`0x6322bc…`), lalu memilih transisi masuk atau keluar sesuai `g_SceneHidden`.

## 17. Perbaikan bug (fase 8b) — penyegaran UI, polaritas tunggu, overlay hitam, BMP

### 17.1 Akar masalah "teks tidak tampil" / "berhenti menunggu klik" [V — diukur]
- **Mesin tidak pernah macet**: alur Start 400 klik otomatis dan `act_r` 400 klik: 0 kasus "berhenti tanpa pesan/pilihan" (per id fungsi: 0), 0 penantian efek > 3000 frame. Log diagnostik `DIAG:` (`PlayerEngine.diagnoseStop`, `StallEvent`: CALL terakhir + argumen, status, sisa frame efek) tidak pernah terpicu.
- **Penyebab nyata** = `PlayerModel.tick()` hanya menggambar ulang bila status berubah; `shown` (huruf mesin ketik) dan `scene` berubah tanpa status berubah → layar basi (nama tampil, teks kosong sampai klik). Perbaikan: `PlayerEngine.sceneRevision` (naik pada setiap tulis `scene`); `tick()` menggambar ulang bila revisi atau status berubah.
- Sebelum/sesudah (`UIRefreshTests`): gambar basi 40/40 dan 749 → 0. Kecepatan ketik: 2 frame per unit UTF-16 (30 unit/dtk pada 60 fps) [D].
- Tiga dugaan penyebab dari laporan: (a) timer tidak melepas `.waitingEffect` — **terbantah** (uji jam palsu); (b) bendera tunggu terbalik — **terbantah** kecuali semantik "selesaikan sekarang" `0x7e/0x6e/0x13c` (lihat tabel); (c) fungsi cut/noop tanpa sinyal selesai — **terbantah** (0 kasus).

### 17.2 Polaritas bendera tunggu (dari disassembly dispatcher `0x43d620` dan handler) [V]
| fungsi | bool | arti |
|---|---|---|
| `0x7e`, `0x6e`, `0x13c` | = 0 | tunggu efek berjalan |
| | ≠ 0 | **selesaikan efek sekarang** (bukan "jangan tunggu") |
| `0x122` | a3 ≠ 0 | tanpa tunggu |
| transisi `0xba…0xf5` | bool (indeks per id, `TransitionTable`) ≠ 0 | tanpa tunggu |
| `0x64`, `0x4f`, `0x127` | bool terakhir ≠ 0 | tunggu |
| `0x131` | a6 ≠ 0 | tunggu |
| `0x120` | a4 = 0 | tunggu |

### 17.3 Overlay `0xae`: hitam murni = transparan [V dari kode]
- `FUN_004245b0` (CVisual): gambar dasar memakai argumen ke-4 = 0 → slot permukaan `+0x30`; overlay memakai argumen ke-4 = 1 → slot `+0x54` → `FUN_00512410` → slot `+0x50` (`FUN_0051d990`) → untuk mode 0 `FUN_005082c0`: per piksel, alfa (bit 24–31) 0xff = salin, 0 = lewati, selain itu campur. Latar mode 0 disalin polos (`FUN_0050e9d0`).
- Alfa piksel dibuat saat salin ke permukaan 32-bit (`FUN_00512530`, slot `+0x3c`): BMP 24/16/8-bit → RGB (0,0,0) menjadi ARGB 0 (alfa 0), selain itu alfa 0xff (16-bit memakai RGB565); BMP 32-bit → pembaca berkas `FUN_004fcf50` **menimpa alfa setiap piksel dengan 0xff** (alfa berkas diabaikan), sehingga 32-bit selalu opak (hitam murni 32-bit tetap hitam).
- Akibat: berkas overlay (selisih parsial di atas latar hitam murni: `HG030004.bmp` 240×230 @ (127,117), 55.200 piksel, 42.158 hitam murni; `HG030001.bmp` 44×26 @ (264,279)) digambar dengan hitam transparan. Sebelumnya player menggambar kotak hitam opak (artefak persegi di wajah). Implementasi: `BMPDecoder` + `GameAssets.overlayImage`; latar tetap opak. Uji: `OverlayRenderTests` (4714/4714 piksel hitam sama dengan latar, 1446/1446 piksel berwarna menimpa).
- Berlaku untuk lapisan lain? Layer `showImageFile` (`0x44`) memakai jalur gambar objek aksi (bukan CVisual); apakah hitam-transparan di sana belum diverifikasi → tidak diterapkan [belum diketahui].

### 17.4 BMP: tabel per jenis (hanya angka) [V]
| jenis | semua | dipakai `0x44` |
|---|---|---|
| dib=40, 24-bit, tanpa kompresi | 2009 | 69 |
| 32-bit, alfa berkas ≠ 0 | 6 | 4 |
| 32-bit, alfa berkas = 0 | 1 | 0 |
ImageIO tidak membawa kanal alfa untuk ketujuh BMP 32-bit (0 dari 7) → perilakunya sudah sama dengan exe (opak). `GameAssets.image` tetap memakai `BMPDecoder` untuk BMP 32-bit supaya tidak bergantung pada versi ImageIO (`BMP32CorpusTests`: 7/7 opak penuh).
- `MIYA01.bmp`: 24-bit, 800×600, tanpa kompresi (CG opak). `EF_*.bmp`: 24-bit, latar hitam + isi putih.

### 17.5 `showImageFile` (`0x44`, `FUN_00445a50`) — tata letak argumen [V], arti sebagian [belum diketahui]
a2 = x, a3 = y (ke rekaman `0x57f1a8`), a4 = kata bendera layer (nilai 1 pada panggilan MIYA01) disimpan di rekaman `+0x60`; a5 → `+0x70`; a6…a8 → `+0x84…0x8c`; alfa awal 0 (naik oleh `0x64`). Arti bit bendera a4 (mode campur normal/additive/kunci warna) **belum terverifikasi**: tidak ada jalur campur yang dibaca dari bendera ini di handler; tidak ditebak.
- Pembandingan visual dengan game asli untuk momen CALL 1037/1310/1322: tidak ada tangkapan game asli pada momen itu (satu-satunya tangkapan asli `ref_3`) → tidak dilaporkan. Catatan: dalam simulasi headless pada CALL 1310/1322 tidak ada overlay pada latar aktif (gambar render bersih); momen persis tangkapan pengguna bergantung pada pilihan alur.

## 18. Perbaikan bug (fase 8c) — gaya jendela `0x157`, keadaan tersembunyi, kartu teks

**Koreksi atas §15.1 dan §15.7:** tafsir "gaya 1 = keterangan tengah-layar tanpa jendela, teks 36 px rata tengah" **salah** (bukan dari exe; bahan pembanding "Asli-A" tidak pernah ada). Dihapus dari player.

### 18.1 `0x157` (a0, a1): a0 = gaya jendela [V]
- Log: `messageWindowBegin` = **`0x157`** (bukan `0x158`; `0x158` = `messageWindowEnd`). Argumen a1 = 0 pada 5.587 panggilan; **a0 membedakan gaya**: 0 (4.983×) dan 1 (604×). Disimpan di `DAT_006323c8` (`CScript_CallFunction` `0x43ec79`) dan menjadi argumen mode ctor `CMessageWindow` (`0x468730`).
- ctor (`0x468730`) dan `FUN_00468940`: `bagian = FUN_0041afb0( mode ≠ 0 && DAT_0063294c ≠ 0 ? DAT_0064ae54 : DAT_0064ae50 )`. `system.dat` kolom 114 = 0, 115 = 1 (pemetaan alamat→kolom: int 4 byte, string 0x1c byte mulai kolom 9 = `0x64a754`; diperiksa pada `0x64a75c` = kolom 11 = 800). Di `Interface.spm`: gerakan 0 = **"メッセージウィンドウ（通常表示）"** (bagian 0: `MessageWindow.png` irisan atas, 757×167), gerakan 1 = **"メッセージウィンドウ（シンプル表示）"** (bagian 1: irisan bawah (0,168)–(760,336), 760×168, krem-hijau pucat). Jadi gaya 1 = **jendela pesan "simple"**, tetap jendela di posisi yang sama (`system.dat` kol. 117/118 = (19, 428) disimpan untuk kedua mode).
- `DAT_0063294c` (opsi; nilai awal 1 ditulis `0x4081a3` di `FUN_00407fd0`): bila 0, semua gaya memakai gerakan 0. Berkas konfigurasi yang mungkin mengubahnya tidak dibaca player → default 1 [D untuk nilai nyata pengguna].
- Wajah: dugaan awal (rutin `FUN_0041ec50`/`FUN_0041ea20` hanya jalan bila mode jendela = 0 atau opsi = 0 → "tanpa wajah") **dibantah pengguna**: kepala pembicara (CALL 305/324, `message(25, 15971, …)` di gaya 1) harus tampil. Player menggambar wajah pada semua gaya (`testSimpleWindowStillDrawsFace`); fungsi `0x41ec50` rupanya bukan penggambar wajah pesan [K→dibatalkan]. Posisi teks/nama/garis di jendela simple belum dibedakan dari normal [D].
- Korpus (`cintaiakureader-cli winstats`, urutan berkas): gaya 0: 43.222 berpembicara+sprite, 21.070 berpembicara tanpa sprite, 12.165 tanpa nama (4 di antaranya dengan sprite); gaya 1: 12.254 berpembicara, 4.645 narasi tanpa nama, hanya **30** dengan id sprite ≥ 0 (tidak ada hubungan gaya ↔ "tanpa nama"). Di luar jendela (`0x157` belum dipanggil): 44 pesan.
- Player: `SceneRenderer.drawMessage(simple:)` memakai irisan bawah untuk `windowStyle != 0` bila `Options.simpleWindow` (default true), wajah tetap digambar. Uji: `testCall352UsesSimpleWindowNotCenteredCaption`, `testWindowStyleMappingAndOption`, `testCorpusWindowBeginArguments`, `testStartFlowAtCall324ShowsBlackScreenWithSimpleWindowAndNoCard`.

### 18.2 `g_SceneHidden` (`0x6311b8`) [V]
- Penulis: keluarga transisi keluar (`0xbb`, `0xbd`, … = 1 dengan warna isi), keluarga transisi masuk (`0xba`, … = 0), **`0xae`** (`Func_ae_SetBackground` `0x45011d` = 0) dan **`0xaf`** (`FUN_00450310`: `g_SceneHidden ← 0`, `[0x632280] ← −1`, lalu memanggil slot `+0x2c` objek global `0x64110c` bila bukan mode replay) — `0xaf` sebelumnya dianggap noop, kini mengosongkan bendera (16 panggilan di 5 skrip; didahului `0xbb` 3×, `0xbd` 1×) [objek yang dipanggil tidak teridentifikasi → ditandai dugaan]. Pembaca di exe: hanya `RestoreSceneState` (muat simpanan) — pemudaran hitam di layar dilakukan objek transisi, bukan pembacaan bendera ini; bendera player mengikuti tulisannya persis.
- Argumen layer transisi masuk (`0xd6 (100, 1, 0)` = waktu 100, jenis 1, tanpa-tunggu 0) tidak mengubah bendera (`0xd6` menulis 0 seperti keluarga masuk lain).
- Urutan alur Start CALL 316–352 (id fungsi dan keadaan tersembunyi sesudah CALL; diperiksa oleh `testHiddenStateTraceCall316To352`): `316 0x64` f · `317 0x7e` f · `318 0xf` f · `319 0x26` f · `320 0x64` f · `321 0x7e` f · **`322 0xbb(0,0)` T** · `323 0x157(1,0)` T · `324 0x159` T · `325 0x4e` T · `326 0x158` T · **`327 0xae` f** · `328 0xba(100,0)` f · `329 0x157` f · `330 0x159` f · … `340 0x7e` f · **`341 0xbb(0,0)` T** · `342 0xf0` T · **`343 0xae` f** · `344 0xba` f · `345…348` f · `349 0xae` f · `350 0xd6` f · `351 0x157` f · `352 0x159` f. Layar hitam hanya di CALL 322–326 dan 341–342 (satu pesan "keterangan" di antaranya); sisanya adegan terlihat. Pada 327 dan 343 bendera sudah 0 tetapi penutup hitam player (`overlayAlpha`) baru naik ke 0 pada transisi masuk berikutnya (328 dan 344).

### 18.3 Kartu teks `EF_07C_*.bmp` (`0x44` dengan a4 = 0) [V dari kode, pembandingan visual: belum ada tangkapan asli]
- `FUN_00473790` (gambar `CActionObject`): bila `obj+0x150 & 4 == 0` → permukaan `+0x54` (rutin sadar-alfa `FUN_005082c0`: alfa 0 dilewati, 0xff disalin), selain itu `+0x30` (polos). `obj+0x150` = a4 `0x44` (`FUN_0046ce60`: `param_1[0x54] ← flags`; `Func_44_ShowImageFile` menyimpan a4 juga di rekaman `0x57f1a8`). Pemuat mengubah piksel 24-bit RGB(0,0,0) menjadi alfa 0 (§17.3). Korpus: a4 ∈ {0 (94×), 1 (276×)} → **semua** `0x44` lewat jalur sadar-alfa; tak ada yang memakai bit 4.
- Akibat: kartu (latar hitam + teks putih) tampil sebagai **teks putih di atas CG**, bukan pita hitam. Sebelumnya player menggambarnya opak (pita hitam 800×200 menutup CG) — itulah "layar menghitam" pada CALL ~316–320. Uji: `testCardBlackIsTransparentAndTextVisible` (2.649 dari 160.000 piksel pita berubah, 1.766 piksel putih baru), `testFlagBit4DrawsPlainOpaque`.
- a4 juga memilih kelas prioritas-z (`FUN_0047fbc0`): prioritas = layer + {bit 0x80: `0x19653`, bit 2: `0x1926b`, bit 0x40: `0x18e72`, bit 1: `0x18a8a`, lainnya: `2`}; jendela pesan memakai `0x19263`. Jadi a4 = 1 (276×) lebih depan dari a4 = 0 (94×); urutan terhadap sprite belum dipetakan (prioritas `CStand` belum dibaca) → player tetap menggambar gambar berkas sesudah sprite [belum diketahui].

### 18.4 Koreksi pengguna atas §18.3 (kartu `EF_07C_*`)
Pengguna melaporkan dari game asli: kartu di `showImageFile` (CALL 315) **berlatar hitam, bukan transparan**. Pembacaan kode di §18.3 (jalur `+0x54` sadar-alfa, hitam murni 24-bit → alfa 0) memberi hasil sebaliknya; **keduanya belum didamaikan** [?]. Dugaan penyebab (belum diverifikasi): rutin `+0x50` memilih rutin gambar menurut kata mode `obj+0x14c | obj+0x154` yang berubah saat tween alfa (`0x64`) berjalan, dan rutin untuk mode 0 (`FUN_005082c0`) tidak menerima alfa global sehingga mode lain harus dipakai pada objek yang memudar. Keputusan: pengamatan game asli diutamakan → player menggambar layer `0x44` opak (`Options.keyImageLayers = false`, bawaan); jalur transparan tetap tersedia sebagai opsi untuk uji. Overlay latar `0xae` (§17.3) tetap hitam-transparan (rutin `CVisual` + data: BMP selisih parsial berlatar hitam murni; tidak dibantah pengamatan apa pun).

## 19. Geometri bagian sprite (`.spm`) — laporan "kepala terlalu ke kiri" (fase 8d)

Bahan: tidak ada tangkapan asli untuk Yukie (kode sprite S04_YUKI, CALL 112/114 alur `act_r`); dua tangkapan yang dilampirkan adalah render player sendiri → **tidak ada klaim cocok/tidak cocok terhadap game asli**. Satu-satunya tangkapan asli (`ref_3`, S01_MOMO varian 7) sebelumnya menunjukkan kepala di y = 66 vs 66–68 dan offset x +7,5 px (§14.1).

### 19.1 Metrik kontinuitas (`SpmContinuityExploreTests`, env `CINTAIAKUREADER_SPM_CONT=1`) [V — diukur]
Per tambalan (sel ≥ 1 dari bagian ≠ 0): piksel tepi opak PNG tambalan (alfa ≥ 250, tetangga-4 tak opak) dibanding piksel badan (sel 0) di lokasi yang sama bila tambalan digambar di `dest`; ukuran = selisih rata-rata RGB (0–255). Juga dicari geseran terbaik (±12 px) untuk menguji "apakah ada offset x/y yang memperbaiki sambungan".
- Cakupan: 10.080 pasangan (berkas .spm, bagian > 0) dari `stand.dat` (6.493 berkas .spm, 16.573 bagian), 10.064 tambalan terukur, 16 dilewati (tepi < 20 piksel). Dipakai di korpus (id `0x120`): 3.744.
- Semua: median **3,05**, persentil 95 **6,24**, maks 41,77. Dipakai korpus: median 3,18, p95 6,69. Sesudah geser terbaik: median 2,76, p95 5,72 (hanya selisih kecil).
- Outlier (> p95): 501; **412 di antaranya geseran terbaik = (0,0)** → selisih tinggi berasal dari isi (arsiran/rona pipi), bukan salah tempat. Hanya **89 tambalan (0,9%)** membaik > 3 dengan geseran; terkonsentrasi di 9 kode sprite (GACK 26, MOMO 23, TAKU 12, SHOU 12, KAZU 10, lainnya ≤ 2), 74 dari 89 berakhiran `_L`; geseran median 9 px (dekat batas pencarian 12), arah x kiri 37 / kanan 32 / nol 20 → **tak ada kecenderungan geser ke kiri**.
- Per akhiran (median/p95): F 2,5/3,7 (n 72) · L 3,2/7,8 (3.582) · N 2,7/5,2 (3.606) · Z 3,2/6,0 (2.804). Kode sprite dengan median tertinggi: HAGUR 9,7 (n 4), GACK 5,3 (190), SUGU 4,5 (104), AZUMI 3,9 (532), TIKA 3,9, TAKU 3,9; terendah: KOYU 2,5, AMI 2,4, TATU 2,3, TENCH 2,0, KYOJI 2,0.
- Sisi tepi (median/p95): atas 2,5/5,1 · bawah 2,7/5,3 · kiri 4,3/14,1 · kanan 4,3/14,8 (kiri/kanan lebih tinggi untuk semua sprite karena tepi tambalan memotong rambut/poni; tidak asimetris kiri-vs-kanan).
- Sprite contoh (selisih tepi pada geseran 0 / terbaik ±8): S04_YUKI `_L` 4,71/4,71 · `_N` varian 4: 4,27/4,27 · varian 8: 2,73/2,73 · S01_MOMO varian 7: 3,51/3,51. Render kepala 9076/9080 menunjukkan mata, alis, mulut menyambung tanpa jahitan (diperiksa mata; tes `SpmGeometrySampleTests`).
- Lebar: kanvas bagian = lebar PNG badan pada 10.064/10.064 tambalan.

### 19.2 Dword `.spm` yang belum dibaca [V]
Di 16.573 bagian stand: 3 dword sesudah rect = (0,0,0) pada **semua**; mask = 0 pada **semua**; `extra` 3 dword tiap sel = (0,0,0) pada semua sel (16.573 badan, 10.065 tambalan). Tidak ada nilai yang bisa berkorelasi dengan offset x (semua konstanta). Penggunaan di exe (`FUN_0052a970`, penggambar bagian CAnime): `extra[0]` = kata bendera (bit `0x30000000` cermin, sisanya mode campur), `extra[1]` = pengali alfa sel (×alfa/256, hanya mode 0), `extra[2]` tak dibaca; bagian: `part+0x34` XOR bendera cermin. Dengan semua nol: tanpa cermin, mode 0. (Pengali alfa 0 pada mode 0 berarti jalur CStand tidak memakai rutin ini apa adanya — rantai pemanggil CStand → penggambar bagian belum ditelusuri [?].)

### 19.3 Rumus penempatan [V dari kode, metrik tidak membedakan]
`FUN_0052a970`: kiri = x + `dest.left` (atau `−dest.right` bila bendera cermin), atas = y + `dest.top`, kanan = kiri + (`dest.right − dest.left`) — **memakai `dest` sel langsung**, bukan lebar PNG atau kanvas. Di data ketiganya identik: `dest` sel 0 = rect bagian = ukuran PNG badan pada 16.573/16.573 bagian (src = PNG penuh). Jadi tiga kandidat rumus (lebar PNG, lebar kanvas, `dest` sel 0) memberi posisi sama persis; tidak ada yang bisa lebih baik dari yang lain. Posisi tambalan relatif ke badan = selisih `dest` (data). Cermin (`0x120.f1` bit 0x10000) belum diterapkan player (tidak dipakai Yukie CALL 112/114: f1 = 0).

### 19.4 Kesimpulan
Tidak ada bukti geometri bagian salah (metrik, dword, rumus kode); **tidak ada perubahan kode**. Persepsi "kepala ke kiri" pada S04_YUKI tidak dapat dikaitkan dengan penempatan tambalan (tambalan menyambung pada geseran 0). Kemungkinan lain yang tak bisa dibuktikan tanpa tangkapan asli: posisi horizontal seluruh sprite (jangkar `standpos` layer 57 = 400 dan `dest.left` badan −151 → pusat badan 390,5; terverifikasi untuk MOMO, diasumsikan sama untuk lainnya) atau cermin `0x120.f1`.

## 20. `0xb2` = kecerahan latar (bukan zoom) — "belakang kartu harus hitam penuh" (fase 8e)

Pengguna (game asli): di CALL 315 kartu "Samurai" tampil dengan **seluruh belakang hitam** dan CG-nya hilang. Player menggambar CG tetap terlihat dengan pita hitam di tengah.
- **Penyebab [V dari kode]:** `0xb2` (log: `bgZoom2(100, 0, 0)`, CALL 312, sebelum `0x158` dan `0xb7`) sebelumnya dilabeli "zoom latar" dan dipotong. Handler `FUN_00450510` (stdcall; EDI = a0 = waktu, EAX = a1 = nilai, a2 ≠ 0 = tunggu): `[0x6322b4] ← 0x10`, **`[0x6322b8] ← a1·256/100`**, lalu tween objek latar `[0x64110c]` dengan **jenis/mode `0x10`** ke nilai itu selama `a0·3/5` frame (`CActionObject_StartAlphaTween` `0x478530`; nilai awal 0x100 diatur `0xae` di `[0x6322b8]`, `0x4500d0`). Mode `0x10` di rutin gambar permukaan (`FUN_0050e600`, slot `+0x170`; versi sadar-alfa slot `+0x248`) = **`dest = src × nilai / 256`** (nilai ≤ 0 → isi hitam, > 255 → salin) = **kecerahan**. Kelompok mode `0x10/0x20/0x80/0x100/0x200/0x100000` di `FUN_0051d990` sama persis dengan tabel jenis `0x64`/`0x13a` ({0, 0x10, 0x20, 0x80, 0x100, 0x200, 0x100000}) → argumen "jenis" `0x64` = **mode gambar** (jenis 3 = `0x80` = campur alfa konstan; jenis 1 = `0x10` = kecerahan). `0xb7` (inline `0x43edca`): `g_ScriptWaitState ← 0x100`, jenis ← 3 = tunggu tween latar.
- Urutan CALL 311–318 alur Start: `message` → **`0xb2(100,0,0)`** (latar memudar ke hitam dalam 60 frame, tanpa tunggu) → `0x158` → **`0xb7`** (tunggu sampai hitam) → `0x44` kartu (a4 = 0) → fade-in → `0xf 300` → fade-out. Jadi kartu selalu di atas latar hitam penuh.
- Korpus: 4 panggilan `0xb2`: a0 = 100 ×3, 200 ×1; a1 = 0 ×3, 50 ×1; a2 = 0 ×4; tidak ada `0xb7` langsung sesudahnya (selalu ada `0x158` di antara).
- Player: `BackgroundState.brightness` (0…1, Codable dengan nilai bawaan 1), `TweenTarget.bgBrightness`; `0xb2` (tween, tunggu bila a2 ≠ 0), `0xb7` (tunggu), `0xae` membuat latar baru dengan kecerahan 1 (seperti `0x4500d0`); render: latar dan overlay dikalikan kecerahan sebelum sprite digambar (hitam sebesar 1 − kecerahan di atas latar saja). `0xb0` (zoom sebenarnya, `0x632294/98` skala + titik pusat) tetap dipotong.
- **Soal kartu opak vs transparan (§18.3–18.4):** di atas latar hitam, kartu opak (pita hitam) dan kartu hitam-transparan menghasilkan gambar yang sama persis (diuji: `testCardIsShownOnFullyBlackBackdrop`, piksel identik). Pengamatan pengguna ("hitam semua di belakang") dijelaskan oleh kecerahan latar, bukan oleh opaknya kartu; pembacaan kode (hitam transparan) kembali menjadi bawaan (`keyImageLayers = true`). Bila ada kartu di atas CG yang tidak dipudarkan dan pengguna melihat pita hitam, opsi bisa dimatikan [belum ada contoh].
- Uji: `testCardIsShownOnFullyBlackBackdrop`, `testBgBrightnessTweenWaitAndReset`, `testBrightnessRenderingAndCodable`. Alat: `cintaiakureader-cli b2stats`.

## 21. `0x123` swapSpriteLayers membuang sprite yang digeser ke layer luar layar — "dua sprite" di CALL 800 (fase 8f)

Pengguna menunjukkan CALL 800 (alur Start, pesan pembicara bernama ibu) dengan dua sprite hampir sama di layar. Dari log: **keduanya Miyako** (kode S03_MIYA, layer 53 dan 57) — padahal pembicara lain; di seluruh CALL 1–900 tidak ada `showSprite` untuk kode ibu (S26_REIKO) sama sekali (hanya wajah di jendela pesan).
- **Penyebab [V dari kode]:** `Func123_SwapSpriteLayers` (`0x44b920`) menukar dua blok properti layer (`0x39` dword), **lalu bila `standpos.dat[layer].flag ≠ 0` mengisi id blok layer itu dengan −1** (sprite dibuang) — untuk kedua layer. Layer berbendera 1 = di luar layar (0, 1, 29, 30, 58, 59, …); layer terlihat (28, 51–57, 86, …) berbendera 0 (uji `testStandPosFlagsOfOffscreenAndVisibleLayers`). Jadi `swap(57, 30)` = "keluarkan sprite tengah ke kanan layar dan buang", `swap(30, 57)` = "masukkan sprite yang baru dibuat di layer 30 ke tengah". Player lama hanya menukar isi dan tidak membuang, sehingga Miyako yang "keluar" (CALL 698/700) tertinggal di layer 30 dan muncul lagi tiap `swap` berikutnya (CALL 719, 774) → dua Miyako di CALL 800.
- Sesudah perbaikan, jejak layer CALL 696–800 bersih (tiap adegan satu sprite masuk lewat layer 29/30 dan keluar lewat layer 30); di CALL 800 hanya layer 57 (id 7758). Uji: `SwapSpriteLayersTests` (5: bendera standpos, keluar, masuk, dua layer terlihat, jejak CALL 690–800 tanpa sprite di layer luar layar).
- Catatan: pergeseran (slide 50 frame) tidak dianimasikan player; sprite yang keluar dibuang seketika. Sprite ibu (S26_REIKO) tidak pernah berdiri di data alur Start ini; hanya wajahnya.

## 22. Fase 9 (#1 + #2) — gerak sprite dan efek mode gambar

Label: **[V]** terverifikasi dari kode exe, **[K]** dugaan-kuat, **[D]** dugaan, **[?]** belum diketahui. Tidak ada tangkapan asli untuk gerak/efek ini → **tidak ada klaim cocok dengan game asli**; semua yang di bawah dari kode dan data. Jam palsu: `advance(frames:)` (60 fps, `frame = t·3/5`).

### 22.1 Kunci temuan: "jenis" = mode gambar
Argumen "jenis" `0x64`, `0x13a` ({0, 0x10, 0x20, 0x80, 0x100, 0x200, 0x100000}[jenis]) = **mode gambar permukaan** (`FUN_0051d990`/`0x51ea30` memilih rutin piksel dari kata mode yang sama): `0x10` kecerahan (`dest = src × nilai/256`, `FUN_0050e600`), `0x80` campur alfa konstan (`FUN_0050e330`; jenis 3 = alfa biasa), `0x20/0x100/0x200/0x100000` rutin lain (belum dibaca). Tween "counter" objek menggerakkan parameter mode itu. Konsekuensi: `0xb2` = kecerahan latar (§20); `0x13a` jenis 3 = alfa sprite.

### 22.2 Gerak sprite (#1)
- **Gerak masuk** `0x120` (a2 = p1) / `0x121` (a5): sprite baru (layer kosong) mulai di posisi dasar + offset arah, lalu bergerak **linear** ke posisi dasar selama `fade` frame (`gameFrames(a3)`; `CStand` ctor `0x4216a0` + `FUN_00476340`, mode 0 = linear; flag `0x10000` = percepatan n(n+1)/2, tidak dipakai di korpus untuk gerak ini) bersamaan dengan fade alfa. Tabel arah (W×H = 800×600) **[V]**: 1 (−50, 0) · 2 (+50, 0) · 3 (0, −150) · 4 (0, +150) · 5 (−100, −150) · 6 (+100, −150) · 7 (−100, +150) · 8 (+100, +150). Sprite yang sudah ada di layer hanya berganti gambar (tanpa gerak). Korpus: p1 ≠ 0 pada 5.026 dari 47.275 `0x120` (arah 2 ×2.122, 1 ×1.996, 4 ×771, 7 ×82, 8 ×54) dan ±200 dari 670 `0x121`.
- **Gerak keluar** `0x122` (a1 = arah, a2 = fade): `FUN_004220b0` — alfa → 0 dan, bila arah 1…8, bergerak ke posisi dasar + offset arah (tabel sama) selama fade, lalu dihapus **[V]**. Korpus: arah ≠ 0 pada 2.339 dari 11.081.
- **Tukar layer** `0x123` (a0, a1, a2 = waktu, a3 = tunggu): `Func123_SwapSpriteLayers` — blok layer ditukar, tiap sprite bergerak **linear** dari posisi dasar layer asal ke posisi dasar layer tujuan (`FUN_00422310` → `FUN_00476340`) selama `gameFrames(a2)`; sprite di layer berbendera `standpos` ≠ 0 dibuang sesudah tiba (§21); **a3 = 0 → skrip menunggu** (`g_ScriptWaitState = 0x200`, jenis 1) **[V]**. Korpus: 5.967 panggilan, a2 = 50 ×4.742 (30 frame), a3 = 0 ×4.860 → sekarang tiap tukar menahan skrip 30 frame (sebelumnya tanpa penantian).
- Mode instan (tanpa `realtime`, skip, `skipEffects`): tanpa gerak, keadaan akhir. Implementasi: `SpriteState.slideDX/DY` (tidak disimpan; selalu 0 saat simpan karena efek diselesaikan dulu), `TweenTarget.spriteSlideX/Y`, `removeAtEnd` untuk sprite yang tiba di layer luar layar.

### 22.3 Efek sprite (#2)
| fungsi | panggilan | argumen (urut) | efek | label |
|---|---|---|---|---|
| `0x13a` (`Func13a_SpriteEffect` `0x44d970`) | 397 | layer, waktu, jenis, nilai %, antrean, tunggu | jenis 3 (390×): tween alfa sprite ke nilai (394 dari 397 bernilai 0; antrean = 1 pada 387) | [V]; jenis 6 (7×) dilewati dan dihitung (`stats.spriteModesSkipped`) |
| `0x12b` (`FUN_0044c480`) | 198 | layer, waktu, sudut°, antrean, tunggu | rotasi bidang (roll): counter `[obj+0x2cc]` → sudut·65536/360; sudut di data: 0, ±15, ±30, ±45 … | roll [V]; tanda arah dan pivot (tengah sel badan) [D] |
| `0x12e` (`FUN_0044c810`) | 207 | layer, waktu, yaw°, pitch°, antrean, tunggu | a2 → counter `[obj+0x320]` = yaw (a2: 180 ×128, 360 ×32, −180 ×20, 720 ×4, −360 ×4 …), a3 → `[obj+0x374]` = pitch (hampir selalu 0), argumen `D3DXMatrixRotationYawPitchRoll` | asal sudut [V]; bentuk: lebar × cos(yaw), tinggi × cos(pitch), tanpa perspektif [D]; 180° = gambar tercermin [V dari rumus] |
| `0x140` (`FUN_0044dd90`) | 18 | layer, bool | bool = 0 → tunggu aksi rotasi (jenis 4); ≠ 0 → pesan 0x2b "selesaikan sekarang" | [V] |
Antrean (`queue ≠ 0`): tween mulai sesudah tween sprite lain pada layer itu selesai, nilai awal diambil saat mulai **[D]** (exe: pesan masuk antrean objek, `FUN_0047a180`; urutan tepat belum dibaca).

### 22.4 Efek layer gambar (#2)
| fungsi | panggilan | argumen | efek | label |
|---|---|---|---|---|
| `0x53` (`FUN_00447460`) | 96 | layer, waktu, skala x %, skala y %, antrean, tunggu | tween skala (counter `0x476da0`), pivot = tengah gambar (`[0x18d/0x18e]` = w/2, h/2) | [V] asal; linear [D] |
| `0x55` (`FUN_004476e0`) | 58 | layer, waktu, sudut°, antrean, tunggu | roll gambar (sudut hingga 14400° = 40 putaran) | [V]/[D] sama dengan sprite |
| `0x58` (`FUN_00447a20`) | 23 | layer, waktu, yaw°, pitch°, antrean, tunggu | yaw/pitch gambar | idem |
| `0x6f` (`FUN_00448f00`) | 127 | layer, bool | bool = 0 → tunggu aksi layer gambar; ≠ 0 → pesan 0x1f "selesaikan" | [V] |
Tetap dipotong dan ditandai: `0x54` (20×, `FUN_00447580`: empat nilai skala, mode counter 4 — belum jelas), `0x5b` (28×, `FUN_00447de0`: getar layer gambar, mirip `0x131`; belum diterapkan), `0xb0` (46×, zoom latar), `0xb5`, `0x11`, `0xf6`, … (sisa 211 panggilan).
Render: pivot di tengah rect gambar/sel badan; `applyRotation` = translate → rotate(−roll) → scale(cos yaw · skala x, cos pitch · skala y) → translate; cos ≈ 0 → tidak tergambar.

### 22.5 Angka sebelum/sesudah (seluruh korpus, per panggilan)
| tingkat | sebelum fase 9 | sesudah |
|---|---|---|
| terverifikasi | 185.985 | 185.985 |
| dugaan (efek berwaktu) | 35.407 | 36.557 |
| dipotong | 1.345 | **211** (`0xb0` 46, `0x5b` 28, `0xb5` 23, `0x54` 20, `0x11` 17, `0xf6` 16, sisanya ≤ 8) |
| tanpa efek | 1.333 | 1.317 |
| belum didukung | 29 | 29 (layar sistem `0x3–0x8`, `0xe` video, `0x2c/0x2d`, `0x1a`, `0x176`) |
Uji (jam palsu): `SpriteMotionTests` (12: arah, linear tiap 6 frame, keluar, tukar masuk/keluar/dua layer, skip, Codable, alur Start CALL 698 menunggu 28–32 frame lalu lanjut tanpa klik), `SpriteModeEffectTests` (9: `0x13a` alfa/antrean/jenis dilewati, `0x12b`, `0x12e`, `0x140`, render cermin yaw 180° ≥ 97% piksel, roll 90° kotak batas tertukar), `ImageTransformTests` (7: `0x53`, `0x55/0x58`, `0x6f`, render skala dan roll 90°, Codable). Alat: `cintaiakureader-cli fxstats`.

## 23. Fase 9 (lanjutan) — kecepatan teks/auto dari exe, layar sistem `0x3–0x8`

### 23.1 `configstring.dat` bukan kecepatan teks [V]
`configstring.dat` = 28 baris dua bilangan = **koordinat (x, y)** widget layar Konfigurasi (mis. 11 baris di x = 440, y = 100…420 berselang 20 dengan dua pemisah (−1, −1); sisanya (92, 700…900) di luar layar); tidak memuat label atau nilai. Kecepatan teks dibaca dari variabel konfigurasi exe, bukan dari tabel ini.

### 23.2 Waktu mesin ketik [V]
- Pembangun teks (`FUN_00469ca0` → `FUN_0046b380`) membuat satu objek `CChar` per huruf dengan **penundaan** kumulatif `+0x1e4`; tiap huruf menambah **`(0x20 − S)/2`** (setengah-lebar/ASCII) atau **`0x20 − S`** (lebar-penuh), tanda baca lebar-penuh 、 。 … (SJIS `0x8141/0x8142/0x8163`) **×4** bila opsi `DAT_00632904` (bawaan 1); `S` = `DAT_0063297c` (nilai awal `0x10` = 16 di `FUN_00407fd0`; disalin ke objek teks di `FUN_00468d30`). Tag `@m##` mengubah `S` (dua digit), `@w####` menambah jeda `nilai × 0x18/5`.
- `CChar::update` (`FUN_00467380`) state 1: **penundaan −8 tiap frame**; bila < 1 → state 3 (tampil, fade masuk `+0x148`). Jadi satuan = 1/8 frame: pada S = 16 → **1 frame per huruf ASCII, 2 frame per huruf lebar-penuh**; jeda tag `@w` = `nilai × 0,6` frame (cocok dengan konversi waktu game `t·3/5`, memastikan satuan 1/8). Huruf k tampil pada frame `ceil(Σ_{j<k} d_j / 8) + 1`.
- Player: `TextTiming.delayUnits/visibleUnits`, `PlayerEngine.textSpeed` (0…32, rentang [K]); menggantikan dugaan lama "2 frame per huruf" (30 huruf/dtk): untuk teks ASCII kini **60 huruf/dtk pada 60 fps**. Fade masuk per huruf (`+0x148`) dan tag `@m/@w/@f` belum ditiru.

### 23.3 Jeda auto [V]
`FUN_0045b7e0`: penghitung naik tiap frame selagi teks selesai diketik; berlanjut bila `((N + 100) × (0x20 − A)) / 0x14 + 1 ≤ penghitung`, `N` = penghitung `+0x1dc` objek teks (naik **2 per huruf** di `FUN_0046b380`), `A` = `DAT_00632980` (bawaan 16). Pada A = 16: `0,8 × (2·huruf + 100) + 1` frame (50 huruf → 161 frame ≈ 2,7 dtk); menggantikan `90 + 3 × huruf` [D]. `TextTiming.autoDelayFrames`, `PlayerEngine.autoSpeed`.

### 23.4 Kecepatan sprite [V]
`DAT_00632ac0` (bawaan 16): durasi sprite × `(0x20 − S)/16` (`Func123`, `Func13a`, ctor `CStand`, …); S = 32 → seketika. `PlayerEngine.spriteFrames`.

### 23.5 Layar sistem [V fungsi, [D] tampilan]
- Fungsi `0x3…0x8` hanya muncul di `System.bin` (1× tiap, `0x7/0x8` 2×; `0x5/0x6/0x7/0x8` a0 = −1): masing-masing `g_AppMode = 0x20` dan menunggu layar ditutup (`g_ScriptWaitState = 0x100000` atau `0x800000`).
  - `0x4` (`FUN_0044ee70`) → `FUN_004395d0(ctx, 8, −1)` = **layar Konfigurasi** (objek `FUN_0045a600`).
  - `0x3` (`FUN_0044ec00`) = **layar Muat** (mode 4: bar simpan/muat, `FUN_004829e0`; `DAT_0057eef4 = 4`).
  - `0x5`, `0x6` (`FUN_0044eeb0`, `FUN_0044ef90`: bendera menu a0 → `DAT_0057ee4c…5c`, `FUN_00488870(…, 0x1000/0x2000)`) = menu mode galeri (CG/…); `0x7` replay, `0x8` event (`Func07_ReplayModeMenu`, `Func08_EventModeMenu`).
- Menu judul (`chooseLayer`): layer 14 = Mulai (856 CALL), **15 = Muat (`0x3`)**, **16 = Tutorial** (prompt 2 pilihan lalu skrip `ACT_T` entri 29 via `gotoScript` di `System.bin`, kembali ke menu; sudah berjalan), **17 = Konfigurasi (`0x4`)**, 19 = Keluar; layer 10–13, 18, 20 tidak berbuat apa pun saat boot (kemungkinan terbuka sesudah tamat); `0x5–0x8` tidak terjangkau dari boot awal.
- Player: status `waitingScreen(.load/.config/.gallery(n))`, `closeScreen()` melanjutkan skrip (kembali ke menu `0xab`). UI: lembar **Konfigurasi** (tampilan sendiri; kecepatan teks/auto/sprite, volume utama/BGM/SE/suara, bar kontrol; disimpan `config.json`), lembar **Muat** (10 slot simpanan format sendiri), lembar pengganti untuk `0x5–0x8` ("belum diimplementasi"). Bar kontrol: tombol 13 "Config menu" membuka Konfigurasi di tengah cerita, tombol 5 "Replay voice" memutar ulang suara. Tata letak, aset (`ConfigMenu01–04.png`, `SaveMenu.png`) dan label layar asli belum ditiru [tidak ada tangkapan asli].
- `transitionIn` (`Func_ba` dll.): `g_SceneHidden ← 0` hanya bila indeks latar `DAT_00632280 ≥ 0` [V]; player mengikuti.
Uji: `SystemScreenTests` (9), `TextTimingTests` (6), `AutonomousFlowTests`/`BasicControlTests` (disesuaikan). `cintaiakureader-cli sysscreens`, `dattable`.

## 24. Fase 9 (lanjutan) — audit audio

Label seperti §22. Sumber: `Func_180/182/184/18e/174/175`, `CBGM` ctor `FUN_0041c1d0`, `FUN_0041ce60`, `FUN_00420690`, `FUN_00425130`, `FUN_0041acb0`.
| butir | temuan | label |
|---|---|---|
| `0x180` playBGM (2.547×) | a0 = indeks `bgm.dat`, a1 = waktu **fade-masuk** (200 ×2.513 → 120 frame), a2 = volume % (100); bila BGM yang sama masih berbunyi (volume > 0) **tidak dimulai ulang** (`FUN_00442500`); tabel "sudah didengar" 0x164/0x165 ← 1 | [V] |
| `0x182` stopBGM (2.303×) | a0 = waktu (100 ×1.800, 200 ×473), a1 ≠ 0 → tunggu (0x4000; a1 = 1 hanya 2×); BGM berhenti. Fade-keluar linear selama waktu: dugaan (objek CBGM `FUN_0041c8d0` tidak dibaca) | [D] |
| `0x18e` (152×) | hentikan BGM kanal A seketika (`[0x6322bc]`, `[0x6322c0] ← 0`) | [K] |
| `0x184` (1×) | `(waktu, volume %)`: counter volume BGM → nilai | [K] |
| ulang BGM | kolom 3 `bgm.dat` (titik ulang) = 0 pada 58/58 baris → ulang dari awal; kolom 4 = **faktor volume lagu 30** pada 58/58 baris; berkas `<id>.ogg` | [K] |
| volume | 6 variabel 0…32 (bawaan 16): `0x632960` **utama**, `0x632964` **BGM**, `0x632968` **SE**, `0x63296c` **suara karakter**, `0x632970` SE sistem, `0x632974` suara sistem (`FUN_004095d0`: `SystemVoiceNN##.ogg`) | [V] pembaca |
| rumus | `A = (m × v) / 65536`, `m = (utama·256)/32`; BGM `v = (((vol%·256/100·cfgBGM)/32 · fade256) >> 8) · 30 / 100`, SE `v = ((vol%·256/100·cfgSE)/32 · fade256) >> 8`, suara `v = (vol%·256/100·cfgSuara) >> 5`; sentibel DirectSound = `2000·log10(A)`, `A ≤ 0` → bisu (−10000), dibatasi 0 dB (`FUN_0041acb0`). Pada bawaan: BGM A ≈ 0,074 (−22,6 dB), SE dan suara 0,25 (−12 dB); BGM sengaja jauh lebih pelan daripada suara | [V] |
| `0x174` playSE (6.282×) | a0 nama, a1 volume % (100 ×6.205), a4 ≠ 0 → tunggu selesai (tidak pernah dipakai di korpus) | [V] |
| `0x175` SE bersaluran (673×) | a0 saluran (0–6), a1 nama, a2 volume % (hingga 200), a4 laju/pitch % (100–300), a5 = 1 → tak dicatat; SE baru di saluran yang sama **menggantikan** yang lama (`FUN_0044aa00`) | [V] saluran/penggantian; pitch belum diterapkan |
| suara karakter | tag `@v…` di teks pesan; suara baru menghentikan yang lama; gain = rumus suara | [K] |
Player: `AudioMix` (rumus), fade BGM sebagai tween (`.bgmFade`, `.bgmVolume`; jam palsu), `AudioSink.setBGMGain/setVoiceGain/playSEChannel` (`AVAudioOutput`: `AVAudioPlayer.volume`, ulang tak hingga, penggantian saluran), `bgmRestartsSkipped` di statistik, volume di Konfigurasi. **Belum:** pitch `0x175.a4`, penantian SE (`0x174.a4`), crossfade BGM lama saat lagu berganti (BGM lama dihentikan seketika), tag `@v` dengan volume sendiri, bentuk gelombang fade (linear dugaan), loop OGG dengan titik ulang tengah (data menunjukkan 0). Uji: `AudioAuditTests` (11).

## 25. Fase 9 #3 dan #4 — gaya transisi dan gerak latar

### 25.1 Gerak latar (backdrop): apa yang ada [V]
Fungsi latar `0xb0…0xb8` (objek latar `[0x64110c]`; `0xae` mengembalikan keadaan awal: skala 0x100, pusat = tengah layar, kecerahan 0x100): `0xb0` **zoom** (46×), `0xb2` **kecerahan** (4×, §20), `0xb4…0xb8` penantian per jenis (`ctx+0xbc`: 0, 1 = zoom, 2, 3 = kecerahan, 4): `0xb5` (23×) tunggu zoom, `0xb7` (6×) tunggu kecerahan. `0xb1`, `0xb3`, `0xb4`, `0xb6`, `0xb8` **tidak dipakai** di korpus (tidak ada geser/putar latar di data). Sebelum fase 9 latar hanya statis (diam atau kecerahan); sekarang zoom juga.
- **`0xb0`** (`FUN_00450340`; a0 = waktu, a1/a2 = skala x/y %, a3/a4 = titik pusat, a5 ≠ 0 → tunggu): `[0x632294/98] ← a·256/100`, `[0x63229c/a0] ← pusat`; tween skala objek latar linear selama `a0·3/5` frame (`FUN_00476da0`), pivot objek ← pusat [V]. Korpus: a0 = 20 ×43 (12 frame), a1 = a2 = 100 ×23 / 125 ×21 (zoom ke 125% lalu kembali), a3/a4 = 400/300 selalu, a5 = 0 selalu; `0xb5` menunggu sesudahnya.
- Player: `BackgroundState.scaleX/Y/pivotX/pivotY` (Codable, bawaan 1/1/400/300), `TweenTarget.bgScaleX/Y`; render: latar (+ overlay + kecerahan) diskalakan di sekitar pusat; `0xae` membuat latar baru (skala 1). Tanpa `realtime` langsung ke keadaan akhir.

### 25.2 Gaya transisi (#3)
Kelas objek transisi yang dibuat tiap handler (vtable `CFade`, `CCrossFade`, `CRuleFade`, `CScrollFade`, `CCurtainFade`, `CMosaicFade`, `CTurnFade`, `CWaveFade`); semua ctor menskalakan durasi `×(0x20 − DAT_00632abc)/16` (**kecepatan transisi**, bawaan 16; sekarang di Konfigurasi, `transitionSpeed`) [V]. Pemetaan (panggilan di korpus) [V dari handler dan ctor]:
| fungsi | kelas | argumen | panggilan |
|---|---|---|---|
| `0xc0`, `0xc3`, … | `CCrossFade` (`FUN_00494730`; param rotasi/skala/pusat bawaan 0/100/100/400/300) | waktu | 1.264 (0xc0) + 41 (0xc3) |
| `0xd6` (masuk), `0xd7` (keluar) | `CScrollFade` (`FUN_00497520`; arah 0…8 → `(dx, dy)` ∈ {(0,0),(1,0),(1,1),(0,1),(−1,1),(−1,0),(−1,−1),(0,−1),(1,−1)}) | waktu, **arah**, tunggu | 882 + 84 |
| `0xe0` (masuk), `0xe1` (keluar) | `CCurtainFade` (`FUN_00495150`; `CurtainFade.bmp`, strip 20 px) | waktu | 648 + 308 |
| `0xe2` (masuk), `0xe3` (keluar hitam), `0xe4`, `0xe5` (keluar putih) | `CRuleFade` (`FUN_00496c10`; berkas **`Rule%02d.fil`** dengan nomor `(a1 & 0xffff) + 1`) | waktu, **nomor aturan**, tunggu | 771 + 792 + 193 + 208 |
| `0xeb`, `0xec` | kelas lain (`FUN_00433260`; a1 = a2 = 5 pada 233 dari 241; dugaan mosaik) | waktu, a1, a2 | 241 + 19 — **belum ditiru (tetap fade)** |
| `0xf5` | bukan objek transisi (`FUN_00433810`: parameter bendera 0x3000, waktu, warna) | 4 argumen | 557 — tetap fade |
- **Peta aturan** `RuleNN.fil` (17 berkas, `System.pac`): 8 byte kepala (u32 lebar = 800, u32 tinggi = 600) + 800×600 byte 8-bit, baris atas dulu [V]; pratinjau `RuleNN.png`. Aturan 2 = bulat (tepi gelap, tengah lebih terang).
- **Visual di player (DUGAAN, tanpa tangkapan asli):** penutup (hitam/putih atau adegan lama) dengan alfa per piksel menurut kemajuan `q` = `overlayAlpha`/`crossAlpha`:
  - aturan: `cakupan = clamp((q·(256 + 64) − nilai)/64, 0, 1)` (nilai kecil tertutup lebih dulu; lebar tepi 64 dugaan);
  - tirai: strip 20 px dari kiri, `cakupan = clamp((q·(W + 256) − 20·⌊x/20⌋)/256, 0, 1)` (`FUN_004955a0`: strip 0x14, nilai strip = P − 20k, P ∈ 0…W + 256), cermin saat masuk (terbuka dari kiri) [K struktur, D arah];
  - gulir: penutup hitam seragam + latar/sprite digeser `q × (dx·800, dy·600)` (`CScrollFade` draw: offset = lerp(arah × layar, 0)); kartu dan gambar berkas tidak ikut bergeser [K];
  - yang lain: fade seragam.
  `TransitionStyle` (tidak disimpan), `TransitionMask`, `SceneRenderer.coverImage/maskedOld/scrollOffset` (`TransitionRender.swift`), `GameAssets.ruleMap`.
- Koreksi: `transitionIn` hanya menurunkan `g_SceneHidden` bila latar ada (§23.5).
Uji (`TransitionStyleTests`, 14): pemetaan kelas, tabel arah, topeng tirai/aturan (monoton, batas, cermin), 17 peta aturan termuat, gaya terpasang dan durasi menurut kecepatan transisi (60/90/0 frame), render tirai/aturan/gulir, zoom latar (tween, tunggu `0xb5`, reset `0xae`, render di sekitar pusat, Codable), pengaturan.

### 25.3 Perbaikan "gerakan latar terlalu slomo"
- **Penyebab (diukur):** satu `composite` transisi bertopeng pada build debug memakan 72 ms (tirai), 82 ms (aturan), 363 ms (silang-aturan); jam UI menjalankan 1 frame per ketukan timer, jadi permainan melambat 4–20×. (Durasi sudah benar: zoom `0xb0` waktu 20 = 12 frame, transisi 50 = 30 frame, tirai/aturan 100 = 60 frame.)
- **Perbaikan:** (1) penutup dibuat 400×300 dengan tabel alfa + penunjuk mentah dan digambar membesar; adegan lama di transisi silang digambar sekali (`SceneSnapshot.rendered`) dan dikalikan topeng lewat lapisan transparan + `destinationIn` (CoreGraphics, tanpa gelung piksel Swift): **tirai 10 ms, aturan 10 ms, silang 12 ms** (sebelumnya 72/82/363) pada build debug; (2) `PlayerModel.frameSource`: UI memakai `WallClockFrames` (frame = selisih waktu dinding × 60, pecahan diakumulasi, batas 10 frame per ketukan) sehingga penggambaran yang lambat tidak memperlambat waktu permainan; tes memakai `FixedFrames` (deterministik).
- Uji: `FrameClockTests` (5).

## 26. Fase 10 langkah 2 — Muat/Simpan, bar simpan kanan, jendela konfirmasi, simpan otomatis
Label: **[V]** dari kode/data, **[K]** dugaan-kuat, **[D]** dugaan, **[?]** tidak diketahui. Tanpa isi cerita.

### 26.1 Bar kanan = daftar slot (bukan tombol quicksave tunggal) [V]
- `CSaveBar` (`FUN_00482450`, vtable `0x55538c`) hanya membuat tiga tombol `button.dat` 14 (gulir atas, y 0), 25 (gulir bawah, y 535), 26 (kunci, y 570). **Sepuluh objek `CSaveMenu`** (vtable `0x554164`, ctor `FUN_00460330`, tiap 0xd64c byte, dibuat di `FUN_0044e700` ke `DAT_0064a2e0…`) mengisi `button.dat` baris 15…24 (y = 35 + 50·i). Tiap baris = gambar 770×50 (`SaveMenu.png`, gerakan 42; **gerakan 43 = baris merah muda "マーキング時" = slot terkunci** [K]) dengan x = x bar, sehingga hanya 30 px kiri (kotak bernomor) tampak ketika bar terbuka. 30 + 10×50 + 35 + 35 + 30 = 600 → bar 30×600. Jumlah kontrol bar = 2 panah + 10 slot + kunci = **13** (itulah "13 kotak" yang dilaporkan pengguna) [K].
- Saat disorot, baris meluncur ke kiri (`FUN_00460830` keadaan 1/3/6; `FUN_00460ca0` menggambar gambar + permukaan teks) dan menampilkan teks `FUN_004611a0`: `"    << NO DATA >>     "` rata tengah bila kosong; bila terisi: judul (`+0xd140`), teks "%d/%d" (kolom x `DAT_0064b020`; bernilai "-" bila `+0xd580 ≤ 0`; arti [?]) dan tanggal `"%d/%02d/%02d %02d:%02d:%02d"` (`+0xd590…d5a4`). Panjang luncur = 770 [D].
- Gelembung info `CSaveInfo` (vtable `0x554054`, `FUN_0045fae0`; slot 0/2 sama dengan `CHelpChip` → bingkai `HelpChip.png` 9-irisan; thumbnail `system.dat` 38/39 = **133×100**, teks mulai x = 145 = kolom 41): kosong → `"@c        << NO DATA >> "` + petunjuk **`"@cLMB to save@nRMB to load@n        Mouse wheel to lock"`** (varian pad: A/B/C). → klik kiri = simpan, klik kanan = muat, klik roda = kunci [K dari string; urutan fungsi tombol tidak diuji].
- Muncul: `FUN_00482760`: x = `DAT_0064a75c (800) − geser(30)`; terbuka bila penunjuk di 30 px terakhir (`DAT_0064a8c8` = `system.dat` kolom 42), opsi quicksave menyala (`DAT_006328d8` ← kolom 15 = 1), `g_AppMode & 0x401`, UI aktif; kunci menahan; animasi `(0x20 − DAT_00632ac8)·8/16` frame (= 8 pada kecepatan menu 16) [V].
- 100 slot biasa (nomor ≥ 100 digambar tiga angka bertumpuk, `FUN_00460ca0`), 10 slot otomatis (gerakan 54…64 = angka "otomatis" + label AUTO) [V]. Tab "Jump to save slot 1/25/50/75" dan "Show autosave data" (`button.dat` 36…40) [V].

### 26.2 Menu penuh (mode 0x40/0x100) [V angka, K susunan]
`CTabBar` (`FUN_004842f0`): x = −30 + geser → 0, **y = 600 − 30 − 35 = 535**; tombol 36…43 (simpan/muat) atau 44…48 (config). `CTitleBar` 280×35 di kiri-atas (gerakan 72 simpan, 73 muat, 74 config, 75…79 mode galeri). Baris di x = 0 (770 lebar) dan bar kanan 30 px melengkapi 800. Tombol tab mode: pindah/hapus/ubah nama (`129…134`, ON merah muda = aktif; OFF = teal). "Choose source data slot" muncul di mode pindah (string exe). Setelah simpan dari menu, permainan kembali (`FUN_004268c0` kasus 1). Teks "Saved into slot %d" (`FUN_004268c0`), "Loaded autosave slot %d", "autosave completed. " [V string].
### 26.3 Latar menu `CMenuBG` [V]
`FUN_0045ed10`: adegan, isi warna (`system.dat` 19/20/21 × 16 = hitam) berkeburaman kolom 22 × 8 (= 128/256), lalu `Interlace.png` (800×600, baris selang-seling hitam/transparan) berkeburaman kolom 23 × 8. Aset menu sendiri **tembus pandang** (rerata alfa `ConfigMenu01` 185/255, `SaveMenu` ≤ 204, `CheckWindow` ≈ 204), jadi adegan tampak di belakangnya. Objek adegan disembunyikan saat masuk menu (`FUN_004539b0`); player menggambar adegan tanpa jendela pesan.
### 26.4 Jendela konfirmasi `CCheckWindow` [V]
Ada 8 gambar `CheckWindow%02d.png` (440×120): 01 "Save?", 02 "Load?", 03 "Move saved data?", 05 "Delete saved data?", 06 "Jump to previous choice?", 07 "Jump to next choice?", 08 "Return to title?", 10 "Okay?" (04 dan 09 **tidak ada**). Delapan situs `CCheckWindow` ctor (`FUN_004294b0`…) dengan indeks `[0x27]` 2…8 dan penanda flag `DAT_00632928…40`. Sepuluh bendera bawaan (`FUN_00407fd0`: `0x632918…0x63293c` = 1, semua "tanya") ↔ opsi Config 96…117 (urutan layar: simpan, muat, quicksave, quickload, pindah, hapus, ke pilihan berikut, kembali ke pilihan, ke judul, keluar). Tombol Ya/Tidak (215×45, tengah transparan) menimpa pita biru; kotak "Do not ask next time" mematikan bendera jenis itu. Letak = [D]; quicksave/quickload memakai 01/02 dan keluar memakai 10 [D].
### 26.5 Simpan otomatis `0x2c` dan `0x2d` [V]
`0x2c` → `Func_2c_AutoSave` (`0x4540f0`) bila bukan mode ulang/peristiwa: memindah `Save%03d.dat` nomor N → N+1 untuk riwayat otomatis, menyimpan ke slot terdepan, pesan **"autosave completed. "**. `0x2d` menulis `DAT_006324ac` (dibaca menu simpan, `FUN_004543f0` menulis `Save\Script.dat`); tanpa efek di player. Dipanggil 6× masing-masing (awal rute `act_b…e`).
### 26.6 Flag tabel `0x160…0x169` = **global**, bukan bagian simpanan [V]
Disimpan ke `Save\Config.dat` (`SaveConfigDat`); `Save%03d.dat` memuat posisi skrip/variabel. Player: `PlayerEngine.flagTables` → `flags.json` (`onFlagsChanged`), `reset()` dan `load(_:)` tidak mengubahnya (**perubahan dari perilaku lama**: sebelumnya ikut dalam simpanan dan direset saat boot). Tabel `0x162` = latar/CG dilihat, `0x164` = BGM didengar, `0x168` = event dilihat.
### 26.7 Player
`SaveStore` (slot 1…100 + 101…110 otomatis; `save_N.json` tetap kompatibel, `.meta.json` judul/tanggal/komentar/kunci, `.png` thumbnail 133×100), `SaveUI` (`SaveBarState`, `SaveMenuState`, aksi), `DialogUI`, `GameUI` (gambar gerakan `Interface.spm`, gelembung 9-irisan, teks), `PlayerModel+Screens` (penunjuk: gerak/klik kiri-kanan-tengah/roda/Escape; tick UI), `PointerInput` (AppKit tipis). Pesan informasi kiri-bawah (`CInfoMessage`) = opsi Config 80/81.
Uji: `SaveStoreTests` (5), `SaveUILogicTests` (7), `SaveModelTests` (8).

## 27. Fase 10 langkah 2 — layar Konfigurasi
- `CConfigMenu` (`FUN_0045a600`): x awal −48 → 0, y = 35 − gulir; tab di (0, 535) (tombol 44…47 = Sistem/Pesan/Suara/Tombol, 48 = Default); `ConfigMenu01…04.png` (770×690/970/427/607) berisi semua judul dan label; kontrol digambar di atasnya dari `button.dat` baris 68…272 (**(x, y) = pusat**, karena `dest` bagian `.spm` negatif) [V]. Area gulir y 35…535 [K]; jangkauan gulir = tinggi gambar − 500 (190/470/0/107).
- Jenis kontrol dari data: penggeser (gerakan 228, kolom 2 = panjang lintasan 354 atau 114; rentang 0…32 atau 0…16), kotak centang (221/222, pita sorot 223/224), tombol radio ON/OFF 78×18 (166…215; ON = kolom 4 = baris terang, OFF = kolom 5 = teal; **kelompok = baris berurutan dengan y sama**), tombol (216 Default warna, 217/218 font), kolom tombol-kunci (kolom 5 = 219), kolom contoh pesan (220). Jumlah: 46 penggeser, 77 radio, tombol centang tab suara 3 + 29 suara-karakter.
- Nilai awal: `FUN_00407fd0` (kecepatan efek/sprite/jendela/menu = 16, teks = auto = 16, enam volume = 16, quicksave menyala, semua konfirmasi menyala, key bawaan: A/B/C = Z/X/C (`0x2c…`), pintasan = F1…F7 (`0x3b…0x41`)) [V]; warna teks per kelompok = `FontColor.dat` (11 kelompok × RGB 0…16); lainnya [D]. `ConfigString.dat` = posisi teks (nama font, nama tombol, nama kelompok warna).
- Yang berefek di player: kecepatan teks/auto/sprite/transisi/menu, 5 volume (sistem disimpan), quicksave, bantuan tombol, pesan informasi, garis di bawah teks, lewati semua/sudah dibaca, "Instantly display already read text", "Disable auto/skip after choices", 10 konfirmasi, **suara per karakter** (`Char.dat` kolom 2 = slot suara 0…28 = tombol 244…272 [V]); sisanya (layar penuh, kursor, font, gradasi/tebal/tepi/bayangan, warna, tombol/pad, aksi mouse, keburaman jendela, kecepatan skip/jendela) **disimpan tetapi belum berefek**.
- Bantuan tombol: teks `button.dat` kolom 6 (232) dalam gelembung HelpChip.
Uji: `ConfigLogicTests` (7), `ConfigModelTests` (8).

## 28. Fase 10 langkah 2 — galeri (mode ekstra)
- `0x5` CG, `0x6` musik, `0x7` adegan (replay), `0x8` peristiwa: `a0` = 5 bendera (bit 0…4) tombol bar mode (`DAT_0057ee4c…5c`); `CExtraMode` (`FUN_00488870`, mode `0x1000/0x2000/0x4000/0x8000`); semua panggilan `a0 = −1`. `0x7`/`0x8` memutar entri: `FUN_0048e980` mengambil pilihan dari antrean (playlist `CPlayList`, balon bernomor) lalu `LoadScriptEntry`; `ReplayMode.bin` entri i = `gotoScript("ReplaySeen.bin", i)`, `EventMode.bin` entri i = `0x16b(i)` [V].
- Data: `cgmode.dat` 90 baris (daftar indeks `visual.dat`), `musicmode.dat` 57, `replaymode.dat` 20 → `scene.dat` kolom 0 = indeks `visual.dat` penanda adegan, `eventmode.dat` 156 → `event.dat` (tipe, judul, …); thumbnail `t_<berkas>.bmp` 144×108 dari `Thumbnail.pac`; `CharaMode*.dat` **tidak ada di edisi ini** (kolom 96/97/112/113 `system.dat` menunjuk berkas hilang) → mode karakter tidak dibuat.
- Buka-kunci [K]: CG ← `0x162`, musik ← `0x164`, peristiwa ← `0x168` (V: ekor segmen `act_r`), adegan ← penanda `scene.dat` di `0x162` [D].
- Tampilan: 5×4 thumbnail (CG, adegan; bingkai 148×112) atau 2×14 tombol 360×35 (musik, peristiwa); halaman 20/28; bar mode `button.dat` 60…63; bar suara 49…54 (mode musik); viewer CG layar penuh dengan bar slideshow 55…58 (kunci, keluar, CG sebelum/berikut); klik kanan = kembali. Letak = [D].
- Mesin: `playGalleryReplay(i)`/`playGalleryEvent(row)` (set `galleryPlayback`, `replayIndex`/`eventIndex`, jalankan entri), `previewBGM`, `cgScene(visual:)`. Belum: playlist beberapa butir, kecepatan slideshow otomatis.
Uji: `GalleryLogicTests` (7), `GalleryModelTests` (6).

## 29. Fase 10 langkah 3 — video `0xe`
- **Berkas [V, header saja]:** 7 berkas `Movie/` (`Opening.mpg` 79 MB, `Ending_01…06.mpg` 99–118 MB): MPEG-1 system stream (bukan MPEG-2), video 800×600, kode laju bingkai 5 (30 fps), stream id `0xc0` (audio MPEG) + `0xe0` (video); `MovieProbe` + `MovieTests.testAllSevenFilesAreMpeg1At800x600`.
- **AVFoundation macOS 26 [V, diuji di mesin ini]:** semua dibuka native — `isPlayable`/`isReadable` true, trek `soun`+`vide`, durasi `Opening.mpg` 91,1 s, bingkai 800×600 terbaca (`AVAssetImageGenerator`) dan `AVPlayerItemVideoOutput` menghasilkan `CGImage` 800×600 dalam beberapa detik pertama (`testAVMoviePlayerDecodesRealFrame`, volume 0). Tidak perlu pustaka tambahan. Untuk iPadOS tidak diuji (diharapkan sama; AVFoundation berbagi kodek).
- **Perilaku exe [V]:** `0xe(file, a1 = 100, a2 = 0)` → `FUN_0044f440`: bila bukan replay senyap (`g_SilentReplay`) dan mode video `DAT_0063281c ≠ 2` → objek `CMovie` (`FUN_0041f590`; mode 0 = DirectShow `CDShow`, selain itu MCI), `g_ScriptWaitState = 0x8000` sampai objek selesai (`FUN_0041fbc0` memeriksa selesai tiap frame). Volume: `v = ((BGM·a1)/32 · master)/32`, dikirim ke pemutar sebagai `v·256/100` → **0,25 pada bawaan (16, 16, 100)**; dipasang di `MovieMix.gain`. Bingkai diskalakan menjaga rasio ke area klien (800×600 pas). Replay senyap dan mode 2: dilewati (belum ditiru: replay senyap).
- **Player:** `MoviePlayer` (protokol netral platform, `RecordingMovie` untuk tes), `AVMoviePlayer` (AVPlayer + video output → `CGImage`), `PlayerStatus.waitingMovie`, `PlayerEngine.movie`/`finishMovie()`; model menggambar bingkai sebagai lapisan penuh, **klik atau Esc melewati [D]** (cara melewati di exe tidak ditemukan), selesai/gagal buka → skrip lanjut. Tanpa pemutar (tes/CLI) video dilewati seperti sebelumnya. Mute memutus suara video. `0xe` kini dukungan "dugaan (ditandai)"; tersisa belum didukung: `0x1a`, `0x176` (2 panggilan).
- Belum diperiksa: sinkron audio/video panjang, `Esc` di exe, perilaku BGM saat video (skrip memanggil `stopBGM` sendiri bila perlu).

## 30. Fase 10 langkah 4 — sisa efek
- **`0xeb…0xef` = `CWaveFade`** (vtable `0x557054`; `FUN_00498830`; pembungkus `FUN_00433260/00433300/004333a0/00433440` = masuk-hitam, keluar-hitam, masuk-putih, keluar-putih; `0xeb` → `FUN_00445350`, `0xec` → `FUN_00445390`; `g_SceneHidden` diset seperti transisi lain; `a0` = waktu `×3/5` lalu `×(0x20 − kecepatan transisi)/16`, `a3` = tunggu) [V]. Gambar (`FUN_00498ad0`): tiap piksel diambil dari sumber yang digeser (dx, dy) lewat tabel sinus/cosinus; besar geseran `tabel × (256 − t) >> (9 − [0x100])` (≈ **16 px pada parameter 5**, kelipatan dua tiap +1; 233 dari 241 panggilan memakai 5) dan frekuensi `<< [0x104]`; keluaran dikalikan alfa (masuk dari hitam / keluar ke hitam). Player: `TransitionStyle.wave(amp, freq)` — gelombang sinus horizontal (per baris) dan vertikal (per kolom) dengan amplitudo `16·2^(amp−5)·cakupan`; panjang gelombang 200 px dan fase = **dugaan**; pemetaan a1 → amplitudo, a2 → frekuensi **dugaan** (hampir selalu sama). `CMosaicFade/CMosaicCrossFade/CTurnFade/CSnap` punya kelas tetapi **tidak ada panggilan di korpus** (fungsi pemakainya tidak dipanggil skrip) → tidak ditiru.
- **`0x5b`** (`FUN_00447de0`, 28 panggilan; `CActionObject_StartShake`): getar layer gambar. Urutan argumen dari statistik: (waktu, layer, bendera, amplitudo, periode, antrean, tunggu); memakai `ShakeState` yang sama dengan getar sprite `0x131`. Layer gambar yang ada → digetarkan (`ImageState.shakeDX/DY`), selain itu **seluruh adegan** (`SceneState.screenShakeX/Y`) [D]. Waktu 0 = berhenti.
- **`0x54`** (`FUN_00447580`, 20 panggilan): (layer, waktu, a2, a3, a4, a5, tunggu): pasangan (a2, a3) = skala awal %, (a4, a5) = skala akhir % dalam `waktu·3/5` frame (korpus: 100,100 → 125/110: zoom pelan) [D: arti dua pasangan].
- **`0xf5`** (557 panggilan, `FUN_00443f70` → `FUN_00433810`): menulis parameter tersimpan (`0x6322e8/ec/f0`, ikut `RestoreSceneState`) pada objek layar dengan bendera `| 0x3000`; muncul sesudah ganti latar/tampil sprite; **arti tetap [?]** → tetap diperlakukan sebagai fade/tunggu (tidak diubah).
- **Pitch SE:** `0x174(nama, a1, a2, a3, tunggu)`: `a1` 100 (6205×)/0 (76×)/30 (1×) = volume, `a2` = 0, `a3` = 100 pada 6281 dari 6282 panggilan (sekali 50). Hanya **satu** panggilan berbeda → pitch tidak dipasang (dampak nol di korpus); `CSE` (`FUN_0041fdd0`) memakai tiga penghitung (volume, a2, a3) tanpa fungsi frekuensi yang terbaca [?].
- **Crossfade BGM:** tidak ada [V]. `0x180` → `FUN_00442500` → `FUN_004090f0`: objek BGM lama dipanggil `vtable+0x2c` (hancur seketika) lalu `CBGM` baru dibuat dan fade-masuk `a1`; yang berfade-keluar hanya `0x182`. Jadi perilaku player (lagu lama berhenti, baru fade-masuk) sudah sesuai; tidak dibuat crossfade.
- **Nama BGM kanan-atas (`CBGMName`, opsi Config 82/83; bawaan mati = kolom 18 = 0):** `FUN_004090f0` membuat `CBGMName` (`FUN_00458450`) tiap lagu dimulai bila `DAT_006328f8 ≠ 0`; gambar judul = bagian ke-i `PlayBGMName.spm` (57 bagian 20 px; `BGMName.spm` dipakai daftar mode musik) [V]. Player: tampil 300 frame dengan fade (letak kanan-atas, lama, fade = dugaan).
Uji: `RemainingEffectTests` (8).

## 31. Analisis klip (original vs player): `0x4f`, alfa awal gambar, nama sel `.spm`, kelas transisi
Rincian dan bukti: `docs/analisis-klip.md`. Label V/K/D/?.
- **`0x4f` imageLayerMove** [V: `Func_4f_ImageMove` `0x447000` + klip]: a4 = antre (bukan "berwaktu"); durasi selalu `a1·3/5` frame (a4 = 0: `FlushQueue` + `FUN_00476340`; a4 ≠ 0: antre `FUN_00478940`). Perubahan perilaku lama (dulu a4 = 0 → seketika).
- **Alfa awal `0x44`** [K]: gambar terlihat penuh; `0x64` pertama dengan target > 0 memulai dari 0 (fade-in), target 0 mulai dari 1; `0x44` baru membuang tween lama layer itu. `0x45` tidak berubah.
- **Nama sel `.spm`** [V]: CP932, bukan UTF-8 (`SpmDocument.decodeName`). Dampak: animasi efek bernama Jepang (mis. retakan kaca `EF_08_A.spm` → `鋭割01_000NN.png`) kini tergambar; 31.858 sel di semua `.spm`, 24 hilang (`charselectchar.spm`).
- **Kelas transisi** [V kode + klip]: pabrik `0x431ce0…0x4334e0` → `CFade` (0x495840), `CCrossFade` (0x494730), `CMosaicFade` (0x496300), `CMosaicCrossFade` (0x495f60), `CCurtainFade` (0x495150), `CScrollFade` (0x497520), `CScrollCrossFade` (0x497060), `CRuleFade` (0x496c10), `CRuleCrossFade` (0x496930), `CTurnFade` (0x497cb0), `CWaveFade` (0x498830), `CWaveCrossFade` (0x498240). Pemetaan id → kelas/mode: `0xba…0xce` CFade (7/7/7: mode 0, 2, 1, 3, 4, 5 + `CCrossFade` pada `0xc0/0xc7/0xce`), `0xcf…0xd4` CMosaicFade mode 0, 2, 1, 3, 4, 5, `0xd5` MosaicCross, `0xd6…0xdb, 0xdd, 0xde` CScrollFade mode 0, 2, 1, 3, 4, 5, 6, 7, `0xdc/0xdf` ScrollCross (dc: dengan pudar), `0xe0/0xe1` CCurtainFade 0/2, `0xe2…0xe5` CRuleFade 0, 2, 1, 3, `0xe6` RuleCross, `0xe7…0xea` CTurnFade 0…3, `0xeb…0xee` CWaveFade 0, 2, 1, 3, `0xef` WaveCross. `0xf1…0xf6` **bukan transisi** (mode filter layar pada objek konteks).
- **Struktur tampilan** [V klip]: kelas non-silang tidak memakai adegan lama (layar langsung hitam/putih, adegan baru dibuka lewat topeng); kelas silang memakai adegan lama.
- **CCurtainFade** (`FUN_004955a0`) [V kode]: strip 20 px; nilai strip `v = P − x_strip` (menutup) / `256 − (P − x_strip)` (membuka), `P = q·(W+256)`; `v ≥ 256` hitam, `0 < v ≤ 128` petak `CurtainFade.bmp` × `v/128`, `128 < v < 256` petak dicerahkan (mode `0x20`, nilai `2v − 256` [D]) alfa penuh. Petak 20×20 = gradien horizontal 255→8.
- **CMosaicFade** (`FUN_00496690`) [V kode]: blok `d = 65 − t/4` (masuk, mode 0/1) atau `t/4 + 1` (keluar, 2/3) dengan `t` 0…256; surface dikecilkan `W/d × H/d` lalu digambar ulang; mode 0: kecerahan `t`, 1: tambah putih `256 − t`, 2: kecerahan `256 − t`, 3: tambah putih `t`; mode 4/5: silang putih tanpa mosaik.
- **CScrollFade** (`FUN_004978a0`) [V kode]: adegan bergeser `lerp(dir·layar → 0)` (masuk) / `lerp(0 → dir·layar)` (keluar) disertai kecerahan (mode 0: `t`, 2: `256 − t`, 1/3: tambah putih, 6/7: tanpa).
- **CScrollCrossFade** (`FUN_00497330`) [V kode; kurva D]: lama bergeser ke arah a2 + menggelap (`256 − t`), baru dari arah a1 + alfa `t`.
- Uji: `ImageMotionTests` (4), `SpmNameTests` (3), `TransitionClassTests` (8), `TransitionStyleTests` (tirai diperbarui).
- **`0x82` setLayerPivot** [V]: pivot skala/rotasi gambar layer = (x, y) piksel dari sudut kiri-atas gambar (−999999 = tengah); `0x44` baru mereset ke tengah. `0x81` (`FUN_004499b0`) menulis `+0x158/+0x15c` objek (arti belum jelas) — noop.
- **AUTO menunggu suara** [V pengguna; model K]: klik otomatis bila jeda teks (`autoDelayFrames`) terpenuhi dan suara pesan (`OggDuration`) selesai; uji `AutoVoiceWaitTests` (3).

## 32. Layar sistem dari klip asli (fase 10 lanjutan)
Rincian: `docs/sistem-ui-asli.md` §7. Ringkas [V klip / K]: bar sistem `x = system.dat[190] = 505` (V kode+klip); bar simpan kanan tanpa lencana memuai, kartu thumbnail 145×109; dialog konfirmasi (185, 244); Config satu gulungan; backlog kanvas dari `Interface.spm` 19…25; tooltip/label info bergaya HelpChip/CInfoMessage; teks exe untuk label info. Uji: `BacklogScreenTests` (4), `SaveUILogicTests` (kartu), `ConfigLogicTests` (gulungan kontinu).

## 33. Tag teks pesan `@s`, `@k` (laporan "BEGIN!!!" dan "MONDAY" tidak muncul)
- **Penyebab [V]:** `parseMessageText` menelan semua karakter token (huruf/angka) sesudah `@s`, jadi `@s4455BEGIN!!!` → "BEGIN" ikut terbuang (hanya "!!!" tersisa); begitu juga `@s4455Monday.`.
- **`@sAABB`** [V klip + data]: tepat 4 angka; **BB = tinggi font** (`@s1826` = bawaan 26 = `TextStyle.size`, 1.975 kemunculan; `@s2228` = 28 (864×); `@s4455` = 55 ("BEGIN!!!"); `@s3038` = 38 ("Let's do this!"); `@s4040` di tengah kalimat = satu huruf besar); AA = lebar sel (dugaan: lebar `CreateFontA`), diabaikan (skala lebar pakai rasio tetap). Teks sesudahnya boleh diawali angka (`@s30331!` = `@s3033` + "1!"). Berlaku sebagai run ukuran sampai `@s` berikutnya (`MessageState.sizeRuns`, dipetakan ke `displayText` oleh `displaySizeRuns`); render memakai font per run, tepi/gradien dari font terbesar pada baris.
- **`@i<2 angka>`, `@w<4 angka>`** hanya menelan angka. **`@k`** [V klip]: pesan **lanjut tanpa klik** begitu teks selesai tampil, dan `0x15a` (teks tanpa pembicara) berikutnya **disambung** ke teks yang masih tampil (mesin ketik melanjutkan; nama/wajah dipertahankan) — contoh klip: "<kalimat>@k" lalu `0x15a` "@hS25_… @n@n @s4455BEGIN!!!" = baris 1 lama, baris 2 kosong, baris 3 "BEGIN!!!" besar. `0x158` mereset. 134 pesan memakai `@k`.
- **`@h<nama>` / `@H<nama>`** [V klip: wajah "BEGIN!!!" berteriak; "Well, sure.@k" lalu `@hS01_MOMO…_L ...sample`]: `nama` = `spriteName` baris `stand.dat` (77 dari 78 nama di korpus; satu salah ketik `S20_AZUMI_0_0_…`). Sprite di layar milik karakter yang sama (dua segmen nama pertama) berganti pose seperti `0x120` pada layer yang ada, dan wajah jendela pesan = `faceFile` baris itu (varian `_L`/`_Z` tak punya wajah → wajah lama tetap). Label "0x15a: dugaan" dihapus.
- **Belum:** `@e`, `@a` tetap dibuang; lebar AA; huruf setengah-lebar katakana (ｲ) di font tidak tergambar benar.
- Uji: `MessageTagTests` (6); `AutonomousFlowTests` disesuaikan (pesan `@k` tanpa klik).

## 34. Sisa transisi/filter: `CTurnFade`, `0xf5`, `0x81`
- **`CTurnFade`** (`0xe7…0xea`; ctor `FUN_00497cb0`, draw `FUN_00497f70`) [V kode]: surface adegan digambar terhadap pusat layar dengan sudut `(256 − t)·64` satuan (65536 = 360° → 16384 = 90°) pada sumbu tegak (yaw, arah 0/2) atau datar (pitch, arah 1/3) disertai kecerahan (mode 0 masuk dari hitam, 1 keluar-hitam, 2 masuk-putih, 3 keluar-putih). Player: `TransitionStyle.turn(axis:)` = skala cos(90°·q) di sumbu itu + penutup hitam/putih (`axis = a1 % 2`; kurva linear D; perspektif tidak ditiru). Dipakai 2× di korpus (tak ada di rute klip) → bentuk visual belum dicocokkan dengan klip [?].
- **`0xf5`** (557×) [V kode + klip]: `FUN_00443f70` → `FUN_00433810` hanya menulis bendera filter layar (`DAT_006322e8 = a2 | 0x3000`, waktu, warna awal) pada objek konteks; **tidak** membuat objek transisi dan tidak menulis `g_SceneHidden`; menunggu hanya bila a4 ≠ 0 (selalu 0). Klip asli (CALL 386) tidak menunjukkan efek. Player: no-op (tanpa silang; adegan lama tetap menunggu transisi berikutnya); dulu silang 30 frame (perubahan perilaku lama). Wujud filter (jika ada) = [?].
- **`0x81`** (5×, selalu `(100, 0, 0)`) [V kode]: `FUN_004499b0` menulis offset jangkar objek (`+0x158/+0x15c`, dikurangkan dari posisi gambar; ctor `FUN_00472150`) — nilai (0, 0) = bawaan, jadi **noop persis**. `0x82` (6×) juga selalu `(100, 0, 0)`.
- Uji: `TurnFadeAndFilterTests` (3).

## 35. Peta tag teks pesan dari exe (`FUN_00469ca0` = penguraian teks `CMessageWindow`/`CMessageBox`)
Satu `switch` pada karakter sesudah `@` (`param_1+0x1a8` = bit mode jendela; bit 1 = jendela pesan normal). Status tunggu skrip = `g_ScriptWaitState` (bit: 2 = skrip berjalan, 4 = menunggu kotak pesan selesai, 8 = jeda halaman, 0x10 / 0x20 / 0x40 = jenis penantian tag; `UpdateScriptRunner` `0x43cb..` hanya melanjutkan skrip bila bernilai 2).
| tag | tindakan di exe | status player |
|---|---|---|
| `@@` | karakter `@` literal | `@@` → "@@" (belum; tak ada di korpus) |
| `@h<nama>` / `@H<nama>` | nama dicari di `stand.dat` (`lstrcmpiA`); wajah jendela pesan diganti; **`h` (kecil)** juga mengganti sprite di layar yang memakai **deret kostum yang sama** (`stand.dat` kolom 0 = `group`, 94 grup ≈ 45 karakter × kostum); `H` hanya wajah | **selesai** (`applyPoseTag`) |
| `@sAABB` | `+0x1f8` = AA (lebar font), `+0x1fc` = BB (tinggi font); bila AA = 0, AA/BB dan jarak diambil dari tabel preset `DAT_0064b318 + BB·0x10` | BB dipakai; AA diabaikan; preset (AA = 0) belum |
| `@k` | `g_ScriptWaitState = 2` → skrip berjalan terus tanpa menunggu klik (teks `0x15a` berikutnya disambung) | selesai |
| `@a` | `ws = 0x10` (bila bit 1): penantian khusus yang tak dilepas `UpdateScriptRunner`; dilepas oleh penanganan klik/kotak pesan — **arti tepat belum jelas** [?] | dibuang |
| `@e` | `ws = 0x20`; pada mode ulang/lompat (`DAT_0057eee0 ≠ 0`) diturunkan jadi 2 (`FUN_00468d30`) — penantian yang dilewati saat skip [K] | dibuang |
| `@p` | `ws = 8` lalu 4: jeda halaman (tunggu klik, kosongkan kotak) | belum (tak ada di korpus) |
| `@t<4 angka>` | `ws = 0x40`, tunggu `n` (×10 ms), lalu ws lama dipulihkan | belum (tak ada di korpus) |
| `@w<4 angka>` | jeda mesin ketik `n·24/5` satuan = `n·0,6` frame (di `+0x1e4`) | belum (2× di korpus: `@w0500@k` ≈ 5 dtk) |
| `@f<2 angka>` / `@m<2 angka>` | kecepatan ketik (`+0x1b0` / `+0x1ac`) | belum (0× di korpus) |
| `@i<2 angka>` | warna teks sejak posisi itu = **warna karakter nomor NN** (`+0x180 = v[NN]`, `v` = vektor warna per karakter `0x64b4e0`; sumber warna pesan: `*(0x64b4ec + idKarakter·4)`) | **selesai** (12 Okt; 315× di korpus, semuanya `@i20` = Azumi = kelompok 9 "Minor Characters") |
| `@v<token>` | suara (karakter `0-9A-Za-z_`) | selesai |
| `@n` | baris baru | selesai |
| `@r<teks>@<furigana>@` | ruby (dua lajur) | belum (tak ada di korpus) |
| `@c`, `@d`, `@l`, `@o<3 angka>`, `@g` | bendera/parameter kotak pesan (`+0x1c4`, `+0x200`, `+0x202`, `+0x1b8`) | tak ada di korpus |
Catatan: korpus memakai `@v` (59.827), `@n` (34.873), `@s` (3.275), `@k` (134), `@h` (72), `@H` (68), `@a` (49), `@e` (11), `@i` (2), `@w` (2).

## 36. Suara tidak terdengar (OGG pendek) dan warna teks per pembicara
- **Suara [V diukur]:** di macOS `AVAudioPlayer(data:)` gagal (`prepareToPlay`/`play` = false, tanpa error) untuk **semua OGG Vorbis pendek** — suara karakter (`00250001.ogg`), suara sistem (`SystemVoice*.ogg`) dan SE (`SE013.ogg`) — padahal BGM panjang (`BGM99.ogg`) dan `AVAudioFile`/`AVAudioPlayer(contentsOf:)` membacanya normal; mencoba `fileTypeHint` tidak membantu. Akibatnya selama ini hanya BGM yang berbunyi. Perbaikan: `OggPlayback` (AudioToolbox `ExtAudioFile` dari memori → WAV PCM 16-bit → `AVAudioPlayer`), dipakai `AVAudioOutput` dan `RecordingAudio`; suara sistem awal (`0x1e`: `SystemVoice1102` "Minato Soft", `SystemVoice0201` judul) kini terdengar. `0x1e` memakai volume suara sistem (`systemVolume`, `0x632974`) dan sambungan `@k` tidak lagi memotong suara pesan sebelumnya. Uji: `OggPlaybackTests` (3).
- **Warna teks:** `char.dat` kolom pertama = kelompok warna (baris `FontColor.dat`: Yamato 10,14,16 · Momoyo 14,12,11 · Kazuko 16,10,9 · Miyako 13,10,14 · Yukie 9,16,9 · Chris 15,15,8 · Shouichi 16,7,3 · Gakuto 15,10,5 · Takuya 9,9,16 · Minor 12,16,12 · Other 16,16,16; ×16 = 0…255), dapat diubah di Config (penggeser 200+4k). Isi teks = gradien warna itu (atas ×0,975, bawah ×0,63), tepi = (11,15,5) + warna×0,07; "Other"/narasi = gaya krem bawaan [V klip: Momoyo cokelat-krem, Yukie hijau, Tesshin hijau pucat; rumus gradien D]. `MessageState.colorGroup`. Uji: `MessageColorTests` (4).
- **Nama pembicara dan garis baris [V pengguna]:** nama memakai warna kelompok pembicara yang sama dengan isi teks; garis di bawah tiap baris (`messageline.png`) tidak tampil semua sekaligus — baris pertama tampil sejak pesan muncul, baris berikutnya baru muncul saat mesin ketik mulai masuk ke baris itu (`m.shown > awal baris`). Uji: `MessageLineAndNameTests` (2).

## 37. Adegan tertutup menutup semua gambar berkas; jendela simple tanpa nama (laporan CALL 644)
- **Latar tidak hitam [V klip 135–145 dtk]:** `0xd0` (mosaik keluar-hitam, CALL 641) menutup adegan beserta layer gambar berkas (layer 50 `#BG001` = gerbang asrama yang baru digeser); pada CALL 644 layar **hitam penuh**. Player menggambar gambar berkas (layer di bawah/atas sprite) SESUDAH penutup (perilaku lama §20 "kartu di atas penutup"), sehingga gambar gerbang tetap terlihat di atas hitam. Perbaikan: semua layer gambar `0x44` digambar sebelum penutup; hanya animasi `0x45` (tombol judul) di atas penutup. Alur Start CALL 316–352 tidak terpengaruh (kartu di atas latar hitam lewat `0xb2`, bukan penutup). Perubahan perilaku lama.
- **Nama pembicara [V klip]:** jendela "simple" (`0x157` a0 = 1, `Interface.spm` gerakan 1) **tidak menampilkan nama** (Tesshin/Momoyo/Ageha di adegan awal, "Freshman Girl", "???"); jendela normal (a0 = 0) menampilkan nama berwarna kelompoknya (Yamato biru, Miyako ungu). Uji: `HiddenSceneAndSimpleNameTests` (2); `EffectTimelineTests` diperbarui.
- **Koreksi (klip asli, pesan Tesshin pertama CALL 305):** nama "Tesshin" dan jendela **normal** tampil, padahal sebelumnya ada `0x157(1,0)` (CALL 304). Penyebab (dan kemungkinan "bug game asli" yang jadi perilaku): `0x157` → `FUN_0043ad90` membuat objek jendela hanya bila belum ada (`DAT_0064a424 == 0`); `0x157` kedua pada CALL 302 (0,0) lalu 304 (1,0) diabaikan, jadi gaya = gaya pembuka pertama. Player meniru: `0x157` saat jendela terbuka diabaikan. Pesan berikut yang dibuka dengan `0x157(1,0)` sesudah `0x158` tetap simple (tanpa nama).
- **Teks besar `@s…` memakan dua baris [V pengguna + klip]:** baris kosong persis di atas baris bertinggi font > dasar ("BEGIN!!!", "Monday.") tidak memakai garis; hanya garis di bawah teks besar yang tampil. Uji: `WindowBeginAndBigTextRuleTests` (2).

## 38. `CWaveFade` (`0xeb…0xef`) dibongkar penuh (laporan "wiggle ripple beda dengan ori", CALL 833)
Dari `FUN_00498ad0` (draw) dan tabel `FUN_00527d80`; dicocokkan visual dengan klip asli (409,4–411,5 dtk) [V]:
- **Tabel:** `sinT[i]`/`cosT[i]` = `round(1024·sin/cos(2π·i/65536))` (65536 entri); `FUN_00431760(dx, dy)` = hypot·1024; `FUN_004986e0(dx, dy)` = atan2 dalam 1/1024° (0…360°).
- **Per piksel (x, y)**, pusat layar (400, 300): `r = hypot(x−400, y−300)`; fase indeks tabel = `(((r·1024 − t·1024) << freq) & ~7)·8 / 360`; besar `m = sinT[fase]·faktor >> (9 − amp)`; arah **radial**: `dx = ((cosT[θ]·m >> 10) + 512) >> 10`, `dy` dengan `sinT[θ]`, θ = sudut piksel dari pusat; piksel tujuan mengambil sumber `(x − dx, y − dy)` (tetangga terdekat), di luar gambar tidak ditulis (tetap hitam/putih dari isian awal). Jadi bukan riak per baris/kolom (dugaan lama §30) melainkan **cincin gelombang dari pusat layar**: panjang gelombang `2880 / 2^freq` px (freq 5 → 90 px), amplitudo maksimum `256 / 2^(9−amp)` px (amp 5 → 16 px), cincin bergerak 1 px per satuan `t`.
- **`t` dan `faktor`** (counter 0…256 selama durasi; kecerahan ikut): mode 0 masuk-hitam (`0xeb`): `t` 0→256, kecerahan `t/256`, faktor `256 − t`; mode 2 keluar-hitam (`0xec`): `t` 256→0, faktor `256 − t`; mode 1 masuk-putih (`0xed`): `t` 256→0, faktor `t`; mode 3 keluar-putih (`0xee`): `t` 0→256, faktor `t`. Dalam variabel player (`q` = tingkat penutup 0…1): faktor = 256·q; `t` = 256(1−q) (hitam) atau 256·q (putih). Sudut tepi layar yang membulat dan tepi melengkung pada klip dihasilkan rumus ini.
- Uji: `testWaveDistortIsRadialRingsFromScreenCenter`.

## 39. `0xf5` = getar seluruh layar; fade-in per huruf (laporan "BEGIN!!!": ada efek getar dan huruf memudar)
- **Koreksi §34/§analisis H1:** `0xf5(waktu, bendera arah, amplitudo, periode, tunggu)` (557×) **bukan filter**, melainkan **getar seluruh layar** — argumen persis `0x131` spriteEffect tanpa layer (`(50, 1, 8, 1, 0)` = 30 frame, arah/bendera 1, ±8 px meluruh, periode 1). Klip asli CALL 412 (menjelang "BEGIN!!!"): seluruh adegan bergetar 119,1–119,6 dtk (selisih frame ≠ 0 di semua piksel), lalu diam. Player memakai mesin getar layar yang sudah ada (`ShakeState`, `screenShakeKey`); tunggu bila a4 ≠ 0. Perubahan perilaku lama (sebelumnya no-op). Dalam tes `TurnFadeAndFilterTests` klaim "tanpa efek terlihat" tidak berlaku lagi untuk `0xf5` (hanya "bukan transisi").
- **Fade-in per huruf [V kode `CChar::update` `0x467380`]:** huruf yang muncul (state 3) menaikkan penghitung `+0xd4` 1 per frame sampai `+0x148` = 6 (`+0x1b0` dari tabel mode jendela `0x57d288`, kolom ke-5 = 6 untuk jendela pesan normal dan simple); alfa = umur/6, linear. Instan pada mode ulang/skip (`DAT_0057eee0 ≠ 0`). Player: `MessageState.ages` (umur per satuan UTF-16, tidak disimpan) diperbarui `tickControls` tiap frame; renderer menggambar tiap kelompok umur yang sama dengan alfa umur/6. Uji: `ScreenShakeAndLetterFadeTests` (3).
- **Perbaikan (laporan "semua bergetar" dan "teks kedip-kedip"):** (1) getar layar sekarang menggeser SELURUH adegan — latar, sprite, gambar berkas, wajah dan jendela pesan — hanya bar kontrol/UI sistem yang diam (`composite` membungkus semuanya dengan satu translasi; sebelumnya hanya latar+sprite). (2) Bug kedip: begitu teks penuh dan `ages` dikosongkan, siklus berikutnya mengalokasikan umur 0 lagi sehingga fade diulang tiap 6 frame; kini pemrosesan fade berhenti bila teks penuh dan `ages` kosong. Uji: `testNoFlickerAfterFullyRevealed`, `testScreenShakeMovesMessageWindowToo`.

## 40. `0xf1…0xf6`: efek objek latar/layar, bukan transisi; peta tag teks tersisa
- **`0xf1…0xf4`** (`FUN_00443240/560/890/c00`): menulis mode-efek + tiga counter pada objek konteks dan menandai objek latar kotor (`[0x64110c + 0x660] = 1`); mode = id mode gambar `FUN_00472150` ({1 → `0x10` kecerahan kali, 2 → `0x20` menuju putih, 9 → `0x400`, 10 → `0x800`, tint per kanal}); `0xf2` (25×): `(waktu, persen, tunggu)` → latar memutih ke `persen`% dalam `waktu·3/5` frame (persen 0 = normal; korpus 0 ×13, 60 ×8, 100 ×4); `0xf1/0xf3/0xf4`: 0 panggilan. Sebelumnya `0xf1…0xf5` semuanya masuk `TransitionTable` (diperlakukan transisi masuk 30 frame dengan silang adegan lama — salah: untuk `0xf2` itu mengganti latar secara halus dan menahan skrip). Kini keluar dari tabel; `0xf2` = tween `BackgroundState.whiten` (render: isian putih beralfa di atas latar, di bawah sprite); `0xf5` = getar layar (§39). `0xf6` (16×; `FUN_004338d0`): tiga nilai (satu instan di `+0x3a8`, dua counter berwaktu `+0x370/+0x38c`) — arti belum diketahui, tetap noop [?].
- **Tag `@a`/`@e`** [?]: `@a` → `g_ScriptWaitState = 0x10`, `@e` → `0x20`; keduanya hanya dilepas oleh penanganan masukan (`FUN_004285b0`/`FUN_004294b0` memeriksa topeng tunggu per objek UI); `@e` diturunkan ke 2 pada mode ulang/lompat. Dugaan: `@e` = tunggu klik di akhir pesan, `@a` = tunggu klik di awal baris; keduanya setara tunggu klik biasa yang sudah dilakukan setiap pesan → tetap dibuang (dampak 60 dari >90.000 pesan).
- Uji: `BackgroundWhitenTests` (3).


## 41. Masukan dan sisa fitur sistem (fase 11 butir B/C/D)
- **Bar auto/skip** (`ModeBarUI`): `Interface.spm` 35 (auto) / 36 (skip), jangkar (430, 570); tombol `button.dat` 30–32 / 33–35 relatif ke bar (kunci, keluar mode, penggeser panjang 175). Dibandingkan dengan klip asli (CALL 167–1080, ±100 dtk): posisi ikon, ✕, penggeser dan kenop cocok ±1 px [V]. Penggeser mengubah `autoSpeed`/`skipSpeed` (0…32); kunci hanya tampilan [K]; bar tampak saat mode aktif dan tidak ada layar/bar kontrol lain.
- **Opsi 132 "Don't wait for voices"** → `autoWaitsForVoice = false`. **Opsi 150** (keburaman jendela): `FUN_00468a40` memanggil gambar jendela dengan alfa `nilai × DAT_0063298c >> 5`; `DAT_0063298c` bawaan `0x20` (`FUN_00407fd0`), jadi **32 = buram penuh**, bukan 16 [V exe]; `CNameWindow` memakai `DAT_0063298c·4` sebagai alfa tujuan. Berkas konfigurasi lama (16) tidak dibawa (kunci `windowOpacity2`).
- **`InputMap`** (platform-netral; kode tombol = kode virtual macOS): peran A/B/C (kolom 161–163; bawaan Z/X/C), pintasan F1…F7 (169–175: panik, kecepatan tinggi, tangkapan layar, mode layar, simpan, muat, config), dapat diganti dari layar Config (klik kolom → tekan tombol; Esc batal; tombol yang dipakai peran lain bertukar). Fungsi klik kanan (176), tengah (180), tombol B (184), C (188), ctrl (192), shift (196): empat pilihan **close window / auto mode / skip read / skip all** [V string `button.dat`]; bawaan 176/181/184/189/194/199. Ctrl/shift bekerja selama ditahan [D]; klik kanan/tengah dan B/C bekerja sebagai pengalih.
- **Mode panik:** `PanicMode.bmp` (800×600, Notepad palsu "File(F) Edit(E) …"): permainan dijeda, suara dibisukan; tombol/klik apa pun kembali (tombol keluar asli tak diketahui [D]).
- **Kursor:** `Interface.spm` 95/96 (41×43) dari `Mouse.png`; opsi 71/72/73 = jenis 1 / jenis 2 / kursor sistem. **Mode layar:** opsi 68/69/70 = layar penuh / layar penuh rasio tetap / jendela (macOS: keduanya layar penuh, rasio selalu dijaga); F4 membalik.
- **Tombol bar 6/10:** `PlayerEngine.choiceHistory` (maks. 50) menyimpan keadaan di klik terakhir sebelum tiap menu `0xa9` (`settledSave`: efek yang berjalan dihitung selesai pada salinan, tanpa mengubah permainan); "Previous choice" memuatnya (di menu pilihan → menu sebelumnya), "Next choice" = skip semua teks sampai menu pilihan berikut (`skipToChoice`). Konfirmasi jenis 8 dan 7. Perilaku asli tidak diamati [D].
- **Simpan/muat keadaan baru [D]:** pivot gambar, pemutihan/zoom/pivot latar, `sizeRuns`, `keep`, `colorGroup` ikut JSON; berkas lama tanpa kunci itu tetap termuat; getar layar dan umur huruf **tidak** disimpan, `shown` selalu penuh saat dimuat (perubahan: sebelumnya `shown` tersimpan apa adanya).
- **Layar Loading:** `Loading.png` (gerakan 97) tidak punya pemanggil yang ditemukan; tidak diimplementasikan.
- **Skip speed:** exe memakai `DAT_00632984 + 1` (bawaan 8 → 9 iterasi/frame) saat bit mode `0x800`; hubungan dengan penggeser 133 tidak terbukti, jadi kecepatan skip pemain tetap tetap [?].
- Uji: `ModeBarTests` (6), `InputMapTests` (3), `KeyboardAndMouseInputTests` (9), `ChoiceNavigationTests` (4), `SaveRoundTripNewStateTests` (3), `WindowOpacityTests` (3), `ScreenModeAndCursorTests` (4), `PanicModeTests` (3).

## 42. Audit korpus dan sisa butir (fase 11 A/E)
- **Audit korpus** (`docs/audit-korpus.md`): 1.097 entri / 27 script; 0 stall; 40 "return tanpa frame" = rutin yang dipanggil (bukan galat). Temuan yang diperbaiki: nama SE tak persis (`SE78`→`SE078`, `SE0208`→`SE208`; `GameAssets.resolveSE`), `.png` ↔ `.bmp` (`CI000001`; `alternateImage`), `0x86/0x87/0x8e/0x176` (pengembalian nyata/dugaan). Tersisa: **`0x1a` = tanggal jendela hari** (butuh tangkapan).
- **`0x1a(bulan, hari)`** [V kode `CScript_CallFunction` case 0x1a]: `DAT_006323cc/d0` = bulan/hari; `FUN_004542e0` menghitung hari-dalam-pekan (`(basis tahun `DAT_0064a934` + hari − 1 + hari-kumulatif bulan sebelumnya) % 7`, kabisat `DAT_0064a938`) → `DAT_006323d4`, lalu `vtable+0x1c` objek `DAT_0064a4cc` (jendela hari; `0x1b`/`0x1c` tampil/sembunyi). Aset `day1…31.png`, `week01…07/11…17.png` (merah = libur [K]); letak di layar [?].
- **Skit keluar (opsi 118/119):** `UpdateAppMode` mode `0x100`/2 memuat skrip kolom 69 hanya bila `DAT_00632ae0 == 0`; radio 118 → 0 (bawaan), 119 → 1 (langsung keluar). `PlayerEngine.exitSkit` ← `PlayerSettings.exitSkitEnabled`. Skit-nya = skrip `act_r` entri 0 (acak 1 dari 106 segmen) — tidak ada kelas tampilan khusus yang perlu ditiru.
- **Playlist galeri** (`CPlayList`, vtable di `FUN_00492e10`; `FUN_0048e4f0` toggle, `FUN_0048e980` ambil berikut, `FUN_0048e790` kosongkan; `FUN_00489b90` dispatcher masukan `CExtraMode`): klik tengah (`DAT_0057ef01`) pada butir terbuka = masuk/keluar antrean (balon bernomor = jumlah + 1; mencabut menurunkan nomor berikutnya); klik kiri (`DAT_0057ef03`, `FUN_0048bfa0`) = putar (butir dalam antrean → kursor antrean di butir itu, lalu `0x7/0x8` memutar butir berikut sebelum menu muncul lagi; bukan antrean → putar sendiri); klik kanan (`DAT_0057ef02`) = kosongkan antrean bila terisi, selain itu tutup. Balon = `EventPlayList.png` (`Interface.spm` bagian 255 balon 54×39; 256…265 angka 0–9, jarak +2). Player: `PlayerEngine.galleryQueue/Pos`, `toggleQueued/clearQueue/playFromQueue/advanceQueue`, aksi galeri `.toggleQueue/.clearQueue`. **Letak balon pada butir = DUGAAN**; antrean musik (lanjut tiap lagu selesai, `FUN_0048f1b0` tiap 0xb4 frame) belum.
- Uji: `AssetNameFallbackTests` (2), `ExitSkitOptionTests` (2), `GalleryPlaylistTests` (5; termasuk rantai tiga peristiwa nyata berurutan lalu kembali ke menu).

## 43. Pembacaan exe untuk opsi Config (tanpa footage baru)
- **Fungsi tombol (`FUN_004270f0`)**: `DAT_006329a0/a4/a8/ac/b0/b4` = klik kanan, klik tengah, tombol B, tombol C, ctrl, shift; nilai bit 1 = tutup jendela, 2 = auto, 4 = skip read, 8 = skip all. Pada **tepi tekan** semua fungsi berlaku; **selama ditahan** hanya bit skip (4/8) — jadi skip = tahan, tutup jendela/auto = sekali per tekan [V]. Bawaan `FUN_00407fd0` = 1/4/1/4/4/2 → id radio **176/182/184/190/194/197** (sebelumnya kutebak 176/181/184/189/194/199; **diperbaiki**: tengah = skip read, C = skip read, shift = auto). Kecepatan skip tombol tahan tetap 9 langkah/frame; mode skip memakai `DAT_00632984 + 1`.
- **Kecepatan skip** `DAT_00632984`: deskriptor penggeser 0…8, bawaan 8 (bukan 0…32/16). **Kecepatan slideshow** `DAT_00632988`: 0…32 bawaan 0; `FUN_00489b90` kasus 4: bila > 0 maju tiap `(0x23 − nilai) × 10` frame.
- **Gaya teks** (`FUN_00467540`, rasterisasi `CChar` dari `GetGlyphOutlineA` format 6 = 65 level): `DAT_00632990` gradasi 0…3 (bawaan 2) → offset kecerahan atas/bawah (0,0), (0,−128), (+64,−64), (+128,0) ditambahkan ke warna dasar tiap baris, dijepit 0…255; `DAT_00632994` tebal 0…2 (bawaan 0): geser-jumlah 1/2 piksel ke kanan, jepit 64; `DAT_00632998` radius tepi 0…2 (bawaan 1) dan `DAT_0063299c` bayangan 0…2 (bawaan 1): peta tepi = maks(glyph·4−1) pada kotak (2r+1)², diperpanjang s piksel ke bawah; isi = campuran warna isi dengan hitam menurut cakupan, alfa = maks tepi/isi. Nilai bawaan kita cocok dengan klip (gradasi bawah ≈ dasar − 64 ≈ 160 = diukur). Radio 137/141/144/147 → bawaan 139/141/145/148 [V sekarang].
- **Jendela tak aktif**: ID 84/85 = "Keep game running / playing sounds when window is inactive" (label di gambar menu). Player macOS: `NSApplication.didResign/BecomeActive` → `PlayerModel.appActive`.
- **Bisu**: perbaikan — `muted` dulu hanya mengganti sink sehingga BGM yang sedang main tetap terdengar (termasuk di mode panik); kini `AudioSink.setSilenced` menurunkan volume keluaran asli ke 0 dan lagu tetap dilacak.
- **Ikon pesan**: `Interface.spm` gerakan 5 "メッセージアイコン（通常時）", 6 "（既読時）" (10 bingkai, tiap 4 tik), 7 "表示途中時のENTERマーク", 8 "既読マーク" [V nama gerakan].
- Uji: `SkipSpeedAndGlyphStyleTests` (5), `MessageIconTests` (3), `SoundBarHideButtonsTests` (2), `SlideshowSpeedTests` (3), `MusicPlaylistTests` (3), `FontChoiceAndVoiceOptionTests` (4), `InactiveWindowOptionTests` (3), `MuteSilencesRunningAudioTests` (1), `DataDirectorySettingsIsolationTests` (1).

## 44. `CModeIcon`: ikon tunggu, tanda sudah-dibaca, tanda ENTER (dari exe, tanpa footage)
`system.dat` kolom 123/124/125 = gerakan `Interface.spm` 5 (ikon biasa) / 6 (ikon sudah-dibaca) / 7 (ENTER); 126/127 = (734, 140) posisi ikon dan ENTER; 128 = gerakan 8 (tanda sudah-dibaca); 129/130 = (732, −18) — semua relatif ke jendela pesan (19, 428) [V] → ikon (753, 568), tanda sudah-dibaca (751, 410).
- **Ikon tunggu** (`FUN_0045ee80`): alfa naik/turun 0x20 per frame (0…0x100 = 8 frame) bila `g_AppMode & 1`, `g_ScriptWaitState & 4`, UI aktif, jendela pesan terbuka (`+0x90 == 2`) dan seluruh teks sudah tampil (`FUN_0046c9c0`); animasi 5 bila belum dibaca, 6 bila sudah.
- **Tanda sudah-dibaca** (`FUN_0045efe0`): digambar bila bendera baca pesan saat ini (`script[+0x20c]` < 0 atau `readFlags[idx] ≠ 0`; dibekukan bila `DAT_00632454` = 1 = fungsi `0x2b`) menyala; tidak bergantung pada status mengetik.
- **Tanda ENTER**: alfa berdenyut ±8 per frame di ujung teks bila `g_ScriptWaitState & 8` (`@p` jeda halaman) dan jendela bukan status 0/3; `@p` ada nol kali di korpus → tidak pernah tampil di game ini.
- Player: `SceneRenderer.Options.messageRead/iconAlpha/iconPhase`, `PlayerModel.iconAlpha`. Uji: `ReadMarkAndIconFadeTests` (3), `MessageIconTests` (3).

## 45. Opsi kecil dari exe (putaran 4)
- **128 "Skip already read text" = `DAT_00632900`** (bawaan mati): `FUN_0043a090` menyalakan bendera `+0x101` bila pesan berikutnya sudah dibaca (`FUN_004542a0`); `FUN_004270f0/00427240` memakainya sebagai skip 9 langkah/frame sampai pesan belum dibaca, dan masukan apa pun (`DAT_0057ef10/01/02/03`) membatalkannya [V]. Player: `PlayerEngine.skipReadAutomatically/readSkipActive/cancelReadSkip()`; `PlayerModel` membatalkan pada klik/tombol.
- **84/85 = `DAT_00632944`/`DAT_00632948`** [V `FUN_0041bbf0`, `FUN_0041b6d0`]: tak aktif → loop tidur kecuali (84 menyala **dan** mode layar bukan layar penuh sungguhan `DAT_00632958 ≠ 0`); suara dijeda bila 85 mati. Mode layar penuh sungguhan (68) selalu jeda — diterapkan.
- **132 = `DAT_00632910`** terbukti dari `FUN_0043a090`: auto maju bila selang lewat dan (opsi menyala **atau** tak ada suara yang masih main); selang = `(panjang teks + 100) × (0x20 − kecepatan auto) / 0x14 + 1`. **`DAT_00632914`** (bawaan 1) = hentikan suara saat maju (checkbox 160 terbalik) — selaras dengan perilaku kita.
- **94 kecepatan jendela = `DAT_00632ac4`**: ctor `CMessageWindow` (`0x468730`) dan `CNameWindow` menyetel langkah fade = `max(0x20 − nilai, 1)` frame menuju alfa 0x100 (kurva linear = D). Player: panel jendela memudar masuk/keluar (`PlayerModel.windowFade`, `SceneRenderer.drawPanel`); hanya di tampilan (`windowAnimationEnabled`), tes tetap instan.
- **158/159 (pengurangan volume saat suara)**: variabelnya tidak ditemukan (kandidat `0x632950/54` ternyata terpakai di tempat lain); tetap tersimpan tanpa efek. Gamepad tidak ada di player.
- Uji: `AutoSkipReadTextTests` (3), `WindowFadeTests` (4), `InactiveFullscreenRuleTests` (1).

## 46. Tabel kontrol Config → variabel exe (`FUN_004026a0`) dan asal nilai awal
- **Tabel deskriptor** (`FUN_004026a0`, ±120 deskriptor `(tipe, … , alamat variabel, nilai)`): urutan di kode = **urutan id `button.dat`** — satu deskriptor per kontrol (radio = satu per pilihan, kotak centang/penggeser = satu). Terbukti pada jangkar: 68–70→`0x632958` (mode layar), 71–73→`0x632978` (kursor), 74/75→`0x6328d8`, 84/85→`0x632944/48`, 92–95→`0x632abc…ac8`, 96–117→`0x632918…940` (konfirmasi), 118/119→`0x632ae0`, 120→`0x63297c`, 127→`0x6328fc`, 128→`0x632900`, 131→`0x632908`, 132→`0x632910`, 133→`0x632984` (maks 8), 137–149→`0x632990…9c`, 150→`0x63298c`, 152–156→`0x632960…70`. Nilai ketiga deskriptor kotak centang = nilai saat **dicentang** (EBX = 0 → terbalik, mis. 160 = `0x632914`, bawaan 1 = hentikan suara; dicentang → 0).
- **Nilai awal** = `FUN_00407fd0` + **kolom `system.dat`** (alamat `0x64a754 + …`; string 0x1c byte, int 4 byte — pemetaan alamat→kolom diuji: kolom 114 = `0x64ae50`, 150 = `0x64aee0`): `0x632978` ← kol. 14 = 0 (kursor jenis 1), `0x6328d8` ← 15 = 1 (quicksave), `0x6328e8` ← 16 = 1 (bantuan), `0x6328ec` ← 17 = 1 (pesan info), `0x6328f8` ← 18 = 0 (nama BGM mati), `0x6328dc` ← 24 = 1 (skip hanya yang dibaca), **`0x6328e0` ← 25 = 0 (158 kurangi BGM saat suara: mati)**, **`0x6328e4` ← 26 = 0 (159 kurangi SFX: mati)**. Semua cocok dengan nilai awal player — **seluruh default Config memang berasal dari `system.dat` (Config.pac)**.
- **158/159**: `FUN_0041c800` (objek BGM) dan `FUN_00420370` (objek SE) memilih pembaruan volume yang berbeda selama suara berputar (`DAT_00640944 ≠ 0`) bila variabelnya menyala (`vtable[0]` vs `[1]` pada tabel fungsi `+0x120`). **Besar pengurangan ada di tabel fungsi itu, bukan di nilai Config; belum terbongkar** → tetap tanpa efek.
- **151** = `0x63294c` (bawaan 1): jendela "sederhana" — sekarang terhubung (`PlayerSettings.simpleWindowEnabled`, bawaan menyala; kotak centangnya kini tampil menyala bawaan).
- 123/124, 157 (`0x632974`), 87–91 (`0x632acc…adc`) punya deskriptor tetapi tak punya kontrol terlihat.
- Uji: `SimpleWindowOptionTests` (2).

## 47. Perbaikan laporan pemakai (app): kedip dialog, suara tak berhenti, suara "lebih awal"
- **Dialog kedip-kedip:** `windowFade` turun 1/16 lalu naik lagi tiap frame karena kasus "target == nilai" jatuh ke cabang turun → bergetar 1 ↔ 0,94. Diperbaiki; uji regresi `WindowFadeSteadyStateTests`.
- **Suara tetap main setelah keluar:** keluar/tutup jendela kini memanggil `PlayerModel.shutdown()` (`AudioSink.stopAll()`: BGM, suara, SE, saluran SE; video), lalu `terminate`, dengan `exit(0)` setelah 1 dtk sebagai jaring pengaman. Hook: `onQuit`, `NSApplication.willTerminateNotification`, `NSWindow.willCloseNotification`. Uji: `ShutdownStopsAllSoundTests`.
- **Suara mulai lebih awal dari teks/gambar:** di exe baris pesan (dan suaranya) baru dibuat bila jendela sudah terbuka penuh (`FUN_0043a090`: `DAT_0064a424[0x24] == 2`); `0x157` kini membuat skrip menunggu animasi buka `(32 − kecepatan jendela)` frame sebelum pesan pertama (hanya di aplikasi: `waitsForWindowOpen`), dan panel digambar kosong selama itu. Uji: `MessageWaitsForWindowOpenTests`. (Durasi dekode OGG diperiksa 1.422 sampel: cocok, jadi bukan soal tempo.)

## 48. Layar biru setelah Start, teks selesai bersama suara, kotak centang
- **Layar biru setelah klik Start:** dasar adegan digambar biru tua (14,15,26) sebagai penanda pengembang; setelah judul memudar ke hitam dan sebelum latar pertama (menunggu efek ±200 frame) tampak biru. Kini hitam murni seperti permukaan exe (`SceneRenderer.composite`). Uji `TextStyleTests` memakai latar terang.
- **[DIBATALKAN atas permintaan pemakai]** Teks selesai tepat saat suara berakhir (kode dan uji dihapus; mesin ketik kembali memakai rumus exe): untuk pesan bersuara (`PlayerEngine.textVoiceSync = (mulai, akhir, dasar)`), jumlah huruf yang tampil = dasar + (sisa × waktu berlalu / durasi suara); penuh tepat di akhir suara. Pesan tanpa suara tetap memakai mesin ketik biasa. Uji `TextRevealMatchesVoiceTests` (3).
- **Kotak centang:** gerakan `Interface.spm` 221 = **tercentang** (✓ merah muda), 222 = kotak gelap kosong = **tidak** tercentang; jadi kotak gelap di layar Config = mati.

## 49. Gelombang: amplitude hanya di awal; suara pembuka menunggu jendela
- **[DIKOREKSI] Gelombang bertahan sepanjang transisi.** Ukuran awal "tebal tepi hitam" menyesatkan (hanya peka pada amplitudo besar); pengukuran ulang dengan galat distorsi ternormalisasi (setiap frame dibagi kecerahannya, dibanding frame akhir) menunjukkan riak asli menurun mulus sampai akhir (±0,95 dtk); faktor kini `256·q^1,25` (`WaveEnvelope`). Durasi transisi lain diukur dari klip: fade a1 = 100 → 0,9–1,0 dtk dan a1 = 50 → 0,5 dtk = sama dengan rumus kita (60/30 frame). Uraian lama di bawah (41%) dibatalkan:
- (dibatalkan) `CWaveFade` vs klip asli [pengukuran tepi hitam]: kecerahan naik linear ±0,9 dtk (9 → 174 pada piksel baris 300), tetapi **tebal tepi hitam akibat distorsi** hanya 10 px pada kecerahan 15%, 6 px pada 24%, 2 px pada 34%, dan 0 sejak 45% — di player lama (faktor = 256·q linear sepanjang transisi) masih 5–9 px pada kecerahan 40–60%. Faktor kini `256·max(0, 1 − (1−q)/0,41)` (`SceneRenderer.WaveEnvelope.span`): gelombang hidup di ±41% pertama lalu tinggal naik kecerahan. Fase gelombang (laju cincin) belum diukur ulang [?]. Uji: `WaveEnvelopeTests` (2).
- **Suara Minato Soft muncul tiba-tiba:** `boot()` dijalankan sebelum jendela tampil sehingga suara pembuka terdengar tanpa gambar; kini aplikasi menunggu 0,6 dtk (`PlayerRoot.bootDelayNanoseconds`) setelah jendela terbuka baru menjalankan boot.
- (Selaras teks-suara dibatalkan.)

## 50. Tes tidak boleh bersuara; bar kontrol saat AUTO
- **Suara Minato Soft "tiba-tiba muncul" (juga setelah game ditutup):** berasal dari **tes yang saya jalankan di latar** — `PlayerModel` bawaan memakai `AVAudioOutput`, `AutoBootTests` mem-boot game sungguhan (suara logo ikut bunyi) dan satu tes memutar voice/SE nyata. Kini `PlayerModel` bawaan = `NullAudio`, `PlayerRoot.makeModel(…, audio:, movie:)` dipakai tes dengan sink senyap, tes AVAudioOutput memakai `setSilenced(true)`; uji `TestsAreSilentTests`.
- **Bar kontrol tak muncul saat AUTO:** `PlayerModel.cursorImage` membuat gambar kursor baru tiap panggilan; lapisan tampilan membandingkan identitas gambar → tiap `refresh()` (60×/dtk saat AUTO/animasi) kursor dan area kursor di-reset terus dan gerak tetikus tak terbaca. Kini objeknya di-cache (`cursorCache`); uji `CursorImageIdentityTests`.

## 51. Bar kontrol dimatikan selama AUTO/SKIP (permintaan pemakai, rekaman layar)
`toolbarShouldOpen` kini false selama `autoMode`/`skipMode` aktif (juga bila bar dikunci): bar mode (✕, penggeser) menempati area bawah yang sama dengan bar kontrol; sebelumnya pointer di bawah membuka bar kontrol dan menyembunyikan bar mode sehingga AUTO tak bisa dimatikan. Cara mengakses SAVE/LOAD/CONFIG saat AUTO: matikan AUTO dulu (✕) atau tombol AUTO di bar kontrol/pintasan. Uji: `ControlBarSuppressedDuringAutoTests` (3).

## 53. Simbol ♪ dan ☆ di teks pesan (laporan pemain, 2026-10-06)
- **Gejala:** "La-la-la♪" dan "Hello, everyone☆" menampilkan karakter aneh (katakana kecil) di akhir; di game asli (video referensi) tidak ada.
- **Penyebab [V]:** teks pesan game Inggris berbasis byte **ANSI** (`FUN_00467540`: `CreateFontA` charset 0, `GetGlyphOutlineA`), bukan Shift-JIS. `MotoyaLMaruM.ttf` memakai ulang posisi Latin-1 sebagai simbol: **U+00B2 = ♪**, **U+00A9 = ☆**, U+00AA ○, U+00AB △, U+00AC □, U+00AE ∀, U+00AF η, U+00D7 ×, U+00F7 ÷ (diperiksa dengan merender glyph font; glyph U+00B2/U+00A9 berbentuk persis ♪/☆ versi setengah-lebar, rasio tinggi:lebar identik). Pembaca arsip mendekode semuanya sebagai Shift-JIS, jadi byte `0xB2`/`0xA9` menjadi katakana setengah-lebar `ｲ` (166×) dan `ｩ` (90×); semuanya muncul sebagai satu huruf besar `@s4040X@s2228` (pola 166/166 dan 84/90).
- **Perbaikan:** `ansiGlyph` memetakan U+FF61…U+FF9F kembali ke karakter Latin-1 dengan byte yang sama (`0xA1 + (u − 0xFF61)`), dipakai di `parseMessageText` (panjang teks dan `sizeRuns` tidak berubah). Font game lalu menggambar ♪/☆ sendiri.
- **Batas:** font pilihan lain (Config ▸ font) tidak punya glyph itu, jadi tampil `²`/`©`; pemetaan simbol per-font belum dibuat [?]. Ghidra tidak dibutuhkan untuk kesimpulan ini, tetapi belum diperiksa bahwa exe tidak punya pemetaan tambahan [?].
- **Uji:** `AnsiSymbolGlyphTests` (4): pemetaan, run ukuran/panjang, glyph font = ♪/☆, korpus tidak menyisakan katakana setengah-lebar.
- **Tindak lanjut (laporan "masih ada"):** backlog dan pesan yang sedang tampil ikut tersimpan di file save (`BacklogEntry`, `MessageState.text`), jadi save yang dibuat sebelum perbaikan masih berisi `ｲ`/`ｩ`. `PlayerEngine.load` kini memetakan teks pesan dan backlog dari save lama dengan `ansiGlyphs(in:)`. Hasil render backlog dengan pipeline game (♪ dan ☆ tampil) diperiksa lewat gambar dari `PlayerModel.frame` [V]. Uji: `OldSaveSymbolMigrationTests` (2).
- **Gaya baris bersimbol (laporan "tulisan jadi begini kalau ada simbol"):** `drawStyled` menghitung tebal tepi, tebal isi dan gradien dari ukuran font; baris pesan memakai font TERBESAR di baris (`dominantFont`), jadi satu simbol `@s4040X` membuat semua huruf 26 px di baris itu bertepi ±1,5× lebih tebal dan bergradien salah (huruf tampak sempit dan gelap) [V: render pipeline game; selisih piksel 4% pada huruf di kiri simbol]. Perbaikan: `SceneRenderer.drawRuns` menggambar tiap run font dengan parameternya sendiri (posisi = offset CoreText × skala lebar); `dominantFont` kini hanya dipakai untuk aturan garis baris. Uji: `TextRunStyleTests` (2; gagal dengan kode lama, lulus dengan kode baru).

## 54. Config ▸ Message ▸ Text color: nama kelompok berwarna (laporan pemakai, 2026-10-06)
- **Klip asli [V]** (`original.mov`, ±9–10 dtk dan ±28–30 dtk): nama tiap kelompok di pil kiri (Yamato, Momoyo, Kazuko, Miyako, Yukie, Chris, Shouichi, Gakuto, Takuya, Minor Characters, Other) digambar dengan **warna teks kelompok itu** (isi bergradien + tepi gelap), bukan putih polos; warna ikut berubah saat penggeser R/G/B digeser.
- **Perbaikan:** `ConfigUI.nameTint` memakai `messageTint` (sama dengan teks pesan) dari nilai penggeser saat ini; `GameUI.text` mendapat parameter `outline`. Render kita dibandingkan dengan klip: urutan warna sama. "Other" (putih) = gaya krem bawaan [V].
- **Uji:** `ConfigColorLabelTests` (3): warna bawaan tiap kelompok, penggeser mengubah warna, piksel label berbeda saat warna berbeda.
- **Kedip layar saat scroll bagian ini di iPad (2026-10-06): tidak terulang lagi setelah dua perbaikan masuk, penyebab pasti TIDAK dipastikan [?].** Perbaikan yang terjadi di antaranya: (1) gaya baris bersimbol per run font (font simbol/bintang besar membuat tepi dan gradien huruf lain salah, §53) — dugaan pemakai: ini terkait; (2) arsip tidak lagi dipetakan (`mapped file` 7,1 GB → 50 MB; mendekati batas ruang alamat iPadOS alokasi gambar bisa gagal sehingga frame tanpa gambar — kandidat lain, tidak terbukti). Di Mac (Release) tidak pernah terlihat kedip (4–9 ms/langkah). `PerfLog` (env `CINTAIAKUREADER_PERF`) tetap terpasang dan tidak aktif; bila kedip muncul lagi, jalankan dengan `devicectl ... --console` untuk menangkap log.

## 55. Lebar sel `@sAABB` dan tanpa pembungkus otomatis (laporan "don't jatuh sendirian", 2026-10-06)
- **Gejala:** baris `(She is a monster! … crossed don't` terpotong sebelum "don't", yang jatuh ke baris sendiri; teks aslinya sudah punya pemenggalan `@n` di "…crossed don't".
- **Data [V]** (korpus 118.182 baris pesan): tanpa tag `@s` lebar maksimum baris = **572 px** (tak satu pun > 600). Baris bertag `@s1826` (2.855 baris): maksimum **682 px** dengan lebar bawaan (456 baris > 600), tetapi **558 px bila lebar huruf × 18/22**; `@s2023`: 616 → 560 px. Penulis naskah memenggal baris pada batas ±572 px **setelah** lebar sel AA diterapkan ⇒ **AA = lebar sel** (`CreateFontA` lebar = AA/2, tak bergantung tinggi; bawaan AA = 22), bukan diabaikan seperti dugaan lama.
- **Pengukuran dengan klip asli [V]:** baris 51 huruf tanpa tag = 569 px (asli) vs 570 px (kita) ⇒ skala huruf bawaan akurat ±1 px; jadi yang salah adalah penanganan AA dan pembungkus 600 px yang ditebak, bukan skala.
- **Perbaikan:** `SizeRun.cell` (AA; nil untuk simpanan lama); `SceneRenderer.runSegments` memotong baris menurut run, tiap potongan memakai font BB dan skala horizontal `advans 'n' = AA/2`; `drawRuns` meletakkan potongan berurutan; **pembungkus otomatis dihapus** (`messageLines` lebar sangat besar) karena semua baris sudah dipenggal penulis. Sebelumnya 466 pesan dibungkus berbeda dari naskah; kini 0.
- **Uji:** `MessageWrapTests` (7): baris yang dilaporkan = 3 baris; `@s1826` = 18/22 lebar bawaan; bawaan tak berubah (AA 22/BB 26 sama dengan tanpa tag; 561 px); simbol besar menambah lebar; lebar aditif untuk huruf bertahap; tak ada pesan di game yang dipenggal ulang (≥ 20.000 pesan); tak ada baris > 600 px setelah AA diterapkan.
- **Batas [?]:** `@s` dengan AA = 0 (tabel preset exe `DAT_0064b318`) belum dipetakan; lebar run besar satu huruf (`@s4040X`) belum dibandingkan dengan klip asli; cuplikan klip untuk baris bertag AA ≠ 22 belum ada, sehingga bukti AA berasal dari korpus (data), bukan rekaman.
- **Simpanan lama (laporan "malah begini", 2026-10-06) [V]:** pesan yang dimuat dari simpanan yang dibuat sebelum perbaikan §55 membawa `SizeRun` tanpa `cell`, sehingga baris `@s1826` memakai lebar bawaan dan melewati tepi layar (baris pertama terpotong di "do"). Penyebab terkonfirmasi pemakai ("gara-gara save lama"). Perbaikan: `SizeRun.withInferredCell()` memulihkan `cell` dari tabel `corpusCell` (tinggi → lebar sel; di korpus 3.599 tag, dominan 99–100% per tinggi: 26→18, 28→22, 23→20, 24→16, 30→30, 33→30, 38→30, 40→40, 44→36, 55→44, …) saat `PlayerEngine.load`; tinggi tak dikenal tetap nil. Uji: `OldSaveSizeRunMigrationTests` (3).


## 56. Kapan game asli memanggil `0x2c` (simpan otomatis) — dan simpan otomatis di pilihan

Pemindaian baris berlabel `func=0x2c` di seluruh `Script.pac` [V]: **6 panggilan**, di 5 skrip (act_b ×3, act_c, act_d, act_e). Tiap panggilan berpola sama: `… message, message, 0x21 setCaption, 0x25, **0x2c**, 0x2d markSave, 0x2b, 0x14, 0x45 showAnimationFile …` — yaitu tepat setelah caption jendela diset dan sebelum animasi/kartu berikutnya (posisi relatif dalam skrip: 13%–91%; satu skrip rute memanggil tiga kali). Arti pola (penanda bab/hari) = DUGAAN [D].
**KOREKSI (9 Okt)**: kesimpulan "game asli tidak menyimpan otomatis di pilihan" SALAH — pemindaian hanya mencari panggilan `0x2c` di skrip. Dari exe: `Func_a9_RunChoiceMenu` (`0x44ae40`) membuat `CSelectMenuManager` lalu, bila argumen ke-4 (`a3`, disimpan di `0x632464`) ≠ 0 dan `g_UiEnabled` ≠ 0, memanggil `Func_2c_AutoSave` — jadi simpan otomatis terjadi di SETIAP menu pilihan, SEBELUM memilih [V]. Korpus: 157 dari 157 panggilan `0xa9` memakai `a3 = 1` (`(0,0,0,1)` ×151, `(0,0,2|3|4,1)` ×7). `Func_ab_RunLayerMenu` (`0x44afe0`) punya pemeriksaan serupa (argumen ke-5; 4 panggilan semuanya 1: menu `system.bin` ×3 dan `charselect`), tetapi di menu judul/pilih karakter UI game belum aktif — **tidak ditiru** [?]. (Hitungan lama "18 menu / 0x2c berdekatan" juga keliru: baris `a9:29` di dump adalah nomor pernyataan, bukan panggilan.)
Player: `engine.choiceAutoSave` (titik klik terakhir sebelum menu; `ChoiceMenu.autoSave` = a3 ≠ 0), ditulis model ke slot otomatis 101…110 dengan pesan "autosave completed."; tidak di mode ulang/peristiwa. Memuat simpanan itu → klik → menu yang sama muncul lagi (format simpanan kita hanya titik klik) [D]. Uji: `ChoiceNavigationTests`.

## 57. Kartu tanggal (`callEffect(Effect.bin, 31, bulan, hari, pekan)`) — bug "tidak muncul"

Footage asli menunjukkan kartu "April 21st (Tue)" (langit sakura; teks bulan besar, tanggal "21st" di kiri-bawahnya, "(Tue)" di kanan). Di skrip: `act_a_op` memanggil `callEffect("Effect.bin", 31, 4, 21, 2)` (378 panggilan serupa di seluruh korpus) [V]. Entri efek: latar `0xae` 903…910 (gambar latar memuat nama bulan), `EF_00_day.spm` grup = hari−1 (layer 100), `EF_00_week.spm` (layer 101), lalu `0xba` fade-out [V dari dump].
Bug: layer `0x45` dibuat berflag alfa 0 dan menunggu `0x64` untuk naik; entri ini **tidak memanggil `0x64`**, sehingga "21st" dan "(Tue)" tak pernah terlihat (hanya latar dengan nama bulan). Perbaikan: `0x45` memakai alfa implisit seperti `0x44` (terlihat penuh; `0x64` pertama dengan target > 0 tetap memulai fade-in dari 0). Posisi cocok dengan footage (x: April 176 px, 21st 309 px pada 800 px) [V]. Uji: `DateCardTests`.
Koreksi catatan lama: "tersisa `0x1a` = tanggal jendela hari (butuh tangkapan)" — tampilan tanggal ternyata lewat efek ini, bukan objek jendela `0x1a`.

## 58. Catatan bug 9 Oktober — tata letak pesan menurut exe, `@w`, SE saluran `0x177`, getar tertinggal, sprite beralfa

**Tata letak pesan (parser tag `FUN_00469ca0`, `@n` = `FUN_0046b8d0`, huruf biasa `FUN_0046b380`) [V kode exe].** Penulis pesan menyimpan: `+0x1a0` = y baris (puncak), `+0x19c` = x berikutnya, `+0xa0` = margin kiri, `+0x1f8` = lebar sel (AA), `+0x1fc` = tinggi font (BB), `+0x188` = jarak antarhuruf, `+0x18c` = jarak antarbaris, `+0x1e4` = penghitung penundaan mesin ketik, `+0x203` = "baris masih kosong".
- `@n`: `y += BB (font saat itu) + jarak baris`; x kembali ke margin. Jadi baris kosong `@s1515` hanya memajukan 15 + 12 px, **bukan** 38 px tetap (jarak 38 = 26 + 12 untuk font dasar). Hanya 3 pesan di korpus berawalan `@s1515@n` (semua di `act_a_op`). Player: `SceneRenderer.lineTops` (jarak = BB saat Enter + 12; letak huruf terhadap puncak baris tidak bergantung ukuran, selisih 25 vs 26 < 1 px [D]; "12" = 38 − 26 dugaan-kuat, nilai `+0x18c` bawaan tidak dibaca).
- `@sAABB`: bila ada huruf di baris itu, `y += BB_lama − BB_baru` (rata bawah); di awal baris tidak menggeser.
- Garis baris (`CMessageLine`, `FUN_00468540`; dibuat oleh `FUN_0043a090`): satu per **indeks baris objek huruf** pada `y huruf + tinggi huruf + 2` (`FUN_0046c660`). Baris kosong tidak punya objek huruf ⇒ tidak punya garis sendiri (garisnya jatuh di posisi pena = bawah baris terakhir, menumpuk dengan garis baris itu). Garis tampil saat mesin ketik mencapai baris itu. Player lama menggambar garis di bawah baris kosong pertama (garis ganda di atas teks pada "<kalimat>" dan "Just one dose…"). Diperbaiki; aturan "baris kosong di atas teks besar tanpa garis" menjadi kasus khusus aturan ini.
- `@wNNNN` (4 digit): `+0x1e4 += NNNN × 24 / 5` (satuan 1/8 frame mesin ketik) bila bukan skip — **jeda mesin ketik**, bukan "mode berbisik". Hanya 2 pemakaian: `…@w0500@k` (Kazuko "Hm?", Momoyo "<kalimat>"). **Belum ditiru** (parser membuang tag). Parser kita membuang semua angka sesudah `@w`/`@i`, padahal exe membaca tepat 4 (`@w`) / 2 (`@i`) digit. `@i20` (316×) mengisi `+0x180` dari tabel (indent?) [?].
- Tag lain terbaca dari kode: `@a` (tunggu klik, state 0x10), `@e` (0x20), `@k` (2), `@p` (8), `@t`+4 digit (tunggu berwaktu 0x40), `@d`, `@l`, `@c` (rata tengah?), `@m`+2 digit (kecepatan huruf), `@f`+2 digit, `@o`+3 digit, `@g`, `@r…@…@` (ruby), `@@` (huruf `@`).

**Glyph yang tidak ada di font.** `É` (byte `0xC9` = `ﾉ` katakana setengah-lebar hasil dekode SJIS → `ansiGlyph`) tidak ada di `MotoyaLMaruM.ttf` (glyph 0), begitu juga U+0081/U+00B8; CoreText memakai Helvetica untuk `É`. Menggambar isi+gradien lewat satu klip untuk seluruh baris gagal sesudah pergantian font: semua huruf sesudahnya hitam-tebal ("É Yo" di `|*°∋°)É Yo`). Diperbaiki: klip per CTRun. **Belum diketahui** apa yang digambar game asli untuk `0xC9`/`0x81 0xB8` (kaomoji `(*ｰ∋ｰ)ﾉ`) [?].

**SE saluran.** `FUN_0044aa00` (play `0x175`) menyimpan nama di `DAT_0062f438[ch·0x50]` dan objek suara di `DAT_00640950[ch·3]`; `0x177` = `FUN_0044ac80(ch, a1, a2)` mengosongkan nama lalu menghancurkan objek (ch < 0 = semua; a1 tidak dibaca; a2 ≠ 0 menunggu 0x1000, selalu 0). Dulu `0x177` diabaikan ("clearAnimObject") sehingga SE yang seharusnya dihentikan skrip (mis. nada dering SE074 sebelum pesan berikutnya) terus berbunyi sampai habis. 441 pemanggilan di korpus (`0,100,0` 316×). Diperbaiki: `AudioSink.stopSEChannel`. Arti argumen terakhir `0x175` (0…4) dan mode ulang belum ditiru [?].

**Getar terus-menerus tertinggal.** `0x131` dengan durasi 0 = getar tanpa henti (`CActionObject_StartShake`: durasi < 1 → flag selamanya) milik objek. `0x123` (tukar layer 57 ↔ 30) hanya menghapus getar layer yang berisi sprite sesudah penukaran; layer yang menjadi kosong menyimpan getarnya dan sprite berikutnya (Momoyo di layer 57, adegan malam hari) mewarisinya (video pengguna). Diperbaiki: getar kedua layer dihapus saat tukar, dan sprite baru (`0x120/0x121` pada layer kosong) tidak mewarisi getar. Uji: `StaleShakeTests`.

**Sprite beralfa.** Sprite = beberapa sel (badan + mata + mulut). Alfa < 1 sebelumnya diterapkan per sel sehingga area wajah terhitung dua kali (wajah tampak "tidak menyatu"; adegan sosok samar alfa 0,3). Kini sprite digambar dalam transparency layer dan dicampur sekali (juga berlaku saat fade masuk/keluar). Uji: `ExeLayoutFixTests`.

**Belum terjawab:** suara Takuya "They say some people think with their second head…" (`00120083.ogg`, Voice3) — berkas utuh (3,284 dtk, halaman EOS, ujung hening) dan dekoder menghasilkan 144.836 frame = granule terakhir; tidak ada bukti terpotong di data atau dekoder. Suara berhenti bila pesan berikut dimulai tanpa suara (`stopVoice`, kecuali opsi 160).

**Teks tanggal tidak ikut memudar.** Argumen terakhir `0x45` = flag: `EF_00_day/week` (kartu tanggal), `EF_12/13`, `KICK_A` = 1; menu pilihan/judul = 0; pilih karakter (`MCSD-*`) = 1024 [V data]. Dulu semua `0x45` digambar di atas penutup fade, sehingga "21st (Tue)" tetap terang saat adegan memudar ke hitam dan masih tampak di atas layar hitam sampai `0x4e` menghapusnya. Kini animasi berflag 1 digambar di bawah penutup (ikut memudar); flag 0/1024 tetap di atas (perilaku lama). Peringkat z sebenarnya di exe (`FUN_0047fbc0`) untuk `0x45` belum dibaca [D]. Uji: `DateCardTests`.

**Latar bulan muncul lagi sesudah fade hitam kartu tanggal.** Akhir `Effect.bin` entri 31: `0xbb(50)` (fade ke hitam) → `0xaf` → `0x4e(-1)` → `wait(100)` → `0xba(50)` (fade masuk). `FUN_00450310` (`0xaf`) bukan sekadar `g_SceneHidden = 0`: ia juga mengisi `DAT_00632280` (indeks latar saat ini, ditulis `Func_ae_SetBackground`) dengan −1 dan memanggil metode objek latar (`DAT_0064110c`, slot +0x2c) — **latar dihapus**. `Func_ba_TransitionIn` (`0x4444c0`) hanya membuka tutup bila indeks latar > −1, jadi fade masuk sesudah `0xaf` menampilkan layar tanpa latar (hitam) [V kode exe]. Player lama hanya membuka tutup sehingga latar bulan ("May") memudar masuk tanpa tanggal/hari (gambar sudah dihapus `0x4e`) sebelum adegan berikut. Diperbaiki: `0xaf` menghapus `scene.background`. Uji: `DateCardTests.testMonthBackgroundDoesNotReappearAfterFadeToBlack` (gagal bila perbaikan dimatikan).

**Urutan gambar jendela pesan — wajah, garis, huruf (laporan foto "Guru Sejarah") [V kode exe].** Prioritas objek (`param_1[0x26]`; angka lebih besar digambar di atas): sprite berdiri ≈ 100.9xx < `CMessageWindow` `0x19263` (103.011) < `CFace` `0x19266` (103.014) < `CMessageLine` `0x19267` (103.015, garis baris) < `CChar` (huruf, prioritas dasar `CObject` `0x19a46` = 105.030, ctor `FUN_004671c0` tidak menimpanya). Jadi di game asli wajah berada DI ATAS panel jendela tetapi DI BAWAH garis baris dan huruf: garis (mulai x = 161) dan huruf pertama (x = 176) menimpa ujung wajah (wajah x = −5…255) — persis seperti render kita dan foto. Urutan draw di `drawMessage`: panel → wajah → nama → garis → huruf, sudah sama. Posisi/ukuran wajah (260×260 di (−5, 382)) tetap [K] hasil pencocokan tangkapan asli (§14.4), tidak dibaca dari data exe.

**`0x17b` = hentikan SE (dering telepon tetap berbunyi).** `Func17b_ClearAnimObject` (`0x44ad80`, nama lama keliru): a0 ≥ 0 → kosongkan nama saluran lalu hancurkan objek SE saluran itu (padanan `0x177`); a0 < 0 → `FUN_004208a0` menelusuri daftar objek SE dan menghancurkan **setiap objek berkanal < 0**, yaitu semua SE dari `playSE`/`0x174` [V kode exe]. 602 dari 617 panggilan memakai −1. `CSE::Update` (`FUN_00420370`): SE tanpa saluran hanya hancur sendiri saat suaranya selesai (atau di mode skip level 9); klik maju hanya menghapus objek jendela pesan dan suara karakter (`FUN_0043acb0/0043ae20/0043af80`), **tidak** SE. Jadi satu-satunya penghenti dering adalah `0x17b(−1)`/`0x177` dari skrip. Contoh: adegan "Take it easy with Capt and Miyako": `playSE(SE048)` (dering 29 dtk) → pesan "My phone rang…" → "I'll call him back later" → `0x17b(−1)` → `playSE(SE050)` (klik 0,04 dtk). Dulu `0x17b` dianggap tanpa efek ⇒ dering terus berbunyi sampai habis. Diperbaiki: `AudioSink.stopSE()`. Uji: `ExeLayoutFixTests.testStopSEFunction0x17b`, `testPhoneRingIsStoppedBeforePhoneOffClick` (gagal bila perbaikan dimatikan). Fungsi lain di daftar "tanpa efek" (`0x13 0x14 0x25 0x0 0x2d …`) belum diaudit ulang lewat exe [?].

## 59. Audit fungsi yang ditandai "tanpa efek" / "cut" (9 Okt) [V kode exe `CScript_CallFunction` `0x43d620`]

Daftar `noop` (18 id) dan `cut` (22 id) diaudit ke dispatcher exe. Kolom "diperiksa" = apa yang dilakukan handler.

| Id (panggilan) | Handler / yang dilakukan | Putusan |
|---|---|---|
| `0x17b` (617) | hapus SE saluran / semua SE tanpa saluran (§58) | **diperbaiki** (`stopSE`) |
| `0x177` (441) | hentikan SE saluran (§58) | **diperbaiki** |
| `0x17c` (26) | `FUN_0044adc0`: `g_ScriptWaitState = 0x1000`, `ctx+0xd0` = a0 → **tunggu SE selesai** (−1 = semua) | **diperbaiki**: `AudioSink.isSEPlaying`, `beginWait` |
| `0x13` (13) / `0x14` (52) | `g_UiEnabled` = 1 (bila `DAT_0064a358 ≠ 0`) / 0. Dibaca ±40 tempat: bar kontrol/bar sistem (`FUN_00481a70`, `481f40`, `482760`, `4837e0`, `481d10`, `4821c0`, `4829a0`), masukan menu (`FUN_0042dc80`, `42e220`), `CSelectMenuManager`, dan syarat autosave menu pilihan/layer | **tidak tanpa efek**; belum ditiru: UI (bar, klik kanan, pintasan) tetap aktif di tempat asli menonaktifkannya [?] dampak |
| `0x26` (40) / `0x27` (25) / `0x28` (1) / `0x29` (3) | `DAT_006311b9` = 0 / 1 (`0x27` juga `DAT_006323e4 = a0`, `DAT_006323eb = a1 ≠ 0`), `DAT_006311ba` = 0 / 1. `FUN_00426ff0` membuang peristiwa klik-maju bila `6311b9`; `FUN_00427240` mengosongkan level skip bila `6311b9` atau `6311ba`. Semua 25 rentang `0x27…0x26` tertutup, memuat 49 pesan yang SEMUANYA ber-`@a` atau `@k` | **diperbaiki** (`inputLocked`, `skipLockedFlag`; pengaman 600 frame bila ada pesan non-`@a/@k`). Bukan opsi Config: dikendalikan skrip |
| `@a` (49 pemakaian; 48 di rentang kunci) | tag pesan → `g_ScriptWaitState = 0x10`; `FUN_0043a090` memakai jeda AUTO yang sama: `((2·huruf + 100) × (0x20 − kecepatan AUTO)) / 0x14 + 1` frame dan menunggu suara selesai (opsi "tidak menunggu suara") | **diperbaiki** (`ParsedMessage.autoAdvance`): maju sendiri meski mode AUTO mati; kecepatan mengikuti Config "Auto speed" |
| `0x2a` (6) / `0x2b` (6) | `DAT_00632454` = 0 / 1; pembaca `FUN_00468d30` (pesan), `FUN_004542a0`, `FUN_0043d500`, `FUN_0045ee80` | arti belum jelas [?] |
| `0x23` (36) | bila `g_AppMode & 0x400` maka `g_AppMode = 1` (keluar mode pesan) | status internal exe; tanpa padanan terlihat |
| `0x25` (8) | akhiri "silent replay" (`g_SilentReplay = 0`) | dipakai saat memulihkan posisi; player tidak memakai silent replay → benar tanpa efek |
| `0x2d` (6) | `DAT_006324ac = 1` (penanda titik simpan); dipakai di klik berikut (`FUN_004543f0(&DAT_0057f148)`) | tanpa padanan; player menyimpan di titik klik |
| `0x21` (28) / `0x22` | menyalin string ke `DAT_00630cb8` / `DAT_00630d38` (keterangan); pembaca `FUN_00450a80` (`0x38`), `UpdateScriptRunner`, `CSelectMenuManager_ctor` | kemungkinan teks keterangan/judul simpan [?] |
| `0x11` / `0x12` (17 / 7) | metode +0xc / +0x10 objek `DAT_00640920` = **`CMouseCursor`** (kursor pedang) | tampil/sembunyi kursor; tidak perlu ditiru di iPad |
| `0xf6`, `0xf8`, `0xfc`, `0xff`, `0x101`, `0x102`, `0x105`, `0x65`, `0x56`, `0x57`, `0x5c`, `0x73`, `0x74`, `0x130`, `0x134`, `0x139`, `0x13b`, `0x142`, `0x144` | keluarga transisi/aksi layer-sprite (mis. `0xf6` → `FUN_004338d0` + state 0x80) | bentuk visual tidak ditiru (cut); sudah tercatat |
| `0x192` (8) | `FUN_004429d0`: `ctx+0xd8` = −1 / += a0 / = a0 dan `g_ScriptWaitState = 0x4000` (tunggu BGM/jeda berhitung) | belum ditiru; efek = jeda [?] |
| `0x0` (1), `0x6d` (1), `0x91` (1), `0x81` (5), `0x184` (1) | jarang (≤5 panggilan): ganti paket konfigurasi, bendera objek layer, hapus layer teks, skala layer, volume BGM objek | dampak diabaikan |

**Sprite ganda sesudah `0x123` (adegan sungai Gakuto–Yukie, laporan foto "masa ada 2") [V kode exe].** `Func123_SwapSpriteLayers` (`0x44b920`): menukar catatan sprite (`DAT_006286a8`, 0x39 int per layer) kedua layer, mengosongkan catatan layer berflag standpos ≠ 0, lalu **hanya bila objek di layer `a` ada** (`DAT_00640c50[a]`) menggerakkan objek dan menukar penunjuk objek (`FUN_0044e5d0`). Cabang objek-`a`-kosong memanggil `FUN_004846f0` (fungsi kosong): sprite di `b` tetap di tempatnya. Skrip: `showSprite(54, Yukie)`, `0x123(53, 57)`, `0x123(57, 54)` (57 kosong), lalu `showSprite(54, Yukie)` lagi. Player lama menukar sprite apa pun hasilnya: Yukie pindah ke 57 dan `showSprite(54)` membuat Yukie kedua. Kini `0x123` dengan layer `a` kosong = tanpa efek. Uji: `ExeLayoutFixTests.testSwapWithEmptyFirstLayerKeepsSecondLayerSprite`, `testRiverSceneHasSingleYukieSprite` (gagal bila perbaikan dimatikan).

**Efek air hanya satu bingkai diam (adegan "<kalimat>") [V data `.spm` + kode `0x7e`].** `callEffect(Effect.bin, 55, …)` (entri 14): `0x4e(0)`, `showAnimationFile(layer, "EF_12.spm", grup 0/1, 0, 0, flag)`, `0x64` alfa, `0x7e` (tunggu aksi layer), diulang. `EF_12.spm` = 139 bagian 800×600 (`水飛沫小_000nn.png` / 大) dan **2 gerakan**: gerakan 0 = bagian 0…38, gerakan 1 = bagian 100…138, tiap bingkai `first` = 2 tik (60/dtk) ⇒ 78 tik ≈ 1,3 dtk. Argumen grup pada `0x45` = indeks GERAKAN (pada berkas 1-bingkai seperti `TitleMenu`/`EF_00_day` gerakan i = bagian i, jadi sama). Player lama menggambar `parts[grup]` (bingkai pertama saja, untuk grup 1 malah bingkai kedua gerakan 0) terus-menerus: dua percikan kecil. Kini: `.imageAnim` tween 0 → total tik (tiap bingkai `max(1, first)` tik), `SceneRenderer.animatedPart` memilih bagian menurut `animTicks`, gambar dihapus saat selesai, dan `0x7e` menunggu (tween bergambar-layer). Hanya berkas `EF_*` bergerakan > 1 bingkai (`EF_12`, `EF_13`, `EF_14_*`); `MCSD-*` (pilih karakter, durasi campuran 0/1/3/5), `TitleMenu`, `SelectMenuTimeLimit`, dll. tidak diubah. Durasi 0 (mis. `EF_14_*`, satu bingkai `EF_13`) diperlakukan 1 tik = D; kecepatan efek ini belum dibandingkan dengan rekaman asli. Uji: `ExeLayoutFixTests.testSpmMotionAnimationFrames`, `testCaptSplashPlaysFullAnimationThenDisappears`.

**Survei animasi `.spm` serupa (9 Okt).** Dua keluarga dipakai lewat `0x45` (217 panggilan): (A) **digerakkan skrip** — `EF_01…EF_10`, `NORMAL_*`, `KICK_A`: semua gerakan 1 bingkai (bagian i = gerakan i); skrip mengganti bingkai dengan `0x84(layer, bingkai)` (1.155 panggilan) + `wait`, jadi tidak ada pemutar otomatis (tidak diubah). (B) **berputar sendiri** — gerakan multi-bingkai dengan durasi `first` tik: `EF_12` (percikan air, 2×39 bingkai × 2 tik), `EF_13` (2×20 × 1), `EF_14_*` (20/44 bingkai, durasi 0), `EF_03_KIRA/LOVE_*` (58 bingkai × 1, pusaran kilau), `EF_11_A–F` (76/85 bingkai; kembang api). (B) kini diputar sekali (tween `.imageAnim`, durasi `max(1, first)`, objek hilang di akhir; `0x4e` menghentikan jamnya). `EF_03` dan `EF_11` dipanggil tanpa `0x7e`/`0x4e` sesudahnya (animasi jalan di latar saat dialog) — **sekali jalan = D** (struktur skrip; loop tak bisa dibuktikan tanpa rekaman). **Tidak diubah, kandidat**: `MCSD-*` (pilih karakter; grup 0 = gerakan 1 bingkai; gerakan hover 6/72 bingkai dengan durasi campuran 0/1/3/5/7 kemungkinan dipicu `0x84`; loop dan arti durasi 0 tak diketahui), `CharSelectPersonalAction` (31–33 bingkai × 1 tik), `EF_10_D` (satu gerakan 30 bingkai).
Catatan exe: `0x45` (`FUN_00445c20`) hanya membuat objek bila layer belum punya objek (`DAT_00641178[layer·3] == 0`); bila ada, hanya catatan/parameter yang ditulis ulang dan `FUN_004846f0` (kosong) dipanggil — player kita mengganti objek lama (belum disamakan) [V kode, perilaku belum diubah].

**Chris "cuma lewat" di perkenalan heroine (laporan foto) [V kode exe + jejak engine].** Rangkaian akhir `act_a_op` memperkenalkan tiap heroine: `showSprite(57, Yukie)`, `0x127(57, 20, +200)`, `showSprite(29)`, `0x123(29, 53)`, `0x127(57, 20, +800)` (Yukie digeser keluar), `showSprite(53, Chris)`, `0x123(53, 57)`, lalu pesan "Chris.". Gerak `0x127`/`0x64`/dll. terikat ke objek sprite di exe: `Func123_SwapSpriteLayers` menukar penunjuk objek (`FUN_0044e5d0`) dan hanya `FlushQueue` objek layer `a`, sehingga gerak +800 yang masih berjalan ikut Yukie ke layer 53. Player lama mengikat tween ke NOMOR layer: setelah penukaran, gerak +800 menggeser Chris (kini di layer 57) keluar layar dan Yukie tertinggal di tengah. Diperbaiki: `TweenTarget.swappingSpriteLayers`; tween sprite yang masih berjalan dipindah mengikuti sprite-nya saat `0x123`. Uji: `ExeLayoutFixTests.testRunningSpriteTweensFollowTheSwappedSprite`, `testHeroineIntroShowsChrisCenteredNotSlidingOut` (gagal bila perbaikan dimatikan: Chris di offset 800).

**Momoyo dan Koyuki pergi bersama — satu kembali (laporan foto backlog "<kalimat>") [V kode exe + jejak realtime].** `act_b` entri 1001: `showSprite(57, Koyuki)`, `showSprite(52, Momoyo)`, `0x123(57, 30, 50, 1)`, `0x123(52, 30, 50, 1)` (layer 30 berflag standpos ≠ 0 = di luar layar), pesan "Yay!". Di exe `Func123_SwapSpriteLayers` menukar catatan sprite lalu **mengosongkan catatan layer berflag** (`R[layer] = −1`) seketika; objek yang sedang meluncur keluar meneruskan geraknya sendiri (tujuan ditetapkan saat penukaran pertama) dan menghapus dirinya di akhir, dan penukaran kedua hanya menukar penunjuk objek tanpa menyentuh gerak itu. Hasil asli: keduanya keluar. Player lama mempertahankan Koyuki di `scene.sprites[30]` selama meluncur, sehingga penukaran kedua menukar Koyuki kembali ke layer 52 (meluncur masuk, tetap di layar) sementara Momoyo keluar. Diperbaiki: sprite yang sedang meninggalkan layar (tween hapus-di-akhir) dipindah ke kunci bayangan (≥ 1000, `PlayerEngine.detachLeavingSprite`; jangkar tetap layer asli) sebelum `0x123` memproses kedua layer, sehingga slot layarnya dianggap kosong. Uji: `ExeLayoutFixTests.testTwoSpritesLeavingThroughSameOffscreenLayerBothLeave`, `testMomoyoAndKoyukiBothLeaveInRouteScene` (gagal bila perbaikan dimatikan).

**Kartu sisipan di belakang sprite (laporan foto "De Niro") — koreksi aturan z-order [V kode exe].** `FUN_0047fbc0`: prioritas objek gambar = `layer + {bit 7: 0x19653, bit nilai 2: 0x1926b, bit 6: 0x18e72, bit nilai 1: 0x18a8a, lainnya: 2}`. Prioritas sprite (`CStand_ctor`, `(999 − n)·100 + 0x3ea + layer` dengan n ≥ 1 atau 999) paling tinggi `99.900 + 1.002 + 86 = 100.988`, lebih kecil dari `0x18a8a` = 101.002. Jadi gambar `0x44` berflag **1** (276 dari 370 panggilan; `CI000026.bmp` di adegan De Niro) berada DI ATAS sprite dan di bawah jendela pesan (`0x19263` = 103.011); hanya flag tanpa bit kelas (0, 4, 0x400 …) yang di bawah sprite. Flag nilai 2 (103.019) bahkan di atas jendela pesan, tetapi tidak dipakai di korpus (a4 hanya 0/1). Catatan lama ("a4 = 0/1 di bawah sprite") keliru membandingkan angka. Diperbaiki di `SceneRenderer.imageIsAboveSprites`; render adegan menampilkan kartu penuh (De Niro) di depan sprite, bukan tertutup sprite. Tes: `ImageSpriteZOrderTests` (diperbarui, + `testFlagOneCardIsDrawnInFrontOfSprite`).

**Pilihan berbatas waktu — panel hijau + cincin putih ("Scoop!", laporan foto) [V kode exe + data `.spm` + jejak engine].** `act_b` entri 220: skrip memanggil `showAnimationFile(0, "SelectMenuTimeLimit.spm", …)` lalu menyusun ratusan gambar kecil, `addChoice(0, "Scoop!")`, dan `0xa9(0, 0, nTimeLimit, 1)` dengan `a2 = 90`. `SelectMenuTimeLimit.spm` punya 2 gerakan: gerakan 0 = panel hijau berbingkai 372×312 (`SelectMenuTimeLimit.png`) di (400,200); gerakan 1 = kotak putih 10×10 yang berderet (x turun 10 per layer di y = 345, dst.) membentuk **cincin putih di tepi panel** — bukan bingkai bawaan gambar. Skrip memudarkan panel (20 satuan = 12 frame) lalu memunculkan segmen satu per satu (`0x64` berantrean, jeda mengikuti `Limit·i/64`); sesudah pilihan semuanya dipudarkan (`0x64` → 0). Jadi tampilan "panel besar berbingkai putih" adalah desain aslinya.
Batas waktu [V]: `Func_a9_RunChoiceMenu` (`0x44ae40`): `DAT_0063245c = (a2 & 0xffff)·3/5` (a2 = 1 → 1); `CSelectMenuManager` menyalinnya ke `+0x1d4` dan menyalakan `+0x1d1` bila ≠ 0. `CSelectMenuManager_Update` (`0x463fb0`) mengurangi penghitung **tiap frame sejak menu dibuat** (sebelum `switch`), dan di keadaan 2 bila penghitung ≤ 0 menulis register A = `0xfffffffe` (−2) lalu mengakhiri menu — tidak ada gambar yang digerakkan oleh exe; indikator waktunya murni skrip. 90 → 54 frame (0,9 dtk). Player lama menunggu selamanya (`timeLimitArg` dicatat tetapi tidak dipakai). Kini `ChoiceMenu.remainingFrames` berkurang di `tickControls` (hanya `realtime`) dan `timeoutChoice()` mengisi A = −2 lalu melanjutkan skrip. Uji: `ExeLayoutFixTests.testTimedChoiceTimesOutAfterGameFrames`, `testTimedChoicePickedInTimeTakesDifferentPathThanTimeout`, `testChoiceWithoutLimitOrWithoutRealtimeNeverTimesOut` (dua pertama gagal bila `timeoutChoice()` dimatikan). Belum diverifikasi [?]: apakah indikator cincin di rekaman asli tampak identik (jeda segmen kita hasil tween skrip, bukan dibandingkan dengan video).

**Cincin waktu tidak bergerak — antrean `0x64` (laporan video menu 3 tombol) [V kode exe untuk antrean; arah animasi D].** `Func_64_ImageAlphaTween` (`0x448940`): `a4 = 0` → `CActionObject_FlushQueue` lalu tween alfa langsung; `a4 ≠ 0` → `FUN_004792a0`: bila antrean objek kosong dan tween alfa sudah selesai, mulai langsung, selain itu **memasukkan** item (tipe 0x1b) ke antrean objek yang dijalankan `FUN_00475170` sesudah efek sebelumnya selesai. Player lama memetakan `a4 ≠ 0` ke `delayUntilPrevious`, yang menghitung waktu mulai dari tween sebelumnya tetapi lalu MENGHAPUS tween itu (`tweens.removeAll`), jadi rantai skrip tiap segmen cincin (`0x64(seg, Limit·i/64, 3, 0, 1)` lalu `0x64(seg, 20, 3, 100, 1)`) tinggal tween terakhir dan cincin selalu penuh/diam. Kini `a4 ≠ 0` = `startTween(queued: true, objectQueue: true)`: menunggu tween alfa layer itu dan tween berantrean lainnya (bukan geser/skala tanpa antrean), nilai awal diambil saat mulai, durasi 0 di dalam antrean tetap berurutan. Efek di menu "Scoop!": tiap segmen memudar ke 0 selama durasi yang naik menurut posisinya lalu memudar masuk 12 frame — gelombang gelap berjalan mengitari cincin. **Belum pasti [?]**: item antrean di exe hanya menyimpan waktu dan bit ease (`item[3]` target alfa tidak terisi di `FUN_004792a0`, kemungkinan nilai sisa/target terakhir di objek); bila target sebenarnya selalu 100 %, cincin justru mengisi dari kosong. Ditunggu perbandingan dengan rekaman asli. Uji: `ExeLayoutFixTests.testQueuedAlphaTweensChainInsteadOfReplacing`, `testTimeLimitRingSegmentsAnimateWhileWaiting` (gagal bila jalur lama dikembalikan).

**Konfirmasi pengguna (10 Okt):** setelah antrean `0x64` diperbaiki, cincin indikator waktu menu berbatas waktu ("Scoop!" dan menu 3 tombol) tampil sesuai harapan di iPad. Arah animasi (gelombang memudar per segmen, bukan pengisian dari kosong) dianggap benar [K: laporan pengguna].

**Kandidat tersisa dikerjakan (10 Okt, sesi "kerjakan kandidat").**
- **`0x13` / `0x14` — `g_UiEnabled` [V kode exe, ditiru].** Penulis: `CNeXAS_Init`, `0x13/0x14` (`CScript_CallFunction`), `UpdateAppMode` (muat slot, mode 0x100 sub 0 → 1; `FUN_004268c0` mode 0x200 → 0), `UpdateScriptRunner` keadaan `0x800000` (→ 1). Pembaca yang terlihat pemain: bar kontrol/bar simpan (`FUN_00481a70`, `481f40`, `482760`, `4837e0`), pintasan menu sistem (`FUN_0042dc80`, `42e220`), `Func_a9_RunChoiceMenu` (simpan otomatis hanya bila UI nyala), `CSelectMenuManager_ctor` (`+0x74` = a0 ≠ 0 **dan UI mati** → batal-klik-kanan diizinkan). Pemakaian: `0x14` sebelum menu pilihan berbatas waktu ("Scoop!" dst.) dan di urutan penutup bab/rute; `0x13` sesudah pilihan. `PlayerEngine.uiEnabled` (disetel ulang saat `start`/muat): bar kontrol, bar quicksave, F5–F7 (simpan/muat/Config) mati saat UI mati; `ChoiceMenu.autoSave = a3 ≠ 0 && uiEnabled`; `cancelAllowed = a0 ≠ 0 && !uiEnabled` (dulu hanya a0 ≠ 0). Uji: `ExeLayoutFixTests.testUiOffDuringTimedChoiceDisablesBarsAndAutosave`, `testUiOnChoiceKeepsAutosaveAndNoCancel`.
- **`@e` [V kode exe, ditiru].** `FUN_00469ca0` case 'e' → `g_ScriptWaitState = 0x20`; `FUN_0043a090`: tanpa klik bila (pesan bersuara → objek suara sudah habis; tanpa suara → teks selesai diketik) dan teks tampil penuh; tanpa jeda AUTO (beda dengan `@a` = state 0x10 + jeda). 13 pemakaian (`"<kalimat>@e"` dst.). `ParsedMessage.endAdvance` → `MessageState.endAdvance`; `tickControls` memanggil `click()` bila `isFullyShown` dan `frameCount ≥ voiceEndFrame`. Uji: `testParseEndAdvanceAndPauseTags`, `testEndTagMessageAdvancesByItself`.
- **`@wNNNN` [V kode exe, ditiru].** case 'w': bila mode pesan biasa, `+0x1e4 += N·0x18/5` (satuan penundaan huruf = 1/8 frame; `@w0500` = 2400 satuan = 300 frame = 5 dtk) sebelum huruf berikut. Di korpus hanya 2 pemakaian, keduanya di akhir pesan sebelum `@k` (`"Hm? @w0500@k"`), dan penghitung direset di awal tiap pesan, jadi tanpa dampak terlihat; tetap ditiru (`TextPause`, `TextTiming.visibleUnits(pauses:)`). Uji: `testTypewriterPauseDelaysFollowingLetters`.
- **`0x192(a0, a1)` [V kode exe, ditiru untuk a0 < 1].** `FUN_004429d0` → state `0x4000`: a0 < 1 menunggu objek BGM (`DAT_0064b73c`) hilang (= fade-keluar `0x182` selesai); a0 ≥ 1 menunggu posisi BGM ≥ a0 (tak ada di korpus: 8 panggilan, semuanya `(−1, 0)` sesudah `0x182(50|100)` di `effect.bin`, `charselect.bin`, `system.bin`). Kini menunggu tween `.bgmFade`. Uji: `testWaitBGMFadeFunction0x192`.
- **`0x2a` / `0x2b` / `0x21` — tidak ada dampak terlihat [V analisis, tetap tanpa efek].** `DAT_00632454` (`0x2b` = 1, `0x2a` = 0) dibaca `FUN_004542a0` / `FUN_0043d500` (silent replay): "anggap pesan saat ini sudah dibaca" (menghentikan berhenti-di-teks-belum-dibaca). Rentang `0x2b … 0x2a` di korpus hanya melingkupi menu pilihan berbatas waktu (tanpa pesan). `0x21` mengisi keterangan slot simpan (`FUN_00450a80`: pesan aktif → teks pesan; tanpa pesan dan tanpa menu → string `0x21`; menu pilihan → daftar label); simpanan player hanya dibuat saat menunggu klik dengan pesan, jadi string itu tak pernah terpakai.
- **Gerakan pilih karakter `MCSD-*` (`0x84`) [V urutan skrip + data, putaran D].** Alur nyata (jejak `charselect.bin`): `rand(4)`, `playSE("select_momo_03")`, `0x84(layer, 1, 0)`, `0x17c(-1)` (tunggu suara), transisi keluar; sesudah memilih aksi: `playSE("action_<nama>_NN")`, `0x84(layer, 2, 0)`, `0x17c`. `MCSD-*.spm` punya 3 gerakan: 0 = diam (1 bingkai), 1 = gerakan "pilih" (mis. Momoyo 4 bingkai 5/5/3/0 tik = kedip mulut 13 tik), 2 = gerakan "aksi" (Momoyo 72 bingkai ≈ 2,3 dtk; Yukie 54–55 × 5 tik). `0x84` pada berkas non-`EF_*` dengan gerakan multi-bingkai kini memutar gerakan itu (`ImageState.loopMotion`, bingkai = `(frameCount − animStart) mod total`) sampai `0x84(layer, 0)`/`0x4e`; sebelumnya hanya bagian pertama gerakan yang tergambar. Berputar (bukan sekali jalan) = D; sama-sama tertahan selama suara (`0x17c`). Uji: `testSelectCharacterMotionLoopsAndResetsToIdle`. Berkas `CharSelectPersonalAction.spm` (11 gerakan × 31–33 bingkai × 1 tik, `0x45` flag 1024 + `0x6e` tunggu) kini diputar sekali dan tertahan di bingkai akhir (sebelumnya satu bingkai diam; `0x4e(70)` menghapus); uji `testPersonalActionPlaysOnceAndHoldsLastFrame`.

**Suara pedang Yukie [V data skrip].** Efek tebasan di `Effect.bin` entri 38/39/42/43/44 (`EF_00_day.spm` kerangka + `0x45`/`0x84`/`0xf`) tidak memuat satu pun `playSE` (0 dari 85–157 panggilan per entri; hanya entri 45 = tendangan `KICK_A` yang punya 76 SE). Pada adegan "slashed three times in an instant" (`act_b`, rute Momoyo, `#287092`) dan duel Yukie–Shakadou (`act_e` `#272380…273123`) skrip memanggil efek itu tanpa SE di sekitarnya; SE di dekatnya hanya `SE035`/`SE024`/`SE063` pada momen lain. Jadi game asli memang hening pada tebasan itu (selain suara pengisi "Haahh!").

**Judul lagu di mode MUSIC keluar dari tombol (laporan foto iPad) [V data `.spm`].** Bagian `BGMName.spm`/`PlayBGMName.spm` punya sel `dest = (−160, −10, 320×20)`: berpusat di jangkarnya, dan teks judul berpusat di dalam sel 320 px itu. `GameUI.drawNamePart(at:)` didokumentasikan menerima sudut kiri-atas tetapi memakai `p` langsung sebagai jangkar, sehingga judul di tombol (x = kiri + 20) tergambar 160 px terlalu kiri (terpotong di tepi layar) dan 10 px terlalu atas; popup nama lagu (`PlayBGMName`, kanan atas) ikut bergeser. Kini jangkar = `p − dest.origin`. Uji: `ExeLayoutFixTests.testMusicNamePartIsDrawnAtRequestedTopLeft` (gagal bila dikembalikan). Render: judul berpusat di tiap tombol 360×35.

**`CI000001.png` pada baris Matsukaze (laporan foto, 11 Okt) [permintaan pemain, D untuk aslinya].** `act_e` entri 150: `showImageFile("CI000012.bmp")` (gambar Matsukaze) untuk "Cheer up…", lalu `showImageFile("CI000001.png")` untuk "Yo, I'm Matsukaze. I'll be your friend." (satu-satunya rujukan `CI000001.png` di skrip). Berkas `.png` itu tidak ada di arsip; fallback `.bmp` lama menampilkan `ci000001.bmp` = dua hermit crab. Pemain menetapkan gambar harus Matsukaze karena dialah pembicaranya → `GameAssets.imageOverrides["ci000001.png"] = "CI000012.bmp"`. Aslinya mungkin ada di arsip patch `Update*.pac` (terdaftar di `system.dat` kolom 73–77, tidak ada di folder pemain); perilaku exe untuk berkas hilang belum dibaca (Ghidra tidak tersambung). Uji: `ExeLayoutFixTests.testMissingCI000001PngShowsMatsukazePicture`.

**Ikon Capt (Shoichi) berkedip lalu hilang tetapi bisa diklik — `0x64` jenis efek (laporan video, 11 Okt) [V kode exe + jejak skrip].**
- **Siapa:** "Capt" = Shoichi Kazama ("Cap", pemimpin Kazama Family). Karakter nomor 7 di `charselect.bin`; memilihnya menuju `ACT_J_翔一シナリオ.bin` entri 9001–9003, hanya satu kalimat "Huh? Capt's door was shut." (tanpa rute). Urutan nomor skrip: 0 Momoyo, 1 Kazuko, 2 Miyako, 3 Yukie, 4 Chris, 5 Chika, 6 Mayo, 7 Shoichi, 8 Gakuto, 9 Takuya, 10 Umeko, 11 keluarga (`ACT_M`), 12 rumah (`ACT_U`).
- **"Skill" Capt = aksi pribadi (personal action):** slot kosong bisa diisi Capt (`setSysReg(4+slot, 7)`), lalu `callEntry(3)` memutar `CharSelectPersonalAction.spm` gerakan 7 (spanduk api, 0,5 dtk), `callEntry(5, slot)` membuat `MCSD-shoichi` di slot itu dan memanggil `0x64(layer, 0, 2, 100)` lalu `0x64(layer, 20, 2, 0)`, lalu `0x6c` (bisa diklik).
- **Penyebab:** `Func_64_ImageAlphaTween` (`0x448940`) menyimpan a2 sebagai jenis: `DAT_0057f1b0[layer] ← {0, 0x10, 0x20, 0x80, 0x100, 0x200, 0x100000}[a2]` dan penghitung yang sama menggerakkan mode itu. Jenis 3 (0x80) = alfa (690 dari 700 panggilan); **jenis 2 (0x20) = kilat putih**: `(layer, 0, 2, 100)` memutihkan objek seketika, `(layer, 20, 2, 0)` mengembalikannya dalam 12 frame — alfa objek tidak disentuh. Player lama membaca semua jenis sebagai alfa: ikon Capt tampil penuh lalu memudar ke 0 (berkedip lalu hilang), tetapi tetap terdaftar bisa diklik. Di exe ikon itu tetap terlihat.
- **Uji klik di exe [V]:** `FUN_00462250` (`CSelectButtonManager`) memindai objek 999…0 dengan `+0x656 ≠ 0` (bisa diklik) dan `vtable+0x20 (x, y)` = `FUN_004798b0` → `FUN_00479990`: uji kotak dan (bila `+0x657`) piksel opak gambar objek itu sendiri; **alfa objek tidak diperiksa**. Jadi objek transparan penuh memang tetap bisa diklik di game asli; itu bukan penyebab laporan.
- **Perbaikan:** `0x64` kini memakai a2: jenis 3 = alfa seperti dulu; jenis 2 → `ImageState.whiten` (tween `.imageWhite`, digambar sebagai pemutihan di piksel berisi, alfa tidak berubah); jenis lain (0/1/4/5/6; korpus: jenis 4 empat kali di `charselect.bin`, mode 0x100 belum diketahui) → tween `.imageFx` tanpa tampilan, hanya waktu dan antrean. Dampak lain: ikon karakter yang dipilih tidak lagi memudar hilang sesudah aksi pribadi (jenis 4 dulu dibaca alfa). Uji: `ExeLayoutFixTests.testWhiteFlashKindDoesNotChangeAlpha`, `testCaptIconStaysVisibleAfterPersonalAction` (gagal bila dikembalikan).

**Dua Chris di layar (adegan Chris menangis, `act_f` entri 230; laporan foto, 12 Okt) [V kode exe].** Skrip memanggil `showSprite(30, Chris 10170)` — layer 30 berjangkar x = 1200 (di luar layar, flag standpos ≠ 0), jadi Chris hanya "ada" supaya wajahnya tampil di jendela pesan — lalu `0x123(54, 30)`, `0x123(57, 30)`, `0x123(53, 30)` untuk mengusir tiga sprite lain. `Func123_SwapSpriteLayers` (`0x44b920`): catatan kedua layer ditukar; `if (flag[a]) R[a] = −1`, `if (flag[b]) R[b] = −1`; objek `a` selalu digerakkan (`FUN_00422310`), tetapi objek `b` hanya bila `R[b] ≥ 0` SESUDAH pengosongan (`R[b]` = catatan `a` lama, dikosongkan bila `b` berflag) — lalu penunjuk objek ditukar (`FUN_0044e5d0`). Untuk `b` = 30 (berflag) objek Chris tidak digerakkan: ia terdaftar di layer 54 tetapi tetap berada di x = 1200, tak terlihat. Player lama meluncurkan kedua sprite ke jangkar baru, sehingga Chris masuk layar di layer 54 dan tampak dua (Chris lama + Chris baru dari `showSprite(57)`). Kini sprite `b` yang tidak digerakkan diberi offset statis (`slideDX/DY` = jangkar fisik lama − jangkar layer barunya) sehingga tetap di luar layar; gerak selanjutnya bertolak dari posisi fisik itu. Uji: `ExeLayoutFixTests.testOffscreenFaceOnlySpriteDoesNotSlideOntoStage` (gagal bila dikembalikan); seluruh uji tukar sprite lama (sungai, Chris perkenalan, Momoyo+Koyuki) tetap lulus.

**Audit kelas-bug lintas rute (12 Okt) [V].** Alat baru `Tests/CintaiAkuReaderPlayerTests/BugClassAuditTests.swift` (aktif bila `CINTAIAKUREADER_BUGAUDIT=<berkas.tsv>`): menjalankan setiap entri setiap skrip (≤ 20.000 panggilan/entri, pilihan pertama) dan memeriksa tiap klik terhadap kelas bug yang pernah diperbaiki.
- **Sprite ganda satu karakter di layar:** 750 temuan, SEMUA sah — klon (`S33_COOK2`, `S20_AZUMI` 2–7 layer: "The seven of us will demolish you as one!", "Targets neutralized."), dan sprite di layer efek ≥ 80 (`S21_JUN` 53+82, `S04_YUKI` 54+83, `S02_KAZU` 27+85). Tidak ada lagi kasus seperti Chris menangis (sudah diperbaiki). `banyak-sprite` (> 4 sprite) 531, semuanya adegan kelompok/klon.
- **Getar menempel / tombol transparan bisa diklik:** 0 temuan di jalur pilihan-pertama.
- **Temuan nyata dari pemeriksaan statis (diperbaiki):**
  1. `gotoScript("ACT_S_スタッフルーム.src", 0)` di `system.bin` (menu AFTER STORY → ruang staf) gagal "script tidak ditemukan". Exe (`LoadScriptEntry` `0x43c080` → `FUN_00521b00(nama, "bin")`, 3 byte di `0x5531c8` = "bin") SELALU mengganti ekstensi nama skrip dengan `.bin`. `GameAssets.script(named:)` kini mencoba `<nama tanpa ekstensi>.bin` bila nama persis tak ada. Uji: `testScriptNameExtensionIsReplacedWithBin`.
  2. `0x16c` (gotoEntry) ke entri yang tidak ada (`act_b` entri 10, sesudah pilihan "Things weren't bad…"): di exe `CDecode_FindEntry` gagal → fungsi kosong, tanpa lompatan; dulu menghentikan permainan. Kini diabaikan dan dicatat. Uji: `testGotoEntryToMissingEntryIsIgnored`.
- **`@i20` — diselesaikan (12 Okt) [V kode exe].** `FUN_00469ca0` case 'i' membaca tepat dua angka NN lalu `+0x180 = v[NN]`; `v` (`0x64b4e0`, vektor int per karakter, disimpan di `Config.dat`) adalah tabel yang sama dengan sumber warna pesan: `FUN_0043a500` membuat teks dengan warna `*(0x64b4ec + idKarakter·4)` (`CString` ctor `FUN_00468d30` param 7 → `+0x180` → warna `CChar`). Jadi `@iNN` = "pakai warna karakter NN"; `@i20` = karakter 20 (Azumi) = kelompok warna 9 "Minor Characters" (12,16,12 = hijau pucat; mengikuti Config) untuk kalimat pikiran `(…)` sesudah `@n`. Player: `ParsedMessage.inkRuns` → `MessageState.colorRuns` (kelompok diselesaikan `fontColorGroup`), `SceneRenderer.drawRuns` memecah segmen di batas `@i` dan memakai tint kelompok itu. Uji: `ExeLayoutFixTests.testInkTagParsesTwoDigitsAndResolvesToCharacterColorGroup`, `testInkTagGivesMessageColorRunForThoughtLine` (gagal bila dimatikan).

**Opsi Config 158/159 "Reduce BGM/SFX volume when voice is playing" (laporan pemain: "reduce ini kayanya ga berfungsi", 12 Okt) [V kode exe].**
- **Pemetaan opsi → variabel [V]:** urutan tabel opsi di `FUN_004026a0` (tabel serialisasi `Config.dat`) mengikuti baris `button.dat`: 152…156 = volume `0x632960…0x632970`, 157 = `0x632974` (baris kosong, tanpa kontrol), **158 = `DAT_006328e0`, 159 = `DAT_006328e4`, 160 = `DAT_00632914`**. Nilai bawaan dari `system.dat` kolom 25 dan 26 (`FUN_00407fd0`: `0x6328e0 ← 0x64a7ac`, `0x6328e4 ← 0x64a7b0`; `0x64a784` = kolom 15 sesuai catatan quicksave) = **0, 0** (mati). Di foto pemain keduanya tercentang karena dinyalakan sendiri.
- **Pemakaian [V]:** `FUN_0041c800` (update per frame `CBGM`) dan `FUN_00420370` (update `CSE`): `if (DAT_00640944 != 0 && opsi != 0)` panggil metode slot 0 dari `CCounter` di `+0x120` (BGM) / `+0x128` (SE), selain itu slot 1. `DAT_00640944` = penunjuk lemah ke objek suara karakter (`CVoice`); `CVoice::update` (`FUN_00425020`) memanggil `vtable+0x2c` (`FUN_0047b3a0`: tandai mati dan nolkan semua penunjuk lemah) begitu buffer tidak lagi berbunyi, dan jalur berhenti (`FUN_004250f0`/`FUN_00464370`) menolkannya sendiri. Jadi "suara berbunyi" = dari mulai suara sampai selesai/berhenti.
- **Penghitung [V]:** `CCounter` (vtable `0x551808`): slot 0 `FUN_0041dea0` (mode 0) menambah posisi hingga durasi, slot 1 `FUN_0041dfb0` mengurangi hingga 0; nilai = `(akhir − awal)·pos/durasi + awal` (`FUN_0041e120`). Konstruktor `CBGM` (`FUN_0041c1d0`) dan `CSE` (`FUN_0041fdd0`) mengisi durasi **0x20 = 32 frame**, awal **0x100**, akhir **0x80**. Pengali itu masuk rumus volume di `FUN_0041ce60` (BGM: `((vol%·256/100)·cfgBGM/32 · pengali >> 8) · trackVol/100`) dan `FUN_00420690` (SE). Jadi BGM/SE turun ke 50% (−6 dB) selama suara berbunyi.
- **Player:** `PlayerEngine.reduceBGMDuringVoice`/`reduceSEDuringVoice` (dari `options["158"]`/`["159"]` lewat `apply`), `voiceDuckUntil` (frame akhir suara; diisi saat pesan bersuara, ulang suara, putar dari backlog; dinolkan saat `stopVoice` dan `reset`), `tickDucking()` tiap frame game menggerakkan `duckBGMPos`/`duckSEPos` 0…32; `duck256(pos) = 256 − 128·pos/32`. BGM: pengali masuk `AudioMix.bgmTerm(fade256:)`. SE: `AudioSink.setSEDuck(_:)` mengalikan semua SE yang berbunyi (`AVAudioOutput` menyimpan volume dasar tiap SE). Perbaikan sampingan: `setSilenced(false)` kini memulihkan volume SE yang sedang berbunyi (dulu tetap 0).
- **Perbedaan yang diketahui [D]:** di exe tiap objek SE punya penghitung sendiri yang mulai dari penuh saat dibuat (SE baru meluncur turun selama 32 frame); player memakai satu penghitung global sehingga SE baru yang dimulai saat suara berbunyi langsung terdengar turun. Penurunan juga tidak dijepit sesudah rumus `min(1, A)` seperti di exe (selisih hanya di volume sangat tinggi).
- **Catatan [?] opsi 160:** `DAT_00632914` bernilai bawaan **1** di exe dan jalur maju pesan (`FUN_0043a090`) hanya menghentikan suara bila `DAT_00632914 ≠ 0`. Artinya nilai ≠ 0 = suara dihentikan saat maju, sedangkan label kotak "Do not stop voices until next voice" menyiratkan sebaliknya. Player menyimpan kotak apa adanya (`options["160"] ≠ 0` → suara bertahan, bawaan tak tercentang = suara berhenti) sehingga perilaku bawaan sama dengan exe; apakah kotak di exe ditampilkan terbalik belum terbukti.
- **Uji:** `ExeLayoutFixTests.testReduceBGMDuringVoiceRampsDownToHalfAndBack`, `testReduceOptionsOffByDefaultNeverDuck`, `testReduceSEDuringVoiceIsIndependentFromBGMOption`, `testReduceOptionsApplyAndVoiceStartOpensDuckWindow` (uji balik: dengan `tickDucking` dimatikan 4 kegagalan di 3 uji).

**AFTER STORY hanya menampilkan MOMOYO/YUKIE/BACK (foto pemain, 12 Okt) [?].** `system.bin` memuat lima tujuan after story: `ACT_N_百代アフター` (Momoyo), `ACT_O_一子アフター` (Kazuko), `ACT_Q_由紀江アフター` (Yukie), `ACT_P_京アフター` (Miyako), `ACT_S_スタッフルーム`. Dugaan: kunci buka-kunci per rute (flag `0x160`/`0x166` pemain: `0x160` = {0:1, 13:4, 19:1, 14–18:0}, `0x166` = {0,1,2:1}); belum dibuktikan. **Chris tidak punya after story di edisi ini [V data] (laporan pemain: "udah finish route chris tapi ga muncul after storynya").** Folder skrip hanya memuat empat berkas `*アフター.bin` (`act_n` Momoyo, `act_o` Kazuko, `act_p` Miyako, `act_q` Yukie) dan `system.bin` hanya memiliki empat `gotoScript` after story ditambah `act_s` ruang staf; tidak ada skrip atau tujuan untuk Chris (`act_f_クリスシナリオ` adalah satu-satunya berkas Chris). Jadi menamatkan rute Chris memang tidak menambah butir di menu AFTER STORY. Syarat tampil butir lain (Kazuko/Miyako/ruang staf) belum terbukti. Probe `CINTAIAKUREADER_PROBE_AFTER=<flags.json>` di `KaomojiProbeTests` belum menghasilkan jawaban: `flags.json` macOS (sinkron 10 Okt) tidak menampilkan tombol EXTRA sehingga klik submenu tak terjadi; perlu `flags.json` terbaru dari iPad.

**Sprite baru di layer yang baru di-hide ikut terhapus (rute Mayo, laporan foto + video pemain, 22 Okt) [V kode exe `Func122_HideSprite` 0x44b610 + `Func_120_121_ShowSprite` 0x44b1e0 + video].** Adegan belajar bersama (`act_g_真与シナリオ` entri 6020, `#2061` "Oh, Wanko, looks like you're in a pinch."): urutan skrip `hideSprite(-1, 0, 20, tanpa-tunggu)` → `showSprite(54, Kazuko 2751)` → `showSprite(29, Shouichi, 0 = tak terlihat)` → `0x123(29, 53, 50, 1)`. Terbukti di exe (22 Okt, Ghidra tersambung): `Func122_HideSprite` dengan `layer < 0` pertama-tama mengisi SEMUA catatan sprite `DAT_006286a8[i·0x39]` (langkah 0xe4 byte) dengan −1 SEKETIKA; lalu untuk tiap objek di tabel `DAT_00640c50` ia memanggil `FUN_004220b0` (animasi keluar objek) dan, bila a4 ≠ 0 (tanpa tunggu), langsung mengosongkan slot tabel objek (`*slot = 0`) — objeknya tinggal memudar sendiri lalu dihancurkan. Sesudahnya `Func_120_121_ShowSprite(54)` melihat catatan < 0 → menginisialisasi catatan baru, dan karena slot objek kosong membuat `CStand_ctor` BARU dengan fade-in `((a3·3/5)·(0x20 − DAT_00632ac0))/16` frame; hanya bila slot objek masih terisi ia memanggil `FUN_00422440` (ganti gambar saja). Jadi Kazuko memang objek baru yang tampil dan tidak boleh ikut terhapus. Dasar tambahan: skrip menampilkan Kazuko (pose 08_01, cocok dengan "in a pinch") tepat sebelum Shouichi masuk. Durasi fade-in di exe sama dengan `spriteFrames` player (a3=20 → 12 frame pada kecepatan 16) [V].
Audit panggilan di adegan ini: 32 terverifikasi, 3 `0x127` (geser/loncat Gakuto, pendekatan) — tidak ada fungsi yang belum diimplementasikan. Di player catatan layer 54 tetap ada selama sprite lama memudar, sehingga `showSprite` hanya "mengganti gambar" (`existed = true`, tanpa fade-in) dan tween hapus-di-akhir milik sprite lama menghapus Kazuko yang baru begitu selesai (12 frame): di realtime Kazuko hilang, di mode instan ada (`CINTAIAKUREADER_PROBE_SPR` realtime=true: hanya layer 53; realtime=false: 53 dan 54). Di video pemain Kazuko memang tidak ada di baris itu dan baru muncul di baris sesudahnya ("My body shakes…"). Perbaikan: `showSprite` (`0x120`/`0x121`) memindahkan sprite lama yang masih keluar ke kunci bayangan (`detachLeavingSprite`, sama seperti `0x123`) sebelum menentukan `existed`, sehingga objek baru memudar masuk dan yang lama hilang sendiri. Uji: `ExeLayoutFixTests.testSpriteShownOnLayerThatIsStillFadingOutSurvives` (gagal bila dimatikan).
- **Keluhan "sprite ngebut" [?]:** durasi di adegan ini seluruhnya dari skrip dan rumus exe yang sudah terbukti: `showSprite` 20 tik → 12 frame (0,2 dtk) dengan geser ±50 px; `0x123(29, 53, 50)` → 30 frame (0,5 dtk) dengan geser dari −600 px (Shouichi masuk dari kiri). Kecepatan sprite di Config pemain = 16 (bawaan). Tidak ada bukti bahwa ini lebih cepat dari exe; yang terlihat salah di video adalah Kazuko yang hilang. Belum ada rekaman asli untuk membandingkan kecepatan.

**`0x127` moveSprite: antrean memutus rantai, mode 0x20000 dibaca linear, rumus percepatan hampiran (audit gerak sprite rute Mayo, 22 Okt) [V kode exe].**
- **Kode exe:** `Func127_MoveSprite` 0x44bfe0 menulis offset (x, y) ke catatan layer lalu, bila objek ada, memanggil `FUN_00422f50(frame, mode = a1 & 0xffff0000, …, antre)`; frame = `((a1 & 0xffff)·3/5·(0x20 − kecepatan sprite))/16` (a1 = 1 → 1). `FUN_00478940`: bila objek sedang diam (penghitung posisi `+0x160`/`+0x17c` selesai, tanpa antrean) gerak dimulai sekarang (`FUN_00476340`), selain itu masuk antrean objek (`FUN_0047a180`) dan dijalankan SESUDAH gerak sekarang selesai; tanpa antre (a4 = 0) antrean dikosongkan (`CActionObject_FlushQueue`) dan gerak menggantikan. `FUN_00476340`: mode `0x10000` = `CCounter` mode 1 (langkah 1,2,3… → posisi k(k+1)/2 dari n(n+1)/2: percepatan), mode `0x20000` = `FUN_00436410` = `CCounter` mode 2 (langkah n, n−1, … → perlambatan), selain itu linear (mode 0). Fungsi yang sama dipakai alfa `0x64` (`CActionObject_StartAlphaTween` 0x478530, mode 0x10000/0x20000 sama).
- **Bug player (dua):** (1) `startTween` membuang semua tween lama pada target yang sama bila bukan `queued`, padahal `0x127` memakai `delayUntilPrevious` — setiap panggilan berantrean menghapus pendahulunya sehingga rantai loncat/geser hanya menyisakan tween TERAKHIR (adegan Gakuto "<kalimat>": `(−10, 0)` → `(+10, 0)` → `(0, 0)` tinggal yang ketiga, 0 → 0, tanpa gerak; juga loncatan Shouichi `(0, +8)` → `(0, 0)`). Di korpus 8.887 dari 12.821 panggilan `0x127` berantrean (a4 = 1), jadi kelas bug ini menyentuh banyak adegan. (2) tween berantrean mengambil nilai awal saat DIPANGGIL, bukan saat mulai berjalan (di exe: nilai penghitung saat antrean dieksekusi). Dengan (1) saja hasilnya −10 → +10 salah dimulai dari 0.
- **Perbaikan:** tween `delayUntilPrevious` tidak lagi menghapus pendahulunya dan memakai nilai awal malas (`lazyFrom`); `Tween.easeOut` (mode 0x20000, rumus tepat k(2n−k+1)/(n(n+1))) ditambahkan dan dipakai `0x127` dan `0x64`; percepatan memakai rumus tepat k(k+1)/(n(n+1)) (dulu p²; selisih ≤ 3%, **perubahan kecil pada perilaku lama**); durasi `0x127` memakai `spriteFrames` (ikut pengaturan kecepatan sprite, sama pada nilai bawaan 16). Uji: `ExeLayoutFixTests.testMoveSpriteQueuedChainStartsFromPreviousEndAndUsesDecelerationMode` (gagal bila `else if !delayUntilPrevious` dikembalikan), `testEaseOutCounterFormulaMatchesExeCounter`, `Phase8Tests.testTweenInterpolatesLinearlyAndEaseInQuadratically` (diperbarui ke rumus tepat).
- **Masih hampiran [D]:** antrean di exe menunggu penghitung posisi X dan Y selesai bersamaan, player menunggu per sumbu (sama bila durasi X dan Y sama, selalu begitu dalam satu panggilan); sprite masuk (`0x120`) memakai geser terpisah, bukan penghitung posisi.

**`0x126` removeSpriteNow menghapus sprite pergi seketika dan geser-keluarnya bocor ke sprite baru (rute Mayo: Chika pergi, Angel masuk; laporan "Mayo overshoot menimpa Angel", 22 Okt) [V kode exe].**
- **Kode exe:** `Func126_RemoveSpriteNow` 0x44be50 `(layer, a1)`: `R[layer] = −1` seketika; a1 = 0 → objek dihancurkan sekarang (`vtable+0x2c`); a1 ≠ 0 → slot objek dikosongkan dan perintah antrean "hancurkan" (kode `0x37`) dimasukkan lewat `FUN_00479420`/`FUN_0047a180`, jadi objek menyelesaikan gerak dan efek yang sedang/antre dulu lalu hilang. `layer < 0` = semua layer. Di korpus 384 panggilan, SEMUA a1 = 1.
- **Urutan di adegan Mayo (`act_g` entri 6020, "It's fine. Mayo and I'll talk." → "What ya usually do, Mayo?"):** `0x13a(53, 50, jenis 3, 0)` Chika memudar, `0x127(53, 50, −400, 0, antre)` Chika bergeser 400 px ke kiri, `0x126(53, 1)`, `0x123(54, 53, 50)`, lalu `showSprite(54, Mayo)` dan `showSprite(53, Angel)`. Maksudnya: Chika memudar dan keluar ke kiri, sprite Mayo yang ditukar ke layer 53 menjadi Angel yang meluncur masuk dari kanan (`showSprite(53)` di layer terisi hanya ganti gambar), dan Mayo baru memudar masuk di layer 54.
- **Bug player:** `0x126` dianggap hapus-seketika dan hanya membuang tween alfa; tween `spriteX(53) → −400` yang tersisa dipindah ke layer 54 oleh `0x123`, lalu menggeser Mayo yang baru ke kiri sejauh 400 px selama 30 frame (`probe`: `spriteX(54) 0→−400 s=4 d=30`) sehingga Mayo "overshoot" melewati dan menimpa Angel. Chika juga hilang seketika tanpa memudar/bergeser.
- **Perbaikan:** `0x126` (realtime) a1 ≠ 0 dengan tween yang berjalan: sprite dipindah ke kunci bayangan (`detachLeavingSprite`), geser/fade-nya ikut, dan tween yang paling akhir selesai diberi `removeAtEnd`; catatan layer kosong seketika sehingga `0x123`/`showSprite` berikutnya menganggap layer kosong. a1 = 0 atau tanpa tween: hapus seketika beserta semua tween layer itu. Uji: `ExeLayoutFixTests.testRemoveSpriteNowLetsLeavingSpriteFinishAndDoesNotLeakItsMoveToNewSprite` (geser maksimum 400 → 0), `testRemoveSpriteNowFlagControlsWhetherLeavingMotionFinishes`; keduanya gagal bila cabang `0x126` dimatikan.
- **Cakupan:** 384 panggilan `0x126` di korpus (layer 54/53/57 terbanyak) memakai pola ini; perilaku mereka ikut berubah menjadi sesuai exe (sprite pergi kini memudar/bergeser sampai selesai).

**Penggantian gambar sprite = crossfade, dan objek yang ada tidak boleh diganti baru (laporan "ganti ke orang lain patah banget" dan "overshoot lalu glitch kembali", rute Mayo, 22 Okt) [V kode exe].**
- **Kode exe:** `Func_120_121_ShowSprite` 0x44b1e0: bila slot objek layer itu SUDAH terisi, ia memanggil `FUN_00422440(id)` dengan EAX = frame fade sprite `((a3 & 0xffff)·3/5·(0x20 − kecepatan sprite))/16` (a3 = 1 → 1) — di layer berbendera standpos ≠ 0 EAX = 0 (seketika). `FUN_00422440` hanya mengganti id gambar (`+0x9c`), menyimpan geometri gambar lama dan baru (`+0x6b0…`, `+0x6d8…`) dan memulai penghitung linear `+0x66c` dari 0x100 ke 0 selama frame itu; posisi, skala, getar, alfa dan gerak objek tidak disentuh. Penggambaran `CStand` (`FUN_00421d00`): selama penghitung berjalan gambar lama dirender ke permukaan sementara bersama latar, gambar baru ke layar, lalu permukaan lama dicampur dengan bobot penghitung (256 → 0) — hasil = (1 − c)·[latar + baru] + c·[latar + lama]. a4 = 0 → skrip menunggu (kedua jalur, baru dan ganti gambar). Pembaruan `CStand` (`FUN_00421c20`) melepas gambar lama saat penghitung selesai.
- **Player lama:** `showSprite` di layer terisi mengganti `SpriteState` utuh dengan yang baru: (1) gambar berganti SEKETIKA (tanpa crossfade) — itu yang terasa "patah" saat pembicara/ekspresi berganti (Takuya ↔ Suguru, dll.); (2) offset, skala, geseran dan rotasi objek ikut ter-reset ke 0, sedangkan tween yang berjalan menulis nilai absolutnya lagi — sprite melompat lalu meluncur ulang ("overshoot lalu glitch kembali"): adegan hermit crab `act_g` entri 6020: `0x123(54, 57, 50)` menggeser Mayo 200 px selama 30 frame lalu `showSprite(57, Mayo pose lain)` jatuh di tengah geseran; geseran melompat 0 → 193 px.
- **Perbaikan:** `showSprite` di layer terisi hanya mengganti id/png/bagian/`.spm`, mempertahankan semua keadaan gerak; bila gambarnya berbeda dan bukan layer berbendera/skip: `SpriteState.crossFrom` (rupa lama) dan `crossAlpha` (1 → 0, tween `TweenTarget.spriteCross` linear selama frame fade) dan skrip menunggu bila a4 = 0. `SceneRenderer`: lapisan transparan, gambar baru berbobot 1 − c (normal) lalu gambar lama berbobot c (`plusLighter`) sehingga sama dengan rumus exe (premultiplied). Uji: `ExeLayoutFixTests.testShowSpriteOnOccupiedLayerCrossfadesOldToNewImage`, `testCrossfadeRenderIsBlendOfOldAndNewImages`, `testExpressionChangeDuringSlideDoesNotResetSlideOffset` (gagal bila diganti ke perilaku lama: geseran 0 → 193); `EffectTimelineTests.testSpriteFadesInOverTheArgumentFrames` diperbarui (ganti gambar kini crossfade 12 frame dan menunggu bila a4 = 0).
- **Alat audit:** `SpriteSettleAuditTests` (`CINTAIAKUREADER_SPRITEAUDIT=<tsv>`, `CINTAIAKUREADER_AUDIT_ONLY`, `CINTAIAKUREADER_SPRITEAUDIT_MSGS`) menjalankan tiap entri dalam mode instan dan realtime lalu membandingkan sprite yang tampak di tiap pesan (disejajarkan menurut teks); dengan kode lama `act_g` menghasilkan 30 selisih (Kazuko hilang, Momoyo/Gakuto/Takuya hilang, geser −100/−400), dengan kode baru 0.
- **Hasil audit lintas rute (22 Okt, kode sesudah semua perbaikan di atas) [V]:** `SpriteSettleAuditTests` pada semua `act_*.bin` (jalur pilihan-pertama, ≤ 300 pesan per entri): putaran 1 (tenang 80 frame) 267 selisih, SEMUANYA selisih offset (gerak panjang 100–200 tik yang belum selesai; 0 kasus sprite hilang/ekstra/beda gambar); putaran 2 hanya pada entri bertemuan (tenang 900 frame, `CINTAIAKUREADER_SPRITEAUDIT_ENTRIES`, `CINTAIAKUREADER_SPRITEAUDIT_SETTLE`): **0 selisih**. Dengan kode lama `act_g` saja menghasilkan 30 selisih (sprite hilang dan geser bocor).
- **Sprite kosong [V korpus]:** `CINTAIAKUREADER_PROBE_SPRIDS` memeriksa 5.831 id sprite berbeda yang dipanggil `0x120`/`0x121`: semuanya punya baris `stand.dat`, gambar terbaca dan bagian `.spm` berisi sel, kecuali 2 id tanpa berkas di arsip (`S02_KAZU_0_04A_06_01_N` 1× di `act_a_op`, `S08_UME_0_02A_05_01_N` 1× di `act_i`): sprite itu tidak tergambar (penggantian dari gambar lama = memudar keluar lewat crossfade). Belum tercakup [?]: `0x13a` jenis selain alfa (7 panggilan, dipotong), wujud `0x131`/`0x12b`/`0x12e` (hampiran), audit hanya jalur pilihan-pertama.

**Teks bantuan bar kontrol/Config hitam (laporan foto iPad "Toggle control bar lock", 22 Okt) [V klip + foto].** `ConfigUI.drawHelp` (bantuan tombol dari `button.dat` kolom 6: bar kontrol saat disorot dan layar Config) menggambar teks dengan tinta gelap `GameUI.ink` — di foto iPad huruf tampak hitam pekat tanpa isi. Di klip asli teks bantuan cyan terang bertepi gelap (sama dengan `GameUI.tooltip`). Kini keduanya memakai `GameUI.helpText` (cyan 0,4/0,97/0,97 → 0,1/0,68/0,74); `ink` dihapus. Uji: `ExeLayoutFixTests.testHelpBubbleTextIsCyanNotBlack` (gagal bila tinta gelap dikembalikan).

**Rotasi sprite `0x12b`/`0x12e`: pivot jangkar + perspektif, bukan tengah badan (audit gerak sprite, 22 Okt) [V kode exe + konstanta].**
- **Kode exe:** `FUN_00473790` (gambar objek aksi) memanggil `FUN_0052d1f0(surface, x, y, skalaX, skalaY, roll, yaw, pitch, flag, alfa)` per sel `CStand` dengan (x, y) = titik asal objek (= jangkar sprite, tempat `dest` sel dihitung relatif) dan meneruskannya sebagai pivot ke `FUN_00518090`: sudut sel relatif pivot (z = 0), `D3DXMatrixRotationYawPitchRoll(yaw = −nilai_yaw, pitch, roll)` (satuan putaran/65536 → radian), lalu perspektif `layar = pivot + d·(x', y')/(d + z')` dengan `d = max(w·0,5, h·0,5) · 3,0` PER SEL (konstanta `.rdata`: 0,5 / 0,0174533 / 1,5259e-5 / 360 / 3,0), tekstur dipetakan ke empat titik terproyeksi.
- **Player lama [D]:** pivot = tengah sel badan, tanpa perspektif (yaw/pitch = skala cos) — roll menggoyang sprite dari pusat badan, bukan dari kaki, dan yaw 180° mencerminkan terhadap tengah badan.
- **Kini:** `SceneRenderer.projectRotated` (rumus di atas, kidal D3DX: `v·Rz(roll)·Rx(pitch)·Ry(yaw)`, y layar ke bawah) dan `drawRotatedCell` (sel dibagi kisi n×n ≤ 12×12, tiap kotak dipetakan afin dari tiga titik terproyeksi dan dipotong ke kuadrannya, kotak merosot dilewati). Uji: `testSpriteRotationProjectionMatchesExeMatrixConventions`, `testSpriteRollSwingsAroundAnchorNotBodyCenter`; uji lama `SpriteModeEffectTests` yang mengunci pivot tengah-badan diperbarui menjadi pivot jangkar.
- **Catatan [D]:** kisi n×n adalah hampiran perspektif mulus (exe memakai dua segitiga per sel); kualitas dan kecepatan di iPad belum dicoba. Citra layer gambar (`0x44`/`0x45`) tetap memakai pivot objek `[0x18f]/[0x190]` seperti sebelumnya (jalur kode lain di `FUN_00473790`).
- **`0x13a` jenis 6 (mode blit `0x100000`) [?]:** 7 panggilan, semuanya `(layer, 20, 6, 0, 0, 0)` tepat sebelum `hideSprite(-1)` di tujuh adegan (`act_a_op` 1×, `act_b` 2×, `act_d`, `act_e`, `act_f` 2×); parameter 0 dan sprite langsung disembunyikan sesudahnya, jadi efek kasatmata kemungkinan nol; wujud mode `0x100000` di rutin blit belum dibaca.

**Effect Lab — layar uji efek di app (permintaan pemain, 22 Okt).** `Sources/CintaiAkuReaderPlayer/EffectLab.swift`: dibuka dari layar Konfigurasi (kotak kecil "EFFECT LAB" kanan-atas) dan memakai MESIN TERPISAH (tanpa suara; permainan di belakangnya tidak disentuh). Tiap tombol memanggil fungsi skrip nyata dengan argumen yang sama seperti skrip cerita, jadi tampilannya sama dengan adegan: ganti sprite (`0x120` di layer terisi = crossfade), layer/latar, tampil/hilang (`0x120`/`0x122`), tukar layer (`0x123`), rotasi (`0x12b` roll −30/+30, `0x12e` yaw 60/180, pitch 40/180, putar 360°, nol), `0x13a` (jenis 3 = alfa 0/50/100; jenis 6 nilai 0/100; jenis 2 dan 4 sebagai pembanding), gerak berantrean `0x127` (loncat ±10 perlambatan→linear→percepatan, hop, geser 200). Bacaan keadaan sprite (roll/yaw/pitch/alfa/silang/offset/geser) dan fungsi terakhir tampil di atas; ketuk layar menyembunyikan panel tombol (jangkar sprite = pivot rotasi di dasar layar). Uji: `EffectLabTests` (13).

**Cakupan dukungan fungsi (22 Okt, seluruh korpus 224.099 panggilan, 145 fungsi berbeda) [V hitung].** terverifikasi 187.212 panggilan (83,54%, 48 fungsi); didukung tetapi ditandai dugaan 36.702 (16,38%, 65 fungsi; terbanyak `0x127` 12.821 — kini sesuai exe kecuali dua detail kecil —, `0x157/0x158` jendela pesan 10.875, transisi `0xc0…0xee`, `0x131` getar 1.187, `0x84`, `0x64`, `0x121`, `0x13a`, `0x12b`/`0x12e` kini rumus exe); tanpa efek di player 99 panggilan (11 fungsi: `0x23`, `0x21`, `0x25`, `0x2d`, `0x2a`, `0x2b`, `0x81`, `0x184`, `0x0`, `0x6d`, `0x91`); **dipotong (efek visual dilewati) 86 panggilan = 0,04% (21 fungsi): `0x11`/`0x12` ×24, `0xf6` ×16, `0xff` ×6, `0x101` ×5, `0xf8` ×4, `0x65` ×4, `0x142` ×4, `0x13b` ×3, `0x73` ×3, `0x105` ×3, `0x134` ×2, `0x56` ×2, `0xfc` ×2, `0x5c` ×2, serta `0x130`, `0x139`, `0x74`, `0x102`, `0x144`, `0x57` ×1**; BELUM didukung (tak dikenal) 0. Jadi belum semuanya persis seperti exe: 21 fungsi jarang dipakai belum tergambar dan 65 fungsi masih bertanda dugaan.

**21 fungsi "dipotong": hasil pembacaan exe (22 Okt) [V struktur, D arti visual].** Dispatcher `CScript_CallFunction` (0x43d620) sudah dibaca penuh (satu `switch` per nomor fungsi). Yang kini ditangani:
- `0x73`, `0x74` (dan seluruh `0x70…0x7d`, `0x7f`) = keluarga "tunggu aksi layer gambar" (satu fungsi per jenis aksi; a1 = 0 → `g_ScriptWaitState = 0x200000`, jenis k, layer a0; a1 ≠ 0 → pesan "selesaikan sekarang"); `0x142`, `0x144` (dan `0x13d…0x13f`, `0x141…0x14a`) = keluarga "tunggu aksi sprite" (`0x200`, jenis k, layer a0). Player menunggu semua tween layer itu (jenis aksi tak dilacak). Uji: `testImageWaitFamilyMembersWaitForLayerEffects`, `testSpriteWaitFamilyMembersWaitForSpriteEffects`.
- `0x11`/`0x12` (24 panggilan, selalu berpasangan di sekitar film akhir tiap rute: `0x14` UI mati → `0x12` → film → `0x11`) = metode 3/4 objek `DAT_00640920`, yang dibuat di `CNeXAS_Init` (0x4366b0) bersama nilai kunci bar `DAT_00632978` (vtable+0x34) → objek `CControlBar` [K]; tanpa efek terlihat di player (UI sudah mati dan film penuh layar) → dikelompokkan `noop`.

Masih dilewati (53 panggilan = 0,02%, 15 fungsi); yang diketahui dari kode dan skrip, tanpa rujukan visual asli sehingga tidak ditiru agar tidak menebak:
| fungsi | panggilan | yang diketahui |
|---|---|---|
| `0xf6` (jenis 3), `0xf8` (jenis 5), `0xfc` (jenis 9), `0x102` (reset jenis 0xf) | 16, 4, 2, 1 | efek objek latar dengan tiga parameter (`FUN_004338d0`/`00433cd0`/`004344d0`/`004351b0`; a1, a2 = jumlah, a3 = langsung), dipakai berpasangan "nyalakan lalu nol-kan" di adegan pusing/hilang fokus (mis. "<kalimat>", "I was getting dizzy"); kemungkinan jejak bayangan/gaung (`FUN_00473790`: salinan bergeser dengan alfa menurun menurut tiga penghitung dan tabel arah `0x57d458`) [D] |
| `0xff` | 6 | zoom adegan: tanda tangan sama dengan `0xb0` (waktu, skala x%, skala y%, pusat x, pusat y, tunggu); dipakai di radio Mayo (200% di (400,100) lalu 100%) dan pembuka (`act_a_op`) [V pola, D objek yang di-zoom] |
| `0x105` | 3 | geser adegan (waktu, dx, dy, …): −150, +600, 0 sesudah `0xff` 150% di pembuka; arah tanda belum diketahui |
| `0x101` | 5 | dua sudut (derajat) putaran adegan (`FUN_00434fa0`: a1, a2 → 0…360): 360/360 (`act_b`), 0→180→360 dan 180→0 (`act_e`) |
| `0x56`, `0x57`, `0x5c`, `0x65` | 2, 1, 2, 4 | varian aksi layer gambar (putar sudut×100, skala sudut, tiga parameter 8/8/8, alfa dari-ke) |
| `0x130`, `0x134`, `0x139`, `0x13b` | 1, 2, 1, 3 | varian aksi sprite (tiga parameter 8/8/8, parameter kedua mode efek `0x13a`, dsb.) |
Untuk menyelesaikan butir ini diperlukan rekaman asli adegan terkait (pembuka sebelum pilih karakter, radio Mayo, adegan pusing rute Momoyo/Yamato, putaran layar rute Yukie/Momoyo).

**Implementasi pendekatan untuk 12 fungsi yang tadinya dipotong (22 Okt; permintaan: "implement saja, tampilan tidak harus dijamin") [struktur V, tampilan D].** `handleSceneFX` di `PlayerEngine+Effects.swift`, model `ViewFX`/`BlurFX`, `SceneRenderer.drawView`/`blurCopies`:
- `0xff` (waktu, skala x%, skala y%, pusat x, pusat y, tunggu) = zoom isi adegan (latar, gambar, sprite; BUKAN jendela pesan) di sekitar pusat; `0x105` (waktu, dx, dy, tunggu) = geser KAMERA (positif = kamera ke kanan/bawah, isi bergeser ke kiri/atas; tanda disimpulkan dari geometri pembuka: `#BG006.bmp` 1600×1200 di (0, −450), zoom 150% di (600, 450), geser −150 → +600 → 0 hanya konsisten bila isi bergeser berlawanan arah dx); `0x101` (waktu, yaw°, pitch°, tunggu) = putar adegan terhadap pusat layar dengan proyeksi berperspektif yang sama dengan sprite (`drawRotatedCell` seluruh adegan). Bit mode di word atas waktu (`0x10000` percepatan, `0x20000` perlambatan) dipakai.
- Gaung (`0xf6`, `0xf8`: waktu, kekuatan %, panjang px, salinan, tunggu; `0xfc`: nomor arah a3 bila a2 > 0; `0x102` = nol-kan; sprite `0x134`, gambar `0x5c`: layer, waktu, kekuatan, panjang, salinan, antre, tunggu): gambar asli lalu salinan k = 1…n yang bergeser `panjang·k/n` px ke tiap arah tabel `0x57d458` dengan alfa `kekuatan·(1 − (k−1)/n)` di atasnya — bentuk gelung `FUN_00473790` [V]; arah bawaan = delapan arah, `0xfc` memilih 0 (diagonal) … 4 (vertikal) [D]. Dipakai di adegan pusing/hilang fokus ("<kalimat>").
- `0x130` (roll sprite ke a4°), `0x56` (sudut layer gambar a2 ×0,01° langsung), `0x57` (yaw/pitch layer gambar seperti `0x58`). `0x65`, `0x139`, `0x13b` (varian dengan parameter belum terpecahkan; 8 panggilan) dikelompokkan `noop`.
- Waktu tunggu `0x10b…0x11f` (jenis k) kini juga menunggu efek adegan. Effect Lab punya tombol ZOOM/GESER/PUTAR/GAUNG/ADEGAN NOL untuk memeriksa di iPad. Uji: `ExeLayoutFixTests.testSceneZoomPanSpinStateAndRender`, `testSceneYaw180MirrorsWorldAboutScreenCenter`, `testSceneBlurAddsHaloAndResets`, `testObjectLevelEffectVariants`; `EffectLabTests.testSceneEffectButtonsRunAndReset`.
- Status dukungan sesudahnya: 0 fungsi "dipotong" di korpus; tampilan tiap fungsi di atas berstatus dugaan.


- **Koreksi arah (22 Okt) [V teks adegan, D kuat geometri]:** arah bukan dideklarasikan di skrip, tetapi dapat disimpulkan dari data. `0x101(20, 0, 180)` di `act_e` disusul teks "Kosugi's vision had turned upside-down" → argumen ke-2 = pitch (urutan (yaw, pitch) seperti `0x12e`); sebelumnya tertukar. `0x105` positif = geser kamera (isi ke kiri), karena hanya tanda itu yang menjaga layar tertutup gambar pembuka. Uji: `testScenePitch180IsUpsideDownAndPanIsCameraMove`.
- **Zoom/geser dipasang sebelum menggambar (22 Okt):** versi pertama memproyeksikan bitmap layar 800×600 sehingga bagian gambar di luar layar hilang (pembuka: layar hitam di sisi); kini `drawViewWorld` memasang transformasi CTM lalu menggambar dunia (seperti skala per objek di exe); hanya putaran yaw/pitch yang memakai bitmap. Uji `testOpeningPanSequenceNeverShowsBlackEdges` (urutan pembuka nyata: tidak ada tepi hitam; gagal bila tanda geser dibalik).

**Koreksi: `0xf6`/`0xf8`/`0xfc`/`0x134`/`0x5c` = gelombang/riak, bukan gaung (22 Okt, dari naskah skrip lain) [D kuat].** Tebakan pertama (jejak salinan bergeser) berasal dari bentuk gelung `FUN_00473790`, tetapi konteks pemakaian di skrip menunjuk distorsi gelombang: `(8, 8, 8)` dipakai di `act_e` tepat sebelum "Made her sword seem to waver, like in a heat haze." dan di `act_d` untuk "The blazing-hot summer of 2009 continued." (latar langit) → fatamorgana panas; `(50, 50, 10)`/`(50, 50, 50)` di `act_a_op` ("<kalimat>"), `act_e` ("even your ears are ringing from that?") → pusing/berdenging; `(30, 30, 5)` di `act_c` (serangan pamungkas Margit); `act_j` memakai `(8, 8, 8)` bersama `0x134` pada sprite. Argumen: (waktu, amplitudo x, amplitudo y, jumlah gelombang, tunggu); `0xfc` = kecepatan gelombang (a3 bila a2 > 0). Implementasi: `WaveFX`, `SceneRenderer.waveWarp` (baris 2 px digeser horizontal, kolom 2 px vertikal, fase bergerak menurut `frameCount`), skala amplitudo 0,12 px per satuan skrip [D; "kecil aja" per pemain, semula 0,3], dunia/sprite/gambar dirender ke bitmap layar lalu digelombangkan. Uji: `testSceneWaveDistortsAnimatesAndResets`, `testObjectLevelEffectVariants`, `EffectLabTests.testSceneEffectButtonsRunAndReset` (tombol HAZE dan PUSING). Bagian "gaung" pada catatan sebelumnya digantikan oleh ini.


### Posisi vertikal sprite besar "_L" saat adegan voli (laporan video iPad "posisi terlalu bawah, ketutupan jendela teks") — tanpa perubahan kode [V data/kode, ? tangkapan asli]

Adegan: `act_d` (rute Miyako) panggilan #51039–#51093: `showSprite(50, Miyako 8304)`, `showSprite(30, Chris 10918)`, `0x127(50, 50, −1600, 0, 0, 0)`, `0x127(30, 50, −1600, 0, 0, 0)`, pesan, lalu `0x122(−1, 0, 20, 0)`.
- **Gerak [V]:** dasar layer 50 = x 800, layer 30 = x 1200 (`standpos`, keduanya di luar layar kanan); offset `−1600` selama `50·3/5 = 30` frame → kedua sprite menyapu layar dari kanan ke kiri lalu keluar (Miyako 800 → −800, Chris 1200 → −400). Jejak realtime player cocok dengan video (offset −213, −533, −853, −1173, −1493, −1600 pada frame 0/6/12/18/24/30).
- **Tinggi [V]:** seluruh 87 baris `standpos` punya y = 600 (nilai y berbeda: hanya 600). Sel badan sprite `_L` (S03_MIYA_…_L / S05_CHRI_…_L): `dest` T −545…−562, B +10 → tinggi 555–572 px, kepala mulai y ≈ 55–70; sprite `_N` (7758): T −481, B +10. Dasar sama (+10), jadi `_L` hanya lebih tinggi, bukan digeser. Posisi y sprite `_N` dikalibrasi terhadap `ref_3` (MSE sprite 111, geseran terbaik (0,0)) [K]; **tidak ada tangkapan asli untuk sprite `_L`** [?].
- **Urutan gambar [V kode]:** kunci gambar jendela pesan `CMessageWindow_ctor` (0x468730) = `0x19263` (103011); kunci `CStand` = `(999 − penghitung)·100 + 0x3ea + layer` = 100902 + layer (penghitung 0) ≤ 100988. Jendela selalu di depan sprite; bagian bawah sprite ketutup jendela memang perilaku exe.
- **Jendela [V]:** tepi atas jendela ≈ y 430; wajah di jendela sudut kiri-atas (−5, 382). Tulisan nama di dada baju renang ("京", "クリス") berada di y ≈ 350–380, tepat di atas jendela — tampak disengaja oleh pembuat aset.
- Probe baru (uji, bukan perilaku): `CINTAIAKUREADER_PROBE_PICK` (pilih menu), `CINTAIAKUREADER_PROBE_SHOTS` (PNG per 3 frame), `CINTAIAKUREADER_PROBE_SPRGEOM="id,id"` (geometri sel .spm), dan keluaran y/flag seluruh `standpos`.

### Tukar layer menggantikan gerak `0x127` yang berjalan (adegan voli, sprite sesudah Chris+Miyako; laporan video iPad "sprite setelahnya terlalu bawah, ketutupan jendela") [V kode exe + jejak]

Koreksi atas catatan sebelumnya: yang dilaporkan bukan Chris/Miyako, melainkan sprite sesudahnya (Azumi layer 30, Koyuki layer 29; keduanya layer berflag di luar layar = hanya untuk wajah di jendela pesan). Skrip (`act_d`, "Kh, what's got their panties in a twist?"): `showSprite(30, Azumi, 4)`, `showSprite(29, Koyuki, 0)`, `0x127(29|30, 50, 0, 400)`, `0x123(30, 0, 20, 0)`, `0x123(29, 1, 20, 0)`, pesan.
- **Exe:** `FUN_00422f50` (dipakai `0x127`) menyimpan (x, y) ke objek (`+0x698/+0x69c`) SEKETIKA; `FUN_00422310` (dipakai `0x123` untuk tiap objek yang digerakkan) memanggil `FUN_00476340` = penghitung baru dari posisi SEKARANG ke `standpos[layer baru] + offset tersimpan` selama waktu tukar, jadi gerak `0x127` yang masih jalan **digantikan**. Objek `a` juga dikosongkan antreannya (`CActionObject_FlushQueue`).
- **Hasil di exe:** Azumi (1200, 750 saat masuk dari bawah) → (−400, 1000) dalam `20·3/5 = 12` frame, alfa 0 → 1 pada 12 frame yang sama; Koyuki dari posisi berjalannya → (1200, 1000). Keduanya berakhir di y 1000 (badan di bawah tepi layar/jendela), hanya kepala sekejap melintas di tepi atas jendela dengan alfa rendah.
- **Player lama:** tween offset `0x127` (30 frame, 0 → 400) berjalan BERSAMAAN dengan luncuran tukar (12 frame): sprite melintas di y ≈ 750–760 (kepala utuh terlihat di atas jendela) lalu terus turun pelan di luar layar. Kini `0x123` mengganti tween offset (`spriteX/Y`) objek yang digerakkan: offset ← nilai akhir tersimpan, luncuran dimulai dari posisi fisik sekarang ke dasar baru + offset akhir (objek `b`: hanya tween yang sudah mulai; antrean `b` tidak dibuang seperti di exe).
- Uji: `ExeLayoutFixTests.testSwapReplacesRunningMoveWithStoredOffset` (gagal bila perbaikan dimatikan: y akhir 759,5 bukan ≥ 950). Uji lama `testRunningSpriteTweensFollowTheSwappedSprite` diubah (hasil akhir sama: offset 800 ikut Yukie; kini lewat luncuran tukar, bukan tween lama yang berpindah kunci).
- Belum bisa dibuktikan [?]: bentuk kilatan di game asli (tak ada tangkapan); alfa kepala saat melintas bergantung pada fade-in 12 frame [D].

## Majikoi S (NeXAS 2012, folder `~/Majikoi S`) — audit awal, 2026-10-24 [V data, ? exe]

Bahan: `Script.pac` S (264 `.bin`, nama `a1_0607_0.bin` dst.) dan patch Inggris (`Update2/3/4.pac`, sudah ditumpuk oleh `CintaiAkuReaderLibrary`).
- **Arsip:** semua `.pac` terbaca (Bgm, Config, Effect, Face, Script, Se, Stand, System, Thumbnail, Visual, Voice; Voice 33.904 entri, Stand 7.005).
- **Tata letak skrip (dua seksi):** `u32 c1` + c1 pasang `(opcode, operand)` = **seksi awal** (inisialisasi variabel global, mis. `a1_0607_0` c1 = 4563); lalu seksi kode utama berformat klasik Majikoi 1 (`u32 c2` + c2 pasang, `a1_0607_0` c2 = 280.720); lalu `u32 stringCount` + string CP932, `u32 nameCount` + nama (297 nama: `SC`, `SC[1]`…, `WEEK[0]`…, `MX`, `MY`…), **satu tabel nama kecil** (`u32 n`, n string; mis. `NAME`, kadang plus teks seperti `str : bank(0) blockNo.2156`), `u32 entryCount` + record 68 byte. Pada Majikoi 1 kata terakhir kode selalu 0 dan opcode pertama 0; di S bebas (mis. operand terakhir 0xe9c4, opcode pertama 27 = ENTRY).
- **Blok sesudah tabel entri:** sebagian skrip (41/264, mis. `a1_0608_2`) masih punya ±155.207 byte sesudah tabel entri; di ujungnya string seperti `sx @関数変数` (kemungkinan badan fungsi skrip/variabel lokal) — disimpan mentah di `ScriptFile.trailer`, arti belum diketahui [?]. `__global.bin` (16 byte) belum terbaca.
- **Hasil `ScriptFile`:** 263/264 skrip terbaca (`MajikoiSLayoutTests`; Majikoi 1 tidak berubah, `preludeSlotCount == 0`). 368.495 panggilan, 145 id fungsi.
- **Id fungsi diberi nomor ulang [V]:** hanya 43 id sama dengan Majikoi 1; 102 id hanya ada di S dan 102 hanya di Majikoi 1. Contoh dari pola argumen: `0x5d` (4 argumen, a2/a3 string polos/bersuara, 58.325 panggilan) tampak sebagai pesan (Majikoi 1: `0x159`), `0xe2` (9 argumen) mirip `showSprite` (`0x120`), `0xfc` (6 argumen, a3 ≈ 101) mirip pergerakan/fade. Pemetaan lengkap belum ada [?]; butuh exe yang sudah di-unpack (exe S dikemas: `.text` entropi 7,98, raw 1,35 MB vs virtual 5,5 MB; Ghidra hanya melihat stub) atau inferensi dari data.

### Majikoi S — id fungsi, hasil baca awal dispatcher (`FUN_00570b70`, dump `process_3528/400000.dll`) [sebagian V, sebagian D]

Dispatcher: `switch(id)` dengan tabel lompat 429 entri di 0x57bf4c; tiap case mengambil argumen sebanyak `argc` di skrip (cocok untuk semua id yang dipakai skrip, [V]). **Id yang sama dengan Majikoi 1 belum tentu berarti sama** (mis. `0xe2`: Majikoi 1 = `fadeIn` 3 argumen, S = 9 argumen; jangan menyalin tabel Majikoi 1).
Model S berbeda: selain layer sprite berdiri (id 28–60 seperti `standpos`), ada **objek bernomor** (100, 101, …) yang dibuat `0x11c(id, "M", …)` lalu diatur lewat setter terpisah (`0x129`, `0x13e`, `0x12d`, `0x132`, `0x12f`).

| id S | argc | panggilan | dugaan | dasar |
|---|---|---|---|---|
| `0x5d` | 4 | 58.325 | **pesan** (a2 nama, a3 teks; `@vS082_A1_0001「…」` = suara) | pola argumen + handler menangani teks [K] |
| `0x5a` | 1 | 58.237 | pembuka/pengatur pesan, satu per pesan (a0 selalu 0) | berpasangan 1:1 dengan `0x5d` [D] |
| `0x5b` | 0 | 13.727 | penyegar/penunggu UI (memanggil beberapa metode UI) | handler [D] |
| `0x6d` | 5 | 8.179 | **setBackground** (a0 indeks latar ≤ 1706, `0`, `100,100,100`) | bentuk sama `0xae` Majikoi 1 [K] |
| `0xe9` | 6 | 11.519 | **gerak sprite berdiri** (layer, waktu, x, y, antre, tunggu) | pola `moveSprite` Majikoi 1 (+800 keluar layar) [K] |
| `0xe2` | 9 | 24.120 | **tampil sprite berdiri** (layer, …, arah, fade, tunggu, 0, 0…) | handler memakai fade `(a&0xffff)·3/5·(0x20−s)/16`, skala `(x<<8)/100`, jaga layer [K]; sumber gambar sprite belum jelas [?] |
| `0x128` | 2 | 11.239 | **hapus objek** (id, dengan-efek; id < 0 = semua) | handler memanggil destruktor objek [K] |
| `0x129` | 6 | 8.755 | **gerak objek bernomor** (id, waktu, x, y, antre, tunggu; set `DAT_007dd410/42c`, tunggu 0x80000) | handler [K] |
| `0xfc`, `0x13e` | 6 | 25.535 / 4.627 | tween pada objek: (id, waktu, mode, nilai%, antre, tunggu); mode memilih bendera dari tabel {0,0x10,0x20,0x80,0x100,0x200,0x100000}; nilai disimpan `(v<<8)/100` | handler `0xfc` [K]; apakah alfa/kecerahan [?] |
| `0x11c` | 9 | 5.669 | **buat objek bernomor** (id, nama "M", x, y, …) | handler [K]; arti "M" [?] |
| `0x7f`/`0xa5`/`0x9b`/`0x8d` | 2/3/4/12 | ±9.7 rb | rangkaian per adegan (transformasi/kamera berpusat 400×300, skala 100%) | handler `0x7f` memanggil objek dengan pusat W/2,H/2 [D] |

Sisa id (mayoritas jarang) belum dibaca. Pembaca Ghidra: `FUN_00570b70` case → handler (alamat tersimpan di `scratchpad/sdispatch.pkl`).

#### Majikoi S — tambahan identifikasi (audio, penghapusan) dan temuan model gambar [sebagian V]

| id S | argc | dugaan | dasar |
|---|---|---|---|
| `0x17e` | 7 | **playBGM** (indeks BGM = a0, baris tabel 0x40 byte; mis. `(12, 100, 0, 0, 0, 100, 0)`) | handler memeriksa `bgm table[a0*0x40+0x38]`, menyimpan parameter, memanggil pemutar [K] |
| `0x180` | 2 | **stopBGM** (a0 = waktu fade?) | handler menghentikan objek BGM `DAT_0083d470` [K] |
| `0x17f`, `0x183` | 2 | pengatur BGM lain (volume/kanal, a1 = 999 = tak terbatas?) | hanya pola [D] |
| `0x18b` | 8 | **playSE** (kanal, nama "SE_263", …, 100, 1) | handler membuat objek suara 0x548 byte dari nama string [K] |
| `0x18c`, `0x18d`, `0x18e` | 3 | pengatur kanal SE sebelum `0x18b` (mis. volume `0x18d(0,0,50)`) | pola [D] |
| `0xe8` | 2 | **hapus sprite berdiri** (layer, dengan-efek) | handler menghancurkan objek di daftar layer berdiri `DAT_0083d4ec` [K] |
| `0x128` | 2 | hapus objek bernomor | `DAT_0083d4fc` [K] |

**Temuan model gambar (penting untuk port):** latar dan sprite di S dibuat **dengan nama berkas**, bukan indeks tabel: `0x11c(0, "BG_107_04_1", 0, 0, 4, 0, 0, 0, 0)` membuat objek latar bernama, `0x3("BG_107_04_1", 100, 0, 1)` memuatnya; `0xe2(layer, 0, arah, fade, tunggu, …)` tidak membawa id sprite (parameter id sprite diisi 0 oleh pembungkus `FUN_00549b80` → `FUN_00549680`; baris tabel berdiri diindeks `param * 0x5c` di `DAT_0083bd88`). Dari mana `0xe2` mengetahui sprite mana yang ditampilkan belum terjawab [?]. Pesan `0x5d` S tidak memuat nama pembicara/id wajah (a2 = 0x80000000 pada 91% panggilan); kode suara berbentuk `@vS0XX_X0_0000` (nama berkas suara), bukan `@vD00030176`.

#### Majikoi S — interpreter VM (`FUN_004e5920`, tabel lompat 67 entri di 0x4e66c8) [V dari decompile]

`switch(opcode)` dengan opcode 0–66; instruksi = pasangan 8 byte `(opcode, operand)` seperti Majikoi 1. **Opcode 0–59 bermakna sama** dengan tabel Majikoi 1 (§11.4): 0 LOAD, 4 PUSHREG, 5 PUSHARG, 6 POPREG, 7 CALL (operand = `argc<<16 | func`), 8 LOADVAR, 9–13 aritmetika, 14 STOREVAR, 15–26 logika/perbandingan (0x19/0x1a dengan operand ≠ 0 = banding string), 28 END (hanya bila `[+0x18c] ≠ 0`), 29 STMT, 34/35 var++/var−−, 43 LNOT, 44 SETLINE, 45/46 geser, 47–56 penugasan majemuk. **Tambahan di S:**
- `0x3f` (63) **JMP**: `pc = operand` (lalu `pc += 1` di akhir loop) — operand = indeks instruksi absolut;
- `0x40` (64) **JZ**: lompat bila A == 0; `0x41` (65) **JNZ**: lompat bila A ≠ 0 (kasus 0x40 jatuh ke 0x41);
- `0x3d` (61) dan `0x42` (66): operasi string pada register (`reg[operand] = …`), arti persisnya belum dirinci [?];
- `0x3e` (62): akhir fungsi skrip (kembalikan nilai bila operand ≠ 0 lalu pulihkan frame; `FUN_004e5830`);
- `CALL` dengan `func & 0x8000` = **panggilan fungsi skrip buatan penulis** (argumen disalin ke variabel lokal, badan fungsi dari blok `trailer`; `FUN_004e5710`), bukan fungsi bawaan.
Distribusi di `a1_0607_0`: opcode 63×8.418, 64×3.332, 65×4.520, 66×281, 61×5 — skrip S memuat logika sungguhan (loop/percabangan), tidak hanya deretan pemanggilan. Opcode 27 (ENTRY) hanya 2× dan 28 tidak muncul: akhir entri ditandai lain (belum dirinci [?]).

#### Majikoi S — hasil menjalankan skrip tanpa tampilan (host kosong), 2026-10-24 [V]

`ScriptVM` kini mengenali opcode 61–66 (`JMPA`/`JZA`/`JNZA` = lompat absolut, lanjut di operand + 1; `RET` = akhir; 61/66 = operasi string, di sini identitas). Uji `MajikoiSLayoutTests.testMajikoiSEntriesRunWithoutVMFaults`: **1.042 entri di 263 skrip dijalankan; 1.030 sampai akhir, 12 berhenti di batas langkah (menunggu hasil host), 0 kegagalan VM** (lompatan tak terselesaikan, tumpukan kurang, pc keluar jangkauan). Panggilan fungsi buatan penulis (`func & 0x8000`, 51 dari 368.495) diteruskan ke host sebagai id ≥ 0x8000; badan fungsinya belum dijalankan [?].
Urutan panggilan nyata `b1_1122_2.bin` entri 0 (probe `CINTAIAKUREADER_PROBE_SCALLS`) memecahkan teka-teki sprite:
- `0xe2(33, 1183, 0, 25, 1, 0, 100, 100, 100)` = **tampil sprite**: `(layer, idSprite, arah, fade, tunggu, 0, 100, 100, 100)` — bentuk sama persis dengan `0x120` Majikoi 1. Id sprite 1183 dipakai lagi sebagai a1 pesan berikutnya (`0x5d(0, 1183, 0x80000000, teks)` = wajah di jendela pesan; `-1` = tanpa wajah), sama seperti `0x159`. Ringkasan lama "a1 = 0" berasal dari histogram yang hanya melihat konstanta.
- Tiap pesan didahului pembantu string `0x1ab(teks, "@v")`, `0x1aa(teks, 3, 3)`, `0x1ab(nama, "@")`, `0x1a9(nama, 0, 1)` (menyaring kode suara `@v…` dan nama pembicara dari string; nama pembicara **tidak** diteruskan sebagai argumen `0x5d`, argumen a2 = 0x80000000) [D].
- `0x11c(id, "teks", x, y, 4, 0, 100, 100, 100)` membuat **objek teks** (bukan latar); `0x129(id, 0, 400, 300, 0, 0)` memindahkannya ke tengah layar; `0xa5(50, 14, 0)` dan `0x5a(0)` menyiapkan jendela/pesan [D].
- `0x6d(1, 0, 100, 100, 100)` = latar (indeks `visual.dat`), `0x17f(100, 0)` / `0x17e(43, 100, 100, 0, 0, 100, 0)` = BGM (hentikan / putar indeks 43), `0xe8(-1, 0)` / `0x128(-1, 0)` = hapus semua sprite / objek.

#### Majikoi S — adegan pertama berjalan di PlayerEngine (profil S), 2026-10-24 [V uji]

- `GameAssets(folder:)` membuka folder S apa adanya (tabel `stand.dat` 22.311 baris, `visual.dat` 2.243, `standpos.dat` 51); bila `Update2.pac` ada, urutan tumpukan patch = `Update4, Update3, Update2` (teks Inggris datang dari `Update3.pac`). `PlayerEngine.profile = .majikoiS` bila `__global.bin` ada.
- `PlayerEngine+MajikoiS.swift`: lapisan penerjemah id S → perilaku engine. Dipetakan: `0x5d` → pesan (`0x159`), `0x6d` → latar (`0xae`), `0xe2` → tampil sprite (`0x120`), `0xe9` → gerak sprite (`0x127`), `0xe8` → hapus sprite (`0x122`), `0x17e` → putar BGM, `0x180` → hentikan BGM, `0x18b` → efek suara. Fungsi lain belum dipahami = tanpa efek, nilai kembali 0.
- **Fungsi string S [V pada `0x1ab`, K lainnya]:** `0x1ab(s, t)` = indeks karakter `t` di `s` atau −1; `0x1ac(s)` = panjang; `0x1aa(s, pos, len)` = potongan; `0x1a9(s, pos, len)` = `s` tanpa potongan; `0x1a8(s, t, pos)` = sisip. Hasil string = handle ≥ 0x20000000 (`PlayerEngine.sStrings`); opcode 66 (`STR2INT`) mengubah string register jadi angka lewat `ScriptHost.stringValue`. Skrip S memakainya untuk mengurai `@vS0XX_X0_0000` dari teks (mis. `001` → id karakter) dan menyiapkan jendela/wajah.
- Hasil `b1_1122_2.bin` entri 0 (patch Inggris): 12 pesan pertama berjalan, suara terbaca (`S0XX_X0_0000`), sprite `1183` → `S001_1FA2AA_080_L.png` di layer 33 + wajah `F_S001_1FA2AA_080_N.png`, latar `BLACK.png` lalu `EV_001_07_00.png`, 0 aset hilang; render adegan tampil dengan jendela pesan biru dari aset S. Uji: `MajikoiSEngineProbeTests.testEnglishSceneRunsWithBackgroundSpriteAndVoice`.
- Belum: nama pembicara (S menyimpannya di variabel skrip, bukan argumen `0x5d`), menu judul/sistem S (`System.bin` S berbeda), pilihan, objek bernomor (`0x11c`, `0x129`, `0xfc`/`0x13e`), efek layar, fungsi buatan penulis (`func & 0x8000`), mode pertempuran.

#### Majikoi S — skrip tertimpa patch Inggris, penyapuan 187 peristiwa, fungsi lain [V uji, D arti]

- **89 skrip patch (`Update3.pac`) punya kolom jumlah-nama = 0x2029** (seharusnya 0x129 = 297); daftar nama di belakangnya utuh. `ScriptFile` kini (mode S, jumlah > 2048) membaca nama selama string berbentuk pengenal sampai ketemu tabel berikutnya; 263/263 skrip tumpukan patch terbaca (`MajikoiSLayoutTests.testPatchedScriptsParse`).
- **Penyapuan `event.dat` S** (187 baris = daftar peristiwa galeri; kolom 4 = skrip, 5 = entri): semua 187 peristiwa dijalankan di `PlayerEngine` sampai selesai/ke `System.bin` tanpa tersangkut — **32.316 pesan**. Pemanggil skrip: `0x3d(nama.bin, entri, 99999×8)` = `gotoScript`, `0x3f(entri, 99999×8)` = lompat entri di skrip yang sama [D].
- **Fungsi S yang terpanggil tetapi belum dipetakan** (urut frekuensi pada 187 peristiwa): `0x58` (menu/pilihan: membuat objek 0x1b8 byte dan menunggu `0x10000`; skrip menanyainya terus-menerus), `0x5a` (satu per pesan), `0x128`/`0x5b`/`0x129`/`0x11c`/`0x13e`/`0xa5`/`0x167`/`0x168`/`0x12d`/`0x17f`/`0x115`/`0x116`/`0x7f`/`0xe5`/`0xe4`/`0x18c`/`0xf3`/`0x11d`/`0x127`/`0xfe`/`0xb5`/`0xfc`/`0xb4`/`0x4b`/`0x55`/`0xb1`. Tabel `System.bin` S dipakai lewat `table-id` (entri dicari dengan id tabel entri, bukan operand ENTRY mentah).
- Dokumentasi tambahan: `0x169(id)` = apakah objek bernomor `id` ada (`FUN_0040ffb0`, predikat).

#### Majikoi S — model objek gambar, string, dan pembandingan dengan video asli (24 Okt 2026) [V banding video]

Video rekaman game asli (Windows, 800×600 di sudut (274, 304) pada 1920×1080) memperlihatkan menu judul, Config, Load, tutorial (`x2_0001_0.bin`) dan layar "FUTURE SELECTION". Dibandingkan kerangka demi kerangka dengan keluaran `PlayerEngine`: latar kelas, sprite Iyo/Kosugi, jendela pesan biru + wajah, pohon masa depan 800×600, panah — **cocok**.
- **`ADD` operand 1 = penjumlahan string** (`FUN_004e5920` case 9): `LOAD 2; PUSHREG; LOAD 3; POPREG; ADD 1` = `pool[2] + pool[3]` = `"BG_023_00_1" + ".png"`. Dulu dibaca sebagai penjumlahan bilangan (2 + 3 = 5 → string `"@v"`), sehingga semua latar bernama hilang. `EQ`/`NE` operand ≠ 0 = banding string. Hasil string = handle dinamis (`ScriptInterpreter.newString`, ≥ 0x20000000); `STR2INT` (op 66) mengurai angkanya.
- **Objek gambar bernomor:** `0x11c(id, nama berkas | indeks visual.dat, x, y, jenis, 0, 100, 100, 100)` membuat gambar di (x, y) = sudut kiri-atas (jenis 4 = di bawah sprite/latar, 5/1 = di atasnya); `0x127(id, nama, x, y, ?)` mengganti gambarnya; `0x128(id | −1, efek)` menghapus; `0x129(id, waktu | mode, x, y, antre, tunggu)` memindahkan ke (x, y) sudut kiri-atas, kata atas waktu = mode (0x10000 percepat, 0x20000 perlambat; frame = `(waktu & 0xffff)·3/5`, contoh `0x129(110, 131122, 230, 180)` = 30 frame perlambat); `0x13e(id, waktu | mode, jenis, alfa%, antre, tunggu)` = tween alfa; `0x12d(id, waktu | mode, skala% x, skala% y, …)` = skala (pivot tengah); `0x167(id)`/`0x168(id)` = lebar/tinggi gambar (skrip memusatkan latar: `0x129(id, 0, (800 − lebar)/2, (600 − tinggi)/2)`). Objek teks (argumen bukan berkas) belum digambar.
- Peluncur S memuat data pemain sendiri; **tanggal lahir:** game S meminta tanggal lahir pemain pada awal (mode ulang tahun: suara aktivasi/system voice berbeda di tiap hari dalam setahun; terbaca dari `System.bin` "バースデイモード" dan teks tutorial) — belum ditiru [laporan pemain 24 Okt].
- Menu asli S (video): judul (Start / Load / Config / Tutorial / Extras / Exit di atas ilustrasi), Config bertab SYSTEM / MESSAGE / SOUND / KEY CONFIG (bagian Display, Program, Message Box, Colors, Voice, Gamepad, Shortcut keys, Functions…), Load/Save 100+ slot (rentang 1~ 25~ 50~ 75~ AUTO, tombol MOVE/DELETE/RENAME, TITLE/EXIT/BACK), backlog biru, bar kontrol bawah dengan SAVE/LOAD/CONFIG.

- **Nama pembicara S [V banding video]:** nama dikirim sebagai string "鍵@Alias" (mis. `燕@Girl`, `久信@Pops`, `ゲイル@Champion`): skrip memanggil `0x1ab(nama, "@")` (indeks `@`) lalu `0x1a9(nama, 0, indeks + 1)` (hapus awalan sampai `@`); yang tampil di jendela = hasilnya ("Girl", "Pops", "Champion"). Nama tanpa `@` ("Tsubame") tampil apa adanya. Kartu judul "2009年 5月" / "京都来所" diputar sebagai objek film NeXAS `0x127(100, "2009年5月.nmv", 0, 0, 17409)` (format `.nmv`: docs/asset-formats.md §8; film mulai transparan, skrip menyalakannya dengan `0x13e(100, 0, 3, 100)` dan menunggu `0x5(830, 0)`) dan panorama latar besar `BG_xxx_Z` lewat `0x129` bertahap (mis. dari (−400, −300) ke (−200, 0)).

- **Menu pilihan S [V banding video tutorial]:** `0x56(indeks, teks, 0)` menambah pilihan (= `0xa8`), `0x57(batal, bawaan, simpan-otomatis, batas-waktu)` menampilkan menu dan menunggu (= `0xa9`; hasil di register A), hasilnya dipakai skrip untuk bercabang. Contoh `x2_0001_0.bin` entri 99: "<opsi A>" / "<opsi B>" (video: dua batang biru-kaca di atas sprite, lebar 300, jarak 50, dengan notifikasi "オートセーブしました" di kiri bawah). Tombol = `selectmenu.png` 55×50 (tutup 10 + kolom tengah diregangkan + tutup 10; tiga baris bawah = bayangan), label rata kiri 16 px, teks kuning-hijau bertepi gelap. Tata letak sama dengan `0xa9` Majikoi 1 (tengah x = 400, y = 260 / 180 bila jendela terbuka).
- **Bendera global S:** `0x54(id, ?, nilai)` / `0x55(id)` = tulis/baca bendera (tabel 0x54 di `flags.json`): tutorial memakai id 177–179 untuk menyapa pemain yang berulang ("<kalimat>"); menu judul memilih entri tutorial menurut jumlah kunjungan.
- **Kamera S (laporan pemain):** adegan S memakai banyak gerak kamera (zoom, miring/tilt, geser); fungsi kandidat: rangkaian `0x7f` / `0xa5` / `0x9b` / `0x8d` (12 argumen berisi pusat 400 × 300 dan skala 100, 9.700 panggilan, tampak sebagai pengaturan awal per adegan) dan setter berpasangan `0x87–0x93`, `0x95–0x9a`, `0xaa–0xad`, `0xb1/0xb2` untuk kategori objek 50 dan 100; panorama latar `BG_xxx_Z` lewat `0x129`. Belum dipetakan [?]; sistem `ViewFX` (zoom/geser/rotasi/gelombang) game pertama bisa dipakai ulang.

#### Majikoi S — kamera (zoom, tilt) dan fungsi sprite berdiri 0xe4–0xfe [V pola panggilan duel prolog, K lainnya]

Urutan panggilan nyata duel prolog (`A1_0500_0.bin`, "<kalimat>…"): latar objek 0 `BG_241_00_1_Z.png` (1600×1200) dipusatkan lewat `0x167/0x168` + `0x129`; lalu `0x129(0, 25, −400, −350, antre)` (geser 50 px), **`0x12d(0, 0x20019, 175, 175, antre)`** (zoom 175 %, perlambat) dan **`0x12f(0, 25, −15, …)`** (miring −15°) pada latar; sprite berdiri: `0xe6(50, id, 0, 100, 100, 100)` (ganti sprite), `0xe9(50, waktu, x, y)` (gerak), **`0xeb(50, waktu, 150|300, 150|300)`** (zoom sprite), **`0xed(50, 0, −15, …)`** (putar), `0xfc(50, 25, 3, nilai%)` (alfa), `0xfe(50, 0)` (belum diketahui), `0xf3(layer, 50, 1, 10, 0, 0, 0)` / `0x135(…)` (dugaan getar), `0xe4(layer | −1, arah, waktu, tunggu)` (hapus dengan arah), `0xe5(a, b, waktu | mode, tunggu)` (tukar layer), `0xb1(waktu, tingkat%, tunggu)` (pudar ke hitam), `0x127(101, "集中線左上1.nmv", …)` (garis kecepatan film `.nmv`). Pemetaan di `PlayerEngine+MajikoiS.swift`: `0xfc → 0x13a`, `0xed → 0x12b`, `0xe4 → 0x122`, `0xe5 → 0x123`, `0xe6 → 0x120` (fade 0), `0xeb` = tween skala sprite baru (`TweenTarget.spriteScale`), `0x12f` = tween roll objek gambar, `0xb1` = objek hitam penuh (id 9000). Uji: `testFightSceneCameraZoomAndTilt`.
- Sinema "A1_01.mpg" (`0x3("A1_01.mpg", 100, 0, 1)` + `0x4c/0x4d`) = video penuh (close-up penutup mata Guile di video asli), bukan gerak kamera; layar dengan pita hitam atas-bawah (adegan jalan Yamato/Miyako) = belum dipetakan [?].

**S: `0x5(waktu, ?)` = tunggu [D]** — waktu dalam satuan 10 ms (`0x5(830, 0)` menahan kartu judul 8,33 s = panjang `2009年5月.nmv`); 444 panggilan, a1 ∈ {0, 1} belum diketahui. Dipetakan lewat `beginWait` (frame = `gameFrames(a0)`); instan pada mode tes/lewati. `0xb1` (pemudar hitam, objek 9000) digambar di bawah objek film.

### Majikoi S: `system.bin` menjalankan judul dan menu — [V jalan] (24 Okt 2026)
`system.bin` (Script.pac, 24 entri, 925 panggilan) adalah skrip judul/menu ASLI S; ia menggambar layar lewat objek (`0x11c`) dan dijalankan apa adanya. Entri 0: `0x0("System.dat")`, `0x1f(0, "EventGroup.dat")` (muat tabel, diabaikan) → logo (`logo.png`, lalu gambar acak `Attention_S0…`) → bila variabel global 8 = 0 → **input tanggal lahir** (`BirthDay_*.png`, entri 0x13; 決定 → dialog `CheckWindow_yes/no`) → menyimpan `0x4c(8, 127, 1)` → **layar judul** (`base0.png` + `TitleMenu_0…5` pada 100/430, 460/430, … + `enquete.png`).
Fungsi baru terpetakan (`PlayerEngine+MajikoiS.swift`):
| id | arti | dasar |
|---|---|---|
| `0x4c(indeks, nilai, simpan)` / `0x4d(indeks)` | variabel global (`DAT_0083a5e0[]`); `simpan ≠ 0` → `flags.json` tabel 0x4d | exe `FUN_0057cbb0/0057cb20` |
| `0x4a(indeks, nilai)` / `0x4b(indeks)` | variabel pengguna (proses saja) | `FUN_0057cc40/0057cbd0` |
| `0x9(t, b, h, j, m, d)` | waktu setempat → variabel pengguna (indeks = argumen) | `GetLocalTime` di `FUN_00569d80` |
| `0x4(n)` | `rand() % n` | `FUN_00569b20` |
| `0x58(teks, waktu, batal, …)` | menu objek = `0xab` Majikoi 1: klik objek `0x146` → A = id; klik kanan → A = `batal`; `waktu` (×10 ms) habis → A = −1 (skrip memanggil lagi: loop diam) | `FUN_005901c0` (`DAT_00829624 = 0x10000`) |
| `0x146(id, ?, klik, aktif, ?)` | objek bisa diklik (seperti `0x6c`) | pola skrip |
| `0x7f(waktu, mode)` / `0x5(waktu, ?)` | tunggu (mode 0 = tunggu selesai) | `FUN_0050f100` (`DAT_00829624 = 0x80`) |
| `0x41` / `0x40` / `0x42` / `0x3f` / `0x3d` | panggil entri / panggil skrip lain / kembali / lompat entri / lompat skrip | = `0x16e/0x16d/0x16f/0x16c/0x16a` |
| `0x13`, `0x14`, `0x2(1)`, `0x22(url,…)` | layar Muat, layar Konfigurasi, keluar, buka URL (diabaikan) | perilaku saat tombol judul diklik [D] |
Perubahan VM: variabel string (operand ≥ 0x80000000: `STOREVAR`, `VAR+=`, `LOAD` + `PUSHARG flag=1`) memegang nama berkas yang dirakit skrip; `STROP61 0/1` = bilangan→string desimal (A/B) — dulu identitas.
Alur terverifikasi dengan `testSystemScriptShowsBirthdayThenTitleThenStarts` dan `testTitleButtonsOpenScreensTutorialAndQuit`: Start → `A1_0500_0.bin` (judul "2009年 5月"), Tutorial → `X2_0001_0.bin`, Load/Config → layar sistem, Exit → keluar. Belum: tombol "Extras" (submenu `TitleMenu_6…15` → mode CG/Musik/Kenangan/Event/掛け合い/Film/Ulang Tahun/Staf/Prelude lewat `eventmode.bin`/`replaymode.bin` dan layar asli), tampilan Muat/Simpan/Config gaya S (`savemenu.png`, `configmenu01–04.png`), tombol survei.

### Majikoi S: antarmuka `Interface.spm`, `button.dat`, Config — [V jalan] (24 Okt 2026)
- **`Interface.spm` S** punya 437 gerakan (Majikoi 1: 250) dengan nama Jepang yang sama; 243 gerakan Majikoi 1 cocok persis menurut NAMA (+ 10 manual: jendela pesan 0→0, 1→2, nama 3→5, teks backlog 19–24→35–40, tanpa-data 67→81). Seluruh kode UI tetap memakai penomoran Majikoi 1; `InterfaceMapS` (dibangkitkan dari dua dump `.spm`) menerjemahkan gerakan→gerakan dan bagian→bagian. Bug lama: nomor 95/96 Majikoi 1 (kursor) = bagian "タイトルバー（キャラモード）" di S → penunjuk bertuliskan "Skit Mode".
- **`button.dat` S** (465 baris, skema sama): id gerakan dinormalkan ke Majikoi 1 saat dimuat (tanpa padanan: S + 10000). Nomor baris bergeser: 25…35 → +10, 36…63 → +20 (disusun ulang ke penomoran Majikoi 1); baris Config S 88…308 dipetakan ke id Majikoi 1 yang setara fungsi (`ConfigMapS`: layar penuh 68–70, kursor 71–73, quicksave 74/75, tooltip 78/79, pesan info 80/81, judul BGM 82/83, kecepatan animasi 92–95, 10 konfirmasi 96–116, kecepatan pesan 120, skip 121/122, garis 125/126, kecepatan auto 130, skip 133, font 135–149, transparansi jendela 150, volume 152–156, tombol 161–175, fungsi klik 176–199, warna teks 200–243), sisanya menjadi `1000 + id S` (mis. warna latar menu, 12 konfirmasi, tampilan ikon, jeda tanda baca, 12 kelompok warna). `system.dat` S: kolom x bar kontrol 187 → 378 (= 195).
- **Tata letak pesan S [V templat-cocok klip]:** wajah (lebar 145–200 × tinggi 210) digambar pada ukuran asli di (0, 394), terpotong di tepi bawah; nama pembicara di x = 211. Bar kontrol: `ControlBar.png` + `ControlBarButton.png` (motion 46, tombol id 3–13 seperti Majikoi 1); bar simpan kanan: `SaveBar.png`.
- **Config S:** `ConfigMenu01–04.png` + kontrol dari `button.dat` (slider 228, centang 221, radio ON/OFF, kolom tombol c5 = 248, tombol contoh pesan c5 = 249); tab = 88–166 sistem, 167–210 + 261–308 pesan, 211–221 suara, 222–260 tombol. Uji: `testSConfigAndSaveMenusRender`.
- **Pesan S** `0x58` menunggu klik tanpa batas waktu bila ada objek yang bisa diklik (waktu habis → −1 menutup submenu Extras).
- **Slot boot S (`system.dat` kolom 57…68):** enam slot `System.bin` → entri 0 (boot), 1 (keluar), 2, 3, 4, 11 (kembali ke judul, dipakai akhir tutorial `0x3d("System.bin", 11)`). `0x2(skit)` = `0xa` Majikoi 1: 0 keluar langsung, ≠ 0 jalankan entri 1 (`0x4d(2)` = skit menyala → `0x40(<skrip skit>, …)` acak lalu `0x2(0)`). `0x3d("system.bin", …)` membersihkan adegan (pesan, sprite, objek). Font teks S = "ＭＳ ゴシック" (`system.dat` kolom 199). Uji: `testTutorialReturnsToCleanTitleAndExitPlaysSkit`.
- **Mode tambahan S (Extras) [V jalan]:** `0x15(mode, tab)` = layar mode: mode 1 CG, 2 musik, 4 kenangan (replay), 8 event, 0x10 karakter (skit; belum). Memakai galeri Majikoi 1 (`GalleryUI`) dengan tata letak S (`GalleryState.sStyle`): latar `visual_mode.png` (sudah gelap + bergaris, tanpa redup tambahan), bar mode `ExtraModeBar` di (372, 0) kanan-atas, bar suara di (482, 570) di SEMUA mode (tombol terakhirnya = BACK), kisi CG/Replay 5×4 mulai (10, 58) jarak 152,4 × 116, tanpa nomor. Replay/Event dijalankan lewat `ReplayMode.bin` / `EventMode.bin` (`system.dat` kolom 69 / 71): entri 0 menerima nomor butir lalu `0x3d(skrip, 0x100 + k)`; sesudah adegan selesai skrip memanggil `0x15` lagi sehingga kembali ke layar mode. Buka-kunci: CG/latar yang tampil (`0x11c` bernama → `visual.dat` lewat `visualIndex(forFile:)`) → tabel flag 0x162; musik lewat `0x17e`; event lewat `0x54(id, -1, 1)` → tabel 0x168. Uji: `testExtraModesOpenAndPlay`.
- **Font pesan S:** "ＭＳ ゴシック" (kolom 199): lebar tetap — setengah-lebar maju 11 px (= `cellHalf`), penuh 22 px, diwujudkan dengan kern per karakter; font pengganti di macOS = Osaka-Mono (`xScale` kini mencari glif "n" lewat karakter karena Osaka-Mono tak punya nama glif "n"). Baris "The game's goal … and live" = 550 px (klip: ≈ 560).

### Majikoi S: perbandingan prolog dengan klip (24 Okt 2026, malam) — [V klip]
- **`0xb1(waktu, tingkat%, tunggu)` = kecerahan layar: 100 = normal, 0 = hitam** (sebelumnya terbalik → latar hitam di pesan 1–4 prolog dan sesudah klip duel). Prolog: `0xb1(0, 0, 1)` mulai hitam → `0xb1(25, 100, 1)` muncul dengan kartu judul di atas jalan; `0xb1(25, 0, 1)` memadamkan sebelum klip `A1_01.mpg`.
- **`0x5a(gaya)` = buka jendela pesan (0 normal, 1 sederhana) = `0x157`; `0x5b()` = tutup jendela = `0x158`** (dipanggil sebelum ganti adegan; klip: jendela menghilang saat transisi).
- **`0xa5(waktu, nomor aturan, tanpa-tunggu)` = `CRuleFade` (`FUN_00537240`, `Rule%02d.fil` nomor + 1)**: dipanggil SESUDAH skrip menyusun adegan baru; layar lama = frame sebelumnya (`prevFrameScene`) yang ditutupi menurut peta aturan sementara adegan baru terbuka — klip t=478 (lubang hitam membesar saat "<kalimat>"). Uji `testRuleTransitionFromPreviousFrame`. Bendera bit 16–18 argumen aturan (balik arah dsb.) belum dipakai.
- **Klip duel `.mpg` terkonfirmasi dalam klip pemain** (t=393–402: layar penuh dengan pita hitam, tanpa jendela pesan) → `0x3("A1_NN.mpg")`.
- Belum dipetakan yang terlihat di 8 baris event pertama: `0x11d(id, "teks", 1, x, y, 1)` (objek teks, 387×), `0x115/0x116(layer)` (pembaca), `0xfe(layer, 0)`, `0x18c(a, b, 0)`, `0xf3(layer, waktu, jenis, a, b, …)` (getar?), `0xb4/0xb5` (efek layar), `0x125(…)`, `0x197()`, `0x7e(waktu, 0)`, `0x17f(100, 0)` (hentikan BGM?).
- **Audio S [D/V]:** `0x17d(lagu, fade, ?, volume, ?)` = putar BGM 5 argumen (judul; mencatat "sudah didengar", `FUN_00511980`); `0x17e` = putar BGM 7 argumen; `0x17f(fade, tunggu)` dan `0x180(fade, tunggu)` = hentikan BGM (dua id, dipanggil sebelum `0x17e`); `0x18b(kanal, "SE_xxx", …)` = SE berkanal; `0x18c(kanal | −1, fade, tunggu)` = hentikan SE.
- **Sprite S [D]:** `0x115(layer)` / `0x116(layer)` = offset x / y sprite sekarang (skrip membacanya lalu `0xe9(layer, waktu, x, y + 10)` untuk "lompat" kecil); `0xf3(layer, durasi, arah, amplitudo, periode, antre, tunggu)` = getar sprite (bentuk persis `0x131` Majikoi 1); `0xb4(waktu, 255, 255, 255, 1)` / `0xb4(waktu, 0, 0, 0, 0)` = kilat putih layar masuk / keluar (objek 9001); `0xc/0xd/0xe`, `0x7d/0x7e/0x79/0x7a`, `0xb2(0,0,0)`, `0x197` tanpa efek tampak.
- **Belum dipetakan (jumlah panggilan di 187 adegan):** `0xb5(waktu, bendera 1/8193/8208, a, b, tunggu)` 541× (efek layar/zoom?), `0x11d(id, teks, 1, x, y, 1)` 774× (objek teks), `0x125(layer, sprite, x, y, 5, 0, 100, 100, 100)` 324× (sprite panorama besar), `0xfe(layer, 0)` 288×, `0x53/0x52(id)` (bendera), `0x132/0x135` (rotasi/gerak objek), `0x4e/0x50`, `0x149`, `0x161/0x162(100)`, `0xbf`, fungsi pengguna `0x8001/0x8002` (badan di ekor skrip, format belum terbaca).


### Majikoi S: fungsi baru dipetakan (24 Okt 2026, sore) — [V kode exe, D = arti visual]
- **`0xb5(waktu, bendera, amplitudo, periode, tunggu)` = getar layar** (541× di korpus; `FUN_00510390` → `FUN_00520b20` menulis bendera/durasi/amplitudo; `FUN_0055a000` menghitung ofset per frame): waktu × 3/5 frame, bendera 1 = arah acak, 0x10 = vertikal, 0x20/0x40 = melingkar, 0x100…0x800 = satu arah; bit 0x1000/0x2000 memilih lapisan yang ikut bergetar (latar/sprite) [V]. Dipetakan ke `0xf5` Majikoi 1 (seluruh layar bergetar, bit 0x3000 dibuang) [D].
- **`0x132(id, waktu|mode, yaw°, pitch°, antre, tunggu)`** = putar objek gambar 3D (180° = cermin); **`0xfe(layer|−1, 0)`** = tunggu efek sprite; **`0x135`** = getar objek gambar (bentuk argumen `0x5b` Majikoi 1, waktu lebih dulu); **`0xb4(waktu, R, G, B, tunggu)`** = warna tambahan layar (kilat putih; objek 9001 aditif).
- **`0x149(id, 0)`** = tunggu efek objek (`DAT_00829624 = 0x80000`); **`0xbf(waktu, skala x%, skala y%, pusat x, pusat y, tunggu)`** = zoom latar (= `0xb0` Majikoi 1).
- **Tabel persisten tambahan:** `0x4e/0x4f`, `0x50/0x51`, `0x52/0x53` = setter `(indeks, nilai, simpan)` / pembaca `(indeks)` tiga tabel bilangan (`0x83a5f0`, `0x83a610`, `0x83a600`); disimpan di `flags.json` dengan kunci id penyetel.
- **`0xf0(waktu, layer, yaw°, pitch°, animasi, tunggu)`** = putar sprite 3D (`FUN_005481e0`); animasi = 0 → langsung. **`0x88` / `0x9f` / `0xa0`** = mulai/akhiri efek layar khusus (objek `0x1b8` byte); hanya jeda waktu yang dipertahankan, bentuk visual belum diterjemahkan [?].
- **Sisa belum dipetakan (200 baris event pertama):** `0x161/0x162(id)` (pembaca objek bernama, hasil dibuang skrip; 562×), pembuka/penutup adegan `0x1/0x37/0x38/0x68/0x69/0x6a/0xaf/0x190 (`0x1a4` BUKAN pembuka adegan: = putar suara bernama, lihat bagian suara intro)`, `0x8000/0x8001` (fungsi pengguna), `0xc2…0xc6` (efek latar jenis 0xf/0x10: rotasi/geser latar, `FUN_0051ee90`), `0xfb` (11 argumen, sprite), `0x138/0x136` (objek gambar), `0xaa/0xab/0xb3`.
- **Render:** sel sprite yang diputar secara afin murni (cermin yaw 180°, roll) digambar satu kali penuh (`SceneRenderer.drawRotatedCell`) — pecahan kuadran menimbulkan garis tipis pada sprite cermin yang bergerak (Majikoi 1).

### Majikoi S: perbandingan dengan rekaman Windows — tata letak teks, kamera, bar (24 Okt 2026, malam) — [V rekaman `2026-10-24 11-08-54.mov`]
- **Pesan:** jarak baris 34 (`@s0002`: 31), garis panduan x = 170…755 dan 7 px di bawah garis dasar, baris pertama baseline 489 (garis 496); teks mulai x = 171; baris lanjutan menjorok selebar 「 / 『 / （; nama pembicara terpusat di x ≈ 229,5. `@s0001/0002` = tingkat perkecil (sel 22 − N), BUKAN tinggi font 1–2 px. Baris dipenggal oleh `@n` skrip (tidak ada pembungkus otomatis): baris yang mencapai tepi kanan jendela memang begitu di game asli.
- **Warna teks:** `FontColor.dat` S punya 5 kolom (nama, teks, R, G, B); RGB di kolom 2…4 (dulu terbaca kolom 1…3 → teks merah muda). Grup 11 "主人公&ﾋﾛｲﾝ以外" = (14,14,14) → abu-putih netral. Tepi huruf S hampir hitam. Font asli "ＭＳ ゴシック" lebih tinggi (kapital 23 px vs 20 px Osaka-Mono pada sel yang sama) → tinggi font S × 1,15, lebar sel tetap 11/22.
- **Antrean gerak (`queue` = 1):** antrean hanya di antara jenis gerak yang sama pada objek yang sama (geser, skala, putar…), bukan semua tween objek; tween sumbu X/Y satu panggilan tidak saling menunggu. Akibatnya kamera miring + zoom + sprite naik terjadi serentak (±0,4 dtk di rekaman, dulu ±1,3 dtk berurutan).
- **Skala/putar sprite:** `0xeb` (skala) berpusat di TENGAH sel gambar utama sprite (sel yang berkas PNG-nya = png sprite, mis. wajah), bukan di jangkar kaki: kepala Guile (`0xeb(50,0,150,150)` + `0xe9(50,…,75,50)`) bergeser ±234 px dari dugaan lama. Putar (`0xed`) berpusat di jangkar. Offset `0xe9` = `standpos[layer] + (x, y)` terkonfirmasi dari exe (`FUN_0054c430`: `+0x28ec/0x28f0` ditambah baris tabel `+0x28e8`).
- **Film mentah (flag 0, 7 berkas `集中線*.nmv` + `驚き23.nmv`):** RGB tersimpan terbalik → garis konsentrasi PUTIH di rekaman (hitam di berkas). Dibalik saat dekode.
- **Bar kiri-bawah (`CInfoMessage`):** teks Jepang asli exe: `オートセーブしました` (autosave; muncul bersama menu pilihan `0x57` — termasuk pilihan pertama tutorial yang muncul sebelum klik apa pun), `N番にセーブしました` (simpan), `最初に戻りました` (kembali ke pilihan pertama). Pesan lain (`N番からロードしました` dll.) DUGAAN.
- **Bar kontrol bawah:** muncul bila pointer di 30 px dasar atau dikunci (tombol pertama merah = terkunci, biru = tidak); `showToolbar` tersimpan mati di `config.json` (sakelar hanya di panel debug) membuat bar kontrol "tak bisa diakses" → di S dipaksa menyala saat memuat konfigurasi.

### Majikoi S: asal tiap angka tata letak pesan (24 Okt 2026) — data game vs rekaman vs dugaan
| Nilai | Asal | Status |
|---|---|---|
| atas jendela 425, lebar 760 | `system.dat` S kolom 287 / 295 (dibaca lewat `assets.sysInt`) | [V data] |
| tepi kiri teks dan garis panduan 170 | `system.dat` S kolom 288 (garis di rekaman: x 170…755; tinta teks mulai 182 vs 183 di rekaman = selisih bearing font pengganti) | [V data] |
| jarak baris 34, garis 7 px di bawah baseline, baseline baris pertama 489 | diukur dari rekaman Windows: puncak garis panduan di y = 496 dan 530 (profil kecerahan kolom x 740–752), baseline huruf ±489; 34 = tinggi font 26 + jarak 8 (g1: 26 + 12) | [V rekaman]; pecahan 26 + 8 [D] |
| `@s0002`: sel 20, jarak 31, garis 493 / 524 / 555 / 586 | rekaman (4 baris, 482 px untuk 48 huruf → sel setengah 10,04; garis tepat 31 px) | [V rekaman]; `@s0001`, `@s0003` diinterpolasi [D] |
| indent gantung = lebar 「 | rekaman: baris lanjutan sejajar huruf pertama sesudah 「 (x 193) | [V rekaman] untuk 「; 『 dan （ [D] |
| nama pembicara terpusat di 229,5, baseline 458 | sembilan pembicara di rekaman (tepi kiri 180…223 sesuai lebar nama) | [V rekaman] ±3 px |
| tinggi huruf × 1,15 | kapital Windows ±23 px vs 20 px Osaka-Mono pada lebar sel yang sama | [V rekaman]; kompensasi font pengganti |
| tepi huruf hampir hitam | piksel tergelap di rekaman ≈ (2, 6, 9) | [V rekaman] |
| warna teks | `FontColor.dat` S, RGB di kolom 2…4 (grup 11 = 14,14,14) | [V data] |
| antrean `queue` per kelompok gerak | rekaman (serentak ±0,4 dtk) + kode exe (`FUN_00548ec0/00548af0`: tiap aksi punya penghitung sendiri) | [V] |
| skala sprite berpusat di tengah sel utama | cocok-kuadrat pergeseran kepala Guile: terukur (−11, +234) vs terprediksi (−16, +226) | [D-kuat] dari satu adegan |
| garis konsentrasi putih | rekaman (7 berkas flag 0; RGB tersimpan terbalik) | [V rekaman] |
| teks bar kiri-bawah | rekaman: `オートセーブしました`, `N番にセーブしました`, `最初に戻りました` | [V rekaman]; teks lain [D] |

### Majikoi S: fungsi sisa — hasil bongkar exe (25 Okt 2026) — [V kode exe, D/? = arti visual]
Konvensi argumen [V]: penanda waktu/kemudahan (`0x10000` = ease-in, `0x20000` = ease-out) ada di register EAX = `a0`; sisanya argumen tumpukan; frame = `(a0 & 0xffff) × 3 / 5` (kecuali `a0 == 1`); bendera tunggu = argumen char terakhir.
| fungsi | handler | arti | tunggu | di korpus |
|---|---|---|---|---|
| `0xb1(waktu, %, tunggu)` | `FUN_00510fa0` | mode layar 1 = `dest × nilai/256` (gelap), awal 256 | `a2 ≠ 0` → `0x80` | sudah dipakai (fade hitam, divalidasi klip) |
| `0xb2(waktu, %, tunggu)` | `FUN_00510c00` | mode layar 2 (`0x20`), awal 0 | `a2 ≠ 0` | selalu berpasangan komplementer dengan `0xb1` (`b1(100)`+`b2(0)` ↔ `b1(0)`+`b2(100)`); tidak ada bingkai putih di rekaman → tetap tanpa gambar |
| `0xb3(waktu, R, G, B, tunggu)` | `FUN_00510820` | mode layar 9 = kali `(R,G,B)/255` (awal 255); satu kanal mode `DAT_008295c4` dengan `0xb1/0xb2/0xb4` (yang terakhir menang) | `a4 ≠ 0` → `0x80` | 849×, selalu `R=G=B=0` lalu `0xb4(…0,0,0…)`; **diterapkan: hanya penantian `a0` frame bila `a4 ≠ 0`** |
| `0xb4(waktu, R, G, B, tunggu)` | `FUN_00510440` | mode 10 = tambah warna (sudah dipetakan) | `a4 ≠ 0` | — |
| `0xaa/0xab(waktu, …, tunggu)` | `FUN_0050db70` / `FUN_0050daf0` | snapshot adegan (`FUN_0051df00`/`FUN_0051e050`) + objek transisi 0x1b0 byte (`FUN_004e94d0`, mode 0/2; lama `a0 × 3/5` frame) | `a3 == 0` | 328×/307×, sebagian besar blok "reset" awal adegan (`0x7e,0xa0,0x96,0x98,0x9a,0xab,0xad,0x8f,0x91,0x93,0x88,0x8a`, semua `(10,0,…)`); transisi adegan nyata di rekaman = hitam–tahan–muncul (`0xb1`), **tanpa** cross-fade [V rekaman 247–261 s] |
| `0x88/0x9f/0xa0` | `FUN_0050eb90` / `0050e0b0` / `0050e040` | objek 0x1b8 byte (`FUN_00521a90` / `00521a20`, `FUN_004ebe70`) | `0x88`: `a6 == 0`; lain: `a1 == 0` | sudah: hanya penantian |
| `0xc2(waktu, sudut°, tunggu)` | `FUN_0050fee0` → `FUN_0051ee90` | putar layar (roll) ke sudut `a1` (`DAT_008295a4 = sudut×0x10000/360`), skala/geser 0 | `a2 ≠ 0` → `0x80`, jenis efek `0xf` | 45×; **bendera tunggu selalu 0** di korpus |
| `0xc3/0xc4/0xc5/0xc6` | `FUN_0050fe90/fe40/fdf0/fda0` | varian zoom/geser/gelombang efek layar yang sama (kanal `0x83e4d8/0x83e5c0/0x83e6a8` terkunci −0x18…0x1800) | `a4`/`a3`/`a3`/`a2 ≠ 0` | 14/13/8/5×; bendera tunggu selalu 0 |
| `0xfb(layer, waktu1, waktu2, a3, a4, mode, %, %x, %y, jenis, tunggu)` | `FUN_00546ab0` | efek sprite dengan mode gambar `{0,0x10,0x20,0x80,0x100,0x200,0x100000}[a5]` dan skala target (`a7`, `a8` %) — mirip "bayangan membesar" aditif (`a5 = 3` = 0x80 di semua 39 panggilan) | `a10 ≠ 0` → `0x200` | 39×, tunggu selalu 0 |
| `0x161/0x162(id)` | `FUN_00588400/005883c0` | pembaca objek bernama; hasil dibuang skrip | — | 562× |
| `0x8000/0x8001/0x8002` | — (fungsi pengguna) | badan di ekor skrip — **sudah terbaca dan dijalankan** (lihat "panel pengaturan cepat dan fungsi pengguna"); 0x8000 = layar Future Selection | tergantung isi | 36/1/14× |
Yang **belum diterapkan secara visual** (karena tak ada rujukan gambar di rekaman): `0xc2…0xc6` (roll/zoom/gelombang seluruh layar; kompositor `FUN_004f16f0`), `0xfb`, `0xb3` gelap-kali, `0x138/0x136`. Semuanya tidak pernah menunggu di korpus, jadi alur skrip tidak terpengaruh.

### Majikoi S: panel pengaturan cepat dan fungsi pengguna (25 Okt 2026) — [V exe + rekaman]
- **Panel pengaturan cepat** (`CQuickConfigPanel`, `FUN_00568160`; `QuickConfig.png` 220 × 280, gerakan `Interface.spm` 275 "クイック設定パネル"): terlihat di rekaman 97–110 s dan 144 s. Meluncur dari tepi kiri (x −220 → 0, ±3 bingkai pada 15 fps) ke (0, 320) begitu pointer masuk persegi panel; tombol/penggeser = baris `button.dat` S 46…55 relatif ke pojok panel (pusat gambar): mode layar 46–48 (y 40), mode skip 49/50 (y 80), kecepatan pesan 51 (y 120), transparansi jendela 52 (y 160), kecepatan suara 53 (y 200, maks 20), volume utama 54 (y 240), kotak "Disable Quick Options Bar" 55 (45, 261). Penggeser panjang 120 px, maks 32 (suara 20). Terikat ke pengaturan Config yang sama; "Disable" = opsi Config 95/96 (`options["1095"] = 1096`). Posisi tombol di rekaman (y 358/398, penggeser 438…558, kotak 581) = data. **Nilai awal di rekaman** (kecepatan pesan tengah, transparansi maks, suara kiri, volume utama maks, "Read Only") cocok dengan nilai awal `system.dat` yang dipetakan hari ini (volume utama 32). Implementasi `QuickPanelUI` + `PlayerModel.quickSlide`; iPad: sentuh strip kiri 30 px. Uji `QuickPanelTests`. [D: sensor = persegi akhir panel, kecepatan luncur = kecepatan menu, kabur saat meluncur tidak ditiru]
- **Kecepatan suara (Config S 220, `0x82a230`, ×1,0…×3,0):** dipakai `FUN_005022f0`/`FUN_0054a820`: bila waktu putar suara × (nilai + 10)/10 tertinggal dari penghitung teks, posisi suara dimajukan (`SetCurrentPosition`) — jadi "kecepatan suara" memajukan suara agar mengejar teks, bukan mengubah frekuensi. Nilainya disimpan (`options["1220"]`, panel & Config) tetapi belum berefek [?].
- **Fungsi pengguna (`0x8000 + n`)**: badan fungsi ada di ekor skrip (41/264 skrip; sebelumnya "blok mentah"). Tata letak [V byte-per-byte, 3 blok habis tepat di akhir berkas pada `h1_0617_0.bin`]: tiap blok = `u32 indeks, u32 c1, c1 pasang, u32 c2, c2 pasang (opcode, operand), u32 nString, string CP932, u32 nNama, nama ("mode @関数内ローカル変数", …), u32 nTabelKecil + string, u32 nEntri + 68 B × n`. Fungsi 0 (`0x8000(mode, end)`, 36 pemanggilan) = layar **Future Selection** (`Future_Base.png`, bar `Bar_NN.nmv`/`Future_NN.nmv`, teks "各種モードにスタッフルームが追加されました", `AllClear.png`; lokal `mode, end, sx, sy`; memanggil 0x8001 39× dan 0x8002 15×); fungsi 1 (`0x8001`, lokal `sx, sy, page, flag`) dan fungsi 2 (`0x8002`, lokal `sx, sy, time`, menggulir latar lewat `0x129`). Panggilan (`FUN_004e5920` kasus 7, `func & 0x8000`): argumen berurutan → variabel lokal 0…n−1, eksekusi mulai di instruksi 0 fungsi, opcode 62 atau pc melewati akhir = kembali (A = nilai kembali). `ScriptFile.userFunctions` + bingkai di `ScriptInterpreter` (lokal, kode, pool string sendiri); simpanan saat fungsi berjalan memakai keadaan sebelum CALL. Semua 30 skrip pemanggil diuji (`UserFunctionSweep`: masuk lalu kembali dalam 239…600 bingkai). Fungsi baru yang dipakai: `0x189(nama, fade, ulang, volume, tunggu)` (SE tanpa kanal, `FUN_0056ebc0`), `0x190(−1)` (hentikan SE tanpa kanal); `0x169(id)` = pencarian nama (`FUN_0040ffb0`), masih mengembalikan 0.

### Majikoi S: format simpanan asli (25 Okt 2026) — [V pada `Config.dat` dan `Script.dat` sampel 100 %, penulis `FUN_0057d340`]
- **`Save\Config.dat`**: `u32 0x6e`, judul game CP932 + NUL, lalu vektor berurutan; tiap vektor = `u32 mentah` (0 = kosong) atau `u32 mentah, u32 termampat, zlib`. Urutan: (0) struktur pengaturan `0x829930` (721 bilangan; **variabel Config `0x82a0d0…` ada di dalamnya**), (1) variabel global `0x83a5e0` (1000), (2) `0x83a610` BGM didengar (56), (3) `0x83a5f0` latar/CG dilihat (2243 = baris `visual.dat`), (4) `0x83a600` (48), (5) `0x83a630` (103), (6) `0x83a640` (103; nilai warna RGB), (7) 36 bilangan (warna teks per kelompok), (8) `0x83a620` peristiwa dilihat (187; −1 di baris 49 dan 170), (9) kosong, (10) 103.
- **Bukti pemetaan Config hari ini:** di sampel, kecepatan animasi `0x82a130…0x82a144` = 16/16/16/16/**24**/16 dan fungsi klik `0x82a25c…0x82a270` = 1/4/1/4/4/2 — persis nilai awal yang dipetakan dari `system.dat` (uji `OriginalSaveImportTests`). Volume dan kecepatan teks di sampel adalah pilihan pemilik berkas, bukan nilai awal.
- **`Save\Script.dat`**: `u32 jumlah` (100 skrip di sampel; bukan semua 264), per skrip: nama + NUL (huruf asli, mis. `System.bin`), `u32 mentah, u32 termampat, zlib` = satu byte "sudah dibaca" per pernyataan (opcode 29), lalu vektor kedua (`u32 mentah`, bila > 0 `u32 termampat` + zlib; mis. 5 bilangan di `X2_0001_0` — kemungkinan pilihan yang sudah diambil).
- **`Save\Save%03d.dat`** (`FUN_00555950`, rename lewat `Save.tmp`): belum ada contoh nyata, jadi belum dibongkar; penulisnya menyimpan daftar variabel bernama (registri), keadaan VM (`FUN_004e8150`), tanda waktu, dan thumbnail.
- **Impor ke player Mac:** menu Berkas ▸ "Impor Save Asli…" (app S) → `PlayerModel.importOriginalSave(from:)` memuat tabel flag (galeri CG/BGM/peristiwa, variabel global) dan menandai teks yang sudah dibaca (kunci `skrip#pernyataan`). Sampel 100 %: 2.924 flag, 739.324 teks terbaca.

### Majikoi 1: peristiwa "Other" di Event Mode terkunci = rancangan asli (25 Okt 2026) — [V exe `Majikoi.exe` + skrip]
- Buka-kunci Event Mode (`CExtraMode`, `0x48864x`): `tabel_0x168[baris event.dat] ≠ 0`; item terkunci tidak bisa dipilih (`0x48c60b`: `[item+0x13a] == 0` → lewati). Satu-satunya penulis tabel itu (selain pemuat berkas) = fungsi skrip `0x168` (`0x4455c0`).
- Baris 0–49 (jenis 0, peristiwa rute) ditandai oleh skrip rute (`act_b` 14, `act_c` 9, `act_d` 5, `act_e` 9, `act_f` 12, `act_m` 1). Baris 50–155 (jenis 1, "Other", 106 buah) HANYA ditandai di ekor tiap segmen `ACT_r_ゲームエンドテキスト.bin`, dan tidak ada skrip lain yang menuju `ACT_r` (hanya nama di `system.dat` kolom 69/70 = slot boot 3).
- **Slot boot 3 = skit keluar**: tombol Exit di judul menjalankan `ACT_r` entri 0, yang memilih acak: `rand(25) ≥ 22` (12 %) → entri 1060 "New Generations" (baris 155); selain itu entri `rand(106) × 10` (minimal 10) → satu dari 105 skit. Tiap keluar lewat Exit membuka satu peristiwa "Other" secara acak — jadi 106 peristiwa itu memang terkunci sampai terundi, bukan karena rute belum selesai. Data iPad pemain (25 Okt): semua 50 peristiwa rute terbuka; "Other" 7/106; data Mac: 45/106 (Exit lebih sering dipakai).

## Sprite cermin (flip) dengan wajah berbeda: jarak perspektif bersama

Saat sprite berputar (pitch) dan sel wajah berbeda ukuran dari badan, tiap sel dulu memakai jarak perspektif sendiri (`max(w,h)/2 × 3`), sehingga wajah tampak melengkung/"wrap" selama flip lalu normal lagi setelah selesai. Sekarang semua sel memakai satu jarak bersama dari gabungan (union) kotak tujuan sel: `SceneRenderer.rotationDistance(cells:)` = `3 × max(lebar, tinggi) / 2`, diteruskan ke `drawRotatedCell(distance:)`. Tes: `SpriteRotationDistanceTests`. Hanya memengaruhi sprite yang sedang berputar; gambar diam tidak berubah [D: sebab diturunkan dari kode, diverifikasi tes, belum dibandingkan dengan rekaman asli].

## Audit fungsi Config Majikoi 1 (akhir proyek)

Semua 189 kontrol Config g1 didaftar (`ConfigAuditTests.testListControlsAndClickEffect`) dan tiap klik diuji mengubah pengaturan. Konsumen tiap opsi (di mesin/UI) diperiksa satu per satu:

- **Nama BGM (82/83)**: popup dulu dipicu hanya bila *nama* lagu berubah; lagu sama yang dihentikan lalu diputar lagi dalam satu langkah skrip tidak memunculkan nama. Kini dipicu juga oleh `PlayerEngine.bgmStarts` (bertambah tiap objek BGM baru benar-benar dimulai; panggilan yang dilewati karena lagu sama masih berbunyi tidak menambah) [D: perilaku exe untuk kasus itu disimpulkan dari `FUN_00442500`]. BGM indeks 57 (dipakai 3 skrip) tak punya bagian nama di `PlayBGMName.spm`, jadi popupnya kosong (data asli).
- **Tombol gamepad (165–167)**: dulu hanya label. Kini `GamepadInput` (GameController, macOS + iPad) memetakan A/B/X/Y/L1/R1/L2/R2 ke kode ≥ 1000; bawaan 165 = Pad A (peran A), 166 = Pad B (peran B), 167 = Pad X (peran C) [urutan bawaan DUGAAN]; bisa ditetapkan ulang lewat Config, kolom gamepad hanya menerima gamepad dan kolom keyboard hanya keyboard. Tidak diuji dengan gamepad fisik.
- Sisanya berfungsi: kecepatan (92–95, 120, 130, 133), keburaman jendela 150, volume 152–156, suara per karakter 158–160 + 244–272, konfirmasi 96–117, skit keluar 118/119, skip 121/122/127/128/131/134, garis teks 125/126, gaya teks 137–149, font 135/136, warna 200–243, jendela sederhana 151, kursor 71–73, layar penuh 68–70, jeda/bisu saat tidak aktif 84/85, bantuan 78/79, pesan info 80/81, quicksave 74/75, tombol keyboard 161–163 + 169–175, fungsi klik/tombol 176–199. Pesan contoh (129) hanya tampil di layar Config (memang begitu).
- Belum: S-only "Button 4" (1229) tidak punya peran.

## Majikoi S: suara intro (26 Okt 2026) — [V rekaman audio + pencocokan gelombang]
- `0x1a4(nama)` = **putar suara karakter bernama** (bukan "pembuka adegan" seperti dugaan lama); `system.bin` merakit nama dengan operasi string (`"S0"+n+"_Z1_000"+k+".ogg"`, `"S000_Z6_"+MMDD+".ogg"`) lalu memanggilnya; `0x1a6` = tunggu suara selesai (status `0x1000000`); `0x1a5` = hentikan suara. Dulu ketiganya tak didukung → intro bisu.
- Rekaman asli (25 Okt 2026, 23:43): 15,4 s suara logo = `s201_z1_0001.ogg` (cocok 0,998), 18,4 s suara peringatan 18+ = `s001_z6_1025.ogg` (cocok 0,991; berkas `z6_MMDD` = suara harian per tanggal, sampai ±23,9 s mencakup kalimat kedua), 24,0 s BGM judul `BGM_99.ogg` mulai (cocok 0,999), 24,9 s suara judul `S?_Z1_0002` (tak terukur karena tertutup BGM). Pembicara `Z1` (`n`) dipilih skrip secara acak tiap peluncuran (uji: 005, 028, 201).
- Perbaikan pendukung: `PlayerEngine.str()` kini membaca variabel string S (`0x80000000…`, argumen negatif) — sebelumnya hanya string dinamis, sehingga nama rakitan terbaca nil.
- Alat pencocokan: `scratchpad/boot/match*.py` (NCC FFT pada 16 kHz; tervalidasi dengan BGM_99).
