# Third-party notices

ArchMobile does not currently vendor third-party source code. It integrates with or documents the following external projects:

- PRoot-Distro — GPL-3.0-only — https://github.com/termux/proot-distro
- Termux app — GPLv3-only — https://github.com/termux/termux-app
- Termux:X11 — GPL-3.0 — https://github.com/termux/termux-x11
- Box64 — MIT — https://github.com/ptitSeb/box64 (optional research candidate; not bundled)
- QEMU — see per-component licensing in https://github.com/qemu/qemu (optional research candidate; not bundled)
- Box64Droid — GPL-3.0 — https://github.com/Ilya114/Box64Droid (legacy reference only; not bundled)
- Termux:API — license to be confirmed before adoption — https://github.com/termux/termux-api (optional future integration; not bundled)
- Termux:Widget — license to be confirmed before adoption — https://github.com/termux/termux-widget (optional reference; not bundled)

The Android app calls the documented Termux RUN_COMMAND interface; it does not embed or modify Termux application code. See [upstream integration register](docs/upstream-integrations.md) for inspected revisions and integration details.
