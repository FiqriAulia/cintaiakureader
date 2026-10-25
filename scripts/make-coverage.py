#!/usr/bin/env python3
"""Membuat grafik coverage terjemahan fungsi skrip (SVG) + tabel (Markdown) dari `docs/coverage.json`.

Data dibuat oleh tes `CoverageReportTests` (hanya nomor fungsi, jumlah panggilan, status — tanpa isi game):
  CINTAIAKUREADER_COVERAGE_OUT=docs/coverage.json CINTAIAKUREADER_GAME_DIR=<game 1> CINTAIAKUREADER_GAME_S_DIR=<edisi S> swift test --filter CoverageReportTests
  python3 scripts/make-coverage.py            # menulis docs/coverage.svg dan docs/coverage.md
Status: V terverifikasi (data/kode/rekaman), K dugaan atau perkiraan (ditandai), N diketahui tanpa efek di player, C efek visual sengaja dilewati,
S diterjemahkan (edisi S; label verifikasi per fungsi tidak dilacak), U belum diterjemahkan.
"""
import json, pathlib, sys
from html import escape

ROOT = pathlib.Path(__file__).resolve().parent.parent
DATA = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "docs/coverage.json"
OUT_SVG, OUT_MD = ROOT / "docs/coverage.svg", ROOT / "docs/coverage.md"
ORDER = ["V", "K", "S", "N", "C", "U"]
LABEL = {"V": "Terverifikasi", "K": "Dugaan / perkiraan", "S": "Diterjemahkan (edisi S)", "N": "Tanpa efek di player", "C": "Efek visual dilewati", "U": "Belum diterjemahkan"}
COLOR = {"V": "#2e9d5b", "K": "#e0a526", "S": "#2a9d9f", "N": "#8a94a6", "C": "#6d7fb3", "U": "#d1495b"}
NAME = {"g1": "Game 1", "s": "Edisi S"}

d = json.loads(DATA.read_text())
games = [g for g in ("g1", "s") if g in d]

def tally(rows):
    f, c = {}, {}
    for _, n, k in rows:
        f[k] = f.get(k, 0) + 1; c[k] = c.get(k, 0) + n
    return f, c

W, PADL, BARW, BARH, GAP = 800, 190, 520, 22, 10
def dot(n): return f"{n:,}".replace(",", ".")
rows_svg, y = [], 70
summary = []
for g in games:
    f, c = tally(d[g]["functions"])
    nf, nc = sum(f.values()), sum(c.values())
    done_f = nf - f.get("U", 0); done_c = nc - c.get("U", 0)
    summary.append((g, d[g]["scripts"], nf, nc, f, c, done_f, done_c))
    rows_svg.append(f'<text x="20" y="{y - 6}" class="h">{escape(NAME[g])} — {d[g]["scripts"]} skrip, {nf} fungsi berbeda, {dot(nc)} panggilan</text>')
    y += 8
    for title, tab, tot, done in (("Fungsi (ID berbeda)", f, nf, done_f), ("Panggilan (bobot pemakaian)", c, nc, done_c)):
        x = PADL
        rows_svg.append(f'<text x="20" y="{y + 16}" class="t">{title}</text>')
        for k in ORDER:
            v = tab.get(k, 0)
            if not v: continue
            w = BARW * v / tot
            rows_svg.append(f'<rect x="{x:.1f}" y="{y}" width="{w:.1f}" height="{BARH}" fill="{COLOR[k]}"><title>{LABEL[k]}: {v}</title></rect>')
            x += w
        rows_svg.append(f'<text x="{PADL + BARW + 10}" y="{y + 16}" class="t">{100 * done / tot:.1f}%</text>')
        y += BARH + GAP
    y += 22
# legenda
lx, ly = 20, y
for k in ORDER:
    if not any(k in s[4] for s in summary): continue
    rows_svg.append(f'<rect x="{lx}" y="{ly}" width="14" height="14" rx="3" fill="{COLOR[k]}"/><text x="{lx + 20}" y="{ly + 12}" class="t">{LABEL[k]}</text>')
    lx += 40 + 7 * len(LABEL[k])
    if lx > W - 160: lx, ly = 20, ly + 22
H = ly + 40
svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" role="img" aria-label="Coverage terjemahan fungsi skrip">
<style>.t{{font:13px -apple-system,Segoe UI,Helvetica,Arial,sans-serif;fill:#1f2933}}.h{{font:600 15px -apple-system,Segoe UI,Helvetica,Arial,sans-serif;fill:#1f2933}}.ti{{font:700 18px -apple-system,Segoe UI,Helvetica,Arial,sans-serif;fill:#1f2933}}</style>
<rect width="{W}" height="{H}" rx="10" fill="#ffffff" stroke="#d5dbe3"/>
<text x="20" y="32" class="ti">Coverage terjemahan fungsi skrip → Swift</text>
{chr(10).join(rows_svg)}
</svg>
'''
OUT_SVG.write_text(svg, encoding="utf-8")

md = ["# Coverage terjemahan fungsi skrip", "", "![coverage](coverage.svg)", "",
      "Dihitung dari seluruh panggilan fungsi di semua skrip tiap game (`CoverageReportTests`); hanya nomor fungsi dan jumlah, tanpa isi game. Pembuat: `scripts/make-coverage.py`.", "",
      "| Game | Skrip | Fungsi berbeda | Sudah diterjemahkan | Panggilan | Tertimbang pemakaian |", "|---|---|---|---|---|---|"]
for g, ns, nf, nc, f, c, df, dc in summary:
    md.append(f"| {NAME[g]} | {ns} | {nf} | {df} ({100 * df / nf:.1f}%) | {dot(nc)} | {100 * dc / nc:.1f}% |")
md += ["", "Keterangan: " + "; ".join(f"**{k}** {LABEL[k].lower()}" for k in ORDER) + ".", ""]
for g in games:
    unsup = sorted([(n, fid) for fid, n, k in d[g]["functions"] if k == "U"], reverse=True)
    if unsup:
        md += [f"## {NAME[g]}: fungsi yang belum diterjemahkan (terbanyak dipanggil)", "", "| ID | Panggilan |", "|---|---|"]
        md += [f"| `0x{fid:x}` | {dot(n)} |" for n, fid in unsup[:20]]
        md.append(f"\n(…dan {max(0, len(unsup) - 20)} lainnya)\n" if len(unsup) > 20 else "")
OUT_MD.write_text("\n".join(md), encoding="utf-8")
print("OK:", OUT_SVG, OUT_MD)
