#!/bin/bash
set -e

APP_NAME="GhostType"
BUILD_DIR="build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
MIN_MACOS="12.0"

# Architectures to build. Default is a universal binary (Apple Silicon + Intel).
# Override for a faster local build, e.g.: ARCHS=arm64 ./build.sh
ARCHS="${ARCHS:-arm64 x86_64}"

# Code signing identity. "-" means ad-hoc signing.
# With ad-hoc signing macOS treats every rebuild as a new app, so Accessibility
# permission must be granted again after each build. Use a stable certificate to
# avoid that, e.g.: SIGN_IDENTITY="Apple Development: Your Name (TEAMID)" ./build.sh
# (list yours with: security find-identity -v -p codesigning)
SIGN_IDENTITY="${SIGN_IDENTITY:--}"

echo "🧹 Cleaning previous build..."
rm -rf "$BUILD_DIR"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

echo "📝 Copying Info.plist..."
cp Info.plist.template "$APP_BUNDLE/Contents/Info.plist"

if [ -f "AppIcon.icns" ]; then
    echo "🖼️ Copying App Icon..."
    cp AppIcon.icns "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
else
    echo "⚠️ Warning: AppIcon.icns not found in root directory! You will have a generic icon."
fi

# Menu bar icon (template image; regenerate both with `swift generate_icon.swift`)
for f in MenuBarIcon.png MenuBarIcon@2x.png; do
    [ -f "$f" ] && cp "$f" "$APP_BUNDLE/Contents/Resources/$f"
done

echo "🔨 Compiling Swift code from Sources directory ($ARCHS)..."
SLICES=()
for ARCH in $ARCHS; do
    OUT="$BUILD_DIR/$APP_NAME-$ARCH"
    swiftc Sources/*.swift -parse-as-library -O \
        -target "$ARCH-apple-macos$MIN_MACOS" \
        -o "$OUT"
    SLICES+=("$OUT")
done

lipo -create "${SLICES[@]}" -output "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
rm -f "${SLICES[@]}"
lipo -info "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

echo "🔏 Signing (identity: $SIGN_IDENTITY)..."
if [ "$SIGN_IDENTITY" = "-" ]; then
    codesign --force --sign - "$APP_BUNDLE"
else
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP_BUNDLE"
fi
codesign --verify --strict "$APP_BUNDLE"

echo "📦 Zipping the App for GitHub Release..."
# ditto keeps the code signature and extended attributes intact
ditto -c -k --keepParent "$APP_BUNDLE" "$BUILD_DIR/$APP_NAME.zip"

echo "✅ Build complete! You can find the app and the ZIP for GitHub at $BUILD_DIR"
