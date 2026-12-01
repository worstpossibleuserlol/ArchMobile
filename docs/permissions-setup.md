# Termux permissions and first-run setup

ArchMobile uses Termux as the command host for an Arch Linux ARM64 userspace. Three separate setup controls are involved; they are not one combined Android permission.

## 1. Allow ArchMobile to send commands to Termux

ArchMobile declares com.termux.permission.RUN_COMMAND and requests it from Android. Review the permission in ArchMobile's app information page if Android does not show a request dialog.

## 2. Allow external commands inside Termux

Termux also requires allow-external-apps = true in ~/.termux/termux.properties. This is Termux's own security setting. ArchMobile does not silently edit it.

Open Termux, add this line to ~/.termux/termux.properties, save the file, and run:

    termux-reload-settings

This setting permits ArchMobile to run commands in the Termux environment. Only enable it for an ArchMobile installation you trust.

## 3. Allow Termux to read Android shared storage

The bundled rootfs is staged in Downloads so Termux can pass it to PRoot-Distro for import. Choose **Permissions & setup → Set up Android shared-storage access** in ArchMobile. Termux runs termux-setup-storage and Android presents its storage-permission prompt. Approve it, then return to ArchMobile.

ArchMobile does not ask for broad file access for itself. Termux's permission is used to read the staged rootfs archive.

## Optional: automatic session opening

Android can prevent Termux from opening a foreground terminal while it is in the background. Termux's Draw over other apps setting can help. It is optional: without it, bring Termux forward by tapping its notification. This permission is granted to Termux from Android settings, not to ArchMobile.
