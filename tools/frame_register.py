#!/usr/bin/env python3
"""Mengukur rotasi/geser antara dua tangkapan layar (misalnya bingkai game asli dengan bingkai hasil mesin kita) lewat registrasi ECC OpenCV.
Dipakai membuktikan bahwa `0xc2` (sudut berbeda 5° vs 0°) TIDAK mengubah gambar (sudut terukur 0,0°, selisih piksel ~0,8/255).
Perlu: numpy, opencv-python-headless.

  python3 tools/frame_register.py a.png b.png [--mask x0,y0,x1,y1 ...]     # wilayah yang dipakai (bawaan: seluruh gambar); abaikan sprite/jendela pesan
"""
import argparse, sys
import cv2, numpy as np

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('a'); ap.add_argument('b'); ap.add_argument('--mask', action='append', default=[])
    o = ap.parse_args()
    a = cv2.imread(o.a, 0).astype(np.float32); b = cv2.imread(o.b, 0).astype(np.float32)
    mask = np.ones(a.shape, np.uint8)
    if o.mask:
        mask[:] = 0
        for m in o.mask: x0, y0, x1, y1 = map(int, m.split(',')); mask[y0:y1, x0:x1] = 1
    warp = np.eye(2, 3, dtype=np.float32)
    cc, warp = cv2.findTransformECC(a, b, warp, cv2.MOTION_EUCLIDEAN, (cv2.TERM_CRITERIA_EPS | cv2.TERM_CRITERIA_COUNT, 200, 1e-6), mask, 5)
    print(f'korelasi {cc:.4f}  sudut {np.degrees(np.arctan2(warp[1, 0], warp[0, 0])):.2f}°  geser ({warp[0, 2]:.1f}, {warp[1, 2]:.1f})  selisih rata-rata {np.abs(a - b)[mask > 0].mean():.2f}/255')
if __name__ == '__main__': main()
