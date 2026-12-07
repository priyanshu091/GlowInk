# GlowInk — Free Glowing Laser Pen & Screen Annotation for macOS

<img src="docs/assets/glowink-icon.png" width="96" height="96" alt="GlowInk app icon">

GlowInk is a free, open-source, iPad-style glowing laser pen for macOS. Use a mouse, trackpad, or compatible pen tablet to draw over your open apps. The whole set of marks stays visible as you keep drawing, then fades together when you pause. Start a stroke during the fade to bring the remaining ink back.

[**Download GlowInk 1.0.1 for Apple Silicon**](https://github.com/priyanshu091/GlowInk/releases/tag/v1.0.1) · [Website](https://priyanshu091.github.io/GlowInk/) · [Report a bug](https://github.com/priyanshu091/GlowInk/issues/new?template=bug-report.yml)

I wanted to use the iPad’s glowing laser pen to explain PDFs and slides on my MacBook with a graphics tablet. I tried DrawPen and other Mac annotation apps, then built GlowInk with help from Codex to get the temporary ink behaviour I wanted. The original document stays untouched. [Draw over a PDF on Mac](https://priyanshu091.github.io/GlowInk/draw-over-pdf.html)

[**Watch the 17-second renderer demo**](https://priyanshu091.github.io/GlowInk/demo.html) to see the shared fade and recovery on a sample slide. The clip uses GlowInk’s actual renderer and timer in an offscreen demo.

## Download and install

GlowInk 1.0.1 supports **macOS 14 or later on Apple Silicon (ARM64)**.

1. Download the DMG or ZIP and `SHA256SUMS.txt` from the [release](https://github.com/priyanshu091/GlowInk/releases/tag/v1.0.1). In the download folder run `shasum -a 256 <downloaded-filename>` and compare it with the line for that file.
2. Open the DMG and drag GlowInk to Applications, or extract the ZIP and move GlowInk there.
3. The packages are **ad-hoc signed and lack Apple notarisation**. macOS may block a downloaded copy. Build from trusted source below, or follow Apple’s guidance only if you trust the download and have verified its checksum. Keep Gatekeeper and SIP enabled. [Apple’s app security guidance](https://support.apple.com/en-us/102445)

## Quick Start

1. Open GlowInk and look for the pen icon in the menu bar and the floating toolbar.
2. Click **On/Off** or press **⌃⌥D** to enter Drawing Mode. Draw over the current screen with a mouse, trackpad, or tablet that delivers standard macOS drawing events.
3. Pause to let ink fade. Press down during the fade to restore the remaining ink and continue writing.
4. Press **Esc** or toggle Drawing Mode off to return to normal desktop interaction. By default, leaving Drawing Mode clears all ink.

Reopen the guide from **GlowInk menu bar icon → Help → Quick Start Guide**. Change or restore shortcuts in **Settings → Keyboard Shortcuts**. Record a key with at least two modifiers, including Control or Command. [Keyboard Shortcuts screenshot](docs/assets/keyboard-shortcuts.png)

| Action | Default shortcut |
| --- | --- |
| Toggle Drawing Mode | ⌃⌥D |
| Clear All Drawings | ⌃⌥C |
| Undo Last Stroke | ⌃⌥Z |
| Redo Last Stroke | ⌃⌥⇧Z |
| Show or Hide Toolbar | ⌃⌥T |
| Exit Drawing Mode | Esc, while Drawing Mode is active |

⌃ is Control, ⌥ is Option, ⇧ is Shift, and ⌘ is Command. The GlowInk menu also offers **⌘Q** to quit while its menu is in use.

## Ink, toolbar and appearance

- **Smart timeout.** Every completed stroke starts one countdown for all annotations. By default ink begins fading at 3.5 seconds and is gone at 5 seconds. The last 1.5 seconds are part of the timeout. A new stroke restores ink that is still fading and pauses the timer until you lift. Set the timeout to 1–60 seconds or Unlimited. The effective fade is capped at half the timeout.
- **Floating toolbar.** Drag it by the handle. Use it to toggle Drawing Mode, choose a colour or thickness, undo, redo, clear, or choose a timeout. Restore a hidden toolbar from the menu bar or its shortcut.
- **Pen appearance.** A bright inner core, saturated body, and soft outer glow give strokes their laser appearance. Settings includes a test canvas and controls for glow, core, opacity, and colour. Existing strokes keep the settings they were drawn with. The crosshair marks the drawing surface.

## Build from source

Use macOS 14 or later on Apple Silicon with Apple Command Line Tools or Xcode and Swift 6.0 or later. The project uses Swift Package Manager and system frameworks. It has no package dependencies.

```sh
swift test -c release --disable-xctest -j 4
./Scripts/build-app.sh
open ./GlowInk.app
```

Quit a running copy before running the shortcut tests so the test process can register the same hotkeys. To create the versioned ARM64 release assets and SHA-256 checksums, run `./Scripts/package-release.sh`.

## Permissions, privacy and troubleshooting

- GlowInk uses transparent AppKit windows and registered global hotkeys. It requires no Accessibility, Input Monitoring, or Screen Recording permissions. Optional launch at login uses the macOS Login Items service. [Apple's login item documentation](https://developer.apple.com/documentation/servicemanagement/smappservice)
- Ink stays in memory, and preferences are stored locally. GlowInk has no account, telemetry, analytics, network service, screenshot capture, or screen recording. Optional project links open the browser when configured and clicked.
- **A shortcut does nothing.** Open Keyboard Shortcuts to check its registration status. Try a different combination or use the toolbar or menu bar. Some system shortcuts can take priority even when registration succeeds.
- **The toolbar disappeared.** Use its shortcut or choose **Show Floating Toolbar** from the GlowInk menu.
- **A window cannot be annotated.** Protected macOS surfaces and some full-screen configurations may limit overlays. Try the app in a normal window.
- **The downloaded app will not open.** Check the SHA-256 checksum and follow the installation guidance above. A trusted local source build is available as an alternative.

## FAQ

- **Is there a free glowing laser pointer for Mac?** GlowInk is a free, open-source screen annotation app with an iPad-style glowing laser pen for Apple Silicon Macs.
- **Can I draw directly over any application?** You can draw over ordinary windows without importing a document. Protected macOS surfaces and some full-screen configurations can limit overlays.
- **Can I customise how long ink stays visible?** Set 1–60 seconds, including the fade, or choose Unlimited. A new stroke or intentional colour selection restores ink that is still fading and restarts the countdown.
- **Is it like the temporary laser pen in Goodnotes or Notability?** It provides a similar temporary pointer workflow for Mac presentations and teaching. GlowInk is an independent project.
- **Can I use a Wacom or XP-Pen tablet?** A tablet must send standard macOS pointer and drag events. Compatibility varies by model and driver. If it does not draw, check whether a mouse works and share the tablet model, driver version, and macOS version in a bug report.
- **Will it run on my MacBook?** This release is ARM64 and requires macOS 14 or later.

## Contributing and licence

Read [CONTRIBUTING.md](CONTRIBUTING.md) and [SECURITY.md](SECURITY.md). GlowInk is distributed under the [MIT licence](LICENSE).
