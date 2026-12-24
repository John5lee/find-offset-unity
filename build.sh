#!/bin/bash
# Build NexusOffsetDump.dylib - can macOS + Xcode (iOS SDK).
set -euo pipefail
cd "$(dirname "$0")"
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
xcrun -sdk iphoneos clang -arch arm64 -dynamiclib -fobjc-arc \
  -isysroot "$SDK" -miphoneos-version-min=14.0 \
  -framework Foundation -framework UIKit \
  -framework CoreGraphics -framework QuartzCore \
  -Os -Wl,-x \
  -o NexusOffsetDump.dylib Tweaks/NexusOffsetDump/NexusOffsetDump.m
file NexusOffsetDump.dylib
