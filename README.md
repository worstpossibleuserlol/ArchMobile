# ArchMobile

ArchMobile runs Arch Linux ARM64 on Android through userspace isolation with PRoot. It does not replace Android, reboot the device, or boot a separate Linux kernel.

The Android application is the launcher and control center. Termux provides the host command environment, PRoot-Distro manages the Linux guest, and Arch Linux ARM supplies the Linux userspace.

## What is included

- **Arch Linux ARM64** — the primary Linux environment, installed on first launch from the official Arch Linux ARM generic AArch64 root filesystem.
- **Terminal and desktop** — terminal-first operation, with optional XFCE + Thunar through Termux:X11.
- **Arch App Store** — curated categories, live configured-repository search, installed-app browser, architecture checks, and Pacman-backed install/remove actions.
- **Runtime Center** — runtime status, integrity checks, updates, recovery, safe cleanup, and full rootfs backup/restore/export.
- **Workspace Checkpoints** — tmux-based terminal workspace saves and restores with periodic checkpoints.
- **Project Vault** — encrypted, deduplicated project-folder snapshots using Restic, with restores staged separately from working files.
- **Optional x86_64 compatibility** — a separate QEMU user-mode Arch environment and optional Box64 translation for supported applications.

## Install and first launch

1. Install the ArchMobile APK.
2. Install and open the official Termux app once.
3. In Termux, configure `allow-external-apps=true` in `~/.termux/termux.properties`, then restart Termux.
4. Open ArchMobile and grant its explicit **Run commands in Termux** permission.
5. Launch Arch Linux. ArchMobile prepares the Termux runtime if needed, downloads the official Arch Linux ARM64 root filesystem, imports it, initializes Arch Linux ARM package-signing keys, performs the initial full package upgrade, and opens the Linux terminal.
6. For the optional desktop, install the Termux:X11 Android companion app, then use Runtime Center → Desktop & sharing to install the XFCE and Termux-side packages.

The root filesystem and Linux applications are downloaded after installation; they are **not bundled inside the APK**. The APK is therefore much smaller than the installed Linux environment. Keep ArchMobile and Termux installed in internal storage.

## Arch App Store

Open **ArchMobile → Runtime Center → Arch App Store**. Browse curated applications, search the configured Arch Linux ARM repositories, inspect installed packages, and select packages for installation or removal.

The store checks Pacman metadata at runtime. Only packages reported as `aarch64` or `any` are marked installable. Install actions use a full system upgrade together with the selected package; removal actions show Pacman's normal removal confirmation. The store does not execute AUR build scripts.

A package being available for ARM64 does not guarantee that it will work in PRoot or on every Android device. Graphical programs need a working desktop display, and some workloads may be slow on software rendering.

## Open-source integrations

ArchMobile integrates with upstream projects through documented interfaces and package managers rather than copying entire applications into this repository:

- [Termux](https://github.com/termux/termux-app) — Android command host.
- [PRoot-Distro](https://github.com/termux/proot-distro) — rootless Linux environment management.
- [Termux:X11](https://github.com/termux/termux-x11) — optional X server and desktop display.
- [QEMU](https://github.com/qemu/qemu) — optional x86_64 user-mode compatibility package from Termux.
- [Box64](https://github.com/ptitSeb/box64) — optional x86_64 Linux userspace translator.
- [tmux-resurrect](https://github.com/tmux-plugins/tmux-resurrect) and [tmux-continuum](https://github.com/tmux-plugins/tmux-continuum) — terminal workspace checkpoint plugins.
- [Restic](https://github.com/restic/restic) — encrypted Project Vault backups.

See `THIRD_PARTY_NOTICES.md` for licenses and exact pins.

## Requirements and limitations

- 64-bit ARM Android device. The app's current Android minimum SDK is API 26.
- Termux 0.109 or newer, installed separately.
- ArchMobile needs the Termux `RUN_COMMAND` permission and the user-configured `allow-external-apps=true` setting. ArchMobile does not silently change Termux security settings.
- Termux:X11 is optional and required for the XFCE path.
- An internet connection and sufficient free internal storage are required for first-time setup and package installation.

ArchMobile runs a Linux **userspace** on Android's existing kernel. It is not a virtual machine with an independent guest kernel, does not provide normal root or kernel-module access, and does not make all systemd services or Linux hardware drivers available. GPU acceleration is not guaranteed; rendering behavior depends on Android, the display server, and the device's graphics stack. Android may stop background Termux processes.

Workspace Checkpoints preserve supported terminal workspace state, not arbitrary process memory or the XFCE desktop. Project Vault defaults to local encrypted backups on the same device; it is not off-device disaster recovery. Keep a separate copy of your vault password and important backups.

## Building

GitHub Actions runs shell syntax, runtime-contract, mocked safety tests, and an Android debug APK build. Successful builds upload an installable artifact named **`ArchMobile_Linux.apk`**. The APK is a debug-signed CI build; the first-run Linux root filesystem is downloaded separately.

To build locally with Java 17, Android SDK platform 36/build-tools 36.0.0, and Gradle 9.6.0:

```sh
gradle --no-daemon :app:assembleDebug
cp app/build/outputs/apk/debug/app-debug.apk ArchMobile_Linux.apk
```

Physical Android validation is still required for Termux hand-off, rootfs import, X11, and device-specific graphics behavior.
