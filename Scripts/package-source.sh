#!/bin/bash
# Build a source archive from an explicit list, independent of Git metadata.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
name="DingDong-$version"
mkdir -p dist
stage=$(mktemp -d "$PWD/dist/.source.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
files=(
  .gitignore .github/workflows/ci.yml .github/PULL_REQUEST_TEMPLATE.md
  LICENSE README.md README.en.md DISCLAIMER.md CONTRIBUTING.md SECURITY.md
  Info.plist Package.swift build.sh Assets/AppIcon.png Assets/Morning.jpg Assets/OffDuty.jpg
  Scripts/PackIcon.swift Scripts/package-source.sh
  Sources/DingDong/*.swift Sources/Engine/*.swift Tests/EngineTests/*.swift
)
for file in "${files[@]}"; do
    [[ -f "$file" && ! -L "$file" ]] || { echo "Invalid source: $file" >&2; exit 1; }
    mkdir -p "$stage/$name/$(dirname "$file")"
    cp -p "$file" "$stage/$name/$file"
done
(cd "$stage" && zip -q -X -r "$name-source.zip" "$name" && unzip -tq "$name-source.zip")
mv "$stage/$name-source.zip" dist/
shasum -a 256 "dist/$name-source.zip"
