# ArchMobile launch flow

## Intended experience

**Open ArchMobile → Arch Linux dashboard → download or launch Arch Linux.** The app opens on a DroidDesk-inspired grouped-card dashboard with Arch Linux branding. The Arch Linux ARM64 base filesystem is not included in the APK; it is downloaded from the dashboard when requested.

The Android frontend is implemented in MainActivity. It uses the installed Termux app as the Linux command host; the Linux terminal itself remains a Termux session.

## Startup stages

1. **Dashboard state:** read the saved install marker and show whether Arch Linux is installed. A first-time user sees the Download Arch Linux ARM64 action.
2. **Download:** fetch the official Arch Linux ARM64 generic rootfs and detached signature over HTTPS. Save the archive, signature, and SHA-256 sidecar in Downloads/ArchMobile. A failed or partial download is deleted and can be retried.
3. **Android checks:** confirm the Termux package is installed, verify the Termux version supports result callbacks, and request the documented RUN_COMMAND permission.
4. **Runtime preparation:** run 79-prepare-archmobile.sh in a background Termux command. It checks ARM64, required Termux tools, PRoot-Distro session support, free storage, and active ArchMobile sessions.
5. **Filesystem verification and import:** verify the SHA-256 checksum and gzip stream, retrieve the Arch Linux ARM signing key, confirm the pinned full fingerprint, verify the detached PGP signature, then import with PRoot-Distro. An existing container is preserved.
6. **First boot and guest validation:** initialize Arch Linux ARM package signing and verify Bash, Pacman, and the initialization marker.
7. **Foreground session:** after the preparation result returns successfully, run 80-start-archmobile.sh as a foreground Termux session. It opens XFCE through Termux:X11 when available, otherwise it opens the Arch Linux terminal.
8. **Session state:** a session-active status is sent only after PRoot-Distro lists the new session. The dashboard can then show the active-session status and stop control.

## Termux setup

Termux 0.109 or newer is required for the Java RUN_COMMAND result callback used to join preparation to the foreground session. ArchMobile declares and requests com.termux.permission.RUN_COMMAND. In Termux, the user must manually set **allow-external-apps=true** in **~/.termux/termux.properties**.

Run **termux-setup-storage** in Termux and grant shared-storage access so Termux can read the downloaded archive staged in Android Downloads.

Android 10+ can prevent a background service from opening another app's activity. Termux's optional Draw Over Apps permission may be needed for the terminal session to open automatically. If it is not granted, the Termux notification can be tapped by the user. ArchMobile does not bypass these Android restrictions.

## Errors and recovery

A failed startup check updates the dashboard status and exposes the Runtime Center and diagnostics actions. The launch card remains available for another attempt. A duplicate launch is rejected rather than starting a second Arch session. The Linux filesystem is not deleted or re-imported during a normal launch.

The diagnostics script reports the host architecture, Android SDK level, storage, required Termux commands, PRoot-Distro version, container integrity, active sessions, and recent ArchMobile logs.

## Device validation still required

CI validates the source, scripts, tests, and Android debug compilation. A real device is still needed to verify in-app downloads, MediaStore access, signature-key retrieval, Termux permissions, first rootfs import, interactive terminal input, session shutdown, Android process recovery, and optional XFCE/X11 launch.
