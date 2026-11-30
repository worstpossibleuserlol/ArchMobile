# Runtime Center and data management

The Runtime Center appears after ArchMobile finishes a launch attempt or when a Linux session is available. It does not replace the automatic loading screen. It provides separate menus for runtime health, backup/storage, desktop integration, compatibility, and performance.

## Runtime checks and maintenance

- Status reports the Android API, host architecture, PRoot-Distro version, available storage/RAM, installed guest, active session, and optional QEMU/Box64 availability.
- Rootfs integrity checks confirm essential executables and the ArchMobile first-boot marker, then run Pacman's local database consistency check.
- Update runs the normal Arch Linux package upgrade. The repair pass refreshes package databases, upgrades packages, and checks Pacman metadata; it cannot reconstruct arbitrary deleted or corrupted files.
- Cache cleanup runs Pacman's safe unused-package-cache cleanup and PRoot-Distro orphan-only cache removal where that option is available. It does not intentionally remove user files or installed applications.
- Package maintenance, backup, restore, and cache cleanup are blocked while the ArchMobile prepare/session locks or PRoot-Distro session registry show an active session.

## Backups and migration

Full backups use PRoot-Distro's own `backup` TAR format and are stored in `$HOME/ArchMobileBackups`. Before backup, ArchMobile estimates the uncompressed rootfs size and requires additional free-space headroom. It validates the resulting gzip stream and verifies the archive contains the ArchMobile container directory.

Restore uses the latest dated user backup, validates it first, and makes an additional safety backup before replacing the installed rootfs. Restore is destructive to the current container contents. Keep an independent copy of important data before proceeding.

Export copies the latest regular backup to Android's Downloads folder under `ArchMobileBackups`. This requires Termux shared-storage setup and Android permission. For device migration, copy the archive into `$HOME/ArchMobileBackups` in the new Termux installation and then use Restore. The archive is not uploaded to a cloud service by ArchMobile.

## Desktop and Android file sharing

The desktop installer installs the Termux-side X11 package and the XFCE/Thunar packages in Arch Linux. The user must separately install the Termux:X11 Android app. Keyboard, mouse, and display settings open the corresponding XFCE settings tools while X11 display :1 is active.

DPI can be set to 96, 120, or 144; the setting is saved and applied on the next desktop launch. XFCE display settings provide the available resolution/mode controls for the active X server.

After running `termux-setup-storage` and granting Android storage permission, the Desktop menu can create `$HOME/storage/shared/ArchMobile`. On the next Arch Linux launch, this directory is bind-mounted at `/mnt/shared`. This is a shared directory, not a copy or automatic synchronization of the whole Android filesystem.

Clipboard helpers use Termux:API's command-line tools. The matching Termux:API Android companion app is required, and the commands are explicit terminal actions. Continuous clipboard sync between Android and every X11 application is not implemented.

## Compatibility and performance

The compatibility report detects the optional QEMU x86_64 guest and Box64 inside the ARM64 guest. QEMU user-mode is a separate x86_64 userspace emulation path; Box64 translates supported x86_64 Linux programs and must be invoked explicitly. Neither is a full virtual machine, and neither guarantees every Windows or Linux application will run.

Per-app launch profiles support native ARM64 and Box64 command execution inside the ARM64 guest. The profile helper validates profile names, runtime type, executable path, and working directory. It does not download applications or automatically install their dependencies.

The performance report displays current resource information and a conservative suggested Box64 build-job count from available RAM and CPU cores. It is not a benchmark or thermal prediction. Android may throttle, restrict, or stop background Termux processes; ArchMobile does not bypass Android power-management policies.

## Upstream references

- PRoot-Distro: https://github.com/termux/proot-distro
- Termux:X11: https://github.com/termux/termux-x11
- Termux:API: https://github.com/termux/termux-api
- Box64: https://github.com/ptitSeb/box64
- QEMU: https://github.com/qemu/qemu


## Runtime Recovery & Repair

The Recovery & Repair menu can inspect PRoot-Distro registration, essential guest executables, the ArchMobile first-boot marker, rootfs presence, and leftover download staging directories.

- **Inspect** is read-only and reports whether the container is registered, whether the guest core responds, and whether first-boot initialization completed.
- **Repair first boot** retries keyring initialization, Arch Linux ARM key population, and package synchronization only when the container is registered, essential guest tools work, and the first-boot marker is absent. It writes the marker atomically only after the commands succeed. Existing rootfs files are not deleted or replaced.
- **Clean abandoned downloads** removes only ArchMobile's matching temporary rootfs staging directories older than 24 hours. Recent staging directories and the installed rootfs are preserved.

All recovery actions acquire the same preparation and session locks and check PRoot-Distro's active-session registry. If essential guest files are missing, the tool stops and preserves the rootfs for manual diagnostics rather than automatically uninstalling or replacing it. A missing container is handled by the normal Retry launch flow. This feature does not promise automatic repair of arbitrary filesystem corruption or a failed PRoot-Distro import.


## Workspace Checkpoints (terminal sessions)

Workspace Checkpoints use two external MIT-licensed projects, installed from pinned upstream Git commits into the Arch guest:

- [tmux-resurrect](https://github.com/tmux-plugins/tmux-resurrect) saves tmux sessions, windows, panes, layouts, working directories, selected process commands, and optionally pane contents.
- [tmux-continuum](https://github.com/tmux-plugins/tmux-continuum) triggers automatic saves every 15 minutes and restores the last saved tmux environment when the tmux server starts.

After installation, close the existing plain terminal and relaunch ArchMobile. The terminal starts inside the `archmobile` tmux session. Manual shortcuts are **Ctrl-b, then Ctrl-s** to save and **Ctrl-b, then Ctrl-r** to restore. The Runtime Center can also request save/restore while the tmux server is active. Checkpoints live locally under `~/.tmux/resurrect`; no cloud upload is performed.

Pane scrollback capture is off by default because terminal output may include private text, passwords, or tokens. The Runtime Center can enable it after a warning. Checkpoint files are created with restrictive permissions. Avoid displaying secrets in terminal panes, especially when scrollback capture is enabled.

This is a **workspace checkpoint**, not a VM snapshot: it does not freeze RAM, pause arbitrary processes, or preserve GPU/application memory. Only supported programs/strategies can be relaunched; other work must be saved by the application itself. Files currently being edited are not rolled back to a historical copy by these plugins. The optional XFCE desktop and its GUI application state are not checkpointed. Android can still stop Termux; the most recent automatic save may be up to 15 minutes old, so use the manual save shortcut before important work or closing the app.
