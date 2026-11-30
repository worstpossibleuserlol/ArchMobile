# Current limitations and compatibility

- **Not a virtual machine:** PRoot runs guest userspace processes on the Android host kernel. It does not boot an Arch kernel.
- **No real root:** the guest's root identity is emulated. Kernel-level operations such as mounting filesystems, loading modules, and managing real network namespaces are unavailable.
- **No full init system:** PRoot does not provide a complete second Linux machine with a separate kernel and all normal service-manager features.
- **Performance trade-off:** PRoot intercepts system calls, so compilation and filesystem-heavy package operations can be slower than native Linux.
- **Graphics are separate:** Termux:X11 supplies an X server. It does not guarantee hardware-accelerated Mali graphics for every application. GPU acceleration is not claimed by this integration.
- **Android background limits:** Android or device power management can stop background processes or prevent a background service from opening the Termux activity. Termux's Draw Over Apps permission may be needed for automatic foreground hand-off; otherwise the user may need to tap the Termux notification.
- **Termux bridge requirements:** the Java RUN_COMMAND result callback requires Termux 0.109 or newer. The user must grant ArchMobile the RUN_COMMAND permission and manually set allow-external-apps=true in Termux's termux.properties.
- **Primary architecture:** the default root filesystem is Arch Linux ARM64 (aarch64) and is intended to execute ARM64 Linux programs natively.
- **Optional x86_64 profile:** the secondary Arch Linux x86_64 OCI image uses QEMU user-mode through PRoot-Distro. It is emulation, not hardware virtualization, and may be substantially slower. It must be installed separately and is not the default launch environment. Compatibility with individual x86_64 programs remains to be tested.
- **Box64:** this optional translator is compiled inside the ARM64 guest and requires explicit launches with box64 ./program. It is experimental in this Android/PRoot combination; compatibility varies by application, ABI, libraries, and graphics needs. Automatic binfmt_misc registration is not enabled.
- **Bundled rootfs:** the APK contains the official generic Arch Linux ARM64 base userspace archive. CI verifies the upstream detached PGP signature against the published Arch Linux ARM signing-key fingerprint, then generates a SHA-256 manifest that is checked again on device before import.
- **Termux shared storage:** Android stages the bundled archive in Downloads/ArchMobile. The user must run `termux-setup-storage` in Termux and grant access before first import. The staged archive is removed after successful import to avoid keeping a second large copy.
- **Not a bootable kernel image:** the generic rootfs includes a kernel package, but PRoot cannot boot it. Android's kernel remains the host kernel; ArchMobile is a complete bundled userspace, not a dual-boot or standalone OS image.
- **Offline base, online packages:** the base OS can be imported without downloading the rootfs. A full pacman upgrade, XFCE, and additional App Store applications still require network access.

The loading screen and Termux foreground-session hand-off are implemented in the session-manager branch, but still require real-device validation. CI compiles a debug APK and runs shell/session tests; it does not prove that Termux permissions, background activity launch, rootfs import, interactive session input, or XFCE/X11 will work on every Android device.
