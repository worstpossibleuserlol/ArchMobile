# ArchMobile session manager

## Storage layout

All runtime state lives in Termux's private application storage, not shared Android storage:

- State directory: $PREFIX/var/lib/archmobile
- Launch log: $PREFIX/var/log/archmobile/launch.log
- Rotated logs: launch.log.1 through launch.log.3
- Preparation lock: prepare.lock
- Foreground session lock: session.lock
- Managed session record: session.pid

The log rotates after it grows beyond 1 MiB. Linux user files and installed packages remain in the PRoot-Distro container and are not reset by startup.

## Start and recovery

The Android loading screen runs 79-prepare-archmobile.sh on each launch. This checks PRoot-Distro's actual container list and session registry; the Android preference flag is not treated as proof that the container still exists.

If the container is absent, preparation returns a specific storage-required state if Termux cannot read Android shared storage, or a rootfs-required state if the staged archive is missing. The Android controller opens the matching guided permission step or stages the verified rootfs copy embedded in the APK. The local archive is checked with SHA-256 and gzip before PRoot-Distro imports it. The staged archive is removed only after successful import and guest validation.

First boot initializes the Arch Linux ARM package-signing keys and writes the initialization marker atomically. It does not silently run a full system upgrade. Package upgrades remain explicit, reviewable Pacman transactions in the Runtime Center or App Store. Later launches preserve the installed container.

The foreground launcher obtains its own lock and checks PRoot-Distro's active-session list before starting a guest. It saves the launcher PID plus the kernel process start-time, then waits until the same PID appears in PRoot-Distro's session list. It announces the session as active only after that check succeeds.

## Safe shutdown

The Stop action runs 89-stop-archmobile.sh. It:

1. Reads the recorded PID and process start-time.
2. Checks that the PID still exists and the start-time still matches, protecting against PID reuse.
3. Checks that PRoot-Distro lists that exact PID for the ArchMobile container.
4. Calls PRoot-Distro's kill command with that session PID, which targets the registered guest process tree.
5. Waits for the session to disappear and removes the state record.

If the record is missing, malformed, stale, or points to a different container, the script clears the record where appropriate and does not kill a process. It never uses a broad process-name kill or PRoot-Distro's --all option.

## Diagnostics

The Runtime Diagnostics action runs 90-runtime-diagnostics.sh. It reports:

- Android host architecture and SDK level
- Termux storage capacity and free space
- Required Termux command availability
- PRoot-Distro version
- ArchMobile container presence and basic rootfs checks
- PRoot-Distro's active session list
- Recent ArchMobile launch log entries

## Upstream interfaces

ArchMobile uses PRoot-Distro's documented ps and kill commands instead of reimplementing process tracking. Termux's Java RUN_COMMAND interface runs the bundled scripts and returns result bundles through a one-shot PendingIntent.

No Termux or PRoot-Distro application source is copied into ArchMobile. See upstream-integrations.md and THIRD_PARTY_NOTICES.md.

## Known limits

- CI validates the helper scripts and state transitions but cannot simulate every Android permission dialog.
- Android can stop Termux in the background or prevent it from opening a foreground activity; user-visible Termux permissions and notifications remain part of the flow.
- A session that was started manually in Termux, rather than by ArchMobile, is detected as an active session for the ArchMobile container and blocks a second automatic launch.
- The PID record is for ArchMobile's foreground session only. PRoot-Distro's live session list remains the source of truth.

## Maintenance coordination

The Runtime Center uses the same ArchMobile preparation and session lock files as the launch flow and checks the PRoot-Distro session registry before operations that modify container state. Rootfs backup/restore and package/cache maintenance are not started while an ArchMobile session is active. This is an additional ArchMobile guard; PRoot-Distro still applies its own container locks.

The Android controller dispatches host maintenance scripts through Termux RUN_COMMAND. Guest-only scripts (Box64 build, terminal toolkit, app-profile installer) are streamed to proot-distro login archmobile -- /bin/bash -s, so host/guest commands are not confused.

Backup and restore are intentionally manual Runtime Center actions, not part of automatic startup. The loading screen transitions to the ARM64 Linux terminal or an available XFCE session.
