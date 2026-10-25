#!/usr/bin/env python3
"""Pemeriksa hak cipta: mencocokkan string di repo dengan SELURUH teks cerita game, supaya dialog tidak ikut ter-commit.
Dua langkah (keluaran langkah 1 adalah teks game: jangan di-commit, simpan di luar repo):

  python3 tools/game_text_scan.py dump --game "<folder game>" --out /tmp/korpus [--game "<folder game S>" ...]    # `cintaiakureader-cli text` tiap skrip
  python3 tools/game_text_scan.py scan --corpus /tmp/korpus --repo .                                                # daftar string repo yang ada di game

Yang dicek: string berkutip "…" / `…` / 「…」 sepanjang ≥ 16 karakter (≥ 14 setelah tag @… dibuang). Hasil berupa label UI pendek dan nama berkas aset boleh diabaikan;
kalimat cerita harus diganti placeholder (`scripts/make-public-copy.py` punya daftar `DIALOGUE` yang menggantinya otomatis).
"""
import argparse, glob, os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

CAND = re.compile(r'''(?:"([^"\n]{16,})"|`([^`\n]{16,})`|「([^」\n]{6,})」)''')
def norm(t): return re.sub(r'\s+', ' ', re.sub(r'@[a-zA-Z]([0-9a-fA-F]{2,4})?', '', t)).strip().lower()

def dump(a):
    os.makedirs(a.out, exist_ok=True); jobs = []
    for gi, g in enumerate(a.game):
        out = subprocess.run([a.cli, 'list', g], capture_output=True, text=True).stdout
        for n in sorted({l.split('\t')[-1] for l in out.splitlines() if l.lower().endswith('.bin') and not l.startswith('#')}): jobs.append((gi, g, n))
    def run(j):
        gi, g, n = j
        open(os.path.join(a.out, f'g{gi}__{n}.txt'), 'w', encoding='utf-8').write(subprocess.run([a.cli, 'text', g, n], capture_output=True, text=True).stdout)
    with ThreadPoolExecutor(6) as ex: list(ex.map(run, jobs))
    print(len(jobs), 'skrip →', a.out)

def scan(a):
    big = []
    for f in glob.glob(os.path.join(a.corpus, '*.txt')):
        for l in open(f, encoding='utf-8', errors='ignore'):
            t = norm(l.rstrip('\n').split(' | ')[-1])
            if len(t) >= 14: big.append(t)
    corpus = '\n'.join(big); hits = {}
    for dp, dn, fn in os.walk(a.repo):
        dn[:] = [d for d in dn if d not in ('.build', 'build', '.git')]
        for f in fn:
            p = os.path.join(dp, f)
            try: s = open(p, encoding='utf-8').read()
            except Exception: continue
            for m in CAND.finditer(s):
                t = next(g for g in m.groups() if g); n = norm(t)
                if len(n) >= 14 and re.search(r'[a-z぀-鿿]', n) and n in corpus: hits.setdefault(p, []).append(t[:90])
    for p, v in sorted(hits.items()):
        print(len(v), p); [print('    ', repr(t)) for t in v[:40]]
    print('selesai:', sum(len(v) for v in hits.values()), 'cocok di', len(hits), 'berkas')

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter); sp = ap.add_subparsers(dest='cmd', required=True)
    d = sp.add_parser('dump'); d.add_argument('--game', action='append', required=True); d.add_argument('--out', required=True); d.add_argument('--cli', default='.build/debug/cintaiakureader-cli'); d.set_defaults(f=dump)
    s = sp.add_parser('scan'); s.add_argument('--corpus', required=True); s.add_argument('--repo', default='.'); s.set_defaults(f=scan)
    a = ap.parse_args(); a.f(a)
if __name__ == '__main__': main()
