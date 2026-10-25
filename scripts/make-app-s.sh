#!/bin/bash
# Membuat "CintaiAku S.app" (macOS): ./scripts/make-app-s.sh [folder-keluaran]  (bawaan: build/). Ikon resmi dari まじこいＳ.exe (hanya dibaca).
set -euo pipefail
cd "$(dirname "$0")/.."
export ICON_FLAGS="--face"
export APP_NAME="Cintai Aku dengan Serius S" PRODUCT="cintaiakureader-player-s" BUNDLE_ID="app.cintaiakureader.cintaiaku.s"
if [ -z "${GAME_EXE:-}" ]; then
  for d in "$(cd .. && pwd)" "$HOME"; do
    [ -f "$d/Cintai Aku dengan Serius S/Majikoi! Love Me Seriously! S/まじこいＳ.exe" ] && GAME_EXE="$d/Cintai Aku dengan Serius S/Majikoi! Love Me Seriously! S/まじこいＳ.exe" && break
  done
fi
export GAME_EXE="${GAME_EXE:-}"
exec ./scripts/make-app.sh "$@"
