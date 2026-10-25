#!/bin/bash
# Mengonversi video game (Movie/*.mpg, MPEG-1 + MP2) ke H.264/AAC .mp4 untuk iPad: iPadOS tidak memutar MPEG-1 (opening/ending dilewati diam-diam).
# Hasil di folder keluaran (bawaan ../movie-ipad); skrip penyalinan ke iPad ikut menyalin *.mp4 ke Movie/ di iPad. Berkas game tidak diubah.
# Pemakaian: ./scripts/transcode-movies-for-ipad.sh [folder-game] [folder-keluaran]    (butuh ffmpeg: brew install ffmpeg)
SRC="${1:-$(cd "$(dirname "$0")/../.." && pwd)/Majikoi! Love Me Seriously!}"; OUT="${2:-$(cd "$(dirname "$0")/../.." && pwd)/movie-ipad}"
command -v ffmpeg >/dev/null || { echo "ffmpeg tidak ditemukan (brew install ffmpeg)"; exit 1; }
mkdir -p "$OUT"
for f in "$SRC"/Movie/*.mpg; do
  b=$(basename "$f" .mpg)
  [ -f "$OUT/$b.mp4" ] && { echo "lewati $b (sudah ada)"; continue; }
  echo "$(date +%T) konversi $b"
  ffmpeg -v error -y -i "$f" -c:v libx264 -preset medium -crf 20 -pix_fmt yuv420p -r 30 -c:a aac -b:a 160k -movflags +faststart "$OUT/$b.mp4.tmp.mp4" && mv "$OUT/$b.mp4.tmp.mp4" "$OUT/$b.mp4"
done
echo "$(date +%T) SELESAI → $OUT"; ls -la "$OUT"
