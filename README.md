# ArchMobile

ArchMobile runs Arch Linux ARM64 on Android through userspace isolation and emulation, without replacing Android or rebooting. It includes a downloadable Linux filesystem, terminal, package management, file manager, and optional desktop environments. Optional x86_64 compatibility can use translation or emulation.

> **Status: runtime integration branches.** The Android frontend and APK build are intentionally deferred while the Linux runtime branches are improved and reviewed. No new APK is produced by these branches.

## Intended launch experience

When the user opens ArchMobile, it should show a loading screen and then launch Arch Linux. The intended path is **loading screen → Arch Linux**, not a permanent setup dashboard. The startup script prepares or resumes the ARM64 environment, completes first-boot initialization once, then opens XFCE when the optional desktop is ready or falls back to the Arch terminal.

The Android loading screen and foreground-session hand-off are not implemented yet. See docs/launch-flow.md.

## How it works

ArchMobile uses the installed Termux app as its Linux host. PRoot-Distro manages the Arch Linux ARM64 root filesystem. Termux:X11 is an optional separate display app for XFCE. Android remains the host OS throughout.

The optional x86_64 profile uses PRoot-Distro's QEMU user-mode integration with the official Arch Linux archlinux:base OCI image. Box64 is an optional ARM64-side translator for explicitly launching x86_64 Linux programs; it is experimental.

See docs/architecture.md, docs/desktop-x11.md, docs/upstream-integrations.md, docs/box64.md, docs/limitations.md, and THIRD_PARTY_NOTICES.md.

## Optional x86_64 Linux compatibility

The QEMU profile installs Termux's qemu-user-x86-64 package and imports a separate x86_64 Arch Linux guest from the official archlinux:base OCI image. It is emulation, not a virtual machine, and may be slow.

The Box64 script builds a pinned upstream revision inside the native ARM64 Arch guest. Supported programs must be started explicitly with box64 ./program. Box64 is not a Windows compatibility layer by itself, and no application compatibility guarantee is made.

## Validation

The integration CI checks shell syntax and runtime-script contracts only. It does not compile or package the Android frontend. Actual ARM64 rootfs import, QEMU x86_64 execution, Box64 compilation/execution, Termux:X11 launch, and Android launch hand-off still need device-level testing.

## Branches

See docs/branches.md. The cumulative work is staged for review; main remains unchanged until an explicit merge.
