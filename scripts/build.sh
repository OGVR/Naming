#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
work_dir="$(mktemp -d "${TMPDIR:-/tmp}/naming-build.XXXXXX")"
trap 'rm -rf "$work_dir"' EXIT
app="$work_dir/Naming.app"
sparkle_version="2.10.1"
sparkle_dir="$project_dir/build/sparkle-$sparkle_version"
sparkle_archive="$work_dir/sparkle.tar.xz"
sparkle_sha256="1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27"
if [[ ! -d "$sparkle_dir/Sparkle.framework" ]]; then
  curl -fL "https://github.com/sparkle-project/Sparkle/releases/download/$sparkle_version/Sparkle-$sparkle_version.tar.xz" -o "$sparkle_archive"
  [[ "$(shasum -a 256 "$sparkle_archive" | awk '{print $1}')" == "$sparkle_sha256" ]] || { echo "Sparkle 다운로드 확인에 실패했어요." >&2; exit 1; }
  mkdir -p "$sparkle_dir"
  tar -xJf "$sparkle_archive" -C "$sparkle_dir"
fi
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks"
if [[ -z "${DEVELOPER_DIR:-}" && -x /Library/Developer/CommandLineTools/usr/bin/swiftc ]]; then
  export DEVELOPER_DIR=/Library/Developer/CommandLineTools
fi
swiftc -module-cache-path "$work_dir/module-cache" -parse-as-library -F "$sparkle_dir" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks "$project_dir/Naming.swift" -o "$app/Contents/MacOS/Naming"
ditto "$sparkle_dir/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"
xattr -cr "$app/Contents/Frameworks/Sparkle.framework"
cp "$project_dir/assets/Naming.icns" "$app/Contents/Resources/Naming.icns"
cp "$project_dir/assets/SupportQR.png" "$app/Contents/Resources/SupportQR.png"
cp "$project_dir/Info.plist" "$app/Contents/Info.plist"
codesign --force --deep --sign - "$app"
codesign --verify --strict "$app"
mkdir -p "$project_dir/build"
output_app="${NAMING_OUTPUT_APP:-$project_dir/build/Naming.app}"
if [[ -e "$output_app" ]]; then
  printf '앱이 이미 있습니다: %s\n옮기거나 다른 경로를 지정해 주세요.\n' "$output_app" >&2
  exit 1
fi
ditto "$app" "$output_app"
printf '개발용 앱: %s\n' "$output_app"
