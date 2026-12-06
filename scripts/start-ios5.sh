#!/data/data/com.termux/files/usr/bin/bash
# Tuned 1-command launcher for real Apple iOS 5.1.1 (iPhone 4 / n90ap / 9B206) on Xiaomi Redmi 8
# Optimized for Snapdragon 439 (8x Cortex-A53, 4 GB RAM) + Termux:X11
set -euo pipefail

export PREFIX=/data/data/com.termux/files/usr
export HOME=/data/data/com.termux/files/home
export PATH="$PREFIX/bin:$PATH"
# IMPORTANT: unset LD_LIBRARY_PATH so Android's Bionic linker namespace allows
# /system/lib64/libEGL.so (hardware Adreno 505 GPU) to resolve libbinder_ndk.so!
unset LD_LIBRARY_PATH
export TMPDIR="$PREFIX/tmp"
# Hardware Adreno 505 OpenGL ES 1.1/2.0/3.2 via Android EGL 1.5
export IT_EGL_DIR="${IT_EGL_DIR:-/system/lib64}"
# Disable synchronous glGetError() stalls after every draw/pointer call (huge FPS boost)
export IT_GLES_STRICT="${IT_GLES_STRICT:-0}"
export IT_GLES_PROF="${IT_GLES_PROF:-0}"

if [ -z "${QEMU:-}" ]; then
    if [ -x "$HOME/qemu-ios/build-redmi8-turbo/qemu-system-arm" ]; then
        QEMU="$HOME/qemu-ios/build-redmi8-turbo/qemu-system-arm"
    else
        QEMU="$HOME/qemu-ios/build-redmi8/qemu-system-arm"
    fi
fi
BASE_DIR="${BASE_DIR:-$HOME/ios5-n90}"
KBOOT="${KBOOT:-$BASE_DIR/kboot.bin}"
LIVE_DIR="${LIVE_DIR:-$HOME/ios5-n90-live}"
OVERLAY_DIR="$LIVE_DIR/overlay"
NOR_RW="$LIVE_DIR/nor.bin"
QMP_SOCK="$HOME/ios5-qmp.sock"
SERIAL_LOG="$HOME/ios5-boot.log"
STDERR_LOG="$HOME/ios5-qemu.err"

REFRESH_HZ="${REFRESH_HZ:-60}"
TB_SIZE="${TB_SIZE:-512}"
IOP_CORE="${IOP_CORE:-on}"
BASEBAND="${BASEBAND:-off}"
PANEL="${PANEL:-}"
HEADLESS="${HEADLESS:-0}"
SNAP_FILE="${SNAP_FILE:-}"

if [ ! -x "$QEMU" ]; then
    echo "ERROR: qemu-system-arm not found at $QEMU" >&2
    exit 1
fi
if [ ! -f "$BASE_DIR/device.lock.json" ]; then
    echo "ERROR: $BASE_DIR/device.lock.json missing (image not prepared yet)" >&2
    exit 1
fi

mkdir -p "$OVERLAY_DIR"
if [ -f "$BASE_DIR/nor.bin" ] && [ ! -f "$NOR_RW" ]; then
    cp "$BASE_DIR/nor.bin" "$NOR_RW"
    chmod 644 "$NOR_RW"
fi

# Read exact identity/machine options from device.lock.json so activation & keybag always match
LOCK_OPTS=$(python3 - "$BASE_DIR/device.lock.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
parts = []
die_id = (d.get("identity") or {}).get("die_id")
if die_id:
    parts.append(f"die-id={die_id}")
mach = d.get("machine") or {}
for k in sorted(mach):
    v = str(mach[k]).replace(",", ",,")
    parts.append(f"{k}={v}")
print(",".join(parts))
PY
)

# Start Termux:X11 display server automatically if not headless
DISP_ARGS=""
if [ "$HEADLESS" = "1" ]; then
    DISP_ARGS="-display none"
else
    export DISPLAY=":0"
    export SDL_VIDEODRIVER=x11
    export SDL_RENDER_DRIVER=software
    export SDL_FRAMEBUFFER_ACCELERATION=0
    export SDL_RENDER_SCALE_QUALITY=0
    export SDL_RENDER_VSYNC=0
    export SDL_HINT_TOUCH_MOUSE_EVENTS=1
    if [ ! -S "$TMPDIR/.X11-unix/X0" ]; then
        pkill -f "termux-x11 :0" 2>/dev/null || true
        if command -v taskset >/dev/null 2>&1; then
            nohup taskset -c 0,1,2,3 termux-x11 :0 -ac >/dev/null 2>&1 &
        else
            nohup termux-x11 :0 -ac >/dev/null 2>&1 &
        fi
        for _ in $(seq 1 30); do
            [ -S "$TMPDIR/.X11-unix/X0" ] && break
            sleep 0.2
        done
    fi
    if command -v termux-x11-preference >/dev/null 2>&1; then
        X11_RES="${PANEL:-640x960}"
        EK_CFG="[[{key: 'PGDN', display: 'VOL-'}, {key: 'PGUP', display: 'VOL+'}, {key: 'HOME', display: '[ HOME ]'}, {key: 'END', display: 'POWER'}, {key: 'KEYBOARD', display: 'KB'}]]"
        termux-x11-preference \
            "displayResolutionMode:custom" \
            "displayResolutionCustom:$X11_RES" \
            "touchMode:Simulated touchscreen" \
            "fullscreen:true" \
            "forceOrientation:portrait" \
            "showAdditionalKbd:true" \
            "additionalKbdVisible:true" \
            "useTermuxEKBarBehaviour:false" \
            "ekbarPosition:bottom" \
            "adjustHeightForEK:false" \
            "opacityEKBar:85" \
            "extra_keys_config:$EK_CFG" >/dev/null 2>&1 || true
    fi
    am start --user 0 -n com.termux.x11/.MainActivity >/dev/null 2>&1 || true
    DISP_ARGS="-display sdl,window-close=off"
fi

# Pin QEMU to the 2.016 GHz Cortex-A53 big cluster (cpu0-3) on Redmi 8
PIN_CMD=""
if command -v taskset >/dev/null 2>&1; then
    PIN_CMD="taskset -c 0,1,2,3"
fi

rm -f "$QMP_SOCK"

MACHINE="iPhone-4,kboot=$KBOOT,nand=$BASE_DIR/nand,nand-overlay=$OVERLAY_DIR,nor-rw=$NOR_RW"
MACHINE="$MACHINE,baseband=$BASEBAND,wifi=on,camera=off,iop-core=$IOP_CORE,gl-renderer=angle"
MACHINE="$MACHINE,usb-cable=on,usb-charger=on,battery-level=100,battery-drain=0,ring-switch=off"
if [ -n "$PANEL" ]; then
    MACHINE="$MACHINE,panel=$PANEL"
fi
if [ -n "$LOCK_OPTS" ]; then
    MACHINE="$MACHINE,$LOCK_OPTS"
fi

CELL_ARGS=""
if [ "$BASEBAND" = "on" ]; then
    CELL_ARGS="-netdev user,id=cell0"
fi

INCOMING_ARGS=""
if [ -n "$SNAP_FILE" ] && [ -f "$SNAP_FILE" ]; then
    INCOMING_ARGS="-incoming file:$SNAP_FILE"
fi

echo "Launching real Apple iOS 5.1.1 (iPhone 4 / 9B206)..."
echo "  QEMU:       $QEMU"
echo "  Base:       $BASE_DIR"
echo "  Live state: $LIVE_DIR"
echo "  Refresh:    ${REFRESH_HZ} Hz | TCG TB: ${TB_SIZE} MiB | IOP: $IOP_CORE | BB: $BASEBAND | Panel: ${PANEL:-native}"
if [ -n "$INCOMING_ARGS" ]; then
    echo "  Instant-resume snapshot: $SNAP_FILE"
fi
echo "  Serial log: $SERIAL_LOG"

exec $PIN_CMD "$QEMU" \
    -M "$MACHINE" \
    -global "driver=s5l8930.display,property=refresh-hz,value=$REFRESH_HZ" \
    -accel "tcg,thread=multi,tb-size=$TB_SIZE" \
    -audio driver=none \
    -netdev user,id=wifi0 \
    $CELL_ARGS \
    -serial "file:$SERIAL_LOG" \
    -qmp "unix:$QMP_SOCK,server=on,wait=off" \
    -no-shutdown \
    $DISP_ARGS \
    $INCOMING_ARGS \
    "$@"
