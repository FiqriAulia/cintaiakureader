# Aplikasi iPad

Cangkang tipis di `ios/` (proyek XcodeGen, `ios/project.yml`); seluruh logika game tetap di paket `CintaiAkuReader` (produk `CintaiAkuReaderPlayer`, tanpa API platform selain lapisan masukan).
Status: **dibangun dan dijalankan di simulator iPad Pro 13" (iPadOS 26.5)**: boot otomatis, layar judul tampil. **Belum dicoba di iPad nyata**. Di simulator sudah diuji lewat sentuhan sungguhan [V]: ketuk 1 jari (menu judul → Config, tombol radio), tarik slider, geser 2 jari menggulir Config, ketuk BACK. Belum diuji: ketuk 2/3 jari, bar kontrol di pita dasar (butuh masuk ke game), mouse/keyboard.

## Memasang
- Simulator: `./scripts/build-ipad.sh sim`
- iPad nyata (terhubung): `./scripts/build-ipad.sh install <TEAM_ID>` (Team ID ada di sertifikat: `security find-certificate -c "Apple Development" -p | openssl x509 -noout -subject`, kolom OU); hanya membangun: `device <TEAM_ID>` (Apple ID gratis cukup; tanda tangan gratis berlaku 7 hari), atau buka `ios/Majikoi.xcodeproj` di Xcode, pilih Team di Signing & Capabilities, pilih iPad ▸ Run.

## Folder game di iPad
Urutan pencarian (`Launcher.rescan`, `GameFolderLocator`):
1. env `CINTAIAKUREADER_GAME_DIR` (hanya simulator/pengembangan),
2. folder Dokumen aplikasi: Files ▸ Di iPad Ini ▸ Majikoi — salin **folder game utuh** ("Majikoi! Love Me Seriously!") ke sana lewat Files/AirDrop/kabel, aplikasi mencari di folder itu dan satu tingkat di bawahnya,
3. pilihan lewat pemilih Files (tombol "Pilih Folder Game…"); disimpan sebagai bookmark, arsip dibaca di tempat tanpa disalin.
Total data game ≈ 7 GB (arsip .pac dibaca langsung, tidak perlu garbro/ekstrak). Simpan di penyimpanan lokal iPad, bukan iCloud Drive yang bisa "mengosongkan" berkas. Simpanan/pengaturan: Application Support aplikasi (terpisah dari Mac; salin manual bila mau memindahkan).

## Masukan
| Aksi | Hasil |
|---|---|
| ketuk 1 jari | klik kiri (tahan/geser = tarik, mis. slider) |
| ketuk 2 jari | klik kanan (tutup jendela / batal / menu sesuai Config) |
| ketuk 3 jari | klik tengah (antrean galeri) |
| geser 2 jari | gulir (daftar simpan, backlog, config) |
| ketuk pita dasar layar (30 px terbawah) | memunculkan bar kontrol (tanpa klik); ketukan berikutnya menekan tombolnya |
| ketuk strip tepi kanan (30 px terkanan) | memunculkan bar quicksave kanan (tanpa klik) |
| **ketuk area hitam KIRI** (landscape, di luar kanvas 4:3) | membuka/menutup (kunci) **bar kontrol**, tanpa mengenai game |
| **ketuk area hitam KANAN** | membuka/menutup (kunci) **bar quicksave**, tanpa mengenai game |
| mouse/trackpad | gerak, kiri/kanan/tengah, gulir seperti di Mac |
| keyboard fisik | kode HID dipetakan ke kode tombol macOS (`HIDKeyMap`): Z/X/C, F1–F7, Esc, panah, Return, Spasi; Ctrl/Shift = ctrl/shift game |
Jeda 70 ms sebelum klik kiri sentuhan dikirim: jari kedua yang datang dalam jeda itu membatalkannya, supaya ketukan 2/3 jari tidak ikut mengklik kiri (ketukan cepat tetap langsung).
Menu "Quit" game = hentikan suara lalu kembali ke layar peluncur (iOS melarang aplikasi menutup dirinya).

## Tampilan
Landscape saja; kanvas 4:3 aspect-fit, **semua area di luarnya (termasuk safe area) hitam**; status bar dan indikator home disembunyikan. Mode layar penuh game (opsi 68/84) tak berlaku.
Teks bantu kuning pengembang ("Menu layer 0xab…") kini hanya muncul di mode debug (sebelumnya ikut tampil di mode main, Mac juga).

## Yang berbeda dari Mac / belum
- Kursor game tidak ada (sentuhan); pointer iPad memakai kursor sistem.
- **Audio (bug "suara tidak keluar" diperbaiki 2026-10-06):** AudioToolbox di iOS TIDAK membaca OGG Vorbis (tes `OggPlaybackTests` gagal di simulator: semua BGM/suara/SE senyap; macOS membacanya). Solusi: `VorbisDecoder.swift`, dekoder Ogg Vorbis I murni Swift (floor 1, residu 0/1/2, coupling, blok pendek/panjang; tanpa pustaka luar). Bukti [V]: keluaran **identik sampel demi sampel (±1 LSB)** dengan AudioToolbox di macOS untuk 4 suara + BGM, rekonstruksi MDCT sempurna untuk semua kombinasi blok, kode Huffman cocok dengan contoh spesifikasi. Satu-satunya selisih: AudioToolbox memotong ±128 frame (±3 ms) di awal aliran; kami mengikuti aturan libvorbis. Kecepatan Release (Mac M-series) ±140× waktu nyata (lagu 3 menit ≈ 1,3 dtk) ⇒ BGM didekode di latar belakang (suara/SE kecil didekode seketika). Build iPad WAJIB Release (`build-ipad.sh` sudah begitu; Debug 20–50× lebih lambat). Floor tipe 0 (encoder kuno) tidak didukung ⇒ senyap bila ada [?: tidak ada di korpus yang diuji]. Belum didengar langsung di iPad nyata [?]. `AVAudioSession` kategori playback sudah diset.
- Video (opening/ending): `AVMoviePlayer`. Terbukti lewat gejala [V]: iPadOS **tidak memutar `.mpg` (MPEG-1)** — opening dan ending dilewati diam-diam di iPad (pemakai belum pernah melihat opening sampai bulan Juli; `isFinished` bernilai true bila item gagal). Perbaikan (10 Okt): `scripts/transcode-movies-for-ipad.sh` mengonversi `Movie/*.mpg` ke H.264/AAC `.mp4` (7 berkas ±148 MB dibanding 735 MB, durasi identik) ke folder `../movie-ipad`; `copy-game-to-ipad.sh` menyalin `.mp4` itu ke `Movie/` di iPad; `PlayerEngine.resolveMovie` memakai `Nama.mp4` di iOS bila ada (macOS tetap `.mpg`). Pemutaran `.mp4` di iPad nyata DIKONFIRMASI pemakai (opening berjalan, 10 Okt) [V]; ending belum dilaporkan. `Opening.mpg` hanya diputar di akhir bagian umum (`act_a_op`, sebelum pilih karakter), `Ending_01…06` di akhir rute (Momoyo, Kazuko, Miyako, Yukie, Chris, rute terakhir) — mulai permainan baru untuk melihat opening. `.mpg` lama di iPad (±735 MB) bisa dihapus lewat app Files bila ruang kurang.
- Orientasi: simulator headless tetap menampilkan potret pada tangkapan layar; Info.plist + `requestGeometryUpdate(.landscape)` sudah diset, dicek di perangkat nyata [?].
- Gamepad belum ada.


## Menyalin game: "penyimpanan tidak cukup" walau ruang cukup
Transfer lewat Finder/AirDrop memakai ruang kerja sementara ±sebesar data, jadi 7,3 GB bisa minta ±14 GB dan gagal walau sisa 12 GB (kapasitas iPad 64 GB, iPadOS sendiri memakai ±20 GB). Solusi: `./scripts/copy-game-to-ipad.sh` — menyalin file per file langsung ke container aplikasi lewat kabel (`devicectl device copy to`), hanya butuh ±7,3 GB, ±4 menit [V: diuji 2026-10-06, semua 13 .pac + 7 video, ukuran di iPad cocok]. Folder `font/` (fontsetup.exe untuk Windows) tidak perlu disalin; MotoyaLMaruM.ttf disalin. Bisa diulang bila terputus.

## Bar hitam di bawah layar (2026-10-06)
Laporan pemakai: "tidak full, ada bar hitam di bawah". Penyebab [V: diukur di simulator]: kanvas mengikuti safe area, jadi iPad menyisakan ±20 pt untuk indikator home di bawah (kanvas terdorong ±10 pt ke atas di tangkapan). Perbaikan: `.ignoresSafeArea()` pada kontainer kanvas di iOS (`PlayerView`); sesudahnya bar atas = bar bawah (602 px = 602 px di simulator potret). Catatan: layar iPad Air 10,9" rasionya 1,44:1 sedangkan game 4:3 (1,33:1) dan kanvas dijaga rasionya (permintaan: luar 4:3 hitam) ⇒ di landscape tetap ada bar hitam tipis di KIRI dan KANAN (±4% lebar), bukan di atas/bawah.

## Zona ketuk di area hitam (usulan pemakai, 2026-10-06)
Game asli punya dua bar tepi yang dipicu pointer: bar kontrol (30 px bawah) dan bar quicksave ("the bar on the right side", 30 px kanan; teks `button.dat` 74/75). Di iPad tidak ada hover, jadi: (1) di landscape, area hitam kiri/kanan di luar kanvas 4:3 menjadi tombol ketuk (kiri = bar kontrol, kanan = bar quicksave) agar tidak ada salah-ketuk ke adegan (`PlayerModel.toggleEdgeBar`, `EdgeZoneLayout`); (2) di layar tanpa area hitam (iPad Pro 13" = 4:3 persis, atau potret) strip tepi bawah/kanan di dalam kanvas jadi cadangan (`revealToolbarForTouch`, `revealSaveBarForTouch`; ketukan di strip hanya memunculkan bar, bukan klik). Zona hitam hanya dipasang bila lebarnya ≥ 12 pt (iPad Air 11": ±43 pt tiap sisi [diukur dari rumus, belum di iPad nyata]). Menahan bar lewat zona memakai kunci yang sama dengan tombol kunci bar; ketuk zona lagi untuk melepas. Tidak berlaku saat AUTO/SKIP (bar kontrol), saat opsi quicksave mati, atau saat layar sistem terbuka.

## Quit = tutup aplikasi; galat "Cannot allocate memory" (2026-10-06)
Laporan pemakai di iPad Air: setelah QUIT lalu "Mulai" muncul "Gagal memuat aset: Voice4.pac couldn't be opened … POSIX 12 Cannot allocate memory", dan QUIT sesudah sandiwara tidak menutup aplikasi. Penyebab [V: pesan galat + perhitungan]: arsip `.pac` di-mmap utuh (`CintaiAkuReaderArchive`, `.alwaysMapped`, ±7,3 GB); kembali ke peluncur lalu "Mulai" memetakan ±7,3 GB lagi sementara pemetaan lama belum lepas ⇒ ±14 GB melebihi batas pemetaan iPadOS (gagal di berkas ke-12 dari 13, Voice4.pac). Perbaikan: QUIT kini **mengakhiri proses** (`Launcher.closeApp`: suspend ke layar utama lalu `exit(0)` 0,5 dtk kemudian), tidak lagi kembali ke peluncur ⇒ tidak ada pemuatan ganda; membuka aplikasi lagi memuat dari nol. Uji di simulator [V]: dengan sandiwara dimatikan, proses berakhir < 1 dtk sesudah QUIT diketuk. `exit(0)` dan selector `suspend` bukan jalur resmi App Store; tidak masalah untuk aplikasi pribadi yang dipasang lewat Xcode.
Catatan: "Pilih folder lain…" di peluncur masih memuat ulang arsip di proses yang sama ⇒ bisa memicu galat yang sama bila dipakai setelah game berjalan; belum diubah [?].

## Layar tidak mati sendiri (2026-10-06)
Permintaan: app mencegah tidur bila lama tidak disentuh (mis. membaca dengan AUTO). `ScreenAwake.keepAwake(true)` dipanggil saat `PlayerView` tampil dan `false` saat hilang; di iPad = `UIApplication.isIdleTimerDisabled`. Tes: `ScreenAwakeTests` (hanya meneruskan perubahan). Belum diperiksa di iPad nyata bahwa layar bertahan menyala > waktu kunci otomatis [?]. Konsekuensi: baterai lebih cepat habis selama game dibuka; layar kembali bisa mati normal setelah app ditutup. Mac: belum (tidak diminta).

## Crash acak "force close" di iPad (2026-10-06)
Laporan pemakai: game tiba-tiba tertutup tanpa pemicu jelas. Laporan crash diambil dari iPad (`xcrun devicectl device copy from --domain-type systemCrashLogs`): 3 crash hari itu (20:22, 20:46, 20:50), semuanya `EXC_BREAKPOINT` (jebakan runtime Swift) saat `Data` gagal mengalokasikan buffer — di tiga tempat berbeda (`SceneRenderer.coverImage`, `OggPlayback.riffWAV`, `Inflate.zlibDecode`). Ringkasan memori tiap crash [V]: **MALLOC hanya ±115 MB**, tetapi **`mapped file` 7,1 GB dan total ruang alamat virtual 8,6 GB**. Tidak ada kematian jetsam untuk Majikoi. Kesimpulan: bukan kehabisan RAM, melainkan kehabisan **ruang alamat virtual** per proses karena seluruh 13 arsip (7,3 GB) dipetakan (`mmap`) selamanya; alokasi berikutnya gagal. (Sama dengan galat "Cannot allocate memory" saat pemuatan ganda: ±14 GB.)
- **Perbaikan:** `CintaiAkuReaderArchive` tidak lagi memetakan berkas; membaca per entri dengan `pread` lewat `ArchiveFile` (index: hanya wilayah awal atau ekor berkas). Total ruang alamat turun dari ±8,6 GB ke ±1,x GB.
- **Uji:** `ArchiveMappingTests` (3): membuka seluruh game menambah < 1,5 GB ruang alamat virtual; entri pertama dan terakhir tiap 13 arsip terbaca dengan ukuran benar; `ArchiveFile` membaca rentang tepat/dipotong di akhir berkas. Tes hash arsip lama (CintaiAkuReader) tetap lulus.
- **Belum terbukti di iPad nyata** bahwa crash berhenti [?]; kalau masih ada, ambil laporan crash baru dengan perintah di atas.


## Majikoi S (peluncur adegan) — 2026-10-24
- Folder game S ("Majikoi! Love Me Seriously! S", dengan patch Inggris `Update2–4.pac`) terdeteksi otomatis (`GameAssets.isMajikoiS`: `__global.bin` ada di `Script.pac`) dan memakai profil skrip S (`PlayerEngine+MajikoiS.swift`).
- Boot S menampilkan **peluncur adegan** (`SceneLauncher.swift`): 187 peristiwa dari `event.dat` (tanggal + nama skrip), 12 per halaman, tombol ◀ ▶ (juga gulir), ketuk baris → adegan dimainkan; adegan selesai (skrip pindah ke `System.bin`) atau Esc/klik-kanan-batal → kembali ke peluncur. Menu judul, simpan/muat, konfigurasi, galeri asli S belum ditiru; pakai bar/backlog/auto/skip yang sudah ada.
- Data pemain S ada di folder terpisah `MajikoiSReader` (bendera galeri, pengaturan, baca) agar tidak bercampur dengan game pertama.
- Dua game di Dokumen: pencarian folder mengambil kandidat pertama (urut nama), jadi "Majikoi! Love Me Seriously!" mengalahkan "… S". Untuk S letakkan hanya folder S di Dokumen atau pakai "Pilih Folder Game…" [pemilih dua game belum ada].

## Majikoi S (aplikasi terpisah)
- Target XcodeGen `MajikoiS` (`ios/project.yml`): bundle id `app.cintaiakureader.cintaiaku.ipad.s`, nama "Majikoi S", ikon dari `まじこいＳ.exe`, folder Dokumen sendiri (Files ▸ Di iPad Ini ▸ Majikoi S). Memakai `ios/Majikoi/MajikoiApp.swift` yang sama; kondisi kompilasi `MAJIKOI_S` mengganti nama, petunjuk salin, dan syarat folder (`Effect.pac`).
- Bangun/pasang: `IPAD_APP=s ./scripts/build-ipad.sh sim|device|install <TEAM>`. Build simulator kedua target sudah diuji; belum dipasang ke iPad. Film `.mpg` S dari `Movie/` belum dikonversi untuk iPad (lihat `scripts/transcode-movies-for-ipad.sh`).
