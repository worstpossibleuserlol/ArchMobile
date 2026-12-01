# ArchMobile launch flow

## Intended experience

**Open ArchMobile → guided checks → Arch Linux.** The app starts on its loading screen and opens the Linux terminal or optional XFCE desktop after the required setup is ready.

ArchMobile runs an Arch Linux ARM64 userspace through Termux and PRoot-Distro. Android keeps its own kernel; this is not a second booted kernel or a virtual machine.

## Startup stages

1. **Check Android and Termux:** confirm Termux is installed, check the Termux version needed for result callbacks, and request the RUN_COMMAND permission from Android.
2. **Check the actual Linux container:** run 79-prepare-archmobile.sh. The script checks PRoot-Distro's live container list and session registry; it does not trust an Android preference as proof that Linux is still installed.
3. **Request shared-storage access only when needed:** if the container is missing, the app guides the user to run termux-setup-storage in Termux and approve Android's storage prompt.
4. **Stage the bundled rootfs only when needed:** if no installed container exists and no staged archive is available, Java copies the verified ARM64 rootfs embedded in the APK to Downloads. Termux verifies SHA-256 and gzip before PRoot-Distro imports the local tarball.
5. **Initialize and validate the guest:** initialize Arch Linux ARM package-signing keys, write the first-boot marker, and verify Bash, Pacman and the imported userspace.
6. **Open a foreground Linux session:** run 80-start-archmobile.sh. It opens XFCE through Termux:X11 when the desktop and companion app are ready; otherwise it opens the ARM64 Linux terminal.
7. **Confirm the session:** ArchMobile reports the session as active only after PRoot-Distro lists the launched process.

If Termux's container is removed or its app data is reset, the next launch checks the actual container again. A missing container causes the bundled rootfs to be staged and imported again. An existing container is preserved.

## Termux setup and permissions

Termux 0.109 or newer is required for the Java RUN_COMMAND result callback. ArchMobile declares com.termux.permission.RUN_COMMAND and asks Android to grant it. Users can review it again from **Permissions & setup** in ArchMobile.

Termux also requires allow-external-apps = true in ~/.termux/termux.properties. This is a separate Termux security setting; ArchMobile does not silently change it. The app explains how to enable it and asks the user to do so in Termux before retrying.

Termux needs Android shared-storage access only for importing the bundled archive. The in-app **Permissions & setup** flow runs termux-setup-storage in a foreground Termux session, where Android can display its storage-permission prompt. ArchMobile does not request broad shared-storage permission for itself.

The **Draw over other apps** permission belongs to Termux and is optional. It can help Termux open terminal sessions automatically on Android 10+, but it is not required to run Linux. Without it, the user may need to tap the Termux notification to bring the session forward.

## Errors and recovery

Preparation has explicit outcomes for:
- Termux shared storage not yet configured (the app opens the permission guide).
- The bundled rootfs needing to be staged again (the app copies the APK asset).
- Another preparation already in progress.
- An existing Linux session already running.
- An invalid archive, failed checksum or damaged container.

The app does not delete an existing Linux container as part of normal startup. Runtime Diagnostics remains available when a check fails.

## Device validation still required

CI validates shell syntax, permission-helper behavior, container-recovery state transitions, runtime contracts and Android debug compilation. A real device is still needed to verify the Termux Android permission prompts, external-command setting, rootfs import, interactive terminal input, session shutdown, background process recovery and optional XFCE/X11 hand-off.
