#!/usr/bin/env python3
"""Alat simpanan asli Majikoi S (`Save%03d.dat`): membaca, menampilkan, dan membuat simpanan percobaan untuk game asli.
Format lengkap: docs/save-format-s.md. Tanpa dependensi di luar pustaka standar Python 3.

  python3 tools/save_s.py dump  Save001.dat                       # metadata, registri, backlog, skrip aktif, ekor
  python3 tools/save_s.py patch --template Save001.dat --script m1_0613_0.bin --label 720 --line 25 \\
        --message "teks bebas" --out Save031.dat                   # simpanan baru di skrip/label lain (layar pinjaman dari template)
  python3 tools/save_s.py fx-saves --template Save001.dat --results hasil-probe.json --out folder/ [--first-slot 40] [--near]
        # satu simpanan per lokasi efek; `hasil-probe.json` dibuat tes FXSiteProbe (lihat docs/panduan-melanjutkan.md)

Yang terbukti di game asli (docs/save-format-s.md): layar saat dimuat dipulihkan dari variabel yang tersimpan (pesan, latar), lanjutan sesudah klik mengikuti label
`スクリプトラベル` di skrip `スクリプトファイル名`; nama skrip lintas-skrip diterima (keluarga skrip dengan 297 variabel).
"""
import argparse, datetime, json, os, re, struct, sys, zlib

# ------------------------------------------------------------------ wadah blok zlib
def blocks(d):
    """Lima blok (`u32 mentah, u32 termampat, zlib`), `u32 n` + n blok vektor, lalu ekor."""
    p = 0
    def blk():
        nonlocal p
        raw, comp = struct.unpack_from('<II', d, p)
        u = b'' if raw == 0 else zlib.decompress(d[p + 8:p + 8 + comp]); p += 8 + comp
        return u
    bl = [blk() for _ in range(5)]
    n, = struct.unpack_from('<I', d, p); p += 4
    vec = [blk() for _ in range(n)]
    return bl, vec, d[p:]

def enc(u): z = zlib.compress(u, 6); return struct.pack('<II', len(u), len(z)) + z
def build(bl, vec, tail): return b''.join(enc(b) for b in bl) + struct.pack('<I', len(vec)) + b''.join(enc(v) for v in vec) + tail

# ------------------------------------------------------------------ tabel bernama [u32 0][u32 n]{nama NUL, i32}
def cp(b): return b.decode('cp932', 'replace')
def named_ints(b, start=0):
    a, n = struct.unpack_from('<II', b, start); pos = start + 8; ents = []
    for _ in range(n):
        e = b.index(b'\0', pos); nm = b[pos:e]; pos = e + 1; v = struct.unpack_from('<i', b, pos)[0]; pos += 4; ents.append([nm, v])
    return a, ents, pos
def put_named(a, ents): return struct.pack('<II', a, len(ents)) + b''.join(nm + b'\0' + struct.pack('<i', v) for nm, v in ents)

def meta(b0):
    """Blok 0: bilangan bernama (waktu simpan, pembicara, …) lalu pasangan string (イベント名, セーブタグ, メッセージ)."""
    a, ints, pos = named_ints(b0, 0)
    m = struct.unpack_from('<I', b0, pos)[0]; pos += 4; strs = []
    for _ in range(m):
        e = b0.index(b'\0', pos); nm = b0[pos:e]; pos = e + 1; e = b0.index(b'\0', pos); v = b0[pos:e]; pos = e + 1; strs.append([nm, v])
    return a, ints, strs, b0[pos:]
def put_meta(a, ints, strs, rest): return put_named(a, ints) + struct.pack('<I', len(strs)) + b''.join(nm + b'\0' + v + b'\0' for nm, v in strs) + rest

def string_pairs(rest):
    """Awal `rest` blok 3 (sesudah registri): `u32 n` + n × (nama NUL, nilai NUL) — メッセージ, 名前, スクリプトファイル名 …"""
    cnt = struct.unpack_from('<I', rest, 0)[0]; p = 4; pairs = []
    for _ in range(cnt):
        e = rest.index(b'\0', p); nm = rest[p:e]; p = e + 1; e = rest.index(b'\0', p); v = rest[p:e]; p = e + 1; pairs.append([nm, v])
    return pairs, p

# ------------------------------------------------------------------ dump
def cmd_dump(a):
    bl, vec, tail = blocks(open(a.file, 'rb').read())
    _, ints, strs, _ = meta(bl[0])
    print('# metadata (bilangan)'); [print(f'  {cp(n)} = {v}') for n, v in ints]
    print('# metadata (string)');  [print(f'  {cp(n)} = {cp(v)!r}') for n, v in strs]
    _, ents, pos = named_ints(bl[3], 0)
    print(f'# registri sistem ({len(ents)} entri)'); [print(f'  {cp(n)} = {v}') for n, v in ents]
    pairs, _ = string_pairs(bl[3][pos:])
    print('# variabel string'); [print(f'  {cp(n)} = {cp(v)!r}') for n, v in pairs]
    print(f'# backlog: {len(bl[4]) // 1040} entri (1040 bita: i32 pembicara, ekspresi, jenis, hitungan-panggilan, teks CP932)')
    for i in range(0, len(bl[4]) - 1039, 1040):
        e = bl[4][i:i + 1040]; h = struct.unpack_from('<4i', e, 0)
        print(f'  {i // 1040:3d} {h} {cp(e[16:].split(b"\0")[0])[:90]!r}')
    print(f'# ekor {tail.hex()}  | blok vektor: {[len(v) for v in vec]}  | gambar kecil {len(bl[1])} bita, gambar slot {len(bl[2])} bita (BGRA 144x108)')

# ------------------------------------------------------------------ patch
def patch(template, out, script=None, label=None, line=None, calls=None, message=None, speaker=None, name='', backlog_from=None, entries=None, now=True):
    bl, vec, tail = blocks(open(template, 'rb').read())
    a, ents, pos = named_ints(bl[3], 0)
    for e in ents:
        n = cp(e[0])
        if n == 'スクリプトラベル' and label is not None: e[1] = label
        elif n == 'スクリプト行数' and line is not None: e[1] = line
        elif n == 'クイックジャンプカウンター' and calls is not None: e[1] = calls
        elif n == 'キャラクター番号' and speaker is not None: e[1] = speaker
    rest = bl[3][pos:]
    pairs, p = string_pairs(rest)
    if script is not None:
        old = next(v for nm, v in pairs if cp(nm) == 'スクリプトファイル名'); new = script.encode()
        assert old in vec[0], 'nama skrip lama tidak ada di blok vektor'
        vec[0] = vec[0].replace(old, new)
        for pr in pairs:
            if cp(pr[0]) == 'スクリプトファイル名': pr[1] = new
    for pr in pairs:
        if cp(pr[0]) == 'メッセージ' and message is not None: pr[1] = message.encode('cp932')
        if cp(pr[0]) == '名前': pr[1] = name.encode('cp932')
    rest = struct.pack('<I', len(pairs)) + b''.join(nm + b'\0' + v + b'\0' for nm, v in pairs) + rest[p:]
    bl[3] = put_named(a, ents) + rest
    if backlog_from:     # salinan k entri pertama backlog dari simpanan lain (harus dari awal skrip yang sama), atau satu entri sintetis
        src = blocks(open(backlog_from, 'rb').read())[0][4]; bl[4] = src[:(entries or len(src) // 1040) * 1040]
    elif message is not None:
        e0 = bytearray(bl[4][:1040] if len(bl[4]) >= 1040 else bytes(1040)); struct.pack_into('<4i', e0, 0, speaker or 0, -1, 1, calls or 1)
        t = message.encode('cp932'); e0[16:1040] = t + b'\0' * (1024 - len(t)); bl[4] = bytes(e0)
    a0, ints, strs, r0 = meta(bl[0])
    tm = datetime.datetime.now(); stamp = {'セーブ年': tm.year, 'セーブ月': tm.month, 'セーブ日': tm.day, 'セーブ時': tm.hour, 'セーブ分': tm.minute, 'セーブ秒': tm.second}
    for e in ints:
        n = cp(e[0])
        if n == 'キャラクター番号' and speaker is not None: e[1] = speaker
        elif now and n in stamp: e[1] = stamp[n]
    for e in strs:
        if cp(e[0]) == 'メッセージ' and message is not None: e[1] = re.sub(r'@v\w+', '', message).replace('@n', ' ').encode('cp932')
    bl[0] = put_meta(a0, ints, strs, r0)
    open(out, 'wb').write(build(bl, vec, tail))

def cmd_patch(a):
    patch(a.template, a.out, a.script, a.label, a.line, a.calls, a.message, a.speaker, a.name, a.backlog_from, a.entries)
    print('ditulis', a.out)

def cmd_fx(a):
    sites = json.load(open(a.results)); slot = a.first_slot; rows = []
    os.makedirs(a.out, exist_ok=True)
    for r in sites:
        key = ('nearLabel', 'nearLine', 'nearClicks') if a.near else ('label', 'line', 'clicks')
        if key[0] not in r: continue
        msg = f"FX{'N' if a.near else ''} 0x{r['fn']} {r['script'].replace('.bin', '')} klik {r[key[2]]}"
        patch(a.template, os.path.join(a.out, f'Save{slot:03d}.dat'), script=r['script'], label=r[key[0]], line=r[key[1]], calls=1, message=msg, speaker=102)
        rows.append((slot, r['fn'], r['script'], r[key[2]], r[key[0]])); slot += 1
    with open(os.path.join(a.out, 'INDEX.md'), 'w') as f:
        f.write('| Slot | Fungsi | Skrip | Klik | Label |\n|---|---|---|---|---|\n')
        for s, fn, sc, cl, lb in rows: f.write(f'| {s} | 0x{fn} | {sc} | {cl} | {lb} |\n')
    print(len(rows), 'simpanan ditulis ke', a.out)

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter); sp = ap.add_subparsers(dest='cmd', required=True)
    d = sp.add_parser('dump'); d.add_argument('file'); d.set_defaults(f=cmd_dump)
    p = sp.add_parser('patch'); p.add_argument('--template', required=True); p.add_argument('--out', required=True); p.add_argument('--script'); p.add_argument('--label', type=int)
    p.add_argument('--line', type=int); p.add_argument('--calls', type=int); p.add_argument('--message'); p.add_argument('--speaker', type=int); p.add_argument('--name', default='')
    p.add_argument('--backlog-from'); p.add_argument('--entries', type=int); p.set_defaults(f=cmd_patch)
    x = sp.add_parser('fx-saves'); x.add_argument('--template', required=True); x.add_argument('--results', required=True); x.add_argument('--out', required=True)
    x.add_argument('--first-slot', type=int, default=40); x.add_argument('--near', action='store_true'); x.set_defaults(f=cmd_fx)
    a = ap.parse_args(); a.f(a)
if __name__ == '__main__': main()
