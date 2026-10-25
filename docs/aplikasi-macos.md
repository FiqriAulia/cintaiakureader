# Aplikasi macOS (Majikoi.app)

## Membuat
```bash
cd <folder repo>
./scripts/make-app.sh          # hasil: build/Majikoi.app (±3,5 MB; aset game TIDAK ikut)
```
Skrip: `swift build -c release`, merakit bundle (`Info.plist`, ikon `AppIcon.icns`: ikon resmi yang dibaca dari resource `Majikoi.exe` oleh `scripts/extract-exe-icon.py` [V: exe punya grup 150 = 32×32 px (wajah) dipakai penuh, diperbesar tanpa blur memenuhi seluruh kanvas 1024 (tanpa border/margin); grup lain 32/48/64 px tidak dipakai]; kalau exe/Pillow tidak ada, jatuh ke `scripts/make-icon.swift` (gambar sendiri). Ikon ini aset game — jangan bagikan .app ke orang lain), tanda tangan ad-hoc (`codesign -s -`), tanpa sandbox. Di Mac lain: klik kanan ▸ Buka (sekali). Versi: `VERSION=1.1 ./scripts/make-app.sh`.

## Memakai
1. Buka `Majikoi.app`. Pertama kali muncul layar **Pilih Folder Game** (atau Berkas ▸ Pilih Folder Game… ⌘O kapan saja). Folder diingat (UserDefaults `gameFolderPath`).
2. Begitu folder terhubung, **game langsung berjalan dari layar judul** (tanpa tombol Boot; tombol itu hanya ada di panel debug).
3. Folder yang dipilih = folder game asli: semua `.pac` (**Script, System, Config, Stand, Face, Visual** wajib; Bgm, Se, Thumbnail, Voice, Voice2–4 dianjurkan), folder `Movie/` (video `.mpg`), `MotoyaLMaruM.ttf` (font). **Tidak perlu GARbro/ekstraksi**; `Majikoi.exe` tidak dibuka.
4. Folder yang tidak lengkap: bila ada yang wajib hilang, layar pemilih menyebut berkasnya; bila hanya yang dianjurkan hilang, game dibuka dengan satu peringatan.
5. Menutup jendela = keluar. Layar penuh: opsi Config 68–70 atau F4. Simpanan, pengaturan, dan tangkapan layar ada di `~/Library/Application Support/MajikoiReader`.
6. Mode pengembang: `Tampilan ▸ Panel Debug` (⌘⌥D), atau jalankan dengan argumen/`CINTAIAKUREADER_GAME_DIR` (panel debug menyala, pemilih dilewati).

## Kode
`Sources/cintaiakureader-player/PlayerApp.swift` (`LauncherView`, pemilih folder, menu), `Sources/CintaiAkuReaderPlayer/GameFolderCheck.swift` (pemeriksaan folder, platform-netral), `PlayerView(model:showDebug:)` (mode main = hanya kanvas). Uji: `GameFolderCheckTests` (4).

## Majikoi S (aplikasi terpisah)
- Target `cintaiakureader-player-s` (`Sources/cintaiakureader-player-s/PlayerApp.swift`): jendela "Majikoi S", folder pilihan disimpan di `gameFolderPathS`, bundle id `app.cintaiakureader.cintaiaku.s`, data (simpanan, bendera, konfigurasi) di `Application Support/MajikoiSReader` (terpisah dari `MajikoiReader`). Folder dianggap Majikoi S bila ada `Effect.pac` (`GameFolderCheck.isMajikoiS`); folder game pertama ditolak dengan pesan jelas.
- Bangun: `./scripts/make-app-s.sh` → `build/Majikoi S.app` (ikon resmi dari `まじこいＳ.exe`, hanya dibaca; ad-hoc signed). Pengembangan: `swift run -c release cintaiakureader-player-s "<folder game S>"` atau env `CINTAIAKUREADER_GAME_DIR`.
- Aplikasi Majikoi (game pertama) tidak berubah; `make-app.sh` kini diparametrisasi (`APP_NAME`, `PRODUCT`, `BUNDLE_ID`, bawaan = sebelumnya).
