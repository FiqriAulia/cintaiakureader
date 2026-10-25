#!/bin/bash
# Menyalin game ke Dokumen aplikasi di iPad (kabel) file per file LANGSUNG ke container, tanpa ruang sementara.
# Finder/AirDrop butuh ruang kerja ±sebesar data (7,3 GB ⇒ ~14 GB) dan gagal "penyimpanan tidak cukup" walau sisa 12 GB; cara ini hanya butuh ±7,3 GB.
# Pemakaian: ./scripts/copy-game-to-ipad.sh [folder-game]   (iPad tersambung, terbuka kuncinya, aplikasi sudah terpasang)
ID=app.cintaiakureader.cintaiaku.ipad
D=$(xcrun devicectl list devices 2>/dev/null | awk '/iPad/ && /available|connected/ {for(i=1;i<=NF;i++) if ($i ~ /^[0-9A-F]{8}-/) {print $i; exit}}')
[ -n "$D" ] || { echo "iPad tidak ditemukan"; exit 1; }
SRC="${1:?pemakaian: copy-game-to-ipad.sh <folder-game>}"; DST="Documents/$(basename "$SRC")"
cd "$SRC" || exit 1
xcrun devicectl device copy to --device $D --domain-type appDataContainer --domain-identifier $ID --source MotoyaLMaruM.ttf --destination "$DST/MotoyaLMaruM.ttf" >/dev/null 2>&1
# Video: iPadOS tidak memutar .mpg (MPEG-1). Bila hasil `transcode-movies-for-ipad.sh` ada (../movie-ipad/Nama.mp4), salin .mp4 itu ke Movie/ di iPad (jauh lebih kecil), selain itu .mpg.
MP4DIR="${MP4DIR:-$(cd "$(dirname "$0")/../.." && pwd)/movie-ipad}"
MOVIES=()
for m in Movie/*.mpg; do b=$(basename "$m" .mpg); if [ -f "$MP4DIR/$b.mp4" ]; then MOVIES+=("$MP4DIR/$b.mp4|Movie/$b.mp4"); else MOVIES+=("$m|$m"); fi; done
LIST=(Script.pac Config.pac Thumbnail.pac Se.pac Visual.pac Bgm.pac Voice2.pac Voice.pac Voice4.pac Face.pac System.pac Voice3.pac Stand.pac)
for item in "${LIST[@]/%/|}" "${MOVIES[@]}"; do
  SRCF="${item%%|*}"; f="${item##*|}"; [ -n "$f" ] || f="$SRCF"
  sz=$(stat -f %z "$SRCF")
  for try in 1 2 3; do
    echo "$(date +%T) salin $f ($((sz/1048576)) MB) percobaan $try"
    if xcrun devicectl device copy to --device $D --domain-type appDataContainer --domain-identifier $ID --source "$SRCF" --destination "$DST/$f" 2>&1 | tail -3; then :; fi
    # verifikasi ukuran di iPad
    got=$(xcrun devicectl device info files --device $D --domain-type appDataContainer --domain-identifier $ID --subdirectory "$DST/$(dirname "$f")" 2>/dev/null | grep -F "$(basename "$f")" | head -1)
    echo "   iPad: $got"
    [ -n "$got" ] && break
  done
done
echo "$(date +%T) SELESAI"
