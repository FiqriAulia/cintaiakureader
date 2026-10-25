# Analisis klip: game asli vs player (mode AUTO dari awal)

Label: **[V]** terverifikasi (kode exe dan/atau pengamatan langsung pada klip), **[K]** dugaan-kuat, **[D]** dugaan, **[?]** tidak diketahui. Tanpa isi cerita: hanya nomor CALL, id fungsi, dan struktur.
Bahan: `refs/original.mov` (676,8 dtk) dan `refs/player.mov` (592,4 dtk), keduanya 1920×1080 @60 fps. Tidak ada git; alat analisis ada di scratchpad sesi (bukan bagian repo), kecuali `RouteDumpTests`/`RouteTraceTests` (env-gated, `Tests/CintaiAkuReaderPlayerTests/RouteDumpTests.swift`).

## 1. Metode dan mutu penyelarasan
1. Area game: asli = kotak 800×600 di (560, 246) pada 1920×1080; player = ±1060×795 di (236, 188).
2. Penghitung `CALL N` di panel log player dibaca OCR (272 titik) → waktu player ↔ nomor CALL. Rute AUTO yang sama dijalankan tanpa tampilan (`RouteDumpTests`, jam game 60 fps) → `calls.tsv` (914 CALL, idx 167–1080), `messages.tsv`, `voice.tsv`.
3. Waktu asli ↔ waktu player: 53 jangkar (pesan/teks yang sama di kedua klip). Asli makin lambat dari player (±14 % di akhir) karena **AUTO asli menunggu suara selesai**, AUTO player tidak (§3).
4. Pemetaan CALL → waktu asli mengandung **drift sampai ±2 dtk** (beberapa transisi ditemukan 1,5–2 dtk lebih lambat dari prediksi). Karena itu bentuk transisi/efek dicocokkan **secara visual** (lembar kontak 12 frame di sekitar puncak perubahan), bukan dari angka saja. Klasifikasi otomatis per-segmen (selisih frame 32×24) hanya dipakai untuk menemukan kandidat; hasilnya kasar (47 dari 104 segmen jatuh ke "lain-lain") dan **tidak** dipakai sebagai bukti.
5. Rute klip = CALL 167–1080 (±990 CALL, ±590 dtk di player). Ekor klip asli (≈ 600–676 dtk) adalah layar sistem (§7).

## 2. Audio (aturan koreksi untuk F)
- `original.mov`: aliran audio ada tetapi **hening digital** (mean/max = −91,0 dB) → OBS tidak merekam audio game. **Tidak ada referensi audio asli** — keberadaan suara asli tidak boleh disimpulkan dari klip.
- `player.mov`: audio ada (mean −35,6 dB, puncak −11,5 dB).
- Karena komparator audio tidak tersedia, F dianalisis hanya dari log CALL player (§3).

## 3. F — suara (hanya sisi player, dari log CALL) [V]
| ukuran | nilai |
|---|---|
| pesan di rute | 178 |
| pesan bersuara (`@vNNNNNNNN`) | 76 |
| panggilan `playVoice` | 76 (satu per pesan bersuara, id unik semua) |
| berkas suara ditemukan | 76 / 76 — **0 hilang** |
| suara dipotong sebelum selesai | **31 / 76** (16 oleh suara berikut, 15 oleh `stopVoice`) |
| total durasi suara / yang terpotong | 250,2 dtk / 30,0 dtk (median bagian terputar pada yang terpotong = 82 %; terburuk 43 %) |
Kesimpulan: "tidak semua suara dipanggil" **tidak** terbukti dari log — semua 76 dipanggil. Yang terjadi: AUTO player maju mengikuti waktu teks dan **tidak menunggu suara selesai**, sehingga 41 % suara terpotong (dan klip player 14 % lebih cepat dari asli). **Catatan pengguna [V]: di versi desktop asli AUTO menunggu suara selesai** (cocok dengan klip asli yang ±14 % lebih lambat). **Diterapkan:** `OggDuration` (durasi dari paket identifikasi + granule halaman terakhir, cocok dengan `AVAudioPlayer` ±0,05 dtk) dan AUTO baru klik bila jeda teks **dan** suara selesai (`autoWaitsForVoice`, bawaan true; `voiceEndFrame`). Model dugaan [K]: `max(jeda teks, durasi suara)` — alternatif `suara + jeda penuh` terlalu lambat (+185 dtk vs ±80 dtk selisih klip); data klip berderau (galat ±2 dtk per pesan), jadi titik tepatnya belum pasti.
Catatan: pada klip player suara terdengar; apakah semua terdengar di perangkat pengguna tidak bisa diperiksa dari log.

## 4. G — gerakan latar / lapisan gambar
**Status: G1 dan G2 sudah diterapkan** (lihat akhir bagian ini).
Fungsi gerak di rute: `0x4f` imageLayerMove ×9, `0x53` skala ×4, `0x54` zoom ×1, `0xb0` zoom latar ×1, `0x127` moveSprite ×19 (sprite; di luar cakupan G).

**G1 — `0x4f` selalu berwaktu [V: kode exe + klip asli].** `Func_4f_ImageMove` (`0x447000`): a4 (parameter `char` pertama) = 0 → `CActionObject_FlushQueue` + `FUN_00476340` (counter posisi dengan **durasi** di register tersembunyi; durasi 0 baru berarti seketika); a4 ≠ 0 → durasi `a1·3/5` frame lewat **antrean** (`FUN_00478940`/`FUN_0047a180`). Jadi a4 = "antre sesudah efek sebelumnya", **bukan** "berwaktu". Klip asli: `0x4f(50, 400, −800, −600, 0, 0)` (CALL 509) menggeser latar-gambar `#BG001.bmp` secara mulus ±4 dtk (400·3/5 = 240 frame = 4 dtk ✓, terlihat di 130,0–133,6 dtk asli). Player (`PlayerEngine+Effects.swift`, `case 0x4f`): `dur = a4 != 0 ? gameFrames(a1) : 0` → **terbalik**; `RouteTraceTests` mengonfirmasi L50 langsung di (−800, −600) dari frame pertama. Korpus: a4 = 0 pada 425 dari 467 panggilan `0x4f` → hampir semuanya seketika di player padahal berwaktu di asli.
Dampak di rute (semua gerak seketika di player): CALL 509 (L50, 4 dtk), 777 (L100, 1 dtk), 858, 860, 865 (L100, 1 dtk + zoom), 895, 905, 976 (L100, 4 dtk), 984 (L101, 4 dtk) = **9**; `0x53` (CALL 864, 894, 904, 991) memakai antrean (a4) dan tween linear → kemungkinan benar, [?] kurva.
**G2 — alfa awal lapisan gambar [K].** Player membuat `0x44` dengan alfa 0 dan hanya `0x64` yang menaikkannya. Di rute, 11 dari 15 `0x44` diikuti `0x64` pada layer yang sama; **4 tidak** (CALL 488 `EF_black`, 776 `CI000001`, 850 dan 891 `YUKI01`) → di player tetap tak terlihat (alfa 0 sepanjang gerak), padahal klip asli menampilkan gambar bergerak pada CALL 858–905 (±441–456 dtk dan ±530–544 dtk asli). Exe: konstruktor dasar objek (`FUN_0047b0a0`) mengisi empat nilai 100 (`+0xec…`) dan tidak ada inisialisasi alfa 0 di konstruktor lapisan gambar (`FUN_0046ce60`/`FUN_0047f6a0`) → dugaan-kuat: tanpa `0x64`, objek **terlihat penuh**; fade-in (`0x64` a3=100) dimulai dari 0 — kedua perilaku konsisten bila alfa awal = 0 **hanya bila 0x64 menyusul** (belum diputuskan cara menirunya; keputusan perilaku lama: dicatat, belum diubah).
**G4 — pivot skala `0x82` [V kode + klip].** `setLayerPivot(layer, x, y)` (`FUN_004499f0`, objek `+0x634/+0x638`; −999999 = tengah) sebelumnya noop → skala selalu terhadap tengah gambar. Pada CALL 902–905 (`0x82(100,0,0)` lalu `0x53` 50 % + `0x4f` ke (0,0)) gambar 1600×1200 harus mengecil dari sudut kiri-atas hingga memenuhi layar; di player ia bergeser ke kanan-bawah dan latar tampak. **Diterapkan:** `ImageState.pivotX/pivotY` (nil = tengah), handler `0x82`, render memakai pivot. `0x81` (`FUN_004499b0`, `+0x158/+0x15c`) masih belum jelas, tetap noop. Render headless urutan CALL 864–866 kini cocok dengan klip asli (zoom-out mulus ke gambar penuh).
**G3 — `0xb0` zoom latar (CALL 420)** dan `0x54` zoom gambar (CALL 779): ada di player (tween skala); kecocokan visual dengan asli = [?] (jendela sampling tidak menangkapnya; drift waktu).
Tabel G (CALL → status):
| CALL | fungsi | asli (klip) | player | status |
|---|---|---|---|---|
| 509 | 0x4f L50 400 | geser mulus 4 dtk [V] | seketika | **beda** |
| 777/779 | 0x4f L100, 0x54 | tidak diperiksa | seketika / tween | [?] |
| 858–865 | 0x4f×3 + 0x53 L100 | geser terlihat [V] | alfa 0 → tak terlihat | **beda** (G1+G2) |
| 891–905 | 0x4f/0x53 L100 | geser terlihat [V] | alfa 0 → tak terlihat | **beda** (G1+G2) |
| 976, 984, 991 | 0x4f/0x53 | di luar jangkar waktu | seketika | [?] |

**Perubahan yang diterapkan (perubahan perilaku lama, tercatat):**
1. `0x4f`: durasi selalu `a1·3/5` frame; a4 ≠ 0 → `queued` (mulai sesudah tween layer yang sama), a4 = 0 → menggantikan tween posisi yang berjalan. Dulu a4 = 0 → seketika.
2. `0x44`: gambar baru `alpha = 1` + `alphaImplicit`; `0x64` pertama dengan target > 0 mengatur alfa ke 0 lebih dulu (fade-in tetap dari 0), target 0 (fade-out) mulai dari 1. `0x44` baru juga membuang tween lama pada layer yang sama (objek baru). `0x45` (animasi) tidak berubah (alfa awal 0). `alphaImplicit` tidak disimpan.
3. Tes: `ImageMotionTests` (4). Dampak ke tes lama: lihat hasil suite.

## 5. H — efek aset (Effect.bin, `0x45`, `0x131`, dll.)
Inventaris di rute: `callEffect` (`0x16d`) ×5 (id 45 ×2, 46 ×2, 47 ×1), `showAnimationFile` (`0x45`) ×3 (`EF_07_A`, `EF_07_B`, `EF_08_A`), `setLayerFrame` (`0x84`) ×103 (semua dalam Effect.bin), `spriteEffect` (`0x131`) ×6, `0x5b` getar ×0, `0xf5` ×3.
**H1 — "kaca pecah" = animasi `EF_08_A.spm` (Effect.bin id 47, CALL 424–450+) [V], BUKAN `0xf5`.** (Koreksi atas dugaan awal laporan ini.) `callEffect(Effect.bin, 47)` memuat `EF_08_A.spm` (30 bagian, tiap bagian satu PNG 800×600 `鋭割01_00000…29.png` = "retak tajam") lalu `0x84 setLayerFrame` 1…N dengan `wait(1)` per bingkai. **Penyebab di player [V]:** nama PNG di `.spm` dibaca sebagai UTF-8, padahal CP932 (seperti nama berkas di `.pac`) → semua sel bernama Jepang tak ditemukan dan tidak tergambar (31.858 sel `.spm`: 0 hilang setelah perbaikan, kecuali 24 sel `charselectchar.spm`). **Diperbaiki** (`SpmDocument.decodeName`, CP932); render headless bingkai 1/5/9/… cocok dengan klip asli (garis retak putih di atas latar hitam). Efek Jepang lain (`荒割`, `風`, `攻撃`, …) ikut terperbaiki. `0xf5` (557×) = mode filter layar (`FUN_00433810`, bendera `0x3000|a2`), bukan transisi bergambar: di klip asli (CALL 386) tidak ada efek terlihat → tetap [?].
**H2 — ketikan keterangan (`0x45` + `0x84`) sudah berfungsi.** `EF_07_A/B`, `EF_08_A` tergambar dan teks muncul huruf demi huruf di kedua klip (CALL 181–200 dan 511+); selisih waktu hanya karena jam. Catatan: keterangan `EF_07_B` (CALL 511) tampil di atas **latar yang sedang bergulir** (G1) — di player latar diam, jadi hasilnya berbeda walau efeknya benar.
**H3 — `0x131` spriteEffect (1.187 panggilan korpus, 6 di rute)**: cuplikan visual yang diperiksa (CALL 738/741) menunjukkan perubahan pose di kedua klip; perbedaan getaran/kilat = [?] (jendela klip tidak cocok karena drift).
**H4 — tidak ditemukan perbedaan lain pada lima `callEffect`** selain G1 dan H1. Pencarian segmen asli berubah-besar tanpa fungsi gambar/transisi dalam ±2,5 dtk menemukan 26 segmen; 20 di antaranya adalah layar sistem di ekor klip (§7), sisanya (6) berada ≤ 2 dtk dari transisi (drift).

## 6. I — transisi (id → kelas exe → bentuk → durasi) dan audit kelengkapan
Durasi = `a0·3/5` frame × (0x20 − kecepatan)/16 (bawaan 16). Kelas diambil dari pabrik-pabrik transisi di exe (`FUN_00431ce0…FUN_004334e0` → ctor): `CFade` (0x495840; mode 0 masuk, 2 keluar-hitam, 1/4 masuk-putih, 3/5 keluar-putih), `CCrossFade` (0x494730), `CMosaicFade` (0x496300; draw 0x496690), `CMosaicCrossFade` (0x495f60), `CCurtainFade` (0x495150; draw 0x4955a0; `CurtainFade.bmp` 20×20), `CScrollFade` (0x497520; draw 0x4978a0), `CScrollCrossFade` (0x497060; draw 0x497330), `CRuleFade` (0x496c10; draw 0x496f70), `CRuleCrossFade` (0x496930), `CTurnFade` (0x497cb0), `CWaveFade` (0x498830), `CWaveCrossFade` (0x498240).
**Temuan struktural [V visual + kode]:** kelas non-silang (aturan, tirai, gulir, mosaik, gelombang) **tidak memakai adegan lama**: layar langsung menjadi hitam (atau putih) lalu adegan baru dibuka lewat topeng; hanya kelas `…Cross`/`CCrossFade` memakai adegan lama. Player dulu memakai silang-adegan-lama untuk semua transisi masuk.
| id (jml rute / korpus) | kelas exe | bentuk asli (klip) | player sebelum | player sekarang |
|---|---|---|---|---|
| `0xba` (10 / 41), `0xc0` (3 / 1.264) | CFade mode 0 / CCrossFade | silang-pudar dari adegan lama [V: CALL 407 dan 505] | silang | tetap (tidak diubah) |
| `0xbb` (8 / 54) | CFade 2 | pudar ke hitam [V] | pudar | tetap |
| `0xc3` (1 / 41), `0xc4` (1 / 1) | CFade mode 1/3 + parameter zoom | silang dengan semburat cerah [V: CALL 505] | silang | tetap; parameter zoom diabaikan [?] |
| `0xcf` masuk, `0xd0` keluar-hitam (1+1 / 9+3) | CMosaicFade 0/2 | **mosaik**: blok 1→65 px sambil menggelap, lalu hitam [V: CALL 641] | pudar | **baru**: `.mosaic` (blok `1+64q` px, pikselkan lalu gelapkan) |
| `0xd6` masuk / `0xd7` keluar (5+1 / 882+84), `0xd8…0xdb`, `0xdd`, `0xde` | CScrollFade mode 0/2/… | adegan bergeser di atas hitam **sambil menggelap/menerang**; arah 5 = masuk dari kiri / keluar ke kiri [V: CALL 665, 671] | geser tanpa gelap, masuk dengan adegan lama di bawah | **baru**: masuk tanpa adegan lama + kecerahan; id `d8…db, dd, de` ikut kelas gulir; dasar hitam |
| `0xdc` (0 / 33) | CScrollCrossFade | lama bergeser keluar (a2) menggelap, baru bergeser masuk (a1) memudar [V kode] | pudar | **baru**: `.scrollCross` (belum ada klip untuk dicocokkan) |
| `0xe0` masuk / `0xe1` keluar (2+1 / 648+308) | CCurtainFade 0/2 | **tirai**: strip 20 px dengan profil `CurtainFade.bmp` (gradien horizontal 255→8 per strip), penutup **hitam** (adegan lama hilang seketika) [V: CALL 769] | gradien halus + adegan lama | **baru**: persis per kode; render headless cocok dengan klip (§6.1) |
| `0xe2…0xe5` (2 / 1.964) | CRuleFade 0/2/1/3 | masuk dari hitam lewat peta aturan (tepi lunak, pusat dulu pada `Rule04`) [V: CALL 419] | adegan lama dimasker | **baru**: masuk dari hitam/putih (e4 = putih); arah topeng tetap |
| `0xeb…0xee` (2 / 267) | CWaveFade 0/2/1/3 | tidak ditemukan di jendela klip | silang + sinus | masuk dari hitam + sinus; [?] bentuk |
| `0xe7`, `0xe8` (0 / 2) | CTurnFade | tidak ada di rute | pudar | **baru**: `.turn` (diputar 90° seperti kartu + gelap/putih); belum dicocokkan klip |
| `0xd5`, `0xe6`, `0xef` (0 / 0) | …CrossFade | tidak dipakai di korpus | — | — |
| `0xf1…0xf6` (f5: 3 / 557; f2: 0 / 25; f6: 0 / 16) | **bukan transisi**: mode filter layar pada objek konteks (`FUN_00443240/560/890/c00/f70/4338d0`; bendera `0x3000`, penghitung ke-3) | `0xf5` tidak terlihat (CALL 386) | pudar polos | `0xf5` kini no-op (tanpa silang); `0xf1…0xf4`, `0xf6` tak diubah [?] |
Fungsi-fungsi lain dari pabrik yang sama (`0xc1, 0xc2, 0xc5…0xc9, 0xcc…0xce, 0xd1…0xd4`) tidak muncul di korpus.
### 6.1 Verifikasi tirai
Render headless rute (CALL 769, 3 frame per kotak) menampilkan: hitam penuh → strip kiri terbuka berurutan → seluruh adegan dalam ±1 dtk, strip 20 px dengan gradien di tiap strip; cocok dengan klip asli (297,25–298,15 dtk).

## 7. J — layar sistem
Lihat `docs/sistem-ui-asli.md` (tangkapan di `docs/screens/original/`).

## 8. Prioritas dan status (G1, G2, kaca/`.spm`, tirai, mosaik, gulir, aturan/gelombang masuk sudah diterapkan; sisanya terbuka)
| # | kelompok | temuan | kejadian di rute (±990 CALL) | estimasi korpus | usaha | prioritas |
|---|---|---|---|---|---|---|
| 1 | (b) gerak latar | `0x4f` terbalik: a4 = antre, selalu berwaktu (G1) | 9 | 467 | kecil (ubah 1 baris + tes) | **tinggi** |
| 2 | (b) gerak latar | lapisan gambar tanpa `0x64` tak terlihat (G2) | 4 dari 15 `0x44` | [?] (belum dihitung) | kecil–sedang (perlu putusan semantik) | **tinggi** |
| 3 | (c) efek aset | kaca pecah = `EF_08_A.spm`; nama sel `.spm` CP932 (H1) — **selesai** | 1 | semua `.spm` bernama Jepang | kecil | selesai |
| 4 | (d) transisi | tirai, gulir (kecerahan), aturan/gelombang masuk dari hitam, gulir-silang — **selesai** (§6) | 3 + 6 + 2 | ±3.900 | sedang | selesai |
| 5 | (d) transisi | mosaik `0xcf/0xd0` — **selesai**; `CTurnFade` (2×) belum | 2 | 12 | — | rendah |
| 6 | (a) suara | AUTO tidak menunggu suara; 31/76 terpotong (F) | 31 terpotong | ±40 % suara | kecil–sedang (ketergantungan ke durasi aset) | sedang |
| 7 | (e) layar sistem | Config satu gulungan, bar sistem x≈505, bubble thumbnail quicksave dll. (J) | — | — | besar | sedang |
| 8 | (c) efek aset | `0x131` spriteEffect: kecocokan belum bisa dinilai | 6 | 1.187 | [?] | perlu rekaman lain |
Estimasi kejadian per kelompok di rute: (a) 31, (b) 13 (9 + 4), (c) 3 (+6 `0x131` tak dinilai), (d) 5 (3 tirai + 2 mosaik; scroll/silang/pudar cocok), (e) 1 rangkaian (≥ 9 layar). Angka korpus = jumlah panggilan fungsi dari `cintaiakureader-cli funcs` (bukan jumlah kejadian yang terlihat berbeda).
