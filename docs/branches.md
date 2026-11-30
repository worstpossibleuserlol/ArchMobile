# Integration branches

The integration work is staged so each subsystem can be reviewed independently. The session-manager branch is stacked on the cumulative Linux-tools branch. None of these branches is merged into main.

| Branch | Scope |
|---|---|
| integration/termux-runtime | Native Android controller scaffold, Termux RUN_COMMAND bridge, Arch ARM64 download/import and terminal scripts. |
| integration/desktop-x11 | XFCE + Thunar installation and Termux:X11 setup/launch integration. |
| integration/emulation | Initial upstream register, runtime limitations, third-party notices, and CI foundation. |
| integration/launch-flow | Single launch entry point, one-time first-boot initialization, X11 activity hand-off, and launch-flow requirements. |
| integration/x86_64-qemu | Optional Arch Linux x86_64 container using Termux QEMU user-mode through PRoot-Distro. |
| integration/box64 | Pinned upstream Box64 source build inside the ARM64 Arch guest. |
| integration/linux-tools | Optional terminal file manager, resource monitor, system summary, fuzzy finder, and syntax-highlighted file viewer. |
| integration/session-manager | Android loading screen and Termux launch hand-off, runtime checks, session locking/recovery, verified shutdown, diagnostics, session safety tests, and Android debug-build CI. |

The cumulative proposal remains reviewable as draft PR #2. The session-manager work is proposed as a stacked draft PR against integration/linux-tools. The repository's main branch is unchanged.
