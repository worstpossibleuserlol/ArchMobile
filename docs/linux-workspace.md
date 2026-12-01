# Linux Workspace

The Linux Workspace center prepares a practical home directory inside the Arch Linux ARM64 guest without replacing user files.

## Workspace setup

Choose **Linux tools & settings → Linux workspace & desktop essentials → Set up Linux home and shared files**.

The setup creates the usual home folders: Desktop, Documents, Downloads, Music, Pictures, Public, Templates, Videos and Projects. When Termux shared storage is already enabled, ArchMobile binds the Android folder at /mnt/shared and creates a Shared files link in the Linux home directory.

Shortcuts are created only for applications already installed in the guest: Thunar, Mousepad, Firefox, Xarchiver and XFCE Task Manager. ArchMobile marks its own shortcuts so a reset removes only those shortcuts and the Shared files link it created. Existing personal folders, files and unmanaged desktop shortcuts are kept.

To connect Android storage, open Termux and run:

    termux-setup-storage

Grant the Android storage permission, then run workspace setup again. The next Linux session exposes the shared folder at /mnt/shared.

## Optional package sets

- **Command-line essentials:** Git, manual pages, Bash completion, less, tree, ZIP tools, rsync, jq, ripgrep, fd and htop.
- **Desktop essentials:** Mousepad, Ristretto, Xarchiver, Thunar archive integration, XFCE Task Manager and GVFS backends.

Before installing, ArchMobile checks each package against the guest live repository metadata and accepts only aarch64 or architecture-independent packages. Pacman displays the full system-upgrade and dependency transaction for the user to review. Package changes are blocked while an ArchMobile session or another maintenance operation is active.

The package sets are optional and may use additional storage. Desktop applications need a working Termux:X11 session. Package availability and dependencies are determined by the configured Arch ARM repositories at install time.
