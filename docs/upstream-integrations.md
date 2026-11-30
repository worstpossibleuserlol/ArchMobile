# Upstream integration register

ArchMobile prefers using upstream projects as installed dependencies or documented external apps. It does not copy whole repositories into this project. Branch names and commit IDs below are the upstream snapshots inspected while preparing this integration. Recheck each upstream before updating dependencies.

| Upstream | Inspected branch / commit | License / status | ArchMobile use |
|---|---|---|---|
| [termux/proot-distro](https://github.com/termux/proot-distro) | `master` / `f8abdd9957f80586fb184fdd7d558950b8e641db` | GPL-3.0-only; active | Primary rootless container manager, installed from Termux packages. Supports local rootfs tar archives and architecture selection. |
| [termux/termux-app](https://github.com/termux/termux-app) | `master` / `8629e632fcb95da272221be327db653fb24befe9` | GPLv3-only; active | External command host through the documented `com.termux.RUN_COMMAND` service. No Termux app source is copied. |
| [termux/termux-x11](https://github.com/termux/termux-x11) | `master` / `24ce2076fe68eff1599da286c5c162f7693c0501` | GPL-3.0; active | Optional graphical display app and companion Termux package. Installed separately by the user. |
| [ptitSeb/box64](https://github.com/ptitSeb/box64) | `main` / `89c9853b45722bbed99851929571a665d22be463` | MIT; active | Optional future x86-64 Linux userspace translation candidate. Not installed or enabled by the initial build. |
| [qemu/qemu](https://github.com/qemu/qemu) | `master` | Multi-component licensing; not vendored | Optional user-mode emulation candidate. PRoot-Distro has QEMU integration hooks, but a compatible Termux package and device execution still need verification. |
| [Ilya114/Box64Droid](https://github.com/Ilya114/Box64Droid) | `main` / `ecdbaec1e5b1b40ee08382a975bfd1afaed4c5c3` | GPL-3.0; legacy / unmaintained according to its README | Research reference only. No source or scripts copied. |
| [termux/termux-api](https://github.com/termux/termux-api) | `master` | License / build details should be rechecked before adoption | Optional future Android device API bridge; not required for the Linux runtime. |
| [termux/termux-widget](https://github.com/termux/termux-widget) | `master` | License not confirmed from repository metadata | Optional shortcut integration; no source copied. |

## Integration notes

### PRoot-Distro

The initial runtime uses the `proot-distro` Termux package. ArchMobile downloads `ArchLinuxARM-aarch64-latest.tar.gz` over HTTPS, checks the gzip stream, and imports it as a named local container. The generic AArch64 instructions do not publish a detached archive signature; the separate Arch Linux ARM package-signing key is not treated as a signature for the rootfs archive. ArchMobile does not fork PRoot-Distro. This avoids duplicating archive parsing, filesystem extraction, and session startup logic.

### Termux RUN_COMMAND

ArchMobile requests `com.termux.permission.RUN_COMMAND` and sends only fixed, bundled scripts to `com.termux.app.RunCommandService`. Termux also requires the user to set `allow-external-apps=true` in `~/.termux/termux.properties`. Both protections remain under user control.

### Termux:X11

The Android X11 app and the Termux-side `termux-x11-nightly` package are both required. PRoot-Distro is launched with `--shared-tmp`; the guest receives `DISPLAY=:1`. The session uses `dbus-run-session`, provided by Arch Linux `dbus`. The shared-UID APK variant is not required by ArchMobile and is intentionally not recommended here.

### Box64 and QEMU

ARM64 Arch packages run natively on an ARM64 phone; they do not need x86 emulation. Box64 and QEMU are optional compatibility paths for non-ARM64 Linux programs. Neither is enabled by default: the Android + PRoot combination needs separate compatibility testing, and QEMU package availability must be checked in the active Termux repository before an installer is shipped.

## Licensing policy

ArchMobile currently uses these projects as external dependencies or external apps; no upstream source code is copied into this repository. Preserve upstream licenses and notices if a future change vendors or modifies upstream code. The ArchMobile repository itself has no project-wide license file yet; the owner should choose one before accepting outside contributions or distributing source under a license.
