# ArchMobile

ArchMobile runs Arch Linux ARM64 on Android through userspace isolation and emulation, without replacing Android or rebooting. It includes a downloadable Linux filesystem, terminal, package management, file manager, and optional desktop environments. Optional x86_64 compatibility can use translation or emulation.

> **Status: runtime integration branches.** The Android frontend and APK build are intentionally deferred while the Linux runtime branches are improved and reviewed. No new APK is produced by these branches.

## Intended launch experience

When the user opens ArchMobile, it should show a loading screen and then launch Arch Linux. The intended path is **loading screen → Arch Linux**, not a permanent setup dashboard. The startup script prepares or resumes the ARM64 environment, completes first-boot initialization once, then opens XFCE when the optional desktop is ready or falls back to the Arch terminal.

The Android loading screen and foreground-session hand-off are not implemented yet. See docs/launch-flow.md.

## Linux environments

- **Arch Linux ARM64:** the default userspace for native ARM64 Linux programs.
- **Arch Linux x86_64:** optional separate QEMU user-mode guest.
- **Box64:** optional experimental x86_64 Linux translator built inside the ARM64 guest.

## Desktop and terminal tools

The optional XFCE desktop includes Thunar. The optional terminal toolkit adds nnn (file manager), btop (resource monitor), fastfetch (system summary), fzf (fuzzy finder), and bat (syntax-highlighted viewer).

See docs/linux-tools.md for installation and usage.

## Validation

The integration CI checks shell syntax and runtime-script contracts only. It does not compile or package the Android frontend. Actual rootfs setup, QEMU execution, Box64 compilation/execution, X11 launch, and Android loading-screen hand-off still need device-level testing.

## Branches

See docs/branches.md. The cumulative work is staged for review; main remains unchanged until an explicit merge.
