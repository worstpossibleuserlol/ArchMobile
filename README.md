# ArchMobile

ArchMobile runs Arch Linux ARM64 on Android through userspace isolation with PRoot. It does not replace Android, reboot the device, or boot a separate Linux kernel.

The Android application uses the supplied Arch logo as its launcher icon and a GitHub-sourced Lottie loading animation while preparing Linux. It is the launcher and control center. Termux provides the host command environment, PRoot-Distro manages the Linux guest, and Arch Linux ARM supplies the Linux userspace.

## What is included

- **Arch Linux ARM64** — the primary Linux environment, bundled in the APK from the official Arch Linux ARM generic AArch64 root filesystem and imported locally on first launch.
- **Offline desktop and applications** — XFCE + Thunar, Firefox, GIMP, Inkscape, MPV and FFmpeg are preinstalled in the bundled Arch rootfs; Termux:X11 is the optional display companion.
- **Offline developer toolkit** — base-devel (GCC/make), Git, CMake, Ninja, Python/pip, Node.js/npm, Go, Rust, plus tmux and command-line utilities. **Arch App Store** adds live repository search and Pacman-backed install/remove actions.
- **Runtime Center** — runtime status, integrity checks, updates, recovery, safe cleanup, and full rootfs backup/restore/export.
- **Workspace Checkpoints** — tmux-based terminal workspace saves and restores with periodic checkpoints.
- **Project Vault** — encrypted, deduplicated project-folder snapshots using Restic, with restores staged separately from working files.
- **Optional x86_64 compatibility** — a separate QEMU user-mode Arch environment and optional Box64 translation for supported applications.

## Install and first launch

1. Install the **ArchMobile_Linux.apk**. It contains the official Arch Linux ARM64 generic base root filesystem as a bundled, signature-verified asset.
2. Install and open the official Termux app once.
3. In Termux, run `termux-setup-storage` and grant shared-storage access. ArchMobile stages the bundled archive in `Downloads/ArchMobile` so Termux can read it.
4. In Termux, configure `allow-external-apps=true` in `~/.termux/termux.properties`, then restart Termux.
5. Open ArchMobile and grant its explicit **Run commands in Termux** permission.
6. Launch Arch Linux. ArchMobile copies the bundled archive to Downloads, verifies its SHA-256 checksum, imports it locally into PRoot-Distro, initializes the Arch Linux ARM package-signing keys, then removes the temporary Downloads copy. No rootfs download is needed during first install.
7. For the optional desktop, install the Termux:X11 Android companion app, then use Runtime Center → Desktop & sharing to install the Termux-side X11 bridge; XFCE and Thunar are already included in the APK.

The APK now contains the **complete official Arch Linux ARM64 base userspace archive**. Termux remains a separate Android app. XFCE, App Store applications, the optional x86_64 guest, and Box64 are additional components installed after the base OS. Keep ArchMobile and Termux in internal storage; allow at least 10 GB of free internal space for first import of this larger offline desktop image.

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

ArchMobile runs a Linux **userspace** on Android's existing kernel. The bundled generic rootfs includes Arch Linux ARM's kernel package and files under `/boot`, but PRoot does not boot that kernel: Android's kernel continues to run the phone. It is not a virtual machine with an independent guest kernel, does not provide normal root or kernel-module access, and does not make all systemd services or Linux hardware drivers available. GPU acceleration is not guaranteed; rendering behavior depends on Android, the display server, and the device's graphics stack. Android may stop background Termux processes.

Workspace Checkpoints preserve supported terminal workspace state, not arbitrary process memory or the XFCE desktop. Project Vault defaults to local encrypted backups on the same device; it is not off-device disaster recovery. Keep a separate copy of your vault password and important backups.

## Building

GitHub Actions runs shell syntax, runtime-contract, mocked safety tests, and an Android debug APK build. Successful builds upload an installable artifact named **`ArchMobile_Linux.apk`**. The APK is a debug-signed CI build and contains the verified Arch Linux ARM64 base root filesystem. The archive is split into 75 MiB CI artifacts because of the large package size; rebuild it from the numbered parts before installing.

To build locally with Java 17, Android SDK platform 36/build-tools 36.0.0, and Gradle 9.6.0:

```sh
gradle --no-daemon :app:assembleDebug
cp app/build/outputs/apk/debug/app-debug.apk ArchMobile_Linux.apk
```

Physical Android validation is still required for Termux hand-off, rootfs import, X11, and device-specific graphics behavior.
