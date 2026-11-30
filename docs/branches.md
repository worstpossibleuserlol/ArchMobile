# Integration and release branches

The integration branches were created in layers so each subsystem could be reviewed independently. The cumulative versions of their work are already present on `main` (including the Termux runtime, desktop/X11 integration, QEMU/Box64 compatibility, Linux tools, session management, runtime recovery, Workspace Checkpoints, Project Vault, and Arch App Store).

| Branch | Feature area |
|---|---|
| `integration/termux-runtime` | Termux RUN_COMMAND bridge, Arch ARM64 userspace preparation, and terminal launch. |
| `integration/desktop-x11` | Optional XFCE/Thunar desktop through Termux:X11. |
| `integration/emulation` | Upstream integration records, runtime limitations, third-party notices, and CI foundation. |
| `integration/launch-flow` | Main launch loading flow and initialization hand-off. |
| `integration/x86_64-qemu` | Optional Arch x86_64 guest through QEMU user-mode. |
| `integration/box64` | Optional pinned Box64 build and application launch profiles. |
| `integration/linux-tools` | Terminal tools and file-manager support. |
| `integration/session-manager` | Runtime Center, session tracking/shutdown, desktop controls, compatibility/performance reporting, and diagnostics. |
| `integration/runtime-recovery` | Safe runtime inspection, repair, and recovery. |
| `integration/workspace-checkpoints` | tmux-resurrect/tmux-continuum workspace saves and restores. |
| `integration/project-vault` | Restic encrypted project snapshots and staged restores. |
| `integration/arch-app-store` | Curated ARM64-aware package catalogue and Pacman-backed package actions. |
| `release/archmobile-linux-apk` | APK identity, icon, artifact packaging, and checksum workflow. |
| `release/bundled-arch-rootfs` | Bundles the PGP-verified official Arch Linux ARM64 generic base filesystem in the APK and imports it locally on first launch. |
| `release/archmobile-offline-suite` | Builds an offline-ready Arch ARM64 desktop, graphics, browser, media, and developer tool suite on a native ARM64 CI runner, then packages the provisioned filesystem into the APK. |

The bundled-rootfs release branch is based on the current cumulative `main` branch. It retains the existing integration features rather than rebuilding the project from an older branch or replacing later runtime scripts with older versions.
