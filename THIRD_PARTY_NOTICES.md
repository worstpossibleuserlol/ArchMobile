# Third-party notices

ArchMobile does not currently vendor upstream application source or prebuilt upstream binaries. It uses these projects as external applications, package dependencies, OCI images, or runtime source inputs:

- [PRoot-Distro](https://github.com/termux/proot-distro) — GPL-3.0-only — rootless container management, installed from Termux packages.
- [Termux app](https://github.com/termux/termux-app) — GPLv3-only — external Android command host through RUN_COMMAND.
- [Termux:X11](https://github.com/termux/termux-x11) — GPL-3.0 — optional external Android X server app and Termux companion package.
- [Termux packages](https://github.com/termux/termux-packages) — package recipes are individually licensed; the QEMU user-mode package recipe was inspected as GPL-2.0.
- [QEMU](https://github.com/qemu/qemu) — multi-component licensing; supplied through Termux's qemu-user-x86-64 package, not vendored here.
- [Arch Linux OCI image build scripts](https://github.com/archlinux/archlinux-docker) — GPL-3.0 — the optional x86_64 archlinux:base image is pulled from the official Docker Hub image, not rehosted by ArchMobile.
- [Box64](https://github.com/ptitSeb/box64) — MIT — source fetched at pinned commit 691a8304aeee112e3038828939a55b8af534073b by the optional guest-side build script; the source is not copied into this repository.
- [nnn](https://github.com/jarun/nnn) — BSD-2-Clause — installed as an Arch package in the optional terminal toolkit.
- [btop](https://github.com/aristocratos/btop) — Apache-2.0 — installed as an Arch package in the optional terminal toolkit.
- [fastfetch](https://github.com/fastfetch-cli/fastfetch) — MIT — installed as an Arch package in the optional terminal toolkit.
- [fzf](https://github.com/junegunn/fzf) — MIT — installed as an Arch package in the optional terminal toolkit.
- [bat](https://github.com/sharkdp/bat) — Apache-2.0 — installed as an Arch package in the optional terminal toolkit.
- [Termux:API](https://github.com/termux/termux-api) — GPLv3 — optional external clipboard bridge; its companion Android app and package are user-installed.
- [Termux:Boot](https://github.com/termux/termux-boot) — GPL-3.0 — evaluated only; not a runtime dependency.

The Android controller uses Termux's documented RUN_COMMAND interface and does not embed or modify Termux application code. Preserve corresponding upstream notices if a future revision vendors source or ships upstream binaries.

The ArchMobile repository does not yet declare a project-wide license. Its owner should choose one before accepting outside contributions or distributing ArchMobile's own source under a stated license.


The session-manager branch also uses these upstream interfaces without copying upstream application source:

- Termux RUN_COMMAND Intent documentation — permissioned Java service, optional PendingIntent result callback, foreground/background command modes, and Android activity-launch limitations: https://github.com/termux/termux-app/wiki/RUN_COMMAND-Intent
- PRoot-Distro session registry — documented ps and kill commands for reading active sessions and stopping a selected tracked guest process tree: https://github.com/termux/proot-distro

Termux 0.109 or newer is required for the command-result callback. Users configure allow-external-apps in Termux themselves. These integrations do not relicense Termux or PRoot-Distro and do not copy their application code into ArchMobile.


Workspace checkpoint integrations (external source fetched at pinned commits during installation, not copied into the ArchMobile repository):

- [tmux](https://github.com/tmux/tmux) — ISC — installed from the Arch Linux package repository.
- [tmux-resurrect](https://github.com/tmux-plugins/tmux-resurrect) — MIT — installed from upstream commit `cff343cf9e81983d3da0c8562b01616f12e8d548`.
- [tmux-continuum](https://github.com/tmux-plugins/tmux-continuum) — MIT — installed from upstream commit `0698e8f4b17d6454c71bf5212895ec055c578da0`.

ArchMobile does not copy these plugin repositories into its own source tree. The installer verifies both remote URLs and exact commit IDs before activation.


Project Vault integration (official upstream binary, downloaded at install time and not copied into the repository):

- [Restic](https://github.com/restic/restic) — BSD-2-Clause — official `restic_0.20.0_linux_arm64.bz2` release asset. The Project Vault installer verifies SHA-256 `1188daded239bccb5952a01d2ad33e77a0d3dc34f9d9fc1e7fdda618d44938ef` before decompression and installation.


Bundled operating-system image:

- [Arch Linux ARM Generic AArch64 root filesystem](https://archlinuxarm.org/platforms/armv8/generic) — the official generic AArch64 base userspace tarball is fetched and signature-verified during the APK build, then embedded as an application asset. The detached signature is checked against the Arch Linux ARM signing key fingerprint `68B3537F39A313B3E574D06777193F152BDBE6A6`. The archive contains many separately licensed packages; consult the package metadata and corresponding upstream licenses for individual components. The bundled image is the base userspace; ArchMobile does not boot the included kernel package.


Loading animation and renderer:

- [MohamedAbulgasem/LoadingOverlay](https://github.com/MohamedAbulgasem/LoadingOverlay), Apache-2.0, pinned to commit `2fec1bc911a89f7c2dd7ddfb2ead5a2bfa5c6fbd`. ArchMobile reuses its `lo_loading_spinner.json` Lottie animation asset. The status text and controls remain ArchMobile-specific.
- [Airbnb Lottie for Android](https://github.com/airbnb/lottie-android), Apache-2.0, Maven artifact `com.airbnb.android:lottie:6.7.1`, renders the animation. The LoadingOverlay Apache-2.0 license text is included under `third_party/licenses/`.
