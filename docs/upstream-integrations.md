# Upstream integration register

ArchMobile uses upstream projects as installed dependencies, external apps, OCI images, or runtime source inputs. It does not copy whole repositories into this project. Revisions below identify the upstream snapshots inspected for this integration; they are not runtime binary pins unless explicitly stated.

| Upstream | Inspected revision | License / status | ArchMobile use |
|---|---|---|---|
| [termux/proot-distro](https://github.com/termux/proot-distro) | master / f8abdd9957f80586fb184fdd7d558950b8e641db | GPL-3.0-only; active | Primary rootless container manager; supports local rootfs archives, OCI images, architecture selection, and QEMU user-mode integration. |
| [termux/termux-app](https://github.com/termux/termux-app) | master / 8629e632fcb95da272221be327db653fb24befe9 | GPLv3-only; active | External Android command host through the documented RUN_COMMAND service. No Termux source is copied. |
| [termux/termux-x11](https://github.com/termux/termux-x11) | master / 24ce2076fe68eff1599da286c5c162f7693c0501 | GPL-3.0; active | Optional graphical display app and companion Termux package. |
| [termux/termux-packages](https://github.com/termux/termux-packages) | master / f9cfade6b829b54de7090ceca85719ae47e0d68e | QEMU package recipe GPL-2.0; active | Supplies the qemu-user-x86-64 package used by the optional x86_64 profile. |
| [archlinux/archlinux-docker](https://github.com/archlinux/archlinux-docker) | master / d9f7a01562208910488140c54ffe402c3e7a231e | GPL-3.0 image-build scripts; active | Publishes official Arch Linux OCI images. The optional x86_64 guest uses the archlinux:base Docker Hub image; ArchMobile does not rehost it. |
| [qemu/qemu](https://github.com/qemu/qemu) | master / 9cda597a1a3903d090e8e55e23f5b8a859da88ab | Multi-component licensing; active | Upstream source behind Termux's QEMU package. ArchMobile uses the packaged user-mode emulator. |
| [ptitSeb/box64](https://github.com/ptitSeb/box64) | main / 691a8304aeee112e3038828939a55b8af534073b | MIT; active | Optional x86_64 Linux user-space translator built inside the native ARM64 Arch guest. |
| [jarun/nnn](https://github.com/jarun/nnn) | master / a93d0bd4c1871bc442165c792c1433984bd1cde5 | BSD-2-Clause; active | Optional terminal file manager installed from Arch repositories. |
| [aristocratos/btop](https://github.com/aristocratos/btop) | main / dff655f59e11bd0a571df43ca9128a96466c35bf | Apache-2.0; active | Optional terminal process/resource monitor installed from Arch repositories. |
| [fastfetch-cli/fastfetch](https://github.com/fastfetch-cli/fastfetch) | dev / 2507f040d11b11ca1267241344a5f16e99cbfaa3 | MIT; active | Optional Linux guest and environment summary tool installed from Arch repositories. |
| [junegunn/fzf](https://github.com/junegunn/fzf) | master / ed173e71e44b2a5fa6264ecf232a153dee6994d0 | MIT; active | Optional terminal fuzzy finder installed from Arch repositories. |
| [sharkdp/bat](https://github.com/sharkdp/bat) | master / c47644f027f726615eb239e249178e13bc21c3d2 | Apache-2.0; active | Optional syntax-highlighted file viewer installed from Arch repositories. |
| [termux/termux-boot](https://github.com/termux/termux-boot) | master | GPL-3.0; active | Evaluated but not adopted: ArchMobile should start when its app is opened, not silently launch at Android device boot. |
| [Ilya114/Box64Droid](https://github.com/Ilya114/Box64Droid) | legacy reference | GPL-3.0; legacy | Research reference only. No source or scripts copied. |

## Runtime integration

PRoot-Distro manages the primary ARM64 guest and optional QEMU x86_64 guest. Termux provides the Android-side runtime. Termux:X11 supplies the optional graphical display. The ArchMobile startup script enters Arch Linux after preparing or resuming the ARM64 environment.

## Linux terminal tools

The optional toolkit script installs nnn, btop, fastfetch, fzf, and bat through Arch Linux's package manager. Before the transaction, it checks live repository architecture metadata and rejects packages that are not built for aarch64 or any. Package changes are shown interactively; ArchMobile does not auto-confirm dependency changes.

The file-manager launcher uses genuine applications already packaged by Arch Linux: Thunar or PCManFM when a Termux:X11 display is available, with nnn as the terminal-only fallback. These optional applications are installed through the Arch App Store, not vendored into ArchMobile. See linux-tools.md for command examples and licensing.

## Licensing policy

No upstream application source code is copied into this repository. ArchMobile uses dependencies through their upstream package managers and documented interfaces. If a future version vendors source or distributes upstream binaries, include the exact corresponding license texts and source obligations for those selected revisions.


## Loading screen and command-result bridge

The Android controller uses the documented Termux Java RUN_COMMAND interface. Termux 0.109 or newer is required when the caller needs a result callback. ArchMobile runs the preparation script as a background command, receives the callback in a one-shot PendingIntent, and then starts the Linux terminal as a foreground command. The user must grant com.termux.permission.RUN_COMMAND and set allow-external-apps=true in Termux's termux.properties. On Android 10 and later, Termux's optional Draw Over Apps permission may be needed to open the terminal activity automatically. These are user-controlled Termux settings; ArchMobile does not change them.

Reference: https://github.com/termux/termux-app/wiki/RUN_COMMAND-Intent

## Session tracking and shutdown

The session manager uses PRoot-Distro's documented ps command to read the live PID/container session table. It records the foreground session PID together with its Linux process start-time, verifies both against the current process and PRoot-Distro session list, then invokes proot-distro kill with that exact PID. This delegates whole guest process-tree cleanup to PRoot-Distro and avoids broad process-name matching or stopping every container.

Reference: https://github.com/termux/proot-distro


## Additional Runtime Center integrations

The Runtime Center uses the documented PRoot-Distro management commands rather than introducing a second rootfs archive format:

- `proot-distro backup` creates the complete container TAR archive; `proot-distro restore` imports it using the same container-directory layout.
- `proot-distro copy` and `sync` are available for explicit file movement; the current Android shared-folder integration instead uses the documented `login --bind SRC:DST` option.
- `proot-distro clear-cache --orphan` is used only when the installed PRoot-Distro version advertises that safe orphan-only option. ArchMobile does not use a whole-cache wipe for routine cleanup.
- `proot-distro ps` and ArchMobile's preparation/session locks are checked before backup, restore, package maintenance, or cache cleanup.

Termux:X11 exposes its DPI setting through the documented `-dpi` option. ArchMobile stores a small allow-listed 96/120/144 preference and applies it on the next launch. The Android Termux:X11 app and the Termux-side `termux-x11-nightly` package are both required.

Termux:API is an optional external integration for explicit clipboard read/write helper commands. The Termux:API Android companion must be installed from the same signing source as Termux; ArchMobile does not vendor its source or claim continuous X11 clipboard synchronization.

References:
- PRoot-Distro: https://github.com/termux/proot-distro
- Termux:X11: https://github.com/termux/termux-x11
- Termux:API: https://github.com/termux/termux-api


## Project Vault: Restic

Project Vault installs the official Restic Linux ARM64 release binary instead of compiling or vendoring Restic source. The installer downloads the pinned `v0.20.0` asset from the upstream Restic GitHub Releases page and checks the release asset's published SHA-256 digest before installing it.

The guest invokes Restic through its documented `RESTIC_REPOSITORY` and `RESTIC_PASSWORD_FILE` environment variables. It uses `backup --files-from-verbatim` for a newline-delimited list of selected project paths and `restore --include` with a separate target directory to avoid overwriting the user's working files. A dedicated tmux server hosts the optional periodic scheduler; ArchMobile starts it again on runtime launch when automatic snapshots are enabled.

References:
- Restic: https://github.com/restic/restic
- Restic 0.20.0 release: https://github.com/restic/restic/releases/tag/v0.20.0
- Restic backup documentation: https://github.com/restic/restic/blob/master/doc/040_backup.rst
- Restic restore documentation: https://github.com/restic/restic/blob/master/doc/050_restore.rst

## Optional GPU bridges (experimental)

ArchMobile's GPU Center follows two independently documented upstream userspace routes, not a kernel-driver installation:

- [Leonisaurov/MaliAcceleration](https://github.com/Leonisaurov/MaliAcceleration), MIT, inspected at `1022f82c6f4619bc7084c5b0fa54f3fc80266ce3`: its per-app environment wrapper unsets software rendering and uses Mesa `virpipe`; its Mali route is virglrenderer → ANGLE → Vulkan. ArchMobile's small adapted per-app environment helper is attributed under `third_party/licenses/MaliAcceleration-MIT.txt`. Its reported test device is Mali-G57 MC2, not Mali-G610.
- [andrewkozzz-cloud/Mali-gpu-bridge](https://github.com/andrewkozzz-cloud/Mali-gpu-bridge), MIT, inspected at `a070c5ca3dcca2a38d0b03c397de3fb2b7b4bcf4`: documents the Termux `virgl_test_server_android --angle-gl` bridge route, also tested on Mali-G57.

GPU Center exposes these as selectable, experimental backends. The GLES path uses Termux packages; the Vulkan path checks for a readable existing Android Mali Vulkan library and writes only a new ArchMobile ICD manifest in Termux PREFIX. Neither path changes Android's vendor library or kernel. Server shutdown uses a recorded PID plus Linux process start-time and command-line verification; it does not kill all virgl processes. A renderer test must report the active renderer before acceleration can be claimed. These bridges are OpenGL rendering paths, not video-decode acceleration.

## DroidDesk mobile desktop reference

[DroidDesk](https://github.com/orailnoor/DroidDesk), GPL-3.0, inspected at `5dd59ff861cea6995c84d1909e2935f3900e1e37`, is used as a design reference for touch-friendly XFCE settings and shortcuts only. ArchMobile's Mobile Workspace profile is an independent implementation; no DroidDesk source, modified Termux:X11 components, or native binaries are copied. It backs up the managed XFCE scalar values before applying changes and offers a reset action.


## DroidDesk-style mobile workspace

[DroidDesk](https://github.com/orailnoor/DroidDesk) is used as a visual and interaction reference only: a compact desktop top panel, a clear workspace area, app shortcuts, and touch-sized controls. ArchMobile's Android UI is independently implemented and retains its own Arch ARM64 + PRoot architecture and existing tools. No DroidDesk app source, modified Termux:X11 components, wallpaper, icons, or binary assets are copied. The inspected DroidDesk repository is GPL-3.0-only; any future source-code reuse would require a separate license and compatibility review.
