# Optional Box64 translator

Box64 is an optional x86_64 Linux user-space translator for the native ARM64 Arch guest. It is separate from the QEMU-backed x86_64 Arch container.

## Why it is optional

- Box64 runs x86_64 Linux programs by translating their instructions and using compatible native host libraries.
- It does not turn an x86_64 Windows executable into a runnable application by itself. Wine is a separate layer with its own requirements.
- Compatibility depends on each program, its shared libraries, graphics requirements, and the Android/PRoot environment.
- Box64 is not installed during the normal ArchMobile startup and is not required for ARM64 Linux programs.

## Build

Run app/src/main/assets/scripts/90-build-box64.sh from the primary Arch Linux ARM64 guest. The script:

1. installs Arch build tools;
2. downloads the Box64 source from the upstream GitHub repository;
3. checks out the pinned revision 691a8304aeee112e3038828939a55b8af534073b;
4. applies the upstream-documented Termux-in-PRoot build settings (ARM64=1, GCC, BAD_SIGNAL=ON);
5. builds with two parallel jobs by default and installs under /usr/local.

The job count can be set with ARCHMOBILE_BUILD_JOBS from 1 to 4. The conservative default avoids using all available memory on a phone. The source checkout is kept at ~/src/box64; the script refuses to overwrite a non-Git directory or discard local modifications.

## Run programs

Use Box64 explicitly from the Arch ARM64 terminal:

    box64 ./program

Automatic binfmt_misc registration is not enabled. Android does not provide the normal systemd-based binfmt setup assumed by many desktop Linux distributions, and ArchMobile does not try to mount or modify kernel binfmt state from an unprivileged userspace.

## Status

This is an experimental compatibility path. The source build command follows the upstream Box64 instructions for Termux inside PRoot, but ArchMobile has not yet compiled or run Box64 on a physical Android device. Do not treat this as a guarantee that every x86_64 application, game, graphics API, or library will work.
