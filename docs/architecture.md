# ArchMobile architecture

ArchMobile is an Android control app for an ARM64 Arch Linux userspace. It does not replace Android, boot a second kernel, or claim to provide a full virtual machine.

```text
ArchMobile Android UI
        |  Termux RUN_COMMAND (explicit permission)
        v
Termux app + Termux package environment
        |
        +-- PRoot-Distro / PRoot: rootless filesystem and process setup
        |       |
        |       +-- Arch Linux ARM64 root filesystem
        |               +-- pacman packages
        |               +-- Bash / CLI tools
        |               +-- XFCE + Thunar (optional)
        |
        +-- Termux:X11 Android app + Termux package (optional desktop)

Optional future compatibility: QEMU user-mode and Box64, not enabled by default.
```

## Why this design

- PRoot-Distro is the maintained container-management layer, so ArchMobile does not maintain its own rootfs extractor or process wrapper.
- The ARM64 root filesystem is downloaded over HTTPS from the official Arch Linux ARM generic AArch64 page. That page does not publish a detached signature for the rootfs tarball, so the setup script checks the gzip stream but does not claim cryptographic archive-signature verification. Arch Linux ARM package-signature verification is initialized separately inside the guest.
- Termux owns Linux-side binaries and storage. ArchMobile invokes a small, fixed set of bundled scripts through Termux's documented `RUN_COMMAND` interface.
- Termux:X11 is a separate optional Android app plus a Termux package. The desktop launch script waits for the Termux:X11 display socket and uses PRoot-Distro's `--shared-tmp` option, `DISPLAY=:1`, and `dbus-run-session`.

## Runtime boundaries

PRoot is user-space path and process emulation over the Android/Linux host kernel. ArchMobile does not provide a guest kernel, hardware virtualization, a real root account, or independent Linux namespaces. See [limitations](limitations.md).
