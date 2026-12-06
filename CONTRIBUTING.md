# Contributing

Use Swift and native macOS APIs. Keep the app offline and dependency-free. Read [AGENTS.md](AGENTS.md) for rendering, input, and verification requirements.

1. Reproduce the issue on a supported macOS version and record the processor architecture.
2. Keep changes focused and add regression coverage when applicable.
3. Quit GlowInk and run `swift test -c release --disable-xctest -j 4`.
4. Build with `./Scripts/build-app.sh` and verify changed behaviour in the resulting app.
5. For visual or performance reports, include settings, display configuration, measured results, and reproducible steps. Use a neutral demo document and omit private content.

Use [Issues](https://github.com/priyanshu091/GlowInk/issues) for reproducible bugs and feature requests. General usage questions belong in [Discussions](https://github.com/priyanshu091/GlowInk/discussions).
