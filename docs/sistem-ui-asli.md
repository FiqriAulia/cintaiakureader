# Layar sistem game asli (dari `original.mov`) — bahan implementasi berikutnya

Label: **[V]** terlihat langsung pada tangkapan, **[K]** dugaan-kuat, **[D]** dugaan, **[?]** tidak diketahui. Koordinat = piksel kanvas 800×600 (asal kiri-atas), diukur dari tangkapan 1:1 dengan galat ±3 px kecuali dinyatakan lain.
Tangkapan: `docs/screens/original/*.png` (9 berkas, diambil dari klip asli ±599–642 dtk; berisi satu baris pesan dan latar adegan sebagai isi slot/backlog — hanya untuk acuan tata letak). **Ini bahan untuk implementasi berikutnya, belum ada perubahan kode.** Perbandingan dengan player memakai keadaan saat ini (`docs/screens/06–20`).

## 1. Urutan interaksi yang terlihat di klip (waktu klip asli) [V]
| ±dtk | kejadian | tangkapan |
|---|---|---|
| 599–609 | Backlog terbuka (roda tetikus ke atas), digulir, ditutup; tooltip kecil "Scroll …" muncul dekat panah atas pada ±605 dtk | `backlog.png` |
| 609–625 | kembali ke adegan; kursor menyorot bar simpan kanan → gelembung thumbnail | `quicksave-hover-slot1.png` |
| ±625 | klik slot quicksave → dialog konfirmasi "Save?" (Yes / No / kotak "Do not ask next time") di atas adegan | — |
| 626–630 | tombol LOAD → **Load Menu** (slot 1 terisi, 2–10 kosong), kursor menyorot baris → gelembung thumbnail | `muat-menu.png` |
| ±631 | klik baris terisi → dialog "Load?" di atas Load Menu | `muat-dialog.png` |
| 631–633 | adegan termuat; label hijau "Loaded from slot N" di kiri-bawah ±3 dtk | `info-pesan-dimuat.png` |
| 636–642 | tombol CONFIG → **Config Menu**; digulir ke KEY CONFIG; tombol bawah disorot; klik TITLE → dialog "Return to title?" | `config-sistem-atas.png`, `config-tombol.png`, `config-tooltip-bar.png`, `config-dialog-judul.png` |

## 2. Bar kontrol, bar simpan kanan, tooltip
- **Bar kontrol bawah** (jendela pesan tampil): ikon bunga (±237, 584) · tombol X (±268) · musik (±308) · ◀| (±349) · ◀ (±388) · ▶ (±430) · ▶▶ (±469) · ▶| (±509) · **SAVE** (±570) · **LOAD** (±648) · **CONFIG** (±728) · lampu hijau (±785, 584). Player sekarang menaruh bar sistem di x = 252 (`SystemBarUI` origin `(252, 570)`), asli **rata kanan mulai x ≈ 505** dan memuat tombol 27–29 pada x ≈ 570/648/728 [V; ukuran tombol ≈ 75×22].
- **Bar simpan kanan** (`CSaveBar`): x 770–800; panah atas (785, 15), 10 lencana nomor 1–10 di y = 35 + 50·i (tengah ≈ 60, 110, …), panah bawah (785, 550) [V; sesuai `button.dat`]. Lencana **tidak memuai** saat disorot (bar tetap 30 px) — **berbeda dari player** (`SaveUI`: baris meluncur/memuai di strip).
- **Gelembung quicksave** (sorot lencana 1): hanya **thumbnail** berbingkai biru-tua + bendera "New" di sudut kanan-atas; kotak ±625–770 × 8–117 (±145×109), tepi kanan = tepi kiri bar (770), **berpusat vertikal pada lencana yang disorot** (lencana 1 tengah ≈ 60 → kotak 8–117) [V satu sampel; aturan umum = K]. Tanpa teks nama/tanggal/petunjuk — **berbeda** dari player (gelembung info berteks, `docs/screens/07–08`). Petunjuk "LMB to save, RMB to load, Wheel to lock" diduga ada di tooltip (±605 dtk, §6).
- **Tooltip bar bawah**: label kecil bertepi biru gelap berteks putih ("Return to the Title Screen"), kotak ±472–668 × 548–568, muncul **di atas** tombol yang disorot (TITLE) dan rata kanan ke tombol; muncul juga di klip untuk tombol Config lain [V]. Player tidak punya tooltip bar.
- **Label info "Loaded from slot N"**: kotak hijau tua bertepi terang, ±0–145 × 575–598 (kiri-bawah), teks kuning-hijau [V]; tampil ±3 dtk lalu hilang [K].

## 3. Load Menu / Save Menu (`muat-menu.png`, `muat-dialog.png`)
- Judul "LOAD MENU" di pita kiri-atas (0,0)–(±275, 35) berhiasan bunga [V]. Pita yang sama berlaku untuk "CONFIG MENU" (Config) [V].
- 10 baris slot: x 35–765, tinggi 50, `y = 35 + 50·i` [V, cocok dengan data]; lencana nomor 1–10 di x 0–30; **baris 1 memuat pesan pertama + tanggal-waktu** (kuning, rata kanan ±560–730) dan bendera "New" di sudut kiri-atas lencana (±30, 45) pada slot terbaru; slot kosong memuat "« NO DATA »" di tengah [V].
- Bilah gulir kanan: panah atas (785, 15), panah bawah (785, 550), jalur x ≈ 783, gagang ±775–792 [V]; di backlog gagang ±782–792 dengan panjang bergantung isi.
- Baris tab bawah (y tengah ≈ 549): `1~` (±5–75), `25~` (±85–155), `50~` (±165–235), `75~` (±245–315), `AUTO` (±325–395); kanan: `MOVE` (±535–605), `DELETE` (±615–690), `EDIT` (±695–768) [V]. Baris paling bawah (y ≈ 584): `TITLE` (±535–610), `EXIT` (±610–690), `BACK` (±692–770), kotak kecil (±785, 584) [?: fungsi tak diketahui].
- **Gelembung thumbnail Load Menu**: kotak ±627–770 × 88–195 (di **bawah** baris yang disorot, rata kanan tepi 770, mis. baris 1 bawah = 85 → atas 88); isi thumbnail berbingkai biru-tua + "New" [V satu sampel; aturan = K]. Bila baris disorot lebih rendah, posisi belum diamati [?].
- **Dialog konfirmasi** ("Load?", "Save?", "Return to title?"): di **tengah layar** x 187–613, y ±245–353 (426×108); judul kiri-atas (biru muda), pita latar motif bulu-panah dan bunga; dua tombol "Yes" / "No" memenuhi lebar (187–400 dan 400–613, y ±280–323); kotak centang "Do not ask next time" di bawahnya (±352–575 × 328–348) [V]. Tidak ada dimming ekstra selain menu di belakangnya [K].

## 4. Config Menu (`config-sistem-atas.png`, `config-tombol.png`)
- **Satu gulungan kontinu** (bukan per-tab): bagian berurutan SYSTEM (Visuals, Effects, Confirmation) → MESSAGE → SOUND → KEY CONFIG (Keyboard, Gamepad, Shortcut keys, Functions); tiap bagian punya judul besar berhuruf renggang (mis. "S Y S T E M", tinggi ±55, x ±48, y ±65) dan subjudul berpita gelap lebar penuh (y ±95–115) [V]. Player (ConfigUI) menggulir **per tab** — berbeda.
- Tombol bawah SYSTEM/MESSAGE/SOUND/KEY CONFIG (y ≈ 549, ±0–95, ±100–195, ±200–295, ±300–395) adalah **tombol lompat**: klik menggulirkan gulungan ke bagian itu, tombol bagian aktif disorot [V pada klip: sorot KEY CONFIG saat gulungan di bagian itu; perilaku klik = K]. `DEFAULT` di kanan (±610–765).
- Bilah gulir kanan memanjang seluruh tinggi isi (panah atas/bawah seperti Load Menu). Isi digulir dengan roda dan gagang.
- Kontrol: baris radio (mis. Screen mode: Fullscreen / Virt. Fullscr. / Window; label di kolom ±125–300 rata kanan, tombol mulai x ±320, tinggi 18, jarak antar-baris 20); slider "Slow … Fast" (jalur ±255–615, kenop ±435); kotak centang "Keep game running…" dengan ikon gaya slider; di KEY CONFIG: kolom tombol lebar ±310–570 berisi nama tombol (Z/X/C, BUTTON1–3, F1–F7), baris Functions dengan 4 opsi per baris ("Close window / Auto mode / Skip read text / Skip all") [V].
- Teks "Don't confirm" dsb. berwarna gelap pada tombol tak aktif, tombol aktif putih krem [V].

## 5. Backlog (`backlog.png`)
Layar sendiri digambar di kanvas: seluruh area 0–765 × 0–600 dipenuhi blok pesan berseparator garis tipis tiap blok (tinggi mengikuti jumlah baris, 2 baris ≈ 88 px); nama pembicara di baris sendiri (kiri ±145) lalu isi; blok tanpa nama = narasi (indent ±155); blok yang disorot memutih-muda; ikon segitiga emas di margin kiri (±18) menandai pesan bersuara yang bisa diulang; baris yang suaranya sedang diputar/terpilih berteks hijau; panah atas/bawah dan gagang gulir di kanan, kotak kecil di kanan-bawah (±785, 585) [V]. Latar adegan terlihat samar di bawah panel teal.

## 6. Tooltip kecil
Label "Scroll …" kecil bertepi biru-gelap dekat panah atas (±605 dtk) dan tooltip bar bawah (§2) memakai gaya yang sama: kotak berbingkai 1 px biru gelap, isi hitam-kebiruan, teks putih 11–12 px [V gaya, K ukuran].

## 7. Status implementasi (diterapkan; perbandingan visual di `docs/screens/` vs `docs/screens/original/`)
| # | butir | status |
|---|---|---|
| 1 | Bar sistem rata kanan | **selesai**: `SystemBarUI.origin` = (505, 570) (= `system.dat[190]` = 505 = 800 − 295; sebelumnya 252). Bar kontrol bawah sudah sesuai sejak awal (SAVE/LOAD/CONFIG di x ≈ 570/648/728). |
| 2 | Bar simpan kanan | **selesai**: lencana tidak memuai; sorot = lencana lebih terang + kartu thumbnail 145×109 (tanpa teks) di kiri bar, berpusat pada lencana; ikon "New" quicksave di (756, 36); kartu ikut area klik dan menjaga bar terbuka. |
| 3 | Dialog konfirmasi | **selesai**: jendela di (185, 244) (diukur dari klip: dulu (180, 240)); tanpa peredupan tambahan dan tanpa label "Slot N". |
| 4 | Tooltip & label info | **selesai**: tooltip HelpChip cyan berpusat di atas tombol (bar sistem, tab/mode menu, tombol bawah Config); label "Loaded from slot N" hijau di kiri-bawah; string exe ("Loaded from slot %d", "Loaded autosave slot %d", "Slot %d is empty", "Autosave slot %d is empty"). |
| 5 | Load/Save Menu | **selesai**: kartu thumbnail di bawah baris sorot rata kanan x = 770 (di atas baris bila tak muat); teks "≪ NO DATA ≫" oranye bergradien, tanggal kuning, ikon "New" di (20, baris + 2); gagang gulir kanan; kotak kecil kanan-bawah. |
| 6 | Config | **selesai**: satu gulungan kontinu ConfigMenu01…04 (690 + 970 + 427 + 607 = 2694 px), tombol bagian melompat ke awal gambar (0 / 690 / 1660 / 2087), tab aktif mengikuti gulir, gagang gulir. |
| 7 | Backlog | **selesai**: layar kanvas (`BacklogUI`): blok `Backlog.png` 3-irisan setinggi isi, nama 24 px di x = 145, isi 26 px di x = 155 (baris 38 px), ikon suara (klik = putar ulang), kursor sorot + teks hijau, bilah gulir, klik kanan/Esc menutup, permainan dijeda. |
Belum/tidak diketahui: fungsi kotak kecil kanan-bawah (digambar inert), tombol-bar-kontrol saat backlog terbuka, perilaku kartu bar untuk lencana bawah (aturan pusat-vertikal + jepit = dugaan).
