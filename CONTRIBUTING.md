# Contributing to ios5-on-android

Contributions that improve ARM64 QEMU performance, Termux:X11 stability, or Android device compatibility are welcome.

## Guidelines

1. **No copyrighted firmware or proprietary binaries:** Never commit or link Apple IPSW files, decrypted firmware images, keys, or NAND dumps.
2. **Clean unified patches:** Keep QEMU source changes cleanly packaged as unified diffs under `patches/` against upstream `samhenrigold/qemu-ios`, and note the target upstream commit.
3. **Shell script hygiene:** Keep scripts in `scripts/` compatible with Termux `bash`/`sh` with LF line endings and verify syntax with `bash -n <script>` before opening a PR.
4. **Reproducible benchmarks:** When proposing performance changes, include your device model, SoC/GPU, Android/ROM version, and before/after FPS or `ptrace` measurements.
