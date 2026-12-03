#!/bin/bash
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
sed '/^import NetworkExtension$/d' "$ROOT/SkyLink/Managers/VPNManager.swift" > "$WORK/VPNManager.swift"
xcrun swiftc -parse-as-library "$HERE/Stubs.swift" "$WORK/VPNManager.swift" "$HERE/Test.swift" -o "$WORK/check"
"$WORK/check"
