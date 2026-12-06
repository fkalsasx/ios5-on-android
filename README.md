# Genuine Apple iOS 5.1.1 Running Natively at 30–60 FPS on a Budget Android Phone (Redmi 8 / Snapdragon 439)

Running **real Apple iOS 5.1.1 (`9B206`, iPhone 4 / `n90ap`)** locally on a 6-year-old budget **Xiaomi Redmi 8** (`Snapdragon 439` / Cortex-A53 + `Adreno 505` + 4 GB RAM) inside **Termux + Termux:X11**, with hardware-accelerated PowerVR SGX535 → Adreno OpenGL ES 3.2 translation, **30–60 FPS** native `640×960` Retina UI, **4.66-second instant snapshot resume**, and a working physical bezel bar (`VOL- | VOL+ | [ HOME ] | POWER | KB`).

> **No cloud streaming. No PC tethering. No Android launcher/skin.** This boots the real ARMv7 XNU kernel, CoreAnimation, and SpringBoard directly on the phone's own CPU and GPU via a heavily optimized ARM64 build of [`samhenrigold/qemu-ios`](https://github.com/samhenrigold/qemu-ios).

<p align="center">
  <img src="screenshots/ios5-home-retina.png" width="240" alt="iOS 5.1.1 Retina Home Screen" />
  <img src="screenshots/ios5-multitasking.png" width="240" alt="iOS 5.1.1 Multitasking Dock" />
  <img src="screenshots/ios5-volume-hud.png" width="240" alt="iOS 5.1.1 Ringer Volume HUD" />
</p>

---

## Target Hardware & Measured Benchmarks

**Device:** Xiaomi Redmi 8 (`olive` / `Mi439`) — Snapdragon 439 (4× Cortex-A53 @ 2.016 GHz + 4× Cortex-A53 @ 1.459 GHz), Adreno 505 GPU (OpenGL ES 3.2), 4 GB RAM, Android 13 (`crDroid 9.10`), Termux + Termux:X11.

| Metric | Measured Result (`640×960` Native Retina, 60 Hz) |
| --- | --- |
| Home Screen swipe (Page 1 ↔ Page 2) | **34.2 FPS mean / 57.5 FPS median** (`min 11.3 ms`, `p90 66.5 ms`) |
| Settings momentum scroll | **38.9 FPS mean / 58.0 FPS median** (`min 14.0 ms`, `p90 50.3 ms`) |
| Instant snapshot resume (cold → unlocked Home) | **4.66 seconds** (v9 GLES snapshot, zero FBO errors) |
| Software FPU / NEON `float32` overhead (`ptrace`) | Cut from **13.0%+ → 0.0%** (native AArch64 NEON + IEEE-754 fast-paths) |
| `tlb_reset_dirty` overhead during app launch (`ptrace`) | Cut from **23.3% → 0.0%** (512-byte L1 write bloom filter + batched runs) |
| SoftMMU TLB miss overhead (`ptrace`) | Cut from **24.7% → ~2%** (1024/2048 dynamic TLB sizing) |
| Main-thread display/UI CPU load | Cut from **56% → 16.8%** (settled idle, zero-copy `UI0`/`UI1` latch) |
| `termux-x11` compositor CPU | **3.3%** (pinned to big Cortex-A53 cluster `cpu0-3`) |
| Hardware buttons (Home, Double-Tap Multitasking, Power, Vol+/-) | **100% functional** via Termux:X11 bezel bar (including 0 ms touch taps & long-press) |

---

## Key Engineering Changes (`patches/redmi8-ios5-turbo.patch`)

All modifications are packaged as a single unified patch against [`samhenrigold/qemu-ios`](https://github.com/samhenrigold/qemu-ios) commit `5cf9781` (27 files, `+1443 / -157` lines):

1. **Native 128-bit AArch64 NEON & Bit-Exact IEEE-754 Hardfloat Fast-Paths (`fpu/softfloat.c`, `target/arm/tcg/vec_helper.c`)**
   - Eliminates **13.0%+** of `CPU 0/TCG` time spent in `float32_add`/`float32_mul`/`parts64_canonicalize` and scalar NEON loops during CoreAnimation, CoreGraphics, and UIKit layout/scrolling.
   - Vectorizes `gvec_fadd_s`, `gvec_fsub_s`, `gvec_fmul_s`, `gvec_fmla_nf_s`, `gvec_fmls_nf_s`, `gvec_fmul_idx_s`, `gvec_fmla_nf_idx_s`, and `gvec_fmls_nf_idx_s` with native `<arm_neon.h>` instructions (`vaddq_f32`/`vmulq_f32`/`vmulq_n_f32`) with fast lane validation and seamless softfloat fallback for subnormals/Infs/NaNs.

2. **Per-MMU 512-Byte L1 Write Bloom Filter & Batched TLB Dirty Clears (`accel/tcg/cputlb.c`, `system/physmem.c`, `hw/arm/gles-host.c`, `accel/tcg/tlb-bounds.h`, `accel/tcg/translate-all.c`)**
   - Raises `CPU_TLB_DYN_MIN_BITS` to `10` (1024) and `DEFAULT_BITS` to `11` (2048), cutting SoftMMU TLB miss overhead from **24.7% → ~2%**.
   - Adds a 512-byte per-MMU-mode write bloom filter + `n_writable` counter inside `cputlb.c` so `tlb_protect_code()` skips all unused ARM MMU modes and read-only iOS `__TEXT` pages in ~2 cycles instead of scanning 30,000+ TLB entries per code page — slashing app-launch `tlb_reset_dirty` overhead from **23.3% → 0.0%**.
   - Batches scattered IOSurface dirty clears into a single sorted TLB pass (`tlb_reset_dirty_runs_all`) and avoids redundant per-frame `DIRTY_MEMORY_VGA` TLB walks during `gles_sync_surface()` writeback.
   - Adds a current-bank fast-path in `tcg_switch_jmp_cache()`.

3. **Android / Termux ARM64 System-EGL & Adreno 505 Bridge (`hw/arm/gles-host-angle.c.inc`, `hw/arm/gles-host.c`, `meson.build`, `util/oslib-posix.c`)**
   - Wires QEMU's PowerVR GLES host directly to Android's native system `libEGL` / `libGLESv2` (`-Dltm_system_egl=true`) so guest CoreAnimation runs on the Adreno 505 hardware GPU instead of software llvmpipe, with `IT_GLES_STRICT=0` to avoid per-draw `glGetError()` pipeline stalls.
   - Enables C++ compilation for `pvrtc.cpp` even with `--disable-plugins`.

4. **BQL-Free Display Presentation & Zero-Copy `UI0`/`UI1` Compositor (`hw/arm/s5l8930_display.c`, `ui/sdl2-2d.c`, `ui/sdl2.c`)**
   - Moves `graphic_hw_update()` onto a top-level `QEMUBH` (`present_bh`) so `vbl_tick()` completes `front_latch()`, `pipe_frame_end()`, `clcd_frame_end()`, and `vbl_rearm()` atomically under BQL without DisplayPipe `swap_id` races.
   - Releases BQL around `SDL_UpdateTexture` / `SDL_RenderCopy` / `SDL_RenderPresent` so TCG vCPU execution overlaps display presentation.
   - Adds direct zero-copy `front_latch()` fast-paths for both single-layer `UI0` and opaque `UI1` swaps (skipping `s->src` staging copy and `blend()`), plus skips redundant idle updates and polls SDL touch at 10–16 ms.

5. **OpenGL ES v9 Snapshot FBO Restoration Fix (`hw/arm/gles-host-snapshot.c.inc`)**
   - Fixes post-snapshot rendering freezes (`0x8cd7 GL_FRAMEBUFFER_INCOMPLETE_MISSING_ATTACHMENT` / `CoreAnimation: rendering error 506`) on multi-context share groups and Android OpenGL ES 3.2:
     - Bumps `SNAP_VERSION` from `8 → 9` and saves/restores unshared per-context FBOs for **every** context in a share group (not only the first context).
     - Translates `GL_TEXTURE_RECTANGLE_ARB → GL_TEXTURE_2D` before `glFramebufferTexture2DEXT` and uses ES 3.2-compatible `GL_RGBA` internal format for uploads on `GLES_HOST_ANGLE`.
     - Increases `SNAP_SCAN_GAP` from `256 → 4096`.

6. **Direct Android/Termux:X11 Hardware Bezel Buttons + 75 ms Minimum Pulse Timer (`hw/arm/ipad1.c`, `ui/sdl2-input.c`, `ui/sdl2.c`)**
   - Maps single keys directly to S5L8930 GPIO pins (`HOME`/`ESC` → Home, `END` → Power/Hold, `PGUP` → Vol+, `PGDN` → Vol-).
   - Adds a per-button `QEMU_CLOCK_VIRTUAL` **75 ms minimum hold pulse timer** so instant 0 ms X11 touch clicks are never dropped by iOS GPIO debouncing, while still supporting rapid double-tap multitasking and real long-presses (`Slide to Power Off` / Voice Control).
   - Adds `SDLK_*` keysym fallback and automatic X11 window focus recovery on touch.

7. **Cortex-A53 Compiler Tuning & Big-Cluster Pinning (`scripts/build-redmi8-turbo.sh`, `scripts/start-ios5.sh`)**
   - Builds with `-O3 -mcpu=cortex-a53+crc+crypto -mtune=cortex-a53 -Dqom_cast_debug=false --disable-plugins` and disables costly default hardening flags (`-fzero-call-used-regs=skip -fno-stack-protector -ftrivial-auto-var-init=uninitialized`).
   - Pins both `qemu-system-arm` and `termux-x11` to the 2.016 GHz big cluster (`cpu0-3`) and configures a 1-row bottom bezel bar (`VOL- | VOL+ | [ HOME ] | POWER | KB`) that sits cleanly below the Retina viewport without shrinking the iPhone display.

---

## How to Build & Run (Termux on ARM64 Android)

### 1. Apply the patch to upstream `qemu-ios`
```bash
git clone https://github.com/samhenrigold/qemu-ios.git ~/qemu-ios
cd ~/qemu-ios
git checkout 5cf9781
git apply /path/to/patches/redmi8-ios5-turbo.patch
```

### 2. Compile the Cortex-A53 Turbo binary
```bash
chmod +x scripts/build-redmi8-turbo.sh
./scripts/build-redmi8-turbo.sh ~/qemu-ios ~/qemu-ios/build-redmi8-turbo
```
*(Adjust `-mcpu=` / `-mtune=` in `scripts/build-redmi8-turbo.sh` if building for another ARM64 SoC.)*

### 3. Prepare your own iOS 5.1.1 (`n90ap`) guest files
Follow upstream [`qemu-ios`](https://github.com/samhenrigold/qemu-ios) documentation using your own legally obtained iPhone 4 (`iPhone3,1`) iOS 5.1.1 (`9B206`) firmware to prepare `~/ios5-n90/` (kboot bundle, NAND page store, and NOR image).

### 4. Launch in Termux:X11
```bash
cp scripts/start-ios5.sh scripts/start-ios5-bg.sh scripts/ios5-fastboot.sh scripts/sparse-copy.py ~/
chmod +x ~/start-ios5.sh ~/start-ios5-bg.sh ~/ios5-fastboot.sh

# Normal launch (or instant resume if a golden v9 snapshot exists)
~/ios5-fastboot.sh
```

---

## Credits & Legal Notice

- Built on top of the incredible work by [`samhenrigold/qemu-ios`](https://github.com/samhenrigold/qemu-ios) and the QEMU project.
- **No Apple intellectual property is included in this repository.** This repository contains only open-source QEMU source patches, build/launch scripts, and benchmark documentation. Users must supply their own legally obtained firmware images.
