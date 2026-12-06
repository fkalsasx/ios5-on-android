#!/data/data/com.termux/files/usr/bin/bash
# Instant-resume launcher (~5 seconds straight into unlocked 640x960 Retina iOS 5.1.1 Home Screen!)
set -euo pipefail
export PREFIX=/data/data/com.termux/files/usr
export HOME=/data/data/com.termux/files/home
export PATH="$PREFIX/bin:$PATH"

LIVE="$HOME/ios5-n90-live"
GOLDEN="$HOME/ios5-n90-snap"
SNAP=""

if [ "${1:-}" = "--golden" ]; then
    if [ ! -f "$GOLDEN/golden.snap" ]; then
        echo "ERROR: $GOLDEN/golden.snap not found!" >&2
        exit 1
    fi
    pkill -9 -f qemu-system-arm 2>/dev/null || true
    rm -f "$LIVE/resume.snap"
    python3 "$HOME/sparse-copy.py" "$GOLDEN/overlay" "$LIVE/overlay"
    [ -f "$GOLDEN/nor.bin" ] && cp -a "$GOLDEN/nor.bin" "$LIVE/nor.bin"
    SNAP="$GOLDEN/golden.snap"
    ENV_FILE="$GOLDEN/snap.env"
elif [ -f "$LIVE/resume.snap" ]; then
    SNAP="$LIVE/resume.snap"
    ENV_FILE="$LIVE/resume.env"
elif [ -f "$GOLDEN/golden.snap" ]; then
    pkill -9 -f qemu-system-arm 2>/dev/null || true
    python3 "$HOME/sparse-copy.py" "$GOLDEN/overlay" "$LIVE/overlay"
    [ -f "$GOLDEN/nor.bin" ] && cp -a "$GOLDEN/nor.bin" "$LIVE/nor.bin"
    SNAP="$GOLDEN/golden.snap"
    ENV_FILE="$GOLDEN/snap.env"
else
    echo "No snapshot found, falling back to normal cold boot..."
    exec "$HOME/start-ios5-bg.sh"
fi

if [ -n "${ENV_FILE:-}" ] && [ -f "$ENV_FILE" ]; then
    # Load saved PANEL / REFRESH_HZ unless explicitly overridden in env
    SAVED_PANEL=$(grep '^PANEL=' "$ENV_FILE" 2>/dev/null | head -n1 | cut -d= -f2- || true)
    SAVED_HZ=$(grep '^REFRESH_HZ=' "$ENV_FILE" 2>/dev/null | head -n1 | cut -d= -f2- || true)
    export PANEL="${PANEL:-$SAVED_PANEL}"
    export REFRESH_HZ="${REFRESH_HZ:-${SAVED_HZ:-60}}"
fi

export SNAP_FILE="$SNAP"
export REFRESH_HZ="${REFRESH_HZ:-60}"
export BASEBAND="${BASEBAND:-off}"
export IT_GLES_PROF="${IT_GLES_PROF:-0}"
"$HOME/start-ios5-bg.sh"

# Wait for incoming migration load to complete and verify VM is running
python3 - "$SNAP" "$LIVE/resume.snap" <<'PY'
import json, os, socket, sys, time
snap, resume_path = sys.argv[1], sys.argv[2]
sock = "/data/data/com.termux/files/home/ios5-qmp.sock"
deadline = time.time() + 45.0
while time.time() < deadline:
    if os.path.exists(sock):
        try:
            s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            s.settimeout(5)
            s.connect(sock)
            buf = b""
            def rl():
                global buf
                while b"\n" not in buf:
                    buf += s.recv(65536)
                l, buf = buf.split(b"\n", 1)
                return json.loads(l.decode())
            rl()
            def cmd(o):
                s.sendall((json.dumps(o) + "\n").encode())
                while True:
                    m = rl()
                    if "event" not in m: return m
            cmd({"execute": "qmp_capabilities"})
            st = cmd({"execute": "query-status"}).get("return", {})
            if st.get("status") == "inmigrate":
                s.close()
                time.sleep(0.3)
                continue
            if not st.get("running"):
                cmd({"execute": "cont"})
            print("INSTANT_RESUME_READY:", cmd({"execute": "query-status"}).get("return", {}))
            s.close()
            if snap == resume_path and os.path.exists(resume_path):
                os.remove(resume_path)
            sys.exit(0)
        except Exception:
            pass
    time.sleep(0.25)
print("TIMEOUT waiting for instant resume", file=sys.stderr)
sys.exit(1)
PY
