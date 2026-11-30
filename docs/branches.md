# Integration branches

The integration work is staged so each subsystem can be reviewed independently. The compatibility and utility branches build on the original runtime, desktop, and launch-flow work; none is merged into main.

| Branch | Scope |
|---|---|
| integration/termux-runtime | Native Android controller scaffold, Termux RUN_COMMAND bridge, Arch ARM64 download/import and terminal scripts. |
| integration/desktop-x11 | XFCE + Thunar installation and Termux:X11 setup/launch integration. |
| integration/emulation | Initial upstream register, runtime limitations, third-party notices, and CI foundation. |
| integration/launch-flow | Single launch entry point, one-time first-boot initialization, X11 activity hand-off, and loading-screen-to-Linux requirements. |
| integration/x86_64-qemu | Optional Arch Linux x86_64 container using Termux QEMU user-mode through PRoot-Distro. |
| integration/box64 | Pinned upstream Box64 source build inside the ARM64 Arch guest. |
| integration/linux-tools | Optional terminal file manager, resource monitor, system summary, fuzzy finder, and syntax-highlighted file viewer. |

The Android frontend and APK build remain deferred until the Linux runtime branches are reviewed and tested.
