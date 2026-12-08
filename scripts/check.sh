#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
work_dir="$(mktemp -d "${TMPDIR:-/tmp}/naming-check.XXXXXX")"
trap 'rm -rf "$work_dir"' EXIT
if [[ -z "${DEVELOPER_DIR:-}" && -x /Library/Developer/CommandLineTools/usr/bin/swiftc ]]; then
  export DEVELOPER_DIR=/Library/Developer/CommandLineTools
fi
awk '/^struct WindowCloseHandler: NSViewRepresentable/ { exit } !/^@main struct Namegyeol:/ { print }' "$project_dir/Namegyeol.swift" > "$work_dir/check.swift"
cat "$project_dir/tests/SafetyChecks.swift" >> "$work_dir/check.swift"
export NAMING_TEST_DIR="$work_dir/files"
swiftc -module-cache-path "$work_dir/module-cache" -parse-as-library "$work_dir/check.swift" -o "$work_dir/check"
"$work_dir/check"
