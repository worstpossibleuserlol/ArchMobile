# ArchMobile launch flow

## Intended experience

**Open ArchMobile → loading screen → Arch Linux.** The app starts on a full-screen loading state and does not route users through a permanent setup dashboard.

The Android frontend is implemented in MainActivity on integration/session-manager. It uses the installed Termux app as the Linux command host; the Linux terminal itself remains a Termux session.

## Startup stages

1. **Android checks:** confirm the Termux package is installed, verify the Termux version supports result callbacks, and request the documented RUN_COMMAND permission.
2. **Runtime preparation:** run 79-prepare-archmobile.sh in a background Termux command. It checks ARM64, required Termux tools, PRoot-Distro session support, free storage, and active ArchMobile sessions.
3. **Filesystem preparation:** if the ArchMobile container is absent, download the official Arch Linux ARM64 generic rootfs over HTTPS, test the gzip stream, and import it. An existing container is preserved.
4. **First boot and guest validation:** initialize Arch Linux ARM package signing and perform the first update only once; then verify Bash, Pacman, and the initialization marker.
5. **Foreground session:** after the preparation result returns successfully, run 80-start-archmobile.sh as a foreground Termux session. It opens XFCE through Termux:X11 when available, otherwise it opens the Arch Linux terminal.
6. **Session state:** a session-active status is sent only after PRoot-Distro lists the new session. The Android screen can then show session controls if the user returns to ArchMobile.

## Termux setup

Termux 0.109 or newer is required for the Java RUN_COMMAND result callback used to join preparation to the foreground session. ArchMobile declares and requests com.termux.permission.RUN_COMMAND. In Termux, the user must manually set allow-external-apps=true in ~/.termux/termux.properties.

Android 10+ can prevent a background service from opening another app's activity. Termux's optional Draw Over Apps permission may be needed for the terminal session to open automatically. If it is not granted, the Termux notification can be tapped by the user. ArchMobile does not bypass these Android restrictions.

## Errors and recovery

A failed startup check stops the launch and exposes Retry, Open Termux, and Runtime Diagnostics actions. A duplicate launch is rejected rather than starting a second Arch session. The Linux filesystem is not deleted or re-imported during a normal launch.

The diagnostics script reports the host architecture, Android SDK level, storage, required Termux commands, PRoot-Distro version, container integrity, active sessions, and recent ArchMobile logs.

## Device validation still required

CI validates the source, scripts, tests, and Android debug compilation. A real device is still needed to verify the Termux version and permission flow, foreground activity launch, first rootfs download/import, interactive terminal input, session shutdown, Android process recovery, and optional XFCE/X11 launch.
