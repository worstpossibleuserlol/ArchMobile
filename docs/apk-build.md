# APK build and delivery

The CI workflow validates the source scripts and mocked safety tests, then compiles the Android application without downloading or embedding the Arch Linux root filesystem.

The build outputs **ArchMobile_2.0.0.apk** and a SHA-256 sidecar. CI enforces a maximum APK size of 100 MiB and checks the APK archive to ensure the Arch Linux root filesystem is not bundled. One GitHub Actions artifact contains the installable APK and checksum; there are no numbered APK parts.

## In-app Arch Linux download

The user taps **Download Arch Linux ARM64** in the ArchMobile dashboard. The Android app downloads the official Arch Linux ARM generic AArch64 archive and detached PGP signature from the HTTPS mirror into Downloads/ArchMobile. It writes a SHA-256 sidecar derived from the received archive. The download uses HTTPS, connection/read timeouts, a progress indicator, and temporary MediaStore files that are published only when complete.

The user then taps **Install downloaded Arch Linux**. Termux must have shared-storage access configured using termux-setup-storage. The preparation script:

1. Verifies the SHA-256 sidecar and gzip stream.
2. Retrieves the pinned Arch Linux ARM signing key.
3. Confirms its full fingerprint is **68B3537F39A313B3E574D06777193F152BDBE6A6**.
4. Verifies the detached signature for the downloaded archive.
5. Checks free space and active PRoot sessions before importing the archive.
6. Initializes Arch Linux ARM package-signing keys and validates Bash and Pacman.

The archive, checksum, and detached signature are deleted only after the import and first-boot validation succeed. If validation fails, the downloaded files remain available for diagnosis/retry unless the download itself was incomplete or invalid.

At least 6 GB of free internal storage is recommended for the initial import and keyring setup. The base system download is independent of APK installation. XFCE, optional x86_64 compatibility, Box64, and additional Arch applications are installed separately.

## Build locally

The local build path requires Java 17, Android SDK platform 36/build-tools 36.0.0, and Gradle 9.6.0:

    gradle --no-daemon :app:assembleDebug
    cp app/build/outputs/apk/debug/app-debug.apk ArchMobile_2.0.0.apk
    stat -c '%s bytes' ArchMobile_2.0.0.apk

The rootfs is downloaded from inside the running app, not by Gradle or CI.

## Validation boundaries

CI validates shell syntax, runtime contracts, mocked rootfs checksum/signature/import behavior, other mocked safety tests, Android compilation, and the APK-size/rootfs-exclusion checks. It does not prove first-run MediaStore access, real keyserver access, Termux shared-storage permissions, PRoot extraction, or XFCE operation on a physical phone.
