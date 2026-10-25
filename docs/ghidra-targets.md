# Target Ghidra untuk `Majikoi.exe` — status fase 4b

GhidraMCP tersedia di fase 4b (basis `0x400000`; `.text` `0x401000–0x53d5ff`, `.rdata` `0x53e000–0x5691ff`, `.data` `0x56a000–0x74c9bb`).
Temuan lengkap, alamat, dan label ada di [script-format.md §11](script-format.md). Dokumen ini hanya melacak status tiap target dan hasil silang-uji.
`Majikoi.exe` tidak diubah maupun dijalankan; yang diubah hanya anotasi di Ghidra (daftar di §11.14).

## Rumus alamat (dipakai untuk string)
| seksi | raw | VA | rumus raw → VA |
|---|---|---|---|
| `.text` | `0x400` | `0x401000` | VA = raw + `0x400C00` |
| `.rdata` | `0x13ca00` | `0x53e000` | VA = raw + `0x401600` |
| `.data` | `0x167c00` | `0x56a000` | VA = raw + `0x402400` |

String: `Config.pac` `0x14fe9c` → VA `0x55149c`; `Do you want to exit?` `0x14ff9c` → `0x55159c` (dirujuk `CExit_OnClose` `0x41b540`);
`System.dat` `0x150054` → `0x551654` (dirujuk `WinMain_Entry` `0x41bd80`, hanya memeriksa keberadaan); `Save\Script.dat` `0x5531cc`; `Save\Config.dat` `0x5514b0`.

## Status target
| # | target | status | ringkasan (angka di §11) |
|---|---|---|---|
| 1 | interpreter (`CScript`, `CScriptObject`, `CScriptObjectGroup`, `CCallObject`) | **selesai** (kecuali `CScriptObject*` [?]) | VM = `CDecode`; langkah `0x51fa10`; opcode 0–59 lengkap; dispatcher 405 id di `0x43d620` |
| 2 | variabel/flag/penghitung, kondisi dan lompat, penanda 27/28 | **selesai** (`CCounter` [?]) | `names[i]` = variabel i; parameter entri; 2.983 lompatan semua terselesaikan; 5 tabel flag persisten |
| 3 | `CRandom` | **selesai** (rentang `0xc` [D-kuat]) | acak hanya lewat fungsi `0xc`; `act_r` entri 0 terdekode; `act_t` #29 bukan acak |
| 4 | pembaca `system.dat`, `CExit` | **selesai** | kolom 65–70 berpasangan (nama, entri); keluar → `act_r` entri 0 |
| 5 | `CPack` (opsional) | **selesai** | entri pertama menang, kunci tak peka huruf; urutan arsip engine |
| 6 | fungsi bernomor berdampak | **sebagian besar selesai** | `0x15e`, `0x122/123/126/127/13a/13c`, `0xc0/d6/e0–e5/eb/f5`, `0x14`, `0xa`, `0x17b`, `0x4e`: arti dari kode; wujud visual efek [?] |

## Silang-uji prediksi (prediksi fase 4a vs hasil)
| prediksi | hasil |
|---|---|
| Jumlah handler fungsi ≥ 145; `argc` per handler = tabel `cintaiakureader-cli funcs` | cocok sebagian: dispatcher 405 id; script memakai **158** fungsi (13 tersembunyi: hasilnya dipakai); `argc` tetap per fungsi (diuji) |
| `0x159`: 4 argumen, nama = a2, teks = a3 | **cocok** |
| `0x16a`: nama script + id entri, lalu muat script (id ada di tabel entri) | **cocok** |
| `0x180` ↔ `bgm.dat`, `0xae` ↔ `visual.dat`, `0x120` ↔ `stand.dat` | tidak terlihat di kode (argumen register); tetap benar di data (§9) |
| Opcode 7 dan 44 selalu sama jumlahnya; 4 dan 6 juga | **cocok**, dengan penjelasan (CALL + SETLINE; PUSHREG/POPREG) |
| Segmen `act_r` hanya dicapai dari luar (`event.dat` tipe 1) | **tidak lengkap**: entri 0 `act_r` memilih segmen secara acak saat keluar |
| `act_t` entri 29: variasi sapaan acak | **tidak cocok**: pencacah persisten tabel flag 160 indeks 13 |
| `system.dat` kolom 65/67/69 = tiga slot script | **terbukti** (slot 1 boot, 2 kembali ke judul, 3 keluar) |

## Fase 5: disassembly nilai kembali (bagian opsional) — selesai
Detail di [script-format.md §12](script-format.md). Hasil: `0xc` = `((seed>>16)&0x7fff) % a0` → `[0,a0)` **terverifikasi**; `0x15f(i)` = `g_SysRegs[i]`; `0x34`/`0x33` = predikat flag galeri (0 di luar galeri); `0x86/0x87/0x8e` = pembaca properti layer gambar;
`0xa9` mengembalikan **0** (jalur hasil pilihan belum ditemukan). Prediksi fase 4b "rentang `0xc` ∈ [0,n) dugaan-kuat" → **cocok**; "`0x34` = putar dari galeri" → **cocok** (lebih tepat: mode event).

## Fase 6: hasil pilihan, UI judul, `.spm`, overlay — selesai (angka dan label di [script-format.md §13](script-format.md))
| # | target | status | alamat (nama di Ghidra) |
|---|---|---|---|
| A | penulis hasil `0xa9` | **ditemukan** [V] | `CSelectMenuManager_Update` `0x463fb0` (vtable `0x5544e4` slot 0) menulis `CScript+0x1f8` (`−1` batal, `−2` waktu habis, indeks tombol); `Func_a9_RunChoiceMenu` `0x44ae40`, `CSelectMenuManager_ctor` `0x463bc0` |
| A | `0xab` | selesai [V] | `Func_ab_RunLayerMenu` `0x44afe0`, `CSelectButtonManager_ctor` `0x462100` (vftable lewat ctor); hasil = id layer lewat entri callback |
| B | fungsi UI judul | selesai (boot 90/90 didukung; 5 tombol tampil) | handler di `0x43d620`: `0x45` `0x445c20`, `0x6c` `0x448e10`, `0x64` `0x448940`, `0x6e` `0x448ea0`, `0xaf` `0x450310`, `0x2e` `0x44f700`, `0x1e` `0x4095d0`, `0x0` `0x44e700`, `0x17e` `0x442320` |
| C | `.spm` | **tata letak penuh** [V] | `CAnime_Load_Spm` `0x52d850` (pembaca `CFile_ReadN_EAXsize` `0x5243a0`, `CFile_ReadCString` `0x5244a0`); pemanggil `0x41f250` → `0x52f2f0` → `0x52f1a0`; kelas `CStand` yang memakai bagian belum dianalisis [?] |
| D | overlay `0xae` | selesai [K] | `Func_ae_SetBackground` `0x4500d0`, `CVisual_ctor` `0x423600`, `FUN_00431810` |
Silang-uji: "`0xa9` mengembalikan 0 dan hasil lewat jalur tak langsung" (§12) → **cocok**; "`.spm` = geometri per bagian + PNG sebagai bagian/lembar sprite" → **cocok** (badan + bagian kecil untuk karakter; lembar `TitleMenu.png` + potongan `src` untuk tombol).
Perubahan di Ghidra (anotasi saja): rename `CSelectMenuManager_Update`, `CSelectMenuManager_ctor`, `CSelectButtonManager_ctor`, `Func_a9_RunChoiceMenu`, `Func_ab_RunLayerMenu`, `Func_ae_SetBackground`, `CVisual_ctor`, `CAnime_Load_Spm`, `CFile_ReadN_EAXsize`, `CFile_ReadCString`; komentar pada `0x52db2e` dan `0x52e227`.

## Fase 7: jangkar sprite, fungsi tersisa, teks — selesai (detail di [script-format.md §14](script-format.md))
| # | target | status | alamat (nama di Ghidra) |
|---|---|---|---|
| A | posisi sprite | **terverifikasi** (kode + render vs. tangkapan asli) | `Func_120_121_ShowSprite` `0x44b1e0` (signatur dari disassembly `0x43fd00/0x43fd54`: ECX = skala %), `CStand_ctor` `0x4216a0` (vftable `0x551bb4`), `StandPos_GetRow_ESI` `0x4231e0`, data `g_StandPosRows_begin` `0x64b60c` (baris 12 byte), tabel slot sprite `0x6286a8` (stride `0xe4`), `LoadDatTable_Generic_Reader` `0x4101c0`; kunci urutan `+0x98 = (999−CCounter)·100 + 0x3ea + layer` [urutan gambar = dugaan] |
| B | fungsi tersisa | selesai (77 id → 11 id belum didukung) | handler di `0x43d620`: `0x1` → `FUN_00438430` (reset adegan), `0x3/0x4` `0x44ec00/0x44ee70` (layar sistem), `0xe` `0x44f440` (video), `0x84` `FUN_00449630`, `0x81/0x82` `0x4499b0/0x4499f0`, `0x91` `0x449c90`, `0x177` `0x44ac80`, `0x17c` `0x44adc0`, `0xb0/0xb2` `0x450340/0x450510`, `0x131` `0x44cc30`, `0x4f` `0x447000`, `0x7e` `0x4494a0`, `0xc3/0xcf/0xd0/0xd7` `0x4447d0/0x444c10/0x444c50/0x444e30` |
| C | teks | parameter font [V] dari disassembly; ukuran/posisi [K] dari pengukuran | `FUN_00467540` (pembuat bitmap teks; `CreateFontA` `0x46781c`, `GetGlyphOutlineA` `0x467874`), IAT `CreateFontA` `0x53e020`, `GetGlyphOutlineA` `0x53e014`, `GetTextMetricsA` `0x53e018`; `FUN_00445600` = handler `0x159` |
Perubahan di Ghidra (anotasi saja): rename `Func_120_121_ShowSprite`, `CStand_ctor`, `StandPos_GetRow_ESI`, `LoadDatTable_Generic_Reader`, data `g_StandPosRows_begin`.
Silang-uji: "`0x120.a2` 0 = tengah" (fase 5, dugaan) → **tidak tepat**: `a2` = arah masuk; posisi tengah berasal dari layer 57 = `standpos[57]` (400, 600).

## Fase 8: efek berwaktu, transisi, getar, UI — selesai (detail: [script-format.md §15–§16](script-format.md))
| target | status | alamat (nama di Ghidra) |
|---|---|---|
| satuan waktu | [V] `frame = t·3/5` | `Func_0f_Wait` `0x44f570`, `Func_64_ImageAlphaTween` `0x448940`, `CActionObject_StartAlphaTween` `0x478530` |
| keadaan tersembunyi | [V] | `g_SceneHidden` `0x6311b8`, `g_SceneHiddenColor` `0x632160`, `ResetSceneState` `0x438430`, `RestoreSceneState` `0x451f40`; handler transisi `0x4444c0…0x445470` (`Func_ba_TransitionIn`, `Func_bb_TransitionOutBlack`, `Func_bd_TransitionOutWhite`, `Func_e2_TransitionIn`, `Func_e3_TransitionOutBlack`, …) |
| gambar/sprite | [V] struktur | `Func_44_ShowImageFile` `0x445a50`, `Func_4f_ImageMove` `0x447000`, `Func_127` `0x44bfe0`, `Func_131_SpriteShake` `0x44cc30`, `CActionObject_StartShake` `0x477b90`, `CActionObject_UpdateEffects` `0x472470`, `CActionObject_FlushQueue` `0x475c50` |
| UI | [V] | `CControlBar_ctor` `0x481d50`, `CSystemBar_ctor` `0x484080`, `CMessageWindow_ctor` `0x468730`, `Func_2c_AutoSave` `0x4540f0`, `CSelectMenu` (tombol) `0x462e80`; vftable kelas UI/efek di §15.6 |
Catatan: hover tombol pilihan (dua set bagian + penghitung alfa) dan getar layer gambar/latar (id fungsi) belum teridentifikasi.

## Yang masih terbuka
Lihat §11.15, §12 dan §13.4: arti SETLINE (opcode 44), wujud visual efek, arti dword tersisa di `.spm`, jangkar sprite (`standpos.dat`), kelas `CStand`, arti a1/a2 `0xae`, `CCounter`/`CScriptObject*`,
peran bit tunggu minor, urutan antar-patch di `CPack`.
