#!/bin/bash
# Packages the built game as "mac-app/build/Zero Hour.app". Contains no EA game files.
# BUILD_DIR: the engine's build folder (default build/macos-vulkan). SIGN_ID: signing identity ("-" = unsigned local use).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; ROOT="$(dirname "$HERE")"
BUILD_DIR="${BUILD_DIR:-$ROOT/build/macos-vulkan}"
BIN="$BUILD_DIR/GeneralsMD/GeneralsXZH"; FONTCONF="$BUILD_DIR/vcpkg_installed/arm64-osx/etc/fonts"
[ -s "$BIN" ] || { echo "No game at $BIN. Run mac-app/build-engine.sh first."; exit 1; }
SIGN_ID="${SIGN_ID:-$(security find-identity -v -p codesigning | awk '/Developer ID Application/{print $2; exit}')}"; SIGN_ID="${SIGN_ID:--}"
mkdir -p "$HERE/build"; STAGE="$(mktemp -d "$HERE/build/stage.XXXXXX")"; trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/Zero Hour.app"; C="$APP/Contents"; mkdir -p "$C/MacOS" "$C/Frameworks" "$C/Resources/fonts" "$C/Resources/Maps"

cp "$BIN" "$C/MacOS/GeneralsXZH"; strip -S "$C/MacOS/GeneralsXZH" 2>/dev/null
python3 -I "$HERE/bundle_libs.py" "$C/MacOS/GeneralsXZH" "$C/Frameworks" \
	"$BUILD_DIR" "$BUILD_DIR/bin" "$BUILD_DIR/_deps/sdl3-build" "$BUILD_DIR/_deps/sdl3_image-build"
MINOS="$(for f in "$C/MacOS/GeneralsXZH" "$C/Frameworks"/*.dylib; do otool -l "$f" | awk '/minos/{print $2; exit}'; done | sort -V | tail -1)"
swiftc -O -swift-version 5 -parse-as-library -target "arm64-apple-macos$MINOS" "$HERE/Launcher.swift" -o "$C/MacOS/Zero Hour"

python3 -I "$ROOT/scripts/tooling/build_big.py" pack "$ROOT/assets/generalsx-big" "$C/Resources/generalsx.big"
cp "$ROOT"/assets/fonts/*.ttf "$ROOT"/assets/fonts/LICENSE.* "$C/Resources/fonts/"
cp -R "$FONTCONF" "$C/Resources/fontconfig"
cp "$ROOT"/LICENSE* "$C/Resources/" 2>/dev/null || true
[ -d "$HERE/maps" ] && cp -R "$HERE/maps/." "$C/Resources/Maps/"
ICONS="$STAGE/AppIcon.iconset"; mkdir "$ICONS"
for s in 16 32 128 256; do
	sips -z $s $s "$ROOT/assets/generalsx-zh_icon.png" --out "$ICONS/icon_${s}x$s.png" >/dev/null
	sips -z $((s*2)) $((s*2)) "$ROOT/assets/generalsx-zh_icon.png" --out "$ICONS/icon_${s}x$s@2x.png" >/dev/null
done
iconutil -c icns "$ICONS" -o "$C/Resources/AppIcon.icns"

cat > "$C/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
	<key>CFBundleName</key><string>Zero Hour</string>
	<key>CFBundleIdentifier</key><string>local.zerohour.mac</string>
	<key>CFBundleExecutable</key><string>Zero Hour</string>
	<key>CFBundleIconFile</key><string>AppIcon</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleShortVersionString</key><string>1.0</string>
	<key>CFBundleVersion</key><string>1</string>
	<key>LSMinimumSystemVersion</key><string>$MINOS</string>
	<key>LSApplicationCategoryType</key><string>public.app-category.strategy-games</string>
	<key>NSHighResolutionCapable</key><true/>
	<key>NSLocalNetworkUsageDescription</key><string>Zero Hour finds other players on your network.</string>
</dict></plist>
PLIST
plutil -lint -s "$C/Info.plist"

if find "$APP" -iname '*.big' ! -name generalsx.big | grep -q .; then echo "Game files found in the app; stopping."; exit 1; fi
sign() { codesign --force --timestamp=none --options runtime --sign "$SIGN_ID" "$@"; }
[ "$SIGN_ID" = "-" ] && sign() { codesign --force --sign - "$@"; }
sign "$C/Frameworks"/*.dylib 2>&1 | grep -v "replacing existing signature" || true
sign "$C/MacOS/GeneralsXZH"; sign "$APP"
codesign --verify --deep --strict "$APP"
OUT="$HERE/build/Zero Hour.app"; rm -rf "$OUT"; mv "$APP" "$OUT"
echo "Built $OUT ($(du -sh "$OUT" | cut -f1 | tr -d ' '), needs macOS $MINOS)"
