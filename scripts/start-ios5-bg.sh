#!/data/data/com.termux/files/usr/bin/bash
export PREFIX=/data/data/com.termux/files/usr
export HOME=/data/data/com.termux/files/home
export PATH="$PREFIX/bin:$PATH"
pkill -TERM -f qemu-system-arm 2>/dev/null || true
for _ in $(seq 1 15); do
    pgrep -f qemu-system-arm >/dev/null 2>&1 || break
    sleep 0.2
done
pkill -9 -f qemu-system-arm 2>/dev/null || true
rm -f "$HOME/ios5-boot.log" "$HOME/ios5-qemu.err"
nohup setsid bash -c '
trap "" HUP
exec /data/data/com.termux/files/home/start-ios5.sh "$@"
' _ "$@" </dev/null >"$HOME/ios5-qemu.err" 2>&1 &
echo "IOS5_PID=$!"
