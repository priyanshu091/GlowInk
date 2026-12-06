# GlowInk project state

GlowInk is an offline native macOS menu bar utility for temporary glowing annotations. Phase 6 prepares the 1.0.0 public release under the MIT licence and a GitHub Pages site. The approved pen, renderer, overlay, toolbar, crosshair, and smart fade carry over.

## Using GlowInk

- Use the toolbar or the GlowInk menu to enter Drawing Mode. Default global shortcuts are ⌃⌥D to toggle drawing, ⌃⌥C to clear, ⌃⌥Z to undo, ⌃⌥⇧Z to redo, and ⌃⌥T to toggle the toolbar. Esc exits while Drawing Mode is active.
- Settings includes General, Pen & Test Canvas, Ink Timeout, and Keyboard Shortcuts. Help reopens Quick Start and About. Optional launch at login uses macOS Login Items and is off until registered.
- A finished stroke or redo starts the shared inactivity countdown. Ink begins fading over the last 1.5 seconds of the default 5-second timeout. Pressing down restores ink still fading. Drawing Mode exits with clear-on-exit enabled by default.

## Architecture

- [GlobalShortcuts.swift](Sources/GlowInk/GlobalShortcuts.swift) owns assignments, persistence, recording and registration rollback. It supplies labels to Settings, Quick Start, the toolbar and menu.
- [ReleaseViews.swift](Sources/GlowInk/ReleaseViews.swift) contains Quick Start, About, and General settings. The repository URL in [Info.plist](Scripts/Info.plist) connects About to the public project.
- [OverlayController.swift](Sources/GlowInk/OverlayController.swift), [InkLifetime.swift](Sources/GlowInk/InkLifetime.swift), and [LaserRenderer.swift](Sources/GlowInk/Engine/LaserRenderer.swift) coordinate simultaneous layer fades, cursor ownership, bounded tile undo and redo, and clipping across displays.

## Build and checks

```sh
swift test -c release --disable-xctest -j 4
./Scripts/package-release.sh
open ./GlowInk.app
```

Quit a running copy before shortcut tests. The ARM64 app targets macOS 14+. The local app and versioned archives in `dist/` are ad-hoc signed. No Developer ID identity was available and Apple notarisation was not submitted. ZIP and DMG checksums, embedded signatures, icon, and ARM64 executable were verified.

Twenty-eight tests passed on the M1, including rebind, duplicate detection, rollback, persistence, menu updates, Quick Start, Help, About, and drawing regressions. Offscreen Retina rendering measured 1.45 ms p95 at defaults, 4.66 ms p95 at maximum width and radius, and 8.83 ms p95 for the eight-sample burst.

## Release and maintenance

[Release notes](RELEASE_NOTES.md) describe the ad-hoc signing status and system requirements. Static site source is in `docs/` and the AppKit shortcut capture is in `docs/assets/`. Real desktop and tablet checks, login-item registration, and remaining demo clips are manual. Keep the native M1 benchmark separate from hosted CI.
