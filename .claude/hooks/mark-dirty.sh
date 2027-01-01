#!/bin/bash
# Mark build/web UI dirty flags based on the edited file path from Claude Code
# PostToolUse hook JSON on stdin.
set -u

/usr/bin/python3 -c '
import json, pathlib, sys

try:
    payload = json.load(sys.stdin)
except Exception:
    sys.exit(0)

path = payload.get("tool_input", {}).get("file_path", "")
if not path:
    sys.exit(0)

if (
    path.endswith((".swift", ".pbxproj", "Info.plist"))
    or "Assets.xcassets/" in path
):
    pathlib.Path("/tmp/pvogame-dirty").touch()

if "sprites/" in path and path.endswith(".py"):
    pathlib.Path("/tmp/pvogame-webui-dirty").touch()
'
