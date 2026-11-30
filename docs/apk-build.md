# APK build and delivery

The CI workflow verifies all source scripts and mocked safety tests, then downloads the official Arch Linux ARM generic AArch64 base rootfs and detached PGP signature from an HTTPS mirror. The pinned PGP signature authenticates the archive independently of the mirror.

Before the APK is compiled, CI:

1. Imports the Arch Linux ARM signing key from a public keyserver.
2. Confirms the full fingerprint is exactly `68B3537F39A313B3E574D06777193F152BDBE6A6`.
3. Verifies the detached signature for `ArchLinuxARM-aarch64-latest.tar.gz`.
4. Checks the gzip stream and enforces a 1.5 GB maximum compressed archive size.
5. Copies the archive, detached signature, SHA-256 manifest, and provenance record into the APK assets.

The build outputs **`ArchMobile_Linux.apk`**, a SHA-256 sidecar, and rootfs provenance. Because the complete APK exceeds the per-artifact download limit, CI splits it into numbered 75 MiB chunks and uploads each chunk as a separate GitHub Actions artifact. Download all chunks (part 00, 01, 02, and any later parts), place them in one directory, and run `cat ArchMobile_Linux.apk.part-* > ArchMobile_Linux.apk` in Termux or a Linux shell. Then verify it with `sha256sum -c ArchMobile_Linux.apk.sha256`. The APK is debug-signed. It includes the official Arch Linux ARM64 base userspace archive, but not Termux or Termux:X11; those remain separate Android applications.

## First install

The Android app streams the bundled rootfs to `Downloads/ArchMobile` through MediaStore. The user must run `termux-setup-storage` in Termux and grant shared-storage access so Termux can read the staged archive. The runtime script checks the staged archive against its SHA-256 sidecar and checks gzip integrity before passing it to PRoot-Distro for local import. After the guest passes validation, the staged Downloads copy is removed. The original compressed rootfs remains embedded in the installed APK.

At least 12 GB of free internal storage is required for the initial import. The bundled base OS, XFCE, browser, creative tools, media utilities, and development suite import without a second rootfs or desktop-package download. Full package upgrades and additional App Store applications still require internet access.

## Build locally

The local build path requires Java 17, Android SDK platform 36/build-tools 36.0.0, Gradle 9.6.0, curl, gzip, GnuPG, and network access to the official Arch Linux ARM host and the public keyserver. Run the same rootfs download/signature verification procedure from the CI workflow before compiling:

```sh
gradle --no-daemon :app:assembleDebug
cp app/build/outputs/apk/debug/app-debug.apk ArchMobile_Linux.apk
```

A local Gradle compile without generating the `app/src/main/assets/rootfs/` files will not produce a working bundled-rootfs APK. The signed rootfs asset must exist before build.

## Validation boundaries

CI validates shell syntax, runtime contracts, mocked rootfs checksum/import behavior, other mocked safety tests, and Android compilation. It does not prove first-run MediaStore access, Termux shared-storage permissions, PRoot extraction, or XFCE operation on a physical phone.


## Offline desktop and developer bundle

The large APK build provisions the official Arch Linux ARM64 root filesystem on a native GitHub-hosted ARM64 runner. CI verifies the upstream tarball signature, initializes the Arch Linux ARM package keyring, installs the offline suite using the guest's native pacman, verifies expected executables, and repacks the resulting filesystem.

Included offline suite:
- XFCE desktop, Thunar, archive tools, file previews, and common XFCE utilities.
- Firefox browser.
- GIMP raster editor and Inkscape vector editor.
- MPV and FFmpeg media tools.
- base-devel, GCC, Git, CMake, Ninja, Python/pip, Node.js/npm, Go, Rust.
- tmux, jq, ripgrep, fd, tree, rsync, htop, btop, fastfetch, fzf, bat, and nnn.

CI fails the APK job unless the final APK is at least 1,000,000,000 bytes and below the 2.25 GB artifact-splitting guardrail. The filesystem remains a genuine Arch Linux ARM64 userspace; no padding files are added. Termux:X11 remains a separate Android companion app. Reserve at least 12 GB free internal storage for first import.
