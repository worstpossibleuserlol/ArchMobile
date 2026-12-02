# ArchMobile

ArchMobile runs Arch Linux ARM64 on Android through userspace isolation with PRoot. It does not replace Android, reboot the device, or boot a separate Linux kernel.

The app is a DroidDesk-inspired Linux desktop control center branded for Arch Linux. It keeps the Android app lightweight and downloads the Arch Linux ARM64 base system from inside the app when you choose to install it. Termux provides the host command environment, PRoot-Distro manages the Linux guest, and Arch Linux ARM supplies the Linux userspace.

## What is included

- **Arch Linux ARM64** — downloadable from the ArchMobile dashboard; the official base image is staged outside the APK and authenticated before import.
- **DroidDesk-style dashboard** — dark grouped cards, system status, desktop actions, application access, and a central settings/runtime hub, using ArchMobile and Arch Linux branding.
- **Terminal and desktop** — terminal-first operation, with optional XFCE + Thunar through Termux:X11.
- **Arch App Store** — curated categories, live configured-repository search, installed-app browser, architecture checks, and Pacman-backed install/remove actions.
- **Runtime Center** — runtime status, integrity checks, updates, recovery, safe cleanup, and full rootfs backup/restore/export.
- **Workspace Checkpoints** — tmux-based terminal workspace saves and restores with periodic checkpoints.
- **Project Vault** — encrypted, deduplicated project-folder snapshots using Restic, with restores staged separately from working files.
- **Optional x86_64 compatibility** — a separate QEMU user-mode Arch environment and optional Box64 translation for supported applications.

## App size and Linux download

The Android APK contains the application, interface, and runtime scripts only. It does **not** contain the Arch Linux filesystem. The GitHub Actions build enforces a **100 MiB APK-size budget** and fails if the base filesystem is accidentally packaged into the APK.

Arch Linux ARM64 is downloaded from the Arch Linux ARM mirror after you tap **Download Arch Linux ARM64** in the app. ArchMobile fetches the archive and its detached PGP signature over HTTPS, calculates a SHA-256 checksum, then passes the files to the Termux-side setup script. Before PRoot-Distro imports the system, the script:

1. Checks the SHA-256 checksum and gzip stream.
2. Retrieves the Arch Linux ARM signing key.
3. Confirms the full key fingerprint is **68B3537F39A313B3E574D06777193F152BDBE6A6**.
4. Verifies the detached signature against the downloaded archive.

The download is staged in Downloads/ArchMobile. The temporary archive, signature, and checksum are removed after the imported guest passes validation. This download is separate from APK installation and may require several gigabytes of free storage and a stable internet connection.

## Install and first launch

1. Install **ArchMobile_2.0.0.apk**.
2. Install and open the official Termux app once (Termux 0.109 or newer is required).
3. In Termux, run **termux-setup-storage** and grant shared-storage access.
4. In Termux, configure **allow-external-apps=true** in **~/.termux/termux.properties**, then restart Termux.
5. Open ArchMobile and tap **Download Arch Linux ARM64**. Keep the app open until the download and integrity checks finish.
6. Tap **Install downloaded Arch Linux**. ArchMobile requests its documented Termux **Run commands** permission, then the setup script imports the signed ARM64 base image into PRoot-Distro and initializes Arch Linux ARM package-signing keys.
7. To use a graphical desktop, install the Termux:X11 Android companion app, then open Runtime Center → Desktop & sharing to install XFCE and the Termux-side X11 packages.

Keep ArchMobile and Termux in internal storage. Allow at least 6 GB of free internal storage for the initial import and package-key initialization. Termux and Termux:X11 remain separate Android applications.

## Arch App Store

Open **ArchMobile → Arch App Store** from the dashboard. Browse curated applications, search the configured Arch Linux ARM repositories, inspect installed packages, and select packages for installation or removal.

The store checks Pacman metadata at runtime. Only packages reported as **aarch64** or **any** are marked installable. Install actions use a full system upgrade together with the selected package; removal actions show Pacman's normal removal confirmation. The store does not execute AUR build scripts.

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

See THIRD_PARTY_NOTICES.md for licenses and exact pins.

## Requirements and limitations

- 64-bit ARM Android device. The app's current Android minimum SDK is API 26.
- Termux 0.109 or newer, installed separately.
- The Android app needs internet access for the in-app Arch Linux ARM64 download.
- ArchMobile needs the Termux RUN_COMMAND permission and the user-configured allow-external-apps=true setting. ArchMobile does not silently change Termux security settings.
- Termux shared-storage access is required for the downloaded archive hand-off.
- Termux:X11 is optional and required for the XFCE path.

ArchMobile runs a Linux **userspace** on Android's existing kernel. PRoot does not boot the Arch Linux kernel package included inside the base filesystem: Android's kernel continues to run the phone. It is not a virtual machine with an independent guest kernel, does not provide normal root or kernel-module access, and does not make all systemd services or Linux hardware drivers available. GPU acceleration is not guaranteed; rendering behavior depends on Android, the display server, and the device's graphics stack. Android may stop background Termux processes.

Workspace Checkpoints preserve supported terminal workspace state, not arbitrary process memory or the XFCE desktop. Project Vault defaults to local encrypted backups on the same device; it is not off-device disaster recovery. Keep a separate copy of your vault password and important backups.

## Building

GitHub Actions runs shell syntax, runtime-contract, mocked safety tests, and an Android debug APK build. The workflow uploads a single artifact named **ArchMobile_2.0.0** containing ArchMobile_2.0.0.apk and its SHA-256 sidecar. The workflow fails if the APK exceeds 100 MiB or if an Arch Linux rootfs asset is found inside it. The APK is a debug-signed CI build; use an appropriate release-signing configuration before distributing a production build.

To build locally with Java 17, Android SDK platform 36/build-tools 36.0.0, and Gradle 9.6.0, run:

    gradle --no-daemon :app:assembleDebug
    cp app/build/outputs/apk/debug/app-debug.apk ArchMobile_2.0.0.apk

The app compiles without a rootfs download. Physical Android validation is still required for in-app downloads, MediaStore access, Termux hand-off, signature-key retrieval, rootfs import, X11, and device-specific graphics behavior.
