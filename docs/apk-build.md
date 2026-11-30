# APK build and delivery

The CI workflow runs the project verification suite and compiles an Android debug APK. On success, it copies the APK to the exact filename `ArchMobile_Linux.apk`, generates a SHA-256 sidecar, and uploads both files as a 14-day GitHub Actions artifact named `ArchMobile_Linux`.

The APK is installable but debug-signed. It contains the Android launcher/controller, bundled shell scripts, and app resources. It does **not** embed Termux, Termux:X11, or the Arch Linux ARM root filesystem. Termux is installed separately; the Linux root filesystem is downloaded by ArchMobile on first launch from the official Arch Linux ARM generic AArch64 source.

The debug APK build does not prove the Linux environment has been exercised on a physical phone. The current CI tests shell syntax, runtime contracts, mocked lock/package/backup behavior, and Android compilation. Physical testing remains needed for Termux's Android command bridge, rootfs import, X11, audio, graphics, background restrictions, and actual package compatibility.
