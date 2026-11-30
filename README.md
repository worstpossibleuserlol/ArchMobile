# ArchMobile

ArchMobile runs Arch Linux ARM64 on Android through userspace isolation and emulation, without replacing Android or rebooting. It includes a downloadable Linux filesystem, terminal, package management, file manager, and optional desktop environments. Optional x86_64 compatibility can use translation or emulation.

> **Status: runtime integration branches.** The Android frontend and APK build are intentionally deferred while the Linux runtime branches are improved and reviewed. No new APK is produced by these branches.

## Intended launch experience

When the user opens ArchMobile, it should show a loading screen and then launch Arch Linux. The intended path is **loading screen → Arch Linux**, not a permanent setup dashboard. The bundled startup entry point is app/src/main/assets/scripts/80-start-archmobile.sh; it prepares or resumes the ARM64 environment, completes first-boot initialization once, then opens XFCE when the optional desktop is ready or falls back to the Arch terminal.

See docs/launch-flow.md. The Android loading screen and foreground-session hand-off are not implemented yet.

## How it works

ArchMobile uses the installed Termux app as its Linux host. PRoot-Distro manages the Arch Linux ARM64 root filesystem. Termux:X11 is an optional separate display app for XFCE. Android remains the host OS throughout.

The optional x86_64 profile uses PRoot-Distro's QEMU user-mode integration with the official Arch Linux archlinux:base OCI image. Box64 can be built inside the native ARM64 guest for explicit x86_64 Linux program launches; that path is experimental.

See docs/architecture.md, docs/desktop-x11.md, docs/upstream-integrations.md, docs/limitations.md, and THIRD_PARTY_NOTICES.md.

## Requirements

- Android 8.0 or newer.
- An ARM64 (aarch64) Android device for the initial Arch Linux ARM64 profile.
- Termux installed from its official F-Droid or GitHub distribution. Do not mix Termux and plugin APKs signed by different distribution sources.
- ArchMobile granted Termux's Run commands in Termux environment permission.
- allow-external-apps=true set by the user in ~/.termux/termux.properties.
- For XFCE: the Termux:X11 Android app plus its Termux companion package.
- For optional x86_64 Linux programs: the Termux qemu-user-x86-64 package and a separate x86_64 Arch container.

## Runtime scripts

| Script | Purpose |
|---|---|
| 00-prepare-termux.sh | Install the required Termux packages. |
| 10-install-arch.sh | Download and import the official Arch Linux ARM64 rootfs. |
| 20-first-boot.sh | Initialize package signing and update the guest once. |
| 30-open-terminal.sh | Enter the ARM64 Arch terminal. |
| 40-install-desktop.sh | Install XFCE, D-Bus, and Thunar in the guest. |
| 50-prepare-x11.sh | Install the Termux:X11 companion package. |
| 60-launch-xfce.sh | Start the X11 server/activity and launch XFCE. |
| 70-update-arch.sh | Update the ARM64 guest. |
| 80-start-archmobile.sh | Prepare/resume the ARM64 environment and launch Linux. |
| 81-install-x86_64-arch.sh | Install the optional QEMU-backed Arch Linux x86_64 environment. |
| 82-open-x86_64-arch.sh | Enter the optional x86_64 environment. |
| 90-build-box64.sh | Fetch and compile the pinned Box64 revision inside the ARM64 guest. |

The first ARM64 rootfs download is large and needs a reliable connection and several gigabytes of free storage because the archive and extracted filesystem temporarily coexist. The official generic AArch64 page does not publish a detached archive signature; the installer uses HTTPS and checks the gzip stream, then initializes Arch Linux ARM package-signature verification inside the guest. Do not confuse package signing keys with a signature for the rootfs archive.

## Desktop

The desktop is optional. Install XFCE + Thunar in the ARM64 guest, install the Termux-side termux-x11-nightly package, then install the Termux:X11 Android app from the official nightly release page. On launch, the startup script prefers XFCE when both sides are available; otherwise it starts the terminal.

Termux:X11 supplies an X server; it does not guarantee accelerated Mali graphics. Hardware acceleration is not claimed.

## Optional x86_64 Linux compatibility

The x86_64 profile is a separate Arch Linux container, installed from the official archlinux:base OCI image through PRoot-Distro. It uses Termux's qemu-user-x86-64 package and QEMU user-mode emulation. This is not a virtual machine and may be slow.

Box64 is an optional alternative for explicitly launching x86_64 Linux binaries from the native ARM64 Arch guest. Its source is pinned and built inside PRoot using upstream's documented Android/Termux settings. It is experimental; compatibility depends on each program and its required libraries.

## Validation

The current integration CI checks shell syntax and runtime-script contracts. It does not compile or package the Android frontend. Actual ARM64 rootfs import, x86_64 QEMU execution, Box64 compilation/execution, Termux:X11 launch, and the Android loading-screen hand-off still need device-level testing.

## Branches

See docs/branches.md. The cumulative work is staged for review; main remains unchanged until an explicit merge.
