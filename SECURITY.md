# Security Policy

This repository contains source patches (`patches/`), Termux launcher scripts (`scripts/`), and benchmark documentation for running `qemu-ios` on ARM64 Android devices.

## Reporting a Vulnerability

Use the repository's **Security → Advisories → Report a vulnerability** option when private reporting is available. If unavailable, open a minimal issue asking for a private contact route without posting exploit details publicly.

## Boundaries

- Only patches and scripts in this repository are maintained here. Upstream QEMU, `samhenrigold/qemu-ios`, Android, Termux, and Termux:X11 vulnerabilities belong to their respective upstream projects.
- This repository does not distribute Apple firmware, IPSW images, bootloaders, or NAND dumps. Never attach proprietary binaries or copyrighted files to issues or advisories.
- Scripts are intended for local developer experimentation inside Termux and are not designed as sandboxed multi-user services.
