# ArchMobile

ArchMobile is an Android controller for an Arch Linux ARM64 userspace. It runs alongside Android using Termux and PRoot-Distro; it does not replace Android, reboot the phone, or boot a guest kernel.

> **Status: runtime foundation.** This branch adds the Android controller and the ARM64 userspace setup flow. It is not yet a verified release APK. End-to-end testing on a physical Android device is still required.

## Runtime architecture

ArchMobile → Termux `RUN_COMMAND` → PRoot-Distro/PRoot → Arch Linux ARM64 root filesystem.

The Android app delegates Linux work to the user's installed Termux environment. It does not embed Termux binaries. PRoot-Distro manages the local Arch root filesystem and interactive sessions.

See [architecture](docs/architecture.md) and [limitations](docs/limitations.md).

## Requirements

- Android 8.0 or newer.
- ARM64 (`aarch64`) Android device.
- Termux installed from its official F-Droid or GitHub distribution. Do not mix APKs signed by different distribution sources.
- ArchMobile granted Termux's `Run commands in Termux environment` permission.
- `allow-external-apps=true` set by the user in `~/.termux/termux.properties`.

## Build

Use JDK 17, Android SDK Platform 36, Build Tools 36.0.0, Android Gradle Plugin 9.5.0, and Gradle 9.6.0. Open the repository in a compatible Android Studio release or run `gradle assembleDebug` after installing the required SDK components. The debug APK is produced at `app/build/outputs/apk/debug/app-debug.apk`.

## First run

1. Install and open Termux once.
2. Open ArchMobile and grant its Termux RUN_COMMAND permission.
3. In Termux, set `allow-external-apps=true` in `~/.termux/termux.properties`, then run `termux-reload-settings` or restart Termux.
4. In ArchMobile, run **Prepare Termux**.
5. Run **Install Arch Linux ARM64**. The script downloads the official generic AArch64 rootfs over HTTPS, checks the gzip stream, and imports it into PRoot-Distro.
6. Run **Initialize Arch Linux**.
7. Run **Open Arch terminal**.

The first rootfs download is large and needs a reliable connection and several gigabytes of free storage because the archive and extracted filesystem temporarily coexist. The official generic AArch64 page links the rootfs tarball but does not publish a detached archive signature. ArchMobile therefore checks the HTTPS download and gzip stream but does not claim an independent archive-signature check. Package-signature verification is initialized separately inside the guest. Do not interrupt installation while PRoot-Distro is extracting the filesystem.

## Safety and data

The setup scripts never overwrite an existing `archmobile` container. Removing or resetting a container is intentionally not exposed in this initial UI. The Android controller sends only fixed, bundled scripts to Termux; it does not provide a free-form shell command editor.
