# ArchMobile

ArchMobile runs Arch Linux ARM64 on Android through userspace isolation and emulation, without replacing Android or rebooting. It includes a downloadable Linux filesystem, terminal, package management, file manager, and optional desktop environments. Optional x86_64 compatibility can use translation or emulation.

> **Current integration branch:** integration/session-manager. It adds the Android loading screen, Termux launch hand-off, runtime checks, session tracking, safe shutdown, diagnostics, tests, and a debug build in CI. main remains unchanged until the work is reviewed and explicitly merged.

## Launch experience

Opening ArchMobile starts with a full-screen loading screen. It checks the Android/Termux bridge, prepares or reuses the Arch Linux ARM64 filesystem, initializes Arch Linux once, checks the guest, and then opens a foreground Termux session running Arch Linux.

The app does not leave a setup dashboard between loading and Linux. Termux supplies the terminal UI; optional XFCE is opened through Termux:X11 when installed and ready. See docs/launch-flow.md.

## Linux environments

- **Arch Linux ARM64:** the default userspace for native ARM64 Linux programs.
- **Arch Linux x86_64:** optional separate QEMU user-mode guest.
- **Box64:** optional experimental x86_64 Linux translator built inside the ARM64 guest.

## Desktop and terminal tools

The optional XFCE desktop includes Thunar. The optional terminal toolkit adds nnn (file manager), btop (resource monitor), fastfetch (system summary), fzf (fuzzy finder), and bat (syntax-highlighted viewer).

## Runtime management

ArchMobile uses PRoot-Distro's session registry to prevent duplicate sessions and to stop only the recorded ArchMobile guest process tree. It stores a small session record and bounded launch logs under Termux's private app storage. Runtime diagnostics report Termux dependencies, free storage, rootfs checks, session state, and recent logs.

See docs/session-manager.md for the session model and safety checks.

## Requirements

- ARM64 Android device for the default Arch Linux ARM64 environment.
- Termux installed and opened once; Termux 0.109 or newer is required for command-result callbacks.
- The user must grant ArchMobile the com.termux.permission.RUN_COMMAND permission and set allow-external-apps=true in Termux's ~/.termux/termux.properties.
- Termux:X11 Android app plus the Termux-side package are optional for XFCE.
- On Android 10+, Termux's Draw Over Apps permission may be needed for Android to bring a foreground terminal session forward automatically.

ArchMobile does not silently change Termux security settings or battery settings.

## Validation

GitHub Actions checks shell syntax, runtime contracts, session-shutdown safety tests, and compiles a debug APK. CI does not upload a release APK. Rootfs installation, Termux activity hand-off, PRoot session behavior, XFCE/X11, and Android background-start behavior still require physical-device testing.

## Branches

See docs/branches.md. The cumulative runtime work is staged for review; main is not modified by this branch.
