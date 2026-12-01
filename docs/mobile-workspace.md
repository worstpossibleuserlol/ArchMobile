# Mobile Workspace profile

ArchMobile's optional Mobile Workspace profile makes the XFCE session easier to use on a phone. It adjusts a small allow-list of XFCE settings (font size, cursor size, window snapping, and panel sizing) and adds desktop shortcuts only for applications already installed.

The profile is an original ArchMobile implementation inspired by DroidDesk's GPL-3.0 mobile-desktop concept. No DroidDesk source or native libraries are copied. Before applying the settings it records their previous scalar values in a private local backup. Reapplying does not replace that original backup. Reset restores the values and removes only desktop shortcuts marked as ArchMobile-managed. Unmanaged shortcuts are left alone.

Apply it from Runtime Center → Desktop & sharing → Apply Mobile Workspace profile, then restart XFCE. Use Reset Mobile Workspace profile to restore the original settings.
