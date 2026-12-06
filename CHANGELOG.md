# Changelog

## 1.0.1

- Route both custom colour controls through one native colour panel. Subsequent strokes use the saved colour for the body, glow and core. Existing strokes keep their own colours.
- Restore crosshair routing for non-activating drawing windows, including mouse movement and dragging.
- Restart the shared inactivity countdown on intentional colour selection and recover ink that is still fading.

## 1.0.0

- Added configurable global shortcuts, conflict feedback, per-action and all-shortcut resets, and dynamic toolbar and menu labels.
- Added first-launch Quick Start, Help, About, General settings, and optional launch at login.
- Added an original app icon and local ARM64 ZIP and DMG packaging with SHA-256 checksums.
- Kept the laser renderer, temporary ink, early fade, instant recovery, overlay, and native crosshair from the approved prototype.

## 0.3.1

- Moved the fade inside the inactivity timeout, restored fading ink on pen-down, and improved native cursor handling.
