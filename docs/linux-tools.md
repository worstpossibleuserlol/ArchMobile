# Optional Linux terminal toolkit

ArchMobile keeps the base Arch Linux ARM64 guest small. The optional toolkit adds terminal tools from their upstream open-source projects through Arch Linux's package repositories.

Run app/src/main/assets/scripts/85-install-linux-tools.sh from the native Arch Linux ARM64 terminal.

| Program | Upstream | Purpose | License |
|---|---|---|---|
| nnn | https://github.com/jarun/nnn | Lightweight terminal file manager | BSD-2-Clause |
| btop | https://github.com/aristocratos/btop | Process and resource monitor | Apache-2.0 |
| fastfetch | https://github.com/fastfetch-cli/fastfetch | System and environment summary | MIT |
| fzf | https://github.com/junegunn/fzf | Interactive fuzzy finder | MIT |
| bat | https://github.com/sharkdp/bat | Syntax-highlighted file viewer | Apache-2.0 |

## Commands

- nnn — browse files and directories in the terminal.
- btop — inspect processes and resource usage visible to the guest.
- fastfetch — show Linux guest and available environment information.
- find . -type f | fzf — interactively select a file path.
- bat /etc/os-release — view a file with syntax highlighting and paging.

For a graphical file manager, install the optional XFCE desktop; its Thunar package remains a separate desktop component. The nnn script is for the normal terminal-only Arch session.

These are guest-side Linux tools. btop and fastfetch report what the Android/PRoot environment exposes; they do not promise complete Android hardware telemetry, Mali GPU metrics, or direct access to every host sensor.
