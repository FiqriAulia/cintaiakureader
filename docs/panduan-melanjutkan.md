# Panduan melanjutkan: edisi S dan perbaikan bug game pertama

Untuk siapa pun yang ingin meneruskan proyek ini sendiri. Repo hanya berisi engine; **game harus Anda sediakan** (salinan sah). Semua alat di sini bekerja dengan folder game milik Anda dan tidak mengirim apa pun ke luar.
Indeks pemetaan dan tabel: [`pemetaan-dan-tabel.md`](pemetaan-dan-tabel.md). Label keyakinan: **V** terverifikasi, **K** dugaan kuat, **D** dugaan, **?** belum diketahui. Naikkan label hanya dengan bukti baru (kode exe, data, atau perbandingan dengan game asli) dan catat buktinya di komentar atau dokumen.

## 1. Menyiapkan lingkungan

| Perlu | Untuk |
|---|---|
| macOS 13+, Xcode 15+ (Swift 5.9) | membangun dan menjalankan |
| `xcodegen` (`brew install xcodegen`) | proyek iPad (`ios/`) |
| `ffmpeg`, Python 3 (+ `numpy`, `opencv-python-headless` untuk alat gambar/suara) | analisis rekaman |
| Ghidra + plugin server (port 8080) | membaca exe game (opsional) |
| Game asli, dan untuk membandingkan: PC Windows (atau emulator) yang menjalankannya | acuan perilaku |

```bash
export CINTAIAKUREADER_GAME_DIR="/jalur/game-pertama"       # berisi Script.pac, System.pac, ...
export CINTAIAKUREADER_GAME_S_DIR="/jalur/edisi-S"          # berisi Script.pac, Effect.pac, Update2.pac, ...
swift build && swift test                         # tanpa game: tes yang butuh game dilewati
swift run cintaiakureader-cli                               # bantuan: list, text, dump, disasm, extract, tables, systemdat, ...
```
Mulai aplikasi: `./scripts/make-app.sh` (game pertama) atau `./scripts/make-app-s.sh` (edisi S); iPad: `./scripts/build-ipad.sh` (lihat `aplikasi-ipad.md`).

## 2. Peta kode

| Lokasi | Peran |
|---|---|
| `Sources/CintaiAkuReader` | pembaca arsip `.pac`, `.dat`/`.spm`/`.nmv`, parser skrip dan mesin virtual (`ScriptVM`), tabel aset (`AssetTables`) |
| `PlayerEngine.swift` | status mesin, tabel `handle()` fungsi game pertama, pesan, pilihan, simpan/muat |
| `PlayerEngine+Effects.swift`, `Effects.swift` | efek berwaktu: tween, getar, zoom, gelombang |
| `PlayerEngine+MajikoiS.swift` | **edisi S**: `callS()` — ruang id fungsi S dan terjemahannya (banyak yang diteruskan ke `callCore` dengan id game pertama) |
| `PlayerSupport.swift` | **tabel dukungan fungsi** (`verified/approximated/cut/noop`): fungsi yang tidak terdaftar di sini tidak dijalankan |
| `PlayerEngine+OriginalSlot.swift`, `OriginalSaveImport.swift` | simpanan asli S: pembaca dan pemutaran ulang sampai label |
| `SceneRenderer.swift` | penggambar adegan 800×600 (latar, sprite, objek, pesan, efek tingkat adegan) |
| `GameAssets.swift`, `GameUI.swift` | resolver aset, tabel `button.dat`/`Interface.spm`, gambar elemen UI |
| `ConfigUI.swift`, `ConfigMapS.swift`, `PlayerSettings.swift`, `InputMap.swift`, `GamepadInput.swift` | layar Config, pemetaan Config S, pengaturan, masukan |
| `PlayerModel*.swift`, `PlayerView.swift` | model SwiftUI, layar sistem di kanvas, penangan pointer/keyboard |
| `Tests/` | tes unit dan **probe** (env-gated; daftar di `SProbeToolsTests.swift`) |

Aturan praktis: fungsi skrip baru di game pertama → tambahkan di `handle()` **dan** `PlayerSupport`; fungsi edisi S → tambahkan `case` di `callS()` (id S tidak lewat tabel `PlayerSupport`).

## 3. Memperbaiki bug game pertama

1. **Reproduksi** di game asli dan di aplikasi ini; rekam keduanya bila visual. Bandingkan bingkai yang sama dengan `tools/frame_register.py` (rotasi/geser terukur + selisih piksel).
2. **Cari fungsi pelakunya**: `cintaiakureader-cli dump <game> <skrip.bin>` mencetak tiap CALL dengan argumen; `cintaiakureader-cli text <game> <skrip.bin>` mencetak teks; `docs/script-format.md` memuat arti fungsi dan labelnya.
3. **Tulis tes** yang gagal (probe env-gated bila butuh game), perbaiki, jalankan seluruh `swift test`. Banyak bug lama berasal dari penggambaran per-sel sprite, urutan tween, dan penantian efek — lihat `SpriteSettleAuditTests` dan `BugClassAuditTests`.
4. **Tulis bukti** di komentar atau dokumen, dan naikkan label jika perlu. Daftar butir berlabel dugaan: `grep -rn "\[D\]\|DUGAAN" Sources` (±150 baris; kelompoknya: yang terkait exe bisa dicek di Ghidra, yang terkait data bisa dicek dari berkas, sisanya butuh rekaman).
5. Tabel dukungan dan grafik cakupan: `swift test --filter CoverageReportTests` + `python3 scripts/make-coverage.py` (lihat `coverage.md`).

## 4. Melanjutkan edisi S

Status per fungsi: `coverage.md` (101 dari 169 fungsi berbeda sudah ada penanganannya; 68 belum, terutama efek layar dan objek). Prioritas yang kami ketahui:

1. **`0xc2…0xc6` (efek layar)** — bungkusnya sudah dibongkar: `0xc2(waktu, n, tunggu)` mengisi satu kanal tween ke `256/(n+1)` dan tidak memutar apa pun (sudut selalu 0); `0xc3` dan `0xc4` memakai fungsi yang sama (`FUN_0051ee90`, sudut diteruskan lewat register EAX), `0xc5` → `FUN_0051ec80` (kanal `0x83e790`/`0x83e878`), `0xc6` → `FUN_0051eb90` (kanal `0x83f6f8`). Bentuk visual ada di kompositor `FUN_004f16f0` (kanal `0x83e4d8`, `0x83e5c0`, `0x83e6a8`, sudut `DAT_008295a4`). **Belum ada rekaman yang menunjukkan efeknya** dengan jelas; `0xc2` tidak terlihat di rekaman (sudut terukur 0,0°, selisih 0,8/255). Mulailah dengan menemukan adegan yang jelas terpengaruh (§5, simpanan percobaan).
2. **`0xfb`, `0x136`, `0x138`** — sudah ada perkiraan (bayangan sprite membesar; getar objek). Bandingkan dengan game asli per fungsi dan naikkan labelnya atau koreksi. Peran argumen `a3/a4/t1` pada `0xfb` belum terpecahkan.
3. **Fungsi belum didukung** — daftar terurut jumlah panggilan di `coverage.md` (`0x8d/0x9b` ±10.000 panggilan, `0x18d/0x18e`, `0x183`, ...). Banyak yang efek objek yang aman dilewati; periksa dulu apakah ada yang berdampak pada alur.
4. **Efek kecepatan suara**, dan beberapa opsi Config khusus S (`ConfigMapS` hanya memetakan; tidak semua opsi punya konsumen).
5. **Menulis simpanan untuk game asli**: posisi (label), pesan, nama skrip, dan latar/sprite yang tersimpan sudah terbukti (`save-format-s.md`); isi tabel variabel di blok 3 dan blok ekor belum dipetakan sehingga adegan penuh belum bisa ditulis.
6. **iPad**: film `.mpg` S belum ditranskode (`scripts/transcode-movies-for-ipad.sh` untuk game pertama).

## 5. Resep analisis yang sudah terbukti

**Simpanan percobaan untuk game asli** (menguji satu efek tanpa memainkan dari awal):
1. Jalankan probe `SProbeFXSites` (`CINTAIAKUREADER_FX=sites.json CINTAIAKUREADER_FX_OUT=hasil.json swift test --filter SProbeFXSites`); `sites.json` = daftar `{fn, script, idx, nth}` (mis. dari `cintaiakureader-cli dump | grep "func=0xc2 "`).
2. `python3 tools/save_s.py fx-saves --template <Save001.dat milik Anda> --results hasil.json --out saves/ [--near]` — membuat `Save040…`; salin ke folder `Save` game asli dan muat di game. `--near` = titik ±3 klik sebelum efek; tanpa itu = awal adegan (skrip membangun latar dan sprite sendiri).
3. Perilaku muat asli yang terbukti: layar saat dimuat berasal dari variabel yang tersimpan, **lanjutan sesudah klik mengikuti label**. Layar awal boleh tampak janggal; yang diincar adalah efek sesudah diklik.

**Mengidentifikasi suara/BGM dari rekaman** (cara suara intro S ditemukan): rekam game asli dengan suara → `ffmpeg -i rekaman.mov -vn -ac 1 -ar 44100 rekaman.wav` → `python3 tools/audio_match.py --wav rekaman.wav --seg logo=15.35:16.35 --game <folder> --pac Voice.pac`. NCC ≥ 0,9 = cocok.

**Membandingkan bingkai**: `ffmpeg -ss <detik> -i rekaman.mov -frames:v 1 f.png`, lalu `tools/frame_register.py a.png b.png --mask x0,y0,x1,y1` (batasi ke area latar agar sprite/jendela pesan tidak mengganggu).

**Membaca exe**: server Ghidra harus hidup di `127.0.0.1:8080`. Penyalur fungsi game pertama `0x43d620`; penyalur S `FUN_00570b70` (satu `switch` per id; panggilan efek layar di `0x575321…0x575513`). Daftar sasaran: `ghidra-targets.md`. Dekompilasi fungsi dengan parameter register (thiscall/`in_EAX`) sering salah baca argumen — cek juga disassembly.

**Menjalankan game asli di Windows dengan Locale Emulator** (perlu untuk membandingkan): `LEProc.exe -run "<exe game>"`; untuk hak admin tanpa pop-up UAC buat task terjadwal "Run with highest privileges" yang menjalankan perintah itu, lalu panggil `schtasks /run /tn <nama>`.

## 6. Sebelum commit (hak cipta)

Repo ini sengaja tanpa aset dan teks game. Sebelum commit:
```bash
python3 tools/game_text_scan.py dump --game "<game 1>" --game "<edisi S>" --out /tmp/korpus     # simpan di luar repo
python3 tools/game_text_scan.py scan --corpus /tmp/korpus --repo .                                # string repo yang ada di game
```
Label UI pendek dan nama berkas aset boleh; kalimat cerita, gambar, suara, simpanan, dan dump tabel bertulisan game tidak boleh. `.gitignore` sudah menolak `*.pac *.dat *.png *.ogg *.mov` dan sejenisnya.
