# Integration branches

The integration work is staged so each subsystem can be reviewed independently. The final `integration/emulation` branch is cumulative and contains the earlier steps.

| Branch | Scope |
|---|---|
| `integration/termux-runtime` | Native Android controller, Termux RUN_COMMAND bridge, Arch ARM64 download and gzip-stream integrity check, PRoot-Distro install and terminal scripts. |
| `integration/desktop-x11` | XFCE + Thunar installation and Termux:X11 setup/launch integration. |
| `integration/emulation` | Upstream register, QEMU/Box64 evaluation, optional add-ons, limitations, licensing notes, and CI workflow. |

The proposed integration should be reviewed and built before it is merged into `main`.
