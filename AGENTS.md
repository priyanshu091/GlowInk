# GlowInk project rules

- Build with native macOS APIs and Swift. Keep the app offline and dependency-free.
- Optimize for an Apple Silicon M1 with 8 GB of unified memory. Measure before claiming performance gains or adding a more complex renderer.
- Preserve the saturated laser body, bright core, and soft halo on light and dark content. Keep the stroke tip under the pointer and preserve handwriting detail.
- Keep the renderer independent of windows. Share it between display overlays and the settings canvas.
- Keep the menu bar reachable in Drawing Mode and restore click-through before finishing any interrupted gesture.
- Work one phase at a time. Preserve working code, keep edits focused, and avoid rereading unchanged files or repeating failed commands without diagnosis.
- Compile and test changes on macOS. Record measured results and any remaining manual checks.
- Update PROJECT_STATE.md after significant milestones. Read it before resuming work.
