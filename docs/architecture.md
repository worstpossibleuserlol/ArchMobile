# ArchMobile architecture

ArchMobile is an Android entry point for an ARM64 Arch Linux userspace. It does not replace Android, boot a second kernel, or claim to provide a full virtual machine.

    ArchMobile Android activity (future frontend)
            | loading screen → Termux RUN_COMMAND startup entry point
            v
    Termux app + Termux package environment
            |
            +-- PRoot-Distro / PRoot: rootless filesystem and process setup
            |       |
            |       +-- Arch Linux ARM64 root filesystem (primary)
            |       |       +-- pacman packages
            |       |       +-- Bash / CLI tools
            |       |       +-- XFCE + Thunar (optional)
            |       |
            |       +-- Arch Linux x86_64 OCI image (optional)
            |               +-- QEMU user-mode through PRoot-Distro
            |
            +-- Termux:X11 Android app + Termux package (optional desktop)

    Optional ARM64 translator: Box64, built inside the ARM64 Arch guest.

## Why this design

- PRoot-Distro is the maintained container-management layer, so ArchMobile does not maintain its own rootfs extractor or process wrapper.
- The ARM64 root filesystem is downloaded over HTTPS from the official Arch Linux ARM generic AArch64 page. That page does not publish a detached signature for the rootfs tarball, so the setup script checks the gzip stream but does not claim cryptographic archive-signature verification. Arch Linux ARM package-signature verification is initialized separately inside the guest.
- Termux owns Linux-side binaries and storage. ArchMobile invokes a small, fixed set of bundled scripts through Termux's documented RUN_COMMAND interface.
- Termux:X11 is a separate optional Android app plus a Termux package. The desktop launch script waits for the Termux:X11 display socket and uses PRoot-Distro's --shared-tmp option, DISPLAY=:1, and dbus-run-session.
- Optional x86_64 support is isolated in a second Arch Linux container. PRoot-Distro selects QEMU user-mode from the container's ELF architecture and requires the matching Termux QEMU package.
- Box64 is built inside the ARM64 Arch guest using upstream's documented PRoot configuration. Programs are launched explicitly through box64; automatic binfmt_misc registration is not assumed.

## Runtime boundaries

PRoot is user-space path and process emulation over the Android/Linux host kernel. ArchMobile does not provide a guest kernel, hardware virtualization, a real root account, or independent Linux namespaces. See limitations.md.
