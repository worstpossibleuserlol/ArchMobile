# ArchMobile

ArchMobile runs Arch Linux ARM64 on Android through userspace isolation and emulation, without replacing Android or rebooting. It includes a downloadable Linux filesystem, terminal, package management, file manager, and optional desktop environments. Optional x86_64 compatibility can use translation or emulation.

> **Status: runtime integration branches.** The Android frontend and APK build are intentionally deferred while the Linux runtime branches are improved and reviewed. No new APK is produced by these branches.

## Intended launch experience

When the user opens ArchMobile, it should show a loading screen and then launch Arch Linux. The intended path is **loading screen → Arch Linux**, not a permanent setup dashboard. The startup script prepares or resumes the ARM64 environment, completes first-boot initialization once, then opens XFCE when the optional desktop is ready or falls back to the Arch terminal.

The Android loading screen and foreground-session hand-off are not implemented yet. See docs/launch-flow.md.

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

## Optional x86_64 Linux compatibility

Run the optional install script from Termux to install the Termux QEMU user-mode package and create a separate Arch Linux x86_64 guest from the official archlinux:base OCI image. The profile is not part of the default startup path and does not replace the ARM64 environment.

The guest is emulated, not virtualized. It can be significantly slower than native ARM64 Linux and application compatibility is not guaranteed.

## Validation

The integration CI checks shell syntax and runtime-script contracts only. It does not compile or package the Android frontend. Actual ARM64 rootfs import, QEMU x86_64 execution, Box64 compilation/execution, Termux:X11 launch, and Android launch hand-off still need device-level testing.

## Branches

See docs/branches.md. The cumulative work is staged for review; main remains unchanged until an explicit merge.
