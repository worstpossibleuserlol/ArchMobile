# APK build and delivery

The CI workflow verifies all source scripts and mocked safety tests, then downloads the official Arch Linux ARM generic AArch64 base rootfs and detached PGP signature from an HTTPS mirror. It verifies the upstream signature before changing the image, then uses QEMU AArch64 user-mode emulation in a chroot to provision a workstation profile into the rootfs before recompressing it for the APK. The pinned PGP signature authenticates the archive independently of the mirror.

Before the APK is compiled, CI:

1. Imports the Arch Linux ARM signing key from a public keyserver.
2. Confirms the full fingerprint is exactly `68B3537F39A313B3E574D06777193F152BDBE6A6`.
3. Verifies the detached signature for `ArchLinuxARM-aarch64-latest.tar.gz`.
4. Checks the gzip stream and enforces a 1.5 GB maximum compressed archive size.
5. Extracts the authenticated base image and installs the full XFCE desktop, file manager, developer toolchain, scripting runtimes, networking utilities, terminal productivity tools, and available multimedia/office/graphics applications using Arch Linux ARM's package manager under QEMU AArch64.
6. Records the installed package inventory, recompresses the provisioned rootfs, and generates a new SHA-256 manifest. The upstream detached signature is retained as provenance for the original base archive; it does not purport to sign the modified workstation image.

The build removes downloaded package archives after the workstation software is installed, verifies the core desktop and developer commands, keeps the resulting APK above 1 GB and below the 4 GB ZIP boundary, and splits it into 200 MiB upload parts. The build runs pacman with its download sandbox disabled only inside the CI chroot because the runner kernel lacks Landlock; it does not bake this build-only override into the guest. On the device, ArchMobile checks `/sys/kernel/security/lsm` and disables only pacman's download filesystem sandbox when Landlock is absent. Package signature verification remains enabled. The build outputs **`ArchMobile_Linux.apk`**, a SHA-256 sidecar, and rootfs provenance. CI enforces a minimum APK size of 1,000,000,000 bytes so a launcher-only or base-only APK cannot pass as the workstation build. Because the complete APK exceeds the per-artifact download limit, CI splits it into numbered 200 MiB chunks and uploads each chunk as a separate GitHub Actions artifact. Download all chunks (part 00, 01, 02, and any later parts), place them in one directory, and run `cat ArchMobile_Linux.apk.part-* > ArchMobile_Linux.apk` in Termux or a Linux shell. Then verify it with `sha256sum -c ArchMobile_Linux.apk.sha256`. The APK is debug-signed. It includes the official Arch Linux ARM64 base userspace archive, but not Termux or Termux:X11; those remain separate Android applications.

## First install

The Android app streams the bundled rootfs to `Downloads/ArchMobile` through MediaStore. The user must run `termux-setup-storage` in Termux and grant shared-storage access so Termux can read the staged archive. The runtime script checks the staged archive against its SHA-256 sidecar and checks gzip integrity before passing it to PRoot-Distro for local import. After the guest passes validation, the staged Downloads copy is removed. The original compressed rootfs remains embedded in the installed APK.

The bundled image includes XFCE, Thunar, Git, Python, base-devel, CMake, Ninja, curl, wget, rsync, unzip, tmux, btop, fastfetch, fzf, bat, nnn, and optional repository-available additions such as Firefox, LibreOffice, GIMP, Inkscape, VLC, MPV, FFmpeg, and Audacity. The exact installed package list is recorded inside the guest at `/var/lib/archmobile/bundled-packages.txt`. Run `84-workstation-status.sh` from Termux to inspect which workstation commands and desktop apps are present. At least 10 GB of free internal storage is recommended for the expanded image, first import, and future package updates. The base OS import and initial keyring setup do not require a network rootfs download. Full package upgrades, XFCE, and optional applications still require internet access.

## Build locally

The local build path requires Java 17, Android SDK platform 36/build-tools 36.0.0, Gradle 9.6.0, curl, gzip, GnuPG, and network access to the official Arch Linux ARM host and the public keyserver. Run the same rootfs download/signature verification procedure from the CI workflow before compiling:

```sh
gradle --no-daemon :app:assembleDebug
cp app/build/outputs/apk/debug/app-debug.apk ArchMobile_Linux.apk
```

A local Gradle compile without generating the `app/src/main/assets/rootfs/` files will not produce a working bundled-rootfs APK. The signed rootfs asset must exist before build.

## Validation boundaries

CI validates shell syntax, runtime contracts, mocked rootfs checksum/import behavior, other mocked safety tests, and Android compilation. It does not prove first-run MediaStore access, Termux shared-storage permissions, PRoot extraction, or XFCE operation on a physical phone.
