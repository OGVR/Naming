#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
work_dir="$(mktemp -d "${TMPDIR:-/tmp}/naming-build.XXXXXX")"
trap 'rm -rf "$work_dir"' EXIT
app="$work_dir/Naming.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
if [[ -z "${DEVELOPER_DIR:-}" && -x /Library/Developer/CommandLineTools/usr/bin/swiftc ]]; then
  export DEVELOPER_DIR=/Library/Developer/CommandLineTools
fi
swiftc -module-cache-path "$work_dir/module-cache" -parse-as-library "$project_dir/Naming.swift" -o "$app/Contents/MacOS/Naming"
cp "$project_dir/assets/Naming.icns" "$app/Contents/Resources/Naming.icns"
cp "$project_dir/assets/SupportQR.png" "$app/Contents/Resources/SupportQR.png"
cp "$project_dir/Info.plist" "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
mkdir -p "$project_dir/build"
if [[ -e "$project_dir/build/Naming.app" ]]; then
  printf 'build/Naming.app이 이미 있습니다. 옮기거나 삭제한 후 다시 실행해 주세요.\n' >&2
  exit 1
fi
ditto "$app" "$project_dir/build/Naming.app"
printf '개발용 앱: %s\n' "$project_dir/build/Naming.app"
