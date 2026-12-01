#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_OUT="${APP_OUT:-$SCRIPT_DIR/dist/nxCompile.app}"

mkdir -p "$APP_OUT/Contents/MacOS" "$APP_OUT/Contents/Resources"
cp "$SCRIPT_DIR/Resources/Info.plist" "$APP_OUT/Contents/Info.plist"
cp "$SCRIPT_DIR/Resources/AppIcon.icns" "$APP_OUT/Contents/Resources/AppIcon.icns"

if command -v xcrun >/dev/null 2>&1 && xcrun --find actool >/dev/null 2>&1 && [ -d "$SCRIPT_DIR/Resources/Assets.xcassets" ]; then
  PARTIAL_PLIST="$(mktemp -t nxcompile-actool.XXXXXX.plist)"
  xcrun actool \
    --compile "$APP_OUT/Contents/Resources" \
    --platform macosx \
    --minimum-deployment-target 14.0 \
    --app-icon AppIcon \
    --output-partial-info-plist "$PARTIAL_PLIST" \
    "$SCRIPT_DIR/Resources/Assets.xcassets" >/dev/null
  rm -f "$PARTIAL_PLIST"
fi

SWIFT_FILES=()
while IFS= read -r -d '' file; do
  SWIFT_FILES+=("$file")
done < <(find "$SCRIPT_DIR/Sources" -name '*.swift' -print0 | sort -z)

swiftc -O -parse-as-library -framework SwiftUI -framework AppKit \
  "${SWIFT_FILES[@]}" \
  -o "$APP_OUT/Contents/MacOS/nxCompile"

touch "$APP_OUT"
echo "Built $APP_OUT"
