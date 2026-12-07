# GlowInk project state

GlowInk is an offline native macOS menu bar utility for temporary glowing annotations. The project distributes GlowInk under the MIT licence. The current public release is 1.0.1. The approved pen, renderer, overlay, toolbar, crosshair, and smart fade carry over.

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

All 28 tests passed on the M1 for the tagged release. Offscreen Retina rendering measured 1.46 ms p95 at defaults, 4.75 ms p95 at maximum width and radius, and 8.76 ms p95 for the eight-sample burst.

## Release and maintenance

[Version 1.0.0](https://github.com/priyanshu091/GlowInk/releases/tag/v1.0.0) includes arm64 ZIP, DMG, and checksums. Both downloads were fetched and verified against the local build from the tagged commit. The [GitHub Pages site](https://priyanshu091.github.io/GlowInk/) is deployed. Private security reporting, Issues, and Discussions are enabled. Static site source is in `docs/` and the AppKit shortcut capture is in `docs/assets/`. Real desktop and tablet checks, login-item registration, and remaining demo clips are manual. Keep the native M1 benchmark separate from hosted CI.

## Continuous integration

[macOS build and tests](https://github.com/priyanshu091/GlowInk/actions/workflows/macos.yml) runs on GitHub-hosted Apple Silicon with Xcode 16.2 and Swift 6.0.3. The release build and all 17 tests that can run without an interactive desktop passed on [PR #1](https://github.com/priyanshu091/GlowInk/pull/1) and in the [post-merge main run](https://github.com/priyanshu091/GlowInk/actions/runs/47671825365). Run the full suite locally for interactive desktop coverage.

## 1.0.1 release

One native AppKit colour panel now supplies custom colours to the shared pen settings. RGB, greyscale and Display P3 input use the renderer’s sRGB colour space. User colour selections restart the existing inactivity countdown and restore ink still fading. Active and completed strokes keep their captured appearances.

Drawing panels accept hover events in Drawing Mode and restore the native crosshair after AppKit dispatch. The non-key panels retain click-through behavior when disabled. A full-screen cross-process probe reproduced the old arrow and verified the updated crosshair, toolbar arrow, and Escape restoration. The original custom colour failure on physical picker interaction was not reproduced independently.

[Version 1.0.1](https://github.com/priyanshu091/GlowInk/releases/tag/v1.0.1), build 6, ships the manually approved ARM64 packages from tagged commit `2d7c5dd`. The 31-test local release suite passed, including an 8.64 ms p95 eight-sample offscreen Retina benchmark. The [release PR](https://github.com/priyanshu091/GlowInk/pull/2) passed all 18 [hosted tests](https://github.com/priyanshu091/GlowInk/actions/runs/47701004003).

## Launch preparation

The launch documentation adds a PDF annotation walkthrough, tablet compatibility guidance, native renderer and timer demo, and an updated sitemap. The demo is rendered offscreen on a neutral sample slide. Capturing the live overlay requires macOS Screen Recording access. Community research, post drafts, and the promotion report are in ignored `release-drafts/`.

The [demo watch page](https://priyanshu091.github.io/GlowInk/demo.html) includes a timestamped description and VideoObject metadata for the 17-second clip. The linked PDF walkthrough includes a graphics-tablet compatibility check. Local HTTP checks passed for canonical URLs, internal links, assets, sitemap entries, and structured data. Search indexing and independent citations remain unverified.
