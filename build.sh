#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export CLANG_MODULE_CACHE_PATH="$PWD/.build/modules"
export SWIFTPM_MODULECACHE_OVERRIDE="$CLANG_MODULE_CACHE_PATH"
swift build -c release -debug-info-format none "$@"
icons=.build/AppIcon.iconset
mkdir -p "$icons"
for size in 16 32 128 256 512; do
    for scale in 1 2; do
        px=$((size * scale))
        suffix=""
        if [[ "$scale" == 2 ]]; then suffix="@2x"; fi
        sips -z "$px" "$px" Assets/AppIcon.png --out "$icons/icon_${size}x${size}${suffix}.png" >/dev/null
    done
done
swift Scripts/PackIcon.swift "$icons" .build/AppIcon.icns
app=dist/DingDong.app
mkdir -p "$app/Contents/"{MacOS,Resources}
cp .build/release/DingDong .build/DingDong.new
mv -f .build/DingDong.new "$app/Contents/MacOS/DingDong"
cp .build/AppIcon.icns "$app/Contents/Resources/"
cp Info.plist "$app/Contents/"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
touch "$app"
