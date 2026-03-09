#!/bin/bash
set -e

APP_NAME="GhostType"
BUILD_DIR="build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"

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

echo "🔨 Compiling Swift code from Sources directory..."
swiftc Sources/*.swift -o "$APP_BUNDLE/Contents/MacOS/$APP_NAME" -parse-as-library

echo "📦 Zipping the App for GitHub Release..."
cd "$BUILD_DIR"
zip -qry "$APP_NAME.zip" "$APP_NAME.app"
cd ..

echo "✅ Build complete! You can find the app and the reproducible ZIP for GitHub at $BUILD_DIR"
