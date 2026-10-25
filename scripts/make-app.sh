#!/bin/bash
# Membuat CintaiAku.app (macOS) dari build release: ./scripts/make-app.sh [folder-keluaran]  (bawaan: build/)
# Cintai Aku dengan Serius S: ./scripts/make-app-s.sh (memakai variabel APP_NAME / PRODUCT / BUNDLE_ID / GAME_EXE di bawah; bawaan = game pertama)
# Tanpa sandbox, tanda tangan ad-hoc (cukup untuk dibuka di Mac ini; Mac lain: klik kanan ▸ Buka). Aset game TIDAK dimasukkan ke bundle — folder dipilih saat pertama dibuka.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-build}"
APP_NAME="${APP_NAME:-Majikoi}"
PRODUCT="${PRODUCT:-cintaiakureader-player}"
BUNDLE_ID="${BUNDLE_ID:-app.cintaiakureader.cintaiaku}"
APP="$OUT/$APP_NAME.app"
VERSION="${VERSION:-1.0}"

swift build -c release --product "$PRODUCT"
BIN="$(swift build -c release --product "$PRODUCT" --show-bin-path)/$PRODUCT"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"

# ikon
TMP="$(mktemp -d)"
# ikon resmi dari resource exe game (hanya dibaca); GAME_EXE bisa diubah. Gagal/tak ada → ikon buatan sendiri.
GAME_EXE="${GAME_EXE:-}"   # exe game milik pemakai untuk ikon (opsional)
if [ -f "$GAME_EXE" ] && python3 scripts/extract-exe-icon.py "$GAME_EXE" "$TMP/icon1024.png" ${ICON_FLAGS:-} 2>/dev/null; then
  echo "ikon: resmi dari $GAME_EXE"
else
  echo "ikon: cadangan (exe/Pillow tidak tersedia)"
  swift scripts/make-icon.swift "$TMP/icon1024.png"
fi
mkdir "$TMP/AppIcon.iconset"
for s in 16 32 128 256 512; do
  sips -z $s $s "$TMP/icon1024.png" --out "$TMP/AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$TMP/icon1024.png" --out "$TMP/AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$TMP/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$TMP"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>$APP_NAME</string>
  <key>CFBundleDisplayName</key><string>$APP_NAME</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>$APP_NAME</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.games</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST

codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"
echo "OK: $APP ($(du -sh "$APP" | cut -f1))"
