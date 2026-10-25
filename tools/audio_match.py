#!/usr/bin/env python3
"""Mencocokkan potongan rekaman (WAV mono) dengan berkas audio di arsip `.pac` lewat korelasi silang ternormalisasi (NCC, lewat FFT).
Dipakai menemukan sumber suara intro Majikoi S (docs/script-format.md "suara intro"): suara logo = s201_z1_0001, peringatan 18+ = s001_z6_<MMDD>, BGM judul = bgm_99.
Perlu: numpy, ffmpeg, dan `cintaiakureader-cli` hasil `swift build` (untuk daftar entri).

  ffmpeg -i rekaman.mov -vn -ac 1 -ar 44100 rekaman.wav
  python3 tools/audio_match.py --wav rekaman.wav --seg logo=15.35:16.35 --seg judul=24.85:26.85 \\
          --game "<folder game>" --pac Voice.pac [--glob 's0*_z1_*'] [--workers 6]

Berkas `.pac` bertipe `none` disimpan mentah: offset dan ukuran dari `cintaiakureader-cli list` langsung dibaca tanpa ekstraksi (cepat). NCC ≥ ~0,9 = cocok; < 0,4 = tidak.
"""
import argparse, fnmatch, os, subprocess, sys
from concurrent.futures import ProcessPoolExecutor
import numpy as np

SR = 16000
def decode(b):
    p = subprocess.run(['ffmpeg', '-v', 'error', '-i', 'pipe:0', '-ac', '1', '-ar', str(SR), '-f', 'f32le', '-'], input=b, capture_output=True)
    return np.frombuffer(p.stdout, dtype=np.float32)

def ncc_peak(x, y):
    n = len(x)
    if len(y) < n: return 0.0
    x = x - x.mean(); nx = np.sqrt((x * x).sum()) + 1e-9
    N = 1 << int(np.ceil(np.log2(len(y) + n)))
    c = np.fft.irfft(np.fft.rfft(x[::-1], N) * np.fft.rfft(y, N), N)[n - 1:len(y)]
    cs = np.concatenate([[0], np.cumsum(y.astype(np.float64) ** 2)]); cs1 = np.concatenate([[0], np.cumsum(y.astype(np.float64))])
    ny = np.sqrt(np.maximum(cs[n:] - cs[:-n] - (cs1[n:] - cs1[:-n]) ** 2 / n, 1e-9))
    return float(np.max(c[:len(ny)] / (nx * ny)))

SEGS = {}; PAC = ''
def init(segs, pac):
    global SEGS, PAC; SEGS, PAC = segs, pac
def work(item):
    name, off, size = item
    try:
        with open(PAC, 'rb') as f: f.seek(off); b = f.read(size)
        y = decode(b)
        return name, {k: ncc_peak(x, y) for k, x in SEGS.items()}
    except Exception:
        return name, {}

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--wav', required=True); ap.add_argument('--seg', action='append', required=True, help='nama=detik_mulai:detik_selesai')
    ap.add_argument('--game', required=True); ap.add_argument('--pac', required=True, help='mis. Voice.pac, Se.pac, Bgm.pac')
    ap.add_argument('--cli', default='.build/debug/cintaiakureader-cli'); ap.add_argument('--glob', default='*.ogg'); ap.add_argument('--workers', type=int, default=6)
    ap.add_argument('--min-size', type=int, default=3000); ap.add_argument('--max-size', type=int, default=400000); ap.add_argument('--top', type=int, default=5)
    a = ap.parse_args()
    boot = np.frombuffer(subprocess.run(['ffmpeg', '-v', 'error', '-i', a.wav, '-ac', '1', '-ar', str(SR), '-f', 'f32le', '-'], capture_output=True).stdout, dtype=np.float32)
    segs = {}
    for s in a.seg:
        k, r = s.split('='); t0, t1 = map(float, r.split(':')); segs[k] = boot[int(t0 * SR):int(t1 * SR)]
    pac = os.path.join(a.game, a.pac)
    listing = subprocess.run([a.cli, 'list', a.game], capture_output=True, text=True).stdout.splitlines()
    items = []
    for l in listing:                       # arsip \t offset \t ukuran \t ukuran-asli \t terkompresi \t nama
        c = l.split('\t')
        if len(c) >= 6 and c[0] == a.pac and fnmatch.fnmatch(c[5].lower(), a.glob.lower()) and a.min_size <= int(c[2]) <= a.max_size: items.append((c[5], int(c[1]), int(c[2])))
    print(f'{len(items)} kandidat di {a.pac}', file=sys.stderr)
    best = {k: [] for k in segs}
    with ProcessPoolExecutor(a.workers, initializer=init, initargs=(segs, pac)) as ex:
        for name, r in ex.map(work, items, chunksize=8):
            for k, v in r.items(): best[k].append((v, name))
    for k in segs:
        print(f'\n[{k}]'); [print(f'  {v:.3f}  {n}') for v, n in sorted(best[k], reverse=True)[:a.top]]
if __name__ == '__main__': main()
