# Current limitations and compatibility

- **Not a virtual machine:** PRoot runs guest userspace processes on the Android host kernel. It does not boot an Arch kernel.
- **No real root:** the guest's root identity is emulated. Kernel-level operations such as mounting filesystems, loading modules, and managing real network namespaces are unavailable.
- **No full init system:** PRoot-Distro documents that systemd, OpenRC, socket activation, cgroups, and real namespaces are outside its normal operating model. Run individual processes instead of expecting a complete system service manager.
- **Performance trade-off:** PRoot intercepts system calls, so compilation and filesystem-heavy package operations can be slower than native Linux.
- **Graphics are separate:** Termux:X11 supplies an X server. It does not guarantee hardware-accelerated Mali graphics for every application. GPU acceleration is not claimed by this initial build.
- **Android background limits:** Android or device power management can stop background processes. Keep Termux visible during setup and desktop sessions; configure battery use only through normal Android settings.
- **Architecture scope:** the first root filesystem is Arch Linux ARM64 (`aarch64`). Cross-architecture programs are not automatically supported.
- **Rootfs provenance:** the official generic AArch64 instructions link the rootfs tarball but do not publish a detached signature for that archive. ArchMobile downloads it over HTTPS and checks gzip integrity; this is not an independent cryptographic signature check of the rootfs archive. Pacman package-signature verification is initialized inside the guest.
- **Experimental compatibility:** Box64Droid is treated as a legacy reference, not a maintained dependency. Box64 and QEMU are optional future work until verified on actual Android devices.

ArchMobile 0.1.0 is a foundation. An APK build, device installation, rootfs import, pacman initialization, and an XFCE session still need end-to-end validation on real hardware.
