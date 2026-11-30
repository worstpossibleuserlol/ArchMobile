# Optional XFCE desktop

The desktop path is optional. The Arch ARM64 command-line environment works without a graphical server.

## Components

- Install xfce4, dbus, and thunar inside the archmobile guest.
- Install the Termux-side termux-x11-nightly package from the Termux X11 repository.
- Install the separate Termux:X11 Android APK from its official nightly release page: https://github.com/termux/termux-x11/releases/tag/nightly. Keep the APK and Termux package from compatible distribution sources.

## Launch sequence

The launcher starts display :1, brings the Termux:X11 Android activity to the foreground, waits for the X11 socket under Termux's temporary directory, and starts the guest session with PRoot-Distro's --shared-tmp option. The guest receives DISPLAY=:1; dbus-run-session creates a session bus and cleans it up when XFCE exits.

--shared-tmp is intentional: Termux:X11 documents this option for PRoot sessions. Adding --shared-x11 on top of it would duplicate the X11 socket bind.

If the display does not start, verify that both Termux:X11 components are installed, that Android allows the app to open, and that Termux has not been stopped by background limits. The launcher reports a timeout rather than pretending a missing display succeeded.

## Graphics boundary

Termux:X11 provides an X server; it does not guarantee accelerated Mali graphics. Applications may use software rendering or fail when they require graphics features that the Android driver stack does not expose to this userspace. This integration is a display path, not a custom GPU driver.
