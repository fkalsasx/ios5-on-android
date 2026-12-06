#!/data/data/com.termux/files/usr/bin/bash
# Cortex-A53 / Snapdragon 439 tuned ARM64 Termux build for qemu-ios (iPhone 4 / iOS 5.1.1)
set -euo pipefail

SRC_DIR="${1:-$HOME/qemu-ios}"
BUILD_DIR="${2:-$SRC_DIR/build-redmi8-turbo}"
PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"

pkg update -y
pkg install -y \
  clang ninja meson pkg-config python git glib pixman sdl2 libslirp \
  openssl libandroid-shmem xorgproto libx11 libxtst termux-x11-nightly

CFLAGS_TURBO="-O3 -mcpu=cortex-a53+crc+crypto -mtune=cortex-a53 -fomit-frame-pointer -fno-plt -fno-semantic-interposition -fzero-call-used-regs=skip -fno-stack-protector -ftrivial-auto-var-init=uninitialized -I$PREFIX/include"
LDFLAGS_TURBO="-L$PREFIX/lib -landroid-shmem -lcrypto"

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"
cd "$BUILD_DIR"

CC=clang CXX=clang++ \
CFLAGS="$CFLAGS_TURBO" \
CXXFLAGS="$CFLAGS_TURBO" \
LDFLAGS="$LDFLAGS_TURBO" \
"$SRC_DIR/configure" \
  --target-list=arm-softmmu \
  --enable-sdl \
  --disable-plugins \
  --disable-docs \
  --disable-guest-agent \
  --disable-tools \
  --disable-capstone \
  --disable-vnc \
  --disable-gtk \
  --disable-curses \
  --extra-cflags="$CFLAGS_TURBO" \
  --extra-ldflags="$LDFLAGS_TURBO" \
  -Dqom_cast_debug=false \
  -Doptimization=3 \
  -Dltm_system_egl=true

# Ensure OpenSSL libcrypto is linked alongside libandroid-shmem on Termux
sed -i 's/-landroid-shmem/-landroid-shmem -lcrypto/g' build.ninja

ninja -j"$(nproc)" qemu-system-arm
ls -lh "$BUILD_DIR/qemu-system-arm"
