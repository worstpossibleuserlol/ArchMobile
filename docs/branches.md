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
| integration/session-manager | Android loading screen and launch hand-off; session recovery, verified shutdown, and diagnostics; Runtime Center with rootfs integrity/update checks, safe cache cleanup, full backup/restore/export; XFCE/Thunar controls, DPI and shared-folder integration, explicit Termux:API clipboard helpers; QEMU/Box64 compatibility reporting, per-app launch profiles, memory-aware build tuning, expanded safety tests, and Android debug-build CI. |

The cumulative proposal remains reviewable as draft PR #2. The session-manager branch now carries the cumulative runtime, desktop, filesystem-management, and compatibility integration proposal as a stacked draft PR against integration/linux-tools. The repository's main branch is unchanged.


- `integration/runtime-recovery` — adds an optional Runtime Recovery & Repair menu: read-only runtime inspection, safe retry of interrupted first-boot initialization, stale download staging cleanup, and mocked safety tests. It is stacked on `integration/session-manager` and does not replace the automatic loading-screen launch flow.

- `integration/workspace-checkpoints` — adds tmux-based local terminal workspace checkpoints using pinned tmux-resurrect and tmux-continuum upstream commits, periodic/manual saves, opt-in scrollback capture, and Android Runtime Center controls. Stacked on `integration/runtime-recovery`.

- `integration/project-vault` — adds encrypted, deduplicated Restic project snapshots, selected folder sources, staged restores, a 30-minute runtime scheduler, Runtime Center controls, and CI tests. Stacked on `integration/workspace-checkpoints`.


- `integration/arch-app-store` — adds a curated ARM64-aware Arch App Store, configured-repository search, installed-app browser, pacman-backed install/remove operations, Android menu integration, documentation and mocked package/architecture safety tests. Stacked on `integration/project-vault`.


- `release/bundled-arch-rootfs` — packages the official, PGP-verified Arch Linux ARM64 generic base root filesystem inside `ArchMobile_Linux.apk`; MainActivity stages it to Android Downloads and the Termux runtime imports it locally into PRoot-Distro. Based on the cumulative `main` branch, which already contains the runtime, desktop, QEMU/Box64, recovery, Workspace Checkpoints, Project Vault, and Arch App Store integrations.
