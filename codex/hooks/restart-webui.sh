#!/bin/bash
# Restart each running sprites/web_ui.py instance on its original --port.
# No-op if none are running. Run this manually after editing sprites/*.py when
# the in-memory Python module in a running web UI server is stale.
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
DEFAULT_PORT=8765
LOG="/tmp/pvogame-webui.log"
PYTHON_BIN="$PROJECT_DIR/sprites/.venv/bin/python3"
if [ ! -x "$PYTHON_BIN" ]; then
    PYTHON_BIN="python3"
fi

cd "$PROJECT_DIR" || { echo "[ERROR] cannot cd to $PROJECT_DIR" >&2; exit 0; }

PIDS=$(pgrep -f 'sprites/web_ui.py' || true)
if [ -z "$PIDS" ]; then
    echo "  web_ui not running; nothing to restart" >&2
    exit 0
fi

INSTANCES=()
for pid in $PIDS; do
    port=$(ps -p "$pid" -o command= 2>/dev/null \
            | /usr/bin/grep -oE -- '--port[= ][0-9]+' \
            | /usr/bin/head -n1 \
            | /usr/bin/awk -F'[= ]' '{print $NF}')
    port=${port:-$DEFAULT_PORT}
    INSTANCES+=("$pid:$port")
done

echo "  restarting ${#INSTANCES[@]} web_ui instance(s): ${INSTANCES[*]}" >&2

for inst in "${INSTANCES[@]}"; do
    pid="${inst%%:*}"
    kill "$pid" 2>/dev/null || true
done
sleep 1
for inst in "${INSTANCES[@]}"; do
    pid="${inst%%:*}"
    if kill -0 "$pid" 2>/dev/null; then
        kill -9 "$pid" 2>/dev/null || true
    fi
done
sleep 1

NEW_PIDS=()
for inst in "${INSTANCES[@]}"; do
    port="${inst#*:}"
    nohup "$PYTHON_BIN" "$PROJECT_DIR/sprites/web_ui.py" --port "$port" --no-browser \
        >>"$LOG" 2>&1 &
    new_pid=$!
    disown "$new_pid" 2>/dev/null || true
    NEW_PIDS+=("$new_pid:$port")
done

sleep 1
ok=0
for entry in "${NEW_PIDS[@]}"; do
    pid="${entry%%:*}"
    port="${entry#*:}"
    for i in 1 2 3 4 5; do
        if curl -fs -o /dev/null "http://127.0.0.1:$port/api/status" 2>/dev/null; then
            echo "  [OK] PID $pid on port $port is healthy" >&2
            ok=$((ok+1))
            break
        fi
        sleep 1
    done
    if ! curl -fs -o /dev/null "http://127.0.0.1:$port/api/status" 2>/dev/null; then
        echo "  [WARN] PID $pid on port $port health check timed out (see $LOG)" >&2
    fi
done

echo "  restart summary: ${ok}/${#NEW_PIDS[@]} healthy" >&2
exit 0
