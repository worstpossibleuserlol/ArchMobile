# ArchMobile

ArchMobile runs Arch Linux ARM64 on Android through userspace isolation and emulation, without replacing Android or rebooting. It includes a downloadable Linux filesystem, terminal, package management, file manager, and optional desktop environments. Optional x86_64 compatibility can use translation or emulation.

> **Status: foundation / early integration.** This repository contains an Android controller and Termux-side setup scripts. It is not yet a verified release APK. End-to-end testing on a physical Android device is still required.

## How it works

ArchMobile uses the installed Termux app as its Linux host. PRoot-Distro manages the Arch Linux ARM64 root filesystem. Termux:X11 is an optional separate display app for XFCE. Android remains the host OS throughout.

See [architecture](docs/architecture.md), [desktop notes](docs/desktop-x11.md), [upstream integrations](docs/upstream-integrations.md), and [limitations](docs/limitations.md).

## Requirements

- Android 8.0 or newer.
- An ARM64 (`aarch64`) Android device for the initial Arch Linux ARM64 profile.
- Termux installed from its official F-Droid or GitHub distribution. Do not mix Termux and plugin APKs signed by different distribution sources.
- ArchMobile granted Termux's `Run commands in Termux environment` permission.
- `allow-external-apps=true` set by the user in `~/.termux/termux.properties`.
- For XFCE: the Termux:X11 Android app plus its Termux companion package.

## Build the Android app

Use JDK 17, Android SDK Platform 36, Build Tools 36.0.0, Android Gradle Plugin 9.5.0, and Gradle 9.6.0. Open this repository in a compatible Android Studio release or run `gradle assembleDebug` from the repository root after installing the required SDK components. The debug APK is produced at `app/build/outputs/apk/debug/app-debug.apk`.

## First run

1. Install and open Termux once.
2. Open ArchMobile and grant its Termux RUN_COMMAND permission.
3. In Termux, set `allow-external-apps=true` in `~/.termux/termux.properties`, then run `termux-reload-settings` or restart Termux.
4. In ArchMobile, run **Prepare Termux**.
5. Run **Install Arch Linux ARM64**. The script downloads the official generic AArch64 rootfs over HTTPS, checks the gzip stream, and imports the archive into PRoot-Distro. The upstream page does not publish a detached signature for the rootfs archive; package-signature verification is initialized separately inside Arch Linux.
6. Run **Initialize Arch Linux**.
7. Run **Open Arch terminal**.

The first rootfs download is large and needs a reliable connection and several gigabytes of free storage because the archive and extracted filesystem temporarily coexist. The official generic AArch64 page links the rootfs tarball but does not publish a detached archive signature; ArchMobile therefore uses HTTPS and checks the gzip stream, then initializes Arch Linux ARM package-signature verification inside the guest. Do not confuse the package-signing key with a signature for the rootfs archive. Do not interrupt installation while PRoot-Distro is extracting the filesystem.

## Optional XFCE desktop

1. In ArchMobile, run **Install XFCE + Thunar**.
2. Run **Prepare Termux:X11** to install the Termux-side package.
3. Install the Termux:X11 Android app from the [official nightly release page](https://github.com/termux/termux-x11/releases/tag/nightly).
4. Run **Launch XFCE**.

The desktop script starts `termux-x11 :1`, waits for its X11 socket, then launches the Arch session with PRoot-Distro's `--shared-tmp` option, `DISPLAY=:1`, and `dbus-run-session`. It attempts to stop the X11 process when the desktop session exits.

## Architecture compatibility

ARM64 Linux programs run natively in the ARM64 guest. x86_64 compatibility is **not enabled by default**. QEMU user-mode and Box64 are tracked as optional research paths in [upstream integrations](docs/upstream-integrations.md); they need device-level validation before becoming one-tap features.

## Branches

See [integration branches](docs/branches.md). The cumulative implementation is staged through `integration/emulation` for review before merging to `main`.

## Safety and data

The setup scripts never overwrite an existing `archmobile` container. Removing or resetting a container is intentionally not exposed in the initial UI. The Android controller sends only fixed, bundled scripts to Termux; it does not provide a free-form shell command editor.
