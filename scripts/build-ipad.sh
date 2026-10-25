#!/bin/bash
# Membangun aplikasi iPad. Pemakaian:
#   ./scripts/build-ipad.sh sim            # bangun + pasang + jalankan di simulator iPad (folder game dari CINTAIAKUREADER_GAME_DIR atau Dokumen simulator)
#   ./scripts/build-ipad.sh install <TEAM> # bangun + pasang ke iPad yang terhubung (kabel/jaringan, sudah dipasangkan); data aplikasi (game, simpanan) TETAP bila dipasang di atas yang lama
#   IPAD_APP=s ./scripts/build-ipad.sh ...  # sama, tetapi untuk aplikasi "Cintai Aku dengan Serius S" (target CintaiAkuS, bundle id app.cintaiakureader.cintaiaku.ipad.s)
#   ./scripts/build-ipad.sh device <TEAM>  # bangun untuk iPad nyata (TEAM = Apple Team ID; Apple ID gratis cukup); lalu pasang lewat Xcode ▸ Window ▸ Devices atau `xcrun devicectl`
# Selalu konfigurasi Release: Debug memperlambat dekode Vorbis (perangkat lunak di iOS) dan penggambaran puluhan kali lipat.
set -euo pipefail
cd "$(dirname "$0")/../ios"
xcodegen generate >/dev/null
MODE="${1:-sim}"
if [ "${IPAD_APP:-}" = "s" ]; then SCHEME=CintaiAkuS; APPNAME="Cintai Aku dengan Serius S"; BUNDLE=app.cintaiakureader.cintaiaku.ipad.s
else SCHEME=CintaiAku; APPNAME=CintaiAku; BUNDLE=app.cintaiakureader.cintaiaku.ipad; fi
if [ "$MODE" = "sim" ]; then
  DEST='platform=iOS Simulator,name=iPad Pro 13-inch (M5)'
  xcodebuild -project CintaiAku.xcodeproj -scheme "$SCHEME" -destination "$DEST" -configuration Release -derivedDataPath build CODE_SIGNING_ALLOWED=NO build | tail -3
  UD=$(xcrun simctl list devices available | grep "iPad Pro 13-inch (M5)" | head -1 | grep -o '[0-9A-F-]\{36\}')
  xcrun simctl boot "$UD" 2>/dev/null || true
  xcrun simctl install "$UD" "build/Build/Products/Release-iphonesimulator/$APPNAME.app"
  xcrun simctl launch "$UD" "$BUNDLE"
else
  TEAM="${2:?isi Team ID: ./scripts/build-ipad.sh device|install ABCDE12345}"
  xcodebuild -project CintaiAku.xcodeproj -scheme "$SCHEME" -destination "${IPAD_DEST:-generic/platform=iOS}" -configuration Release -derivedDataPath build -allowProvisioningUpdates DEVELOPMENT_TEAM="$TEAM" build | tail -3
  echo "OK: ios/build/Build/Products/Release-iphoneos/$APPNAME.app"
  if [ "$MODE" = "install" ]; then
    DEV=$(xcrun devicectl list devices 2>/dev/null | awk '/iPad/ && /available|connected/ {for(i=1;i<=NF;i++) if ($i ~ /^[0-9A-F]{8}-/) {print $i; exit}}')
    [ -n "$DEV" ] || { echo "iPad tidak ditemukan (buka kunci, sambungkan, percayai Mac ini)"; exit 1; }
    xcrun devicectl device install app --device "$DEV" "build/Build/Products/Release-iphoneos/$APPNAME.app" | tail -3
  fi
fi
