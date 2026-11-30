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


## Project Vault (encrypted project snapshots)

Project Vault uses the official Restic Linux ARM64 release binary, pinned to **0.20.0** and SHA-256 verified before installation. It stores an encrypted, deduplicated local repository at `~/ArchMobileProjectVault/repository`.

1. Install / update Restic from Runtime Center.
2. Initialize the encrypted repository and enter a password in the Termux terminal. Save that password somewhere safe outside this device; the local password file is mode 0600, but a copy of the repository alone is not enough to recover it.
3. Add the project folders to protect. Only existing directories inside the Arch Linux home are accepted. The home directory itself, the vault repository and the password/config folder cannot be selected.
4. Create a snapshot manually, or enable automatic snapshots. Enabling automation creates an initial snapshot, then schedules another every 30 minutes while ArchMobile is running.

The automatic scheduler runs in a separate tmux server and is restarted by the ArchMobile launch flow after Android stops Termux. It cannot run while Android has stopped the entire Termux/PRoot runtime. The most recent snapshot can therefore be older than 30 minutes after a long shutdown.

The default exclude file omits common caches and generated directories such as `.cache`, `node_modules`, Gradle caches, Cargo registries, `target`, and `build`. Review `~/.config/archmobile/project-vault/excludes.txt` before relying on the first backup; edit it to match your projects. Configured source folders are recorded in `sources.list`.

Restoring a file or folder always writes into `~/ArchMobileProjectVault/Restores/<timestamp>` while leaving the current project untouched. Review the restored files before copying them back. The restore flow does not automatically overwrite or merge into your working project.

The repository is local to this device by default. It is useful for accidental edits/deletions, but it is not protection against losing the phone or its storage. Restic's repository is encrypted; the password file is local for unattended snapshots. Keep a separate copy of the password and copy/export the repository to separate storage for off-device protection. Cloud and remote backends are not configured by this feature. Snapshot retention is manual; ArchMobile does not automatically forget or prune old snapshots.

Automatic backups use the same backup lock as manual snapshots to prevent overlapping Restic writes. Repository verification is available as a manual Runtime Center action. Snapshot and restore behavior should still be tested on a physical Android device before relying on it for important data.


## Arch App Store

Arch App Store is an Android-controlled catalogue and package browser for the Arch Linux ARM64 guest. It reads the guest's configured Arch Linux ARM sync databases through Pacman rather than downloading application binaries from a separate store.

The curated catalogue includes:

- **Office & productivity:** LibreOffice.
- **Graphics & design:** GIMP, Inkscape, Krita, Blender.
- **Video & audio:** VLC, MPV, Audacity.
- **Internet:** Firefox and Chromium.
- **Development:** Geany, Neovim, GCC, Python, Rust, Node.js and Git.
- **File management:** Thunar, PCManFM and Ark.
- **Terminal & system tools:** Alacritty, tmux, btop, htop, Fastfetch, fzf, bat and nnn.
- **Desktop environments:** XFCE, LXQt and MATE package groups, plus Xfce Terminal.
- **Fonts & accessibility:** Noto, DejaVu and Liberation fonts, plus Orca.

The catalogue is intentionally curated, while repository search can find other packages in the currently configured Arch Linux ARM package databases. Every displayed package is checked against Pacman's metadata; only `aarch64` and architecture-independent (`any`) packages are marked installable. A package group is shown separately from a single package. Availability can change as Arch Linux ARM updates its repositories, so the runtime check is authoritative.

Installing an application runs `pacman -Syu --needed PACKAGE`, which performs a full system upgrade and installs the selected package in the same transaction. It does not use an unsafe sync-only partial-upgrade flow. Pacman shows the transaction and asks for confirmation in the Termux session. Removing a package uses `pacman -Rns PACKAGE` and also requires review of Pacman's proposed removal list. Desktop environment groups are install-only from this catalogue; remove their individual packages through Pacman if needed.

The store does not install from the AUR or execute PKGBUILD scripts. Package-file import is not enabled. Repository search is restricted to the guest's configured repositories and does not claim to cover AUR packages. Searching depends on the existing sync databases; use the store's full-system-upgrade action to refresh package databases safely.

The Android UI lists curated catalogue results, installed applications, and repository search results. Package state is checked in the Arch guest when the list is requested. The package database may be stale until the next full system upgrade. App availability does not guarantee that a graphical program will work in PRoot: GUI software normally needs a working XFCE/Termux:X11 desktop, and applications may have additional Android, memory, display, or hardware limitations. The store does not claim GPU acceleration or device-specific compatibility.
