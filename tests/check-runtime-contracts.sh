#!/usr/bin/env bash
set -Eeuo pipefail
trap 'status=$?; printf "Runtime contract assertion failed at line %s (exit %s)\\n" "$LINENO" "$status" >&2' ERR
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
scripts="$root/app/src/main/assets/scripts"
required_files=(79-prepare-archmobile.sh 80-start-archmobile.sh 81-install-x86_64-arch.sh 82-open-x86_64-arch.sh 85-install-linux-tools.sh 86-open-file-manager.sh 89-stop-archmobile.sh 90-build-box64.sh 90-runtime-diagnostics.sh 91-runtime-center.sh 92-desktop-center.sh 93-compatibility-center.sh 94-performance-center.sh 95-install-app-profiles.sh 96-runtime-recovery.sh 97-workspace-checkpoints.sh 98-project-vault.sh 99-arch-app-store.sh 100-gpu-center.sh 101-mobile-workspace.sh 102-linux-workspace.sh 103-termux-access-setup.sh 104-download-arch-rootfs.sh)
for file in "${required_files[@]}"; do
  [[ -s "$scripts/$file" ]] || { echo "Missing runtime script: $file" >&2; exit 1; }
done
prep="$scripts/79-prepare-archmobile.sh"
start="$scripts/80-start-archmobile.sh"
stop="$scripts/89-stop-archmobile.sh"
diag="$scripts/90-runtime-diagnostics.sh"
activity="$root/app/src/main/java/com/worstpossibleuserlol/archmobile/MainActivity.java"
manifest="$root/app/src/main/AndroidManifest.xml"

grep -Fq 'ArchLinuxARM-aarch64-latest.tar.gz' "$prep"
grep -Fq 'gzip -t "$ROOTFS_ARCHIVE"' "$prep"
grep -Fq 'proot-distro install --name "$CONTAINER_NAME" --architecture aarch64' "$prep"
grep -Fq 'flock -n 8' "$prep"
grep -Fq 'proot-distro ps' "$prep"
grep -Fq 'flock -n 9' "$start"
grep -Fq 'proot-distro ps' "$start"
grep -Fq 'proot-distro kill "$session_pid"' "$start"
grep -Fq 'session_registered=1' "$start"
grep -Fq 'termux-x11 :1' "$start"
grep -Fq 'process_starttime "$session_pid"' "$stop"
grep -Fq 'proot-distro kill "$session_pid"' "$stop"
grep -Fq 'No process was stopped' "$stop"
grep -Fq 'df -h "$PREFIX"' "$diag"
grep -Fq 'proot-distro ps' "$diag"
grep -Fq '79-prepare-archmobile.sh' "$activity"
grep -Fq '80-start-archmobile.sh' "$activity"
grep -Fq '89-stop-archmobile.sh' "$activity"
grep -Fq '90-runtime-diagnostics.sh' "$activity"
grep -Fq 'makeLoadingScreen' "$activity"
grep -Fq 'RUN_COMMAND_PENDING_INTENT' "$activity"
grep -Fq 'supportsResultCallbacks' "$activity"
grep -Fq 'com.termux.permission.RUN_COMMAND' "$manifest"
grep -Fq 'RuntimeStatusReceiver' "$manifest"
grep -Fq 'RuntimeResultReceiver' "$manifest"
grep -Fq 'qemu-user-x86-64' "$scripts/81-install-x86_64-arch.sh"
grep -Fq 'qemu-x86_64' "$scripts/81-install-x86_64-arch.sh"
grep -Fq 'archlinux:base' "$scripts/81-install-x86_64-arch.sh"
grep -Fq -- '--architecture x86_64' "$scripts/81-install-x86_64-arch.sh"
grep -Fq 'ptitSeb/box64.git' "$scripts/90-build-box64.sh"
grep -Fq '691a8304aeee112e3038828939a55b8af534073b' "$scripts/90-build-box64.sh"
grep -Fq -- '-DBAD_SIGNAL=ON' "$scripts/90-build-box64.sh"
grep -Fq 'box64 ./program' "$scripts/90-build-box64.sh"
grep -Fq 'nnn btop fastfetch fzf bat' "$scripts/85-install-linux-tools.sh"
grep -Fq 'pacman -Si "$package"' "$scripts/85-install-linux-tools.sh"
grep -Fq 'pacman -Syu --needed' "$scripts/85-install-linux-tools.sh"
grep -Fq 'for manager in thunar pcmanfm' "$scripts/86-open-file-manager.sh"
grep -Fq 'exec nnn' "$scripts/86-open-file-manager.sh"
grep -Fq 'file_manager(){' "$scripts/92-desktop-center.sh"
grep -Fq 'pcmanfm' "$scripts/92-desktop-center.sh"
grep -Fq 'ARCHMOBILE_PM_BIN' "$scripts/92-desktop-center.sh"
if grep -R -nE 'pacman .*--noconfirm' "$scripts"; then
  echo "A runtime script still bypasses Pacman transaction review." >&2
  exit 1
fi
grep -Fq 'interactive command in Termux.' "$activity"
[[ -s "$root/tests/test-linux-tools.sh" ]]
[[ -s "$root/tests/test-file-manager.sh" ]]
[[ -s "$root/tests/test-desktop-file-manager.sh" ]]
[[ -s "$root/tests/test-gpu-center.sh" ]]
[[ -s "$root/tests/test-mobile-workspace.sh" ]]
[[ -s "$root/tests/test-linux-workspace.sh" ]]
[[ -s "$root/tests/test-permission-setup.sh" ]]
grep -Fq "showPermissionsMenu" "$activity"
grep -Fq "openTermuxOverlaySettings" "$activity"
grep -Fq "103-termux-access-setup.sh" "$activity"
grep -Fq "termux-storage-setup" "$activity"
grep -Fq "storage-required" "$prep"
grep -Fq "rootfs-required" "$prep"
grep -Fq '104-download-arch-rootfs.sh' "$activity"
grep -Fq 'rootfs-download' "$activity"
grep -Fq "showLinuxWorkspaceMenu" "$activity"
grep -Fq "102-linux-workspace.sh" "$activity"
grep -Fq "install-cli" "$scripts/102-linux-workspace.sh"
grep -Fq "install-desktop" "$scripts/102-linux-workspace.sh"
grep -Fq 'virgl_test_server_android' "$scripts/100-gpu-center.sh"
grep -Fq 'GALLIUM_DRIVER=virpipe' "$scripts/100-gpu-center.sh"
grep -Fq 'process_starttime' "$scripts/100-gpu-center.sh"
grep -Fq 'xfconf-query' "$scripts/101-mobile-workspace.sh"
grep -Fq 'xfconf-before.tsv' "$scripts/101-mobile-workspace.sh"
grep -Fq 'showGpuMenu' "$activity"
grep -Fq '101-mobile-workspace.sh' "$activity"
grep -Fq '100-gpu-center.sh' "$activity"

runtime="$scripts/91-runtime-center.sh"
desktop="$scripts/92-desktop-center.sh"
compat="$scripts/93-compatibility-center.sh"
performance="$scripts/94-performance-center.sh"
profiles="$scripts/95-install-app-profiles.sh"
grep -Fq 'ensure_profile_dir' "$profiles"
grep -Fq '! -L "$profile"' "$profiles"
[[ -s "$root/tests/test-app-profiles.sh" ]]
grep -Fq 'proot-distro backup' "$runtime"
grep -Fq 'proot-distro restore' "$runtime"
grep -Fq 'clear-cache --orphan' "$runtime"
grep -Fq 'flock -n 8' "$runtime"
grep -Fq 'flock -n 9' "$runtime"
grep -Fq 'pacman -Dk' "$runtime"
grep -Fq 'termux-x11-nightly' "$desktop"
grep -Fq 'xfce4-display-settings' "$desktop"
grep -Fq 'termux-clipboard-set' "$desktop"
grep -Fq 'archmobile-clipboard-paste' "$desktop"
grep -Fq 'qemu-x86_64' "$compat"
grep -Fq 'MemAvailable' "$performance"
grep -Fq 'archmobile-app-profile' "$profiles"
grep -Fq 'box64' "$profiles"
grep -Fq -- '-dpi "$desktop_dpi"' "$start"
grep -Fq -- '--bind "$shared_dir:/mnt/shared"' "$start"
grep -Fq 'runtimeCenter' "$activity"
grep -Fq 'showRuntimeCenter' "$activity"
grep -Fq 'maintenance-' "$activity"
grep -Fq '95-install-app-profiles.sh' "$activity"
[[ -s "$root/tests/test-runtime-center.sh" ]]


recovery="$scripts/96-runtime-recovery.sh"
grep -Fq 'repair-first-boot' "$recovery"
grep -Fq 'clean-stale-downloads' "$recovery"
grep -Fq 'flock -n 8' "$recovery"
grep -Fq 'flock -n 9' "$recovery"
grep -Fq 'age >= 86400' "$recovery"
grep -Fq 'showRecoveryMenu' "$activity"
grep -Fq '96-runtime-recovery.sh' "$activity"
[[ -s "$root/tests/test-runtime-recovery.sh" ]]


workspace="$scripts/97-workspace-checkpoints.sh"
grep -Fq 'tmux-resurrect' "$workspace"
grep -Fq 'tmux-continuum' "$workspace"
grep -Fq 'continuum-save-interval' "$workspace"
grep -Fq 'continuum-restore' "$workspace"
grep -Fq 'continuum-boot' "$workspace"
grep -Fq 'resurrect-capture-pane-contents' "$workspace"
grep -Fq 'TMUX_TMPDIR' "$workspace"
grep -Fq 'archmobile-workspace-launch' "$start"
grep -Fq 'archmobile-workspace-launch' "$root/app/src/main/assets/scripts/30-open-terminal.sh"
grep -Fq 'showWorkspaceMenu' "$activity"
grep -Fq '97-workspace-checkpoints.sh' "$activity"
[[ -s "$root/tests/test-workspace-checkpoints.sh" ]]


vault="$scripts/98-project-vault.sh"
grep -Fq 'restic_0.20.0_linux_arm64.bz2' "$vault"
grep -Fq '1188daded239bccb5952a01d2ad33e77a0d3dc34f9d9fc1e7fdda618d44938ef' "$vault"
grep -Fq 'RESTIC_PASSWORD_FILE' "$vault"
grep -Fq 'flock -n 9' "$vault"
grep -Fq 'restic_cmd restore "$snapshot" --target "$target" --include "$normalized"' "$vault"
grep -Fq 'Automatic snapshots are enabled every 30 minutes' "$vault"
grep -Fq 'RESTORE_INTERVAL=1800' "$vault"
grep -Fq 'archmobile-vault' "$start"
grep -Fq 'GUEST_SESSION_WRAPPER=' "$start"
grep -Fq 'tmux -L archmobile-vault new-session -d -s archmobile-project-vault-scheduler' "$start"
grep -Fq 'exec /bin/bash -lc "$1"' "$start"
grep -Fq 'GUEST_SESSION_WRAPPER" archmobile-session' "$start"
! grep -Fq 'start_project_vault_scheduler' "$start"
grep -Fq 'showProjectVaultMenu' "$activity"
grep -Fq '98-project-vault.sh' "$activity"
[[ -s "$root/tests/test-project-vault.sh" ]]

store="$scripts/99-arch-app-store.sh"
grep -Fq 'pacman -Syu --needed' "$store"
grep -Fq 'pacman -Rns' "$store"
grep -Fq 'Architecture' "$store"
grep -Fq 'aarch64' "$store"
grep -Fq 'showArchAppStoreMenu' "$activity"
grep -Fq '99-arch-app-store.sh' "$activity"
[[ -s "$root/tests/test-arch-app-store.sh" ]]

# The Android app downloads the signed ARM64 rootfs at runtime; it is not bundled.
grep -Fq 'dispatchScript("104-download-arch-rootfs.sh", "rootfs-download", true)' "$activity"
grep -Fq 'SIGNING_KEY=' "$scripts/104-download-arch-rootfs.sh"
grep -Fq 'gpg --homedir "$GPG_HOME" --batch --verify' "$scripts/104-download-arch-rootfs.sh"
! grep -Fq 'getAssets().open("rootfs/"' "$activity"
grep -Fq 'R.raw.archmobile_loading' "$activity"
grep -Fq 'addLottieOnCompositionLoadedListener' "$activity"
grep -Fq 'android:icon="@mipmap/ic_archmobile"' "$manifest"
[[ -s "$root/app/src/main/res/raw/archmobile_loading.json" ]]
[[ -s "$root/app/src/main/res/drawable/ic_archmobile_user_foreground.xml" ]]
[[ -s "$root/app/src/main/res/mipmap-anydpi-v26/ic_archmobile.xml" ]]
[[ -s "$root/third_party/licenses/LoadingOverlay-Apache-2.0.txt" ]]
[[ -s "$root/third_party/licenses/MaliAcceleration-MIT.txt" ]]

grep -Fq 'downloadArchRootfs' "$activity"
grep -Fq '104-download-arch-rootfs.sh' "$activity"
grep -Fq 'ROOTFS_IMPORTED_KEY' "$activity"
! grep -Fq 'getSharedPreferences(PREFS, MODE_PRIVATE).getBoolean(ROOTFS_IMPORTED_KEY, false)' "$activity"
grep -Fq 'dispatchScript("79-prepare-archmobile.sh", "prepare", true)' "$activity"
grep -Fq 'downloadArchRootfs();' "$activity"
grep -Fq 'exitCode == 25' "$activity"
grep -Fq 'exitCode == 26' "$activity"
[[ -s "$root/tests/test-bundled-rootfs.sh" ]]

echo "ArchMobile runtime integration contracts passed."
