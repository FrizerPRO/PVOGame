#!/bin/bash
# Rebuild PVOGame and relaunch it on an available iOS Simulator.
# Invoked by the Stop hook (see .claude/settings.json) whenever the
# PostToolUse hook has marked the tree as dirty via /tmp/pvogame-dirty.
#
# Output goes to stderr so the Claude hook machinery can surface it in the UI
# without polluting the model's context (stdout is suppressed by the hook).
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
SCHEME="PVOGame"
BUNDLE_ID="Dick.PVOGame"
PREFERRED_DEVICE="${PVOGAME_SIMULATOR:-}"

cd "$PROJECT_DIR" || { echo "❌ cannot cd to $PROJECT_DIR" >&2; exit 0; }

# Selection priority:
#   1. $PVOGAME_SIMULATOR if set (booted preferred)
#   2. Any already-booted available iPhone simulator
#   3. iPhone 17 Pro if available
#   4. First available iPhone simulator from the newest iOS runtime
SIM_INFO=$(xcrun simctl list devices -j 2>/dev/null \
  | /usr/bin/python3 -c '
import json, re, sys

try:
    data = json.load(sys.stdin)
except Exception:
    sys.exit(0)

preferred = sys.argv[1].strip() if len(sys.argv) > 1 else ""

def runtime_version(runtime_id):
    m = re.search(r"iOS-(\d+)-(\d+)", runtime_id)
    return (int(m.group(1)), int(m.group(2))) if m else (0, 0)

iphones = []
for runtime_id, devices in data.get("devices", {}).items():
    if "iOS" not in runtime_id:
        continue
    ver = runtime_version(runtime_id)
    for d in devices:
        if not d.get("isAvailable"):
            continue
        name = d.get("name", "")
        if "iPhone" not in name:
            continue
        iphones.append((ver, d.get("state") == "Booted", name, d["udid"]))

if not iphones:
    sys.exit(0)

chosen = None
if preferred:
    matches = [x for x in iphones if x[2] == preferred]
    if matches:
        matches.sort(key=lambda x: (x[1], x[0]), reverse=True)
        chosen = matches[0]

if chosen is None:
    booted = [x for x in iphones if x[1]]
    if booted:
        booted.sort(key=lambda x: x[0], reverse=True)
        chosen = booted[0]

if chosen is None:
    p17 = [x for x in iphones if x[2] == "iPhone 17 Pro"]
    if p17:
        p17.sort(key=lambda x: x[0], reverse=True)
        chosen = p17[0]

if chosen is None:
    iphones.sort(key=lambda x: x[0], reverse=True)
    chosen = iphones[0]

print(f"{chosen[3]}\t{chosen[2]}")
' "$PREFERRED_DEVICE")

SIM_ID="${SIM_INFO%%	*}"
DEVICE_NAME="${SIM_INFO#*	}"

if [ -z "$SIM_ID" ]; then
    echo "❌ No available iPhone simulator found" >&2
    exit 0
fi

echo "🔨 PVOGame: building for $DEVICE_NAME ($SIM_ID)..." >&2

LOG=$(mktemp)
if ! xcodebuild \
        -project PVOGame.xcodeproj \
        -scheme "$SCHEME" \
        -destination "platform=iOS Simulator,id=$SIM_ID" \
        -quiet \
        build >"$LOG" 2>&1; then
    echo "❌ Build failed. Last 25 lines:" >&2
    tail -25 "$LOG" >&2
    rm -f "$LOG"
    exit 0
fi
rm -f "$LOG"

APP_PATH=$(xcodebuild \
        -project PVOGame.xcodeproj \
        -scheme "$SCHEME" \
        -destination "platform=iOS Simulator,id=$SIM_ID" \
        -showBuildSettings 2>/dev/null \
    | awk -F' = ' '
        $1 ~ /TARGET_BUILD_DIR$/ { d=$2 }
        $1 ~ /FULL_PRODUCT_NAME$/ { p=$2 }
        END { if (d && p) print d"/"p }
      ')

if [ ! -d "$APP_PATH" ]; then
    echo "❌ Could not locate built .app (got: $APP_PATH)" >&2
    exit 0
fi

open_simulator_gui() {
    local dev_dir xcode_app
    dev_dir="$(xcode-select -p 2>/dev/null || true)"
    xcode_app="${dev_dir%/Contents/Developer}"
    # Xcode 27+ uses DeviceHub.app; Xcode 26 and earlier use Simulator.app.
    if [ -d "$xcode_app/Contents/Applications/DeviceHub.app" ]; then
        open "$xcode_app/Contents/Applications/DeviceHub.app" >/dev/null 2>&1 || true
    elif [ -d "$dev_dir/Applications/Simulator.app" ]; then
        open "$dev_dir/Applications/Simulator.app" >/dev/null 2>&1 || true
    else
        open -a Simulator >/dev/null 2>&1 || true
    fi
}

xcrun simctl boot "$SIM_ID" >/dev/null 2>&1 || true
xcrun simctl terminate "$SIM_ID" "$BUNDLE_ID" >/dev/null 2>&1 || true
if ! xcrun simctl install "$SIM_ID" "$APP_PATH" >/dev/null 2>&1; then
    echo "❌ simctl install failed" >&2
    exit 0
fi
if xcrun simctl launch "$SIM_ID" "$BUNDLE_ID" >/dev/null 2>&1; then
    open_simulator_gui
    echo "✅ PVOGame reinstalled and relaunched on $DEVICE_NAME" >&2
else
    echo "⚠️  install ok, launch failed" >&2
fi
