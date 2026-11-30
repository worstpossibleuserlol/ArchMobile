# Upstream integration register

ArchMobile uses upstream projects as installed dependencies, external apps, OCI images, or runtime source inputs. It does not copy whole repositories into this project. Revisions below identify the upstream snapshots inspected for this branch; they are not runtime binary pins unless explicitly stated.

| Upstream | Inspected revision | License / status | ArchMobile use |
|---|---|---|---|
| [termux/proot-distro](https://github.com/termux/proot-distro) | master / f8abdd9957f80586fb184fdd7d558950b8e641db | GPL-3.0-only; active | Primary rootless container manager. Supports local rootfs archives, OCI images, architecture selection, and QEMU user-mode integration. |
| [termux/termux-app](https://github.com/termux/termux-app) | master / 8629e632fcb95da272221be327db653fb24befe9 | GPLv3-only; active | External Android command host through the documented RUN_COMMAND service. No Termux source is copied. |
| [termux/termux-x11](https://github.com/termux/termux-x11) | master / 24ce2076fe68eff1599da286c5c162f7693c0501 | GPL-3.0; active | Optional graphical display app and companion Termux package. |
| [termux/termux-packages](https://github.com/termux/termux-packages) | master / f9cfade6b829b54de7090ceca85719ae47e0d68e | QEMU package recipe GPL-2.0; active | Supplies the qemu-user-x86-64 Termux package used by the optional x86_64 profile; it provides qemu-x86_64 on supported ARM64 devices. |
| [archlinux/archlinux-docker](https://github.com/archlinux/archlinux-docker) | master / d9f7a01562208910488140c54ffe402c3e7a231e | GPL-3.0 image-build scripts; active | Publishes official Arch Linux OCI images. ArchMobile pulls the archlinux:base image from the official Docker Hub image for the optional x86_64 guest; it does not rehost the image. |
| [qemu/qemu](https://github.com/qemu/qemu) | master / 9cda597a1a3903d090e8e55e23f5b8a859da88ab | Multi-component licensing; active | Upstream source behind Termux's QEMU package. ArchMobile uses the packaged QEMU user-mode emulator, not a vendored QEMU build. |
| [ptitSeb/box64](https://github.com/ptitSeb/box64) | main / 691a8304aeee112e3038828939a55b8af534073b | MIT; active | Optional x86_64 Linux user-space translator. Its source is fetched at this pinned commit and built inside the native ARM64 Arch guest. |
| [termux/termux-boot](https://github.com/termux/termux-boot) | master | GPL-3.0; active | Evaluated but not adopted: ArchMobile should start when its app is opened, not silently launch at Android device boot. |
| [Ilya114/Box64Droid](https://github.com/Ilya114/Box64Droid) | legacy reference | GPL-3.0; unmaintained according to its README | Research reference only. No source or scripts copied. |

## PRoot-Distro and PRoot

The primary runtime installs proot-distro through Termux's package manager. The ARM64 guest is downloaded from the official Arch Linux ARM generic AArch64 URL over HTTPS; the archive is checked with gzip -t and then imported. The generic AArch64 page does not publish a detached signature for the rootfs archive, so ArchMobile does not claim signed-rootfs verification.

PRoot-Distro's quiet container listing prints bare container names. ArchMobile uses this output rather than parsing human-readable terminal formatting.

## Termux RUN_COMMAND

The later Android frontend is expected to request com.termux.permission.RUN_COMMAND and send the fixed startup script to com.termux.app.RunCommandService. Termux also requires the user to set allow-external-apps=true in ~/.termux/termux.properties. Both protections remain under user control.

## Termux:X11

The Android X11 app and the Termux-side termux-x11-nightly package are both required. Termux:X11 documents --shared-tmp for PRoot sessions. The launcher opens the X11 Android activity, starts display :1, waits for the socket, and then launches XFCE with DISPLAY=:1 and dbus-run-session.

## QEMU x86_64 user-mode

The optional x86_64 profile installs Termux's qemu-user-x86-64 package, then asks PRoot-Distro to import the official archlinux:base OCI image as architecture x86_64. PRoot-Distro reads the guest's ELF architecture and selects the matching QEMU user-mode executable. This is a separate x86_64 userspace container and does not change the default ARM64 environment.

The official Docker Hub Arch Linux image is amd64-only. The x86_64 profile is therefore intentionally optional and only targeted at ARM64 Termux hosts with the matching QEMU package. The install script verifies that the guest reports x86_64 after setup.

## Box64

Box64 is compiled inside the primary ARM64 guest, not directly inside the Android Termux host. The script follows the upstream instructions for a Termux PRoot environment (ARM64=1, GCC, and BAD_SIGNAL=ON) and pins the source to a reviewed commit. Programs must be launched explicitly with box64 ./program. This is experimental and is not presented as a guaranteed compatibility layer.

## Licensing policy

No upstream application source code is copied into this repository. ArchMobile uses dependencies through their upstream package managers and documented interfaces. The optional Docker image is distributed by Arch Linux, not rehosted here. Box64 source is downloaded by the build script when requested. If a future version vendors source or distributes prebuilt upstream binaries, include the exact corresponding license texts and source obligations for those selected revisions.
