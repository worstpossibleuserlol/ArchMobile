# ArchMobile architecture

ArchMobile is an Android entry point for an ARM64 Arch Linux userspace. It does not replace Android, boot a second kernel, or claim to provide a full virtual machine.

    ArchMobile dashboard (DroidDesk-inspired, Arch Linux branding)
        |
        +-- app-only APK (CI enforced <= 100 MiB)
        |
        +-- in-app Arch Linux ARM64 download
        |       +-- official archive and detached PGP signature over HTTPS
        |       +-- SHA-256 sidecar generated for local transfer integrity
        |       +-- downloaded to Downloads/ArchMobile through MediaStore
        |
        +-- Termux RUN_COMMAND (background preparation + result callback)
                |
                +-- 79-prepare-archmobile.sh
                        +-- dependency, shared-storage, and free-space checks
                        +-- SHA-256 + gzip validation
                        +-- pinned Arch Linux ARM signing-key fingerprint check
                        +-- detached PGP signature verification
                        +-- local PRoot-Distro ARM64 import if absent
                        +-- first-boot keyring initialization and guest checks
        |
        +-- Termux RUN_COMMAND (foreground session)
                |
                +-- 80-start-archmobile.sh
                        +-- PRoot-Distro session registry
                        +-- Arch Linux ARM64 terminal
                        +-- optional XFCE via Termux:X11

RuntimeStatusReceiver: token-checked stage updates
RuntimeResultReceiver: one-shot Termux command results
89-stop-archmobile.sh: verified session shutdown
90-runtime-diagnostics.sh: host / guest health report

## Why this design

- The dashboard uses a DroidDesk-inspired dark, grouped-card layout but keeps ArchMobile and Arch Linux branding. Its actions connect to ArchMobile's existing runtime scripts and feature centers rather than replacing working runtime tools with visual mockups.
- PRoot-Distro is the maintained container-management layer, so ArchMobile does not maintain its own rootfs extractor or process wrapper.
- The APK build does not bundle the large Arch Linux base filesystem. The user initiates the download in the app. MainActivity downloads the official archive and detached signature over HTTPS and stages them in Android Downloads. The Termux-side setup script checks the archive hash and gzip stream, retrieves the Arch Linux ARM signing key, pins the full fingerprint to **68B3537F39A313B3E574D06777193F152BDBE6A6**, verifies the detached signature, and only then imports the archive with PRoot-Distro.
- The generic rootfs provides Arch Linux ARM's base AArch64 userspace and also contains a kernel package. ArchMobile does not boot that kernel: PRoot runs the userspace on Android's existing kernel. The first import and keyring initialization do not require a full package upgrade. Users can run a normal full upgrade later through Runtime Center.
- Termux owns Linux-side binaries and storage. ArchMobile invokes a small, fixed set of bundled scripts through Termux's documented RUN_COMMAND interface and receives the callback in Java.
- PRoot-Distro's ps registry supplies the session PID/container mapping. ArchMobile stores the PID and process start-time for its foreground session, verifies both before shutdown, then uses PRoot-Distro's kill command to stop that tracked guest process tree.
- Termux:X11 is a separate optional Android app plus a Termux package. The desktop launcher waits for the Termux:X11 display socket and uses PRoot-Distro's --shared-tmp option, DISPLAY=:1, and dbus-run-session.
- Optional x86_64 support is isolated in a second Arch Linux container. PRoot-Distro selects QEMU user-mode from the container's ELF architecture and requires the matching Termux QEMU package.
- Box64 is built inside the ARM64 Arch guest using upstream's documented PRoot configuration. Programs are launched explicitly through Box64; automatic binfmt_misc registration is not assumed.

## Runtime boundaries

PRoot is user-space path and process emulation over the Android/Linux host kernel. ArchMobile does not provide a guest kernel, hardware virtualization, a real root account, or independent Linux namespaces. See limitations.md.
