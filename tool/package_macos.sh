#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
target="$repo/target"
app="$repo/build/macos/Build/Products/Release/follow_codex.app"
zip="$target/FollowCodex-macos-app.zip"

cd "$repo"
flutter pub get
flutter build macos --release

mkdir -p "$target"
rm -f "$zip"
ditto -c -k --sequesterRsrc --keepParent "$app" "$zip"
echo "Created $zip"
