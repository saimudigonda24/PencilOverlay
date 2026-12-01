#!/bin/bash
set -e

APP_DIR="PencilOverlay.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp Info.plist "$APP_DIR/Contents/Info.plist"
clang -O2 -fobjc-arc -Wall -Wextra \
  -framework Cocoa -framework Carbon -framework ApplicationServices \
  main.m -o "$APP_DIR/Contents/MacOS/PencilOverlay"

codesign --force --deep --sign - "$APP_DIR"
echo "Built $APP_DIR successfully."
