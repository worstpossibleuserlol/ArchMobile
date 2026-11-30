# ArchMobile launch flow

## Required user experience

Opening ArchMobile should show a loading screen, prepare or resume the Linux runtime, and then enter Arch Linux. The intended experience is **loading screen → Arch Linux**, not a permanent setup dashboard.

The Android frontend is intentionally not being built in this integration phase. This document and the startup script define the contract that a later frontend must call.

## Runtime entry point

The bundled startup script at app/src/main/assets/scripts/80-start-archmobile.sh is the single launch entry point. It:

1. Confirms the phone is ARM64 and checks the Termux runtime dependencies.
2. Installs the official Arch Linux ARM64 root filesystem only when the archmobile container is absent.
3. Checks the first-boot marker and initializes Arch Linux ARM package keys and package updates only once.
4. Starts XFCE in Termux:X11 when XFCE and both X11 components are already installed.
5. Otherwise, opens the Arch Linux ARM64 terminal.

An existing container is never reset or overwritten by this entry point. If installation or initialization fails, it stops and reports the error rather than continuing into a broken session.

## Future Android frontend contract

When app implementation begins, the Android activity should:

- show a full-screen loading state immediately on launch;
- invoke the bundled startup script through the explicitly permissioned Termux RUN_COMMAND bridge;
- display stage text supplied by the runtime bridge while setup or startup is in progress;
- hand the foreground to the Linux desktop/terminal session when it is ready;
- not show a home dashboard between the loading screen and Arch Linux.

The frontend must not claim a session is ready just because the Termux service accepted the command. It needs a real ready signal or a confirmed foreground session. That hand-off is not implemented in this branch.

## First-launch versus later launches

- First launch downloads and imports the ARM64 rootfs, initializes Arch Linux ARM keys, updates the guest, and enters Linux.
- Later launches reuse the existing container and do not repeat the first-boot package update.
- If XFCE is installed and Termux:X11 is available, launch the desktop.
- If the desktop is not installed or X11 is unavailable, launch the Arch terminal.
