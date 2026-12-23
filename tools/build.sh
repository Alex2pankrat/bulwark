#!/usr/bin/env bash
# Builds every distributable into build/ (web also copied to release/web).
#   tools/build.sh [linux|windows|web|android]   (no argument = all four)
# Android needs JAVA_HOME, ANDROID_HOME and a keystore in the environment:
#   GODOT_ANDROID_KEYSTORE_RELEASE_PATH / _USER / _PASSWORD
set -euo pipefail

GODOT="${GODOT:-godot}"
TARGET="${1:-all}"
cd "$(dirname "$0")/.."
# The project version is the single source of truth for artifact names (project.godot
# config/version, kept in sync with export_presets.cfg by tools/check_version.py).
VERSION="$(grep -m1 '^config/version=' project.godot | cut -d'"' -f2)"
test -n "$VERSION"

mkdir -p build/{linux,windows,web,android} release

build() {  # preset, output, extra-args...
  local preset="$1" out="$2"; shift 2
  echo "== $preset -> $out =="
  "$GODOT" --headless --path . --export-release "$preset" "$out" "$@"
}

if [[ "$TARGET" == all || "$TARGET" == linux ]]; then
  build Linux build/linux/bulwark.x86_64
fi
if [[ "$TARGET" == all || "$TARGET" == windows ]]; then
  build Windows build/windows/bulwark.exe
fi
if [[ "$TARGET" == all || "$TARGET" == web ]]; then
  build Web build/web/index.html
  rm -rf release/web && mkdir -p release/web
  cp build/web/* release/web/
  # The exported shell paints the page black; under `keep` aspect that shows as seams around
  # the letterboxed game. Match it to the game's own background so a phone screen looks whole.
  sed -i 's/background-color: black;/background-color: #14181b;/' release/web/index.html
  # Pre-compress the big files so the local preview and any static host ship ~10 MB
  # instead of 40 MB. tools/serve_web.py serves the .gz siblings with Content-Encoding.
  python3 tools/serve_web.py --dir release/web --compress-only
  echo "   web build copied to release/web (serve it with tools/serve_web.py)"
fi
if [[ "$TARGET" == all || "$TARGET" == android ]]; then
  build Android build/android/bulwark.apk
  cp build/android/bulwark.apk "release/bulwark-${VERSION}-android.apk"
  echo "   signed APK copied to release/bulwark-${VERSION}-android.apk"
fi

echo "done"
