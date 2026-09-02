#!/bin/zsh

set -euo pipefail

project_dir="${0:A:h}"
build_dir="$project_dir/.build/release"
app_dir="$project_dir/dist/Vintide.app"

cd "$project_dir"
if [[ ! -f "$project_dir/Supporting/AppIcon.icns" || "$project_dir/Supporting/AppIcon.svg" -nt "$project_dir/Supporting/AppIcon.icns" ]]; then
    "$project_dir/make-icon.sh"
fi
swift build -c release

mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources"
cp "$build_dir/Vintide" "$app_dir/Contents/MacOS/Vintide"
cp "$project_dir/Supporting/Info.plist" "$app_dir/Contents/Info.plist"
cp "$project_dir/Supporting/AppIcon.icns" "$app_dir/Contents/Resources/AppIcon.icns"
cp "$project_dir/THIRD_PARTY_NOTICES.md" "$app_dir/Contents/Resources/THIRD_PARTY_NOTICES.md"

build_number="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $build_number" "$app_dir/Contents/Info.plist"

codesign --force --sign - "$app_dir"
echo "$app_dir"
