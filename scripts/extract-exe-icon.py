#!/usr/bin/env python3
"""Mengambil ikon resmi dari resource Majikoi.exe (hanya dibaca, tidak diubah) lalu membuat PNG 1024×1024 untuk ikon .app.
Pemakaian: extract-exe-icon.py <Majikoi.exe> <out.png>   (butuh Pillow). Ikon yang dipakai: grup 150 (32×32, wajah) memenuhi seluruh kanvas 1024×1024 tanpa border. Gagal → exit 1 supaya make-app.sh memakai ikon cadangan."""
import struct, sys, io
from PIL import Image, ImageDraw

def load_icons(path, group=150):
    d = open(path, 'rb').read()
    pe = struct.unpack_from('<I', d, 0x3c)[0]
    nsec = struct.unpack_from('<H', d, pe + 6)[0]; osz = struct.unpack_from('<H', d, pe + 20)[0]
    opt = pe + 24
    ddoff = opt + (96 if struct.unpack_from('<H', d, opt)[0] == 0x10b else 112)
    rva, _ = struct.unpack_from('<II', d, ddoff + 16)
    if rva == 0: raise SystemExit(1)
    secs = [struct.unpack_from('<8sIIII', d, opt + osz + i * 40)[1:] for i in range(nsec)]  # vs, va, rs, rp
    def off(r):
        for vs, va, rs, rp in secs:
            if va <= r < va + max(vs, rs): return r - va + rp
        raise SystemExit(1)
    base = off(rva)
    def walk(o, path, res):
        nn, ni = struct.unpack_from('<HH', d, o + 12)
        for i in range(nn + ni):
            nm, ofs = struct.unpack_from('<II', d, o + 16 + i * 8)
            if ofs & 0x80000000: walk(base + (ofs & 0x7fffffff), path + [nm], res)
            else:
                r, s, _, _ = struct.unpack_from('<IIII', d, base + ofs); res.append((path + [nm], off(r), s))
    res = []; walk(base, [], res)
    icons = {p[1]: d[o:o + s] for p, o, s in res if p[0] == 3}
    groups = [d[o:o + s] for p, o, s in res if p[0] == 14 and p[1] == group] or [d[o:o + s] for p, o, s in res if p[0] == 14]
    best = None
    for g in groups:
        cnt = struct.unpack_from('<H', g, 4)[0]
        ents = [struct.unpack_from('<BBBBHHIH', g, 6 + i * 14) for i in range(cnt)]
        out = struct.pack('<HHH', 0, 1, cnt); data = b''; o = 6 + 16 * cnt
        for w, h, cc, _, pl, bc, by, idn in ents:
            im = icons[idn]; out += struct.pack('<BBBBHHII', w, h, cc, 0, pl, bc, len(im), o + len(data)); data += im
        ico = Image.open(io.BytesIO(out + data))
        size = max(ico.info.get('sizes', {ico.size}))
        ico.size = size; ico.load()
        if best is None or size[0] > best.size[0]: best = ico.convert('RGBA')
    if best is None: raise SystemExit(1)
    return best

def compose(sprite, out, opaque=False):
    S = 1024  # penuh sampai tepi kanvas, tanpa margin/border; macOS yang membulatkan sudutnya
    big = sprite.resize((S, S), Image.NEAREST)  # piksel tegas, tanpa blur
    if opaque:  # ikon iOS tidak boleh punya kanal alfa
        flat = Image.new('RGB', (S, S), (0, 0, 0)); flat.paste(big, (0, 0), big); big = flat
    big.save(out)

def compose_face(icon, out, opaque=False):
    """Majikoi S: ikon exe-nya sprite chibi seluruh badan (256×256 halus); ambil WAJAH saja (kotak 124 px dari kepala sampai dagu) supaya memenuhi kanvas seperti ikon Majikoi 1; latar = warna rambut gelap."""
    S = 1024
    face = icon.crop((66, 20, 190, 144)).resize((S, S), Image.LANCZOS)
    bg = Image.new('RGBA', (S, S), (36, 31, 34, 255)); bg.alpha_composite(face)
    (bg.convert('RGB') if opaque else bg).save(out)

if __name__ == '__main__':
    args = [a for a in sys.argv[1:] if a not in ('--opaque', '--face')]
    if len(args) != 2: raise SystemExit('pemakaian: extract-exe-icon.py <game.exe> <out.png> [--opaque] [--face]')
    icon = load_icons(args[0])
    (compose_face if '--face' in sys.argv else compose)(icon, args[1], opaque='--opaque' in sys.argv)
