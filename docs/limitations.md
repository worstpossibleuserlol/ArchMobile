# Current limitations and compatibility

- **Not a virtual machine:** PRoot runs guest userspace processes on the Android host kernel. It does not boot an Arch kernel.
- **No real root:** the guest's root identity is emulated. Kernel-level operations such as mounting filesystems, loading modules, and managing real network namespaces are unavailable.
- **No full init system:** PRoot does not provide a complete second Linux machine with a separate kernel and all normal service-manager features.
- **Performance trade-off:** PRoot intercepts system calls, so compilation and filesystem-heavy package operations can be slower than native Linux.
- **Graphics are separate:** Termux:X11 supplies an X server. It does not guarantee hardware-accelerated Mali graphics for every application. GPU acceleration is not claimed by this integration.
- **Android background limits:** Android or device power management can stop background processes. Keep Termux visible during setup and desktop sessions; configure battery use only through normal Android settings.
- **Primary architecture:** the default root filesystem is Arch Linux ARM64 (aarch64) and is intended to execute ARM64 Linux programs natively.
- **Optional x86_64 profile:** the secondary Arch Linux x86_64 OCI image uses QEMU user-mode through PRoot-Distro. It is emulation, not hardware virtualization, and may be substantially slower. It must be installed separately and is not the default launch environment. Compatibility with individual x86_64 programs remains to be tested.
- **Box64:** the build script fetches a pinned upstream revision and compiles it inside the ARM64 guest. It is experimental in this Android/PRoot combination; compatibility varies by program and libraries. Users must invoke programs with box64 ./program; automatic binfmt_misc registration is not enabled.
- **Rootfs provenance:** the official generic AArch64 instructions link the rootfs tarball but do not publish a detached signature for that archive. ArchMobile downloads it over HTTPS and checks gzip integrity; this is not an independent cryptographic signature check of the rootfs archive. Pacman package-signature verification is initialized inside the guest.

The Android frontend's loading-screen-to-Linux hand-off is a documented requirement, not implemented in this branch. ARM64 rootfs import, QEMU x86_64 execution, Box64 compilation/execution, Termux:X11 launch, and the Android launch hand-off still require physical-device testing.
