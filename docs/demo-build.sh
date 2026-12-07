#!/usr/bin/env bash
set -euo pipefail

# Custom build script for Animal Crossing: New Horizons (60 FPS patched).
# Clean runs perform two nxnative passes:
#   1) Initial build to extract game files into *_build/extract/ (skipped once extracted)
#   2) Patch ExeFS/RomFS + update env.txt, then build the final patched .app

NXNATIVE="/Volumes/Development/Projects/nxnative"
GAME_DIR="/Volumes/Development/Games/_sources/Animal Crossing - New Horizons"
KEYS="/Volumes/Development/Games/_sources/prod.keys"
ICON="$GAME_DIR/icon-01006f8002326000.png"
TITLE_ID="01006F8002326000"
APP_NAME="Animal Crossing - New Horizons"
ENV_FILE="$HOME/Library/Application Support/nxnative/$TITLE_ID/env.txt"

cd "$NXNATIVE"
# shellcheck disable=SC1091
source .venv/bin/activate

echo "==> Ensuring Metal Toolchain is installed..."
xcodebuild -downloadComponent MetalToolchain

run_build() {
  python3 scripts/build_ipa_from_nsp.py "$GAME_DIR" \
    -k "$KEYS" \
    --platform mac-app \
    --app-name "$APP_NAME" \
    --icon "$ICON" \
    --title-id "$TITLE_ID"
}

# 1. Extract first if the build folder doesn't exist yet
if [ ! -f "$GAME_DIR/${TITLE_ID}_build/extract/v2228224/ExeFS/main" ]; then
  echo "==> Initial build (extracting game files before patching)..."
  run_build
else
  echo "==> Existing extracted files found; skipping initial extract build."
fi

# 2. Apply tmouh/acnh-60fps (3.0.3) patches idempotently
echo "==> Applying 60 FPS patches..."
python3 "$GAME_DIR/patches/60fps/apply_60fps.py"

# 3. Ensure runtime 60 FPS overrides are in env.txt
mkdir -p "$(dirname "$ENV_FILE")"
touch "$ENV_FILE"
for kv in "DM_FPS_TARGET=60" "DM_PRESENT_INTERVAL=display"; do
  key="${kv%%=*}"
  if grep -q "^${key}=" "$ENV_FILE"; then
    sed -i '' "s|^${key}=.*|${kv}|" "$ENV_FILE"
  else
    printf '%s\n' "$kv" >> "$ENV_FILE"
  fi
done
echo "==> Updated $ENV_FILE"

# 4. Build/pack the Mac app
echo "==> Building patched $APP_NAME.app..."
run_build
