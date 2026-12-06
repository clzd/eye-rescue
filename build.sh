#!/bin/bash
# Builds "Eye Rescue.app" (Apple Silicon + Intel) into ./build
# Needs Xcode or the Xcode Command Line Tools (run: xcode-select --install)
# Usage: ./build.sh            release build
#        ./build.sh --debug    adds a developer-only --flash-now launch option
set -euo pipefail
cd "$(dirname "$0")"
APP="build/Eye Rescue.app"
FLAGS=(-O -swift-version 5)
[[ "${1:-}" == "--debug" ]] && FLAGS+=(-DDEBUG)
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"
for arch in arm64 x86_64; do
  swiftc "${FLAGS[@]}" -target "$arch-apple-macos13.0" Sources/main.swift -o "build/EyeRescue-$arch"
done
lipo -create build/EyeRescue-arm64 build/EyeRescue-x86_64 -output "$APP/Contents/MacOS/EyeRescue"
rm build/EyeRescue-*
# Ad-hoc signature with the hardened runtime and the App Sandbox turned on.
codesign --force --options runtime --entitlements EyeRescue.entitlements --sign - "$APP"
codesign --verify --strict "$APP"
echo "Built: $(pwd)/$APP"
