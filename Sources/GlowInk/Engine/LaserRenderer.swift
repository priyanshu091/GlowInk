import CoreGraphics

@MainActor
final class LaserRenderer {
    private final class ActiveStroke {
        var geometry: StrokeGeometry
        let palette: LaserPalette
        var pending: [TileKey: [LaserSegment]] = [:]
        var coverage: [TileKey: CoverageTile] = [:]
        var images: [TileKey: CGImage] = [:]
        var tip: [TileKey: [LaserSegment]] = [:]

        init(point: CGPoint, appearance: LaserAppearance) {
            geometry = StrokeGeometry(at: point)
            palette = LaserPalette(appearance)
        }

        var keys: Set<TileKey> {
            Set(coverage.keys).union(pending.keys).union(tip.keys)
        }
    }

    private struct TileSnapshot {
        let key: TileKey
        let image: CGImage?
    }

    private struct UndoEntry {
        let sequence: UInt64
        let snapshots: [TileSnapshot]
        let bytes: Int
    }

    private var completed: [TileKey: CGImage] = [:]
    private var undoHistory: [UndoEntry] = []
    private var redoHistory: [UndoEntry] = []
    private var undoBytes = 0
    private var active: ActiveStroke?
    private var pixels = Int(TileKey.side)

    var drawingBounds: CGRect?
    private(set) var retiredSequence: UInt64 = 0

    var canUndo: Bool { !undoHistory.isEmpty }
    var hasInk: Bool { !completed.isEmpty }
    var nextRedoSequence: UInt64? { redoHistory.last?.sequence }
    var latestSequence: UInt64? { undoHistory.last?.sequence }
    var isDrawing: Bool { active != nil }

    func setBackingScale(_ scale: CGFloat) {
        let size = max(1, Int((TileKey.side * scale).rounded()))
        guard pixels != size else { return }
        pixels = size
        if let active {
            active.coverage = active.coverage.compactMapValues { $0.resampled(to: size) }
            active.images.removeAll()
        }
    }

    func begin(at point: CGPoint, appearance: LaserAppearance) -> [CGRect] {
        let invalidated = finish()
        discardRedo()
        let active = ActiveStroke(point: point, appearance: appearance.normalized)
        self.active = active
        active.tip = distribute([active.geometry.tip], spread: active.palette.spread)
        return invalidated + damage([active.geometry.tip], spread: active.palette.spread)
    }

    func append(_ point: CGPoint) -> [CGRect] {
        guard let active else { return [] }
        let oldTip = active.geometry.tip
        guard let stable = active.geometry.append(point) else { return [] }
        let newTip = active.geometry.tip
        let spread = active.palette.spread
        var affected = Set(active.tip.keys)
        for (key, segments) in distribute(stable, spread: spread) {
            active.pending[key, default: []].append(contentsOf: segments)
            affected.insert(key)
        }
        active.tip = distribute([newTip], spread: spread)
        affected.formUnion(active.tip.keys)
        for key in affected {
            active.images.removeValue(forKey: key)
            if active.tip[key] == nil, active.pending[key] == nil, active.coverage[key]?.isEmpty == true {
                active.coverage.removeValue(forKey: key)
            }
        }
        return damage([oldTip, newTip] + stable, spread: spread)
    }

    @discardableResult
    func finish(sequence: UInt64 = 0) -> [CGRect] {
        guard let active else { return [] }
        var snapshots: [TileSnapshot] = []
        var bytes = 0
        for key in active.keys {
            guard let overlay = activeImage(for: key) else { continue }
            let base = completed[key]
            guard let merged = TileRaster.composite([base, overlay].compactMap { $0 }) else { continue }
            completed[key] = merged
            snapshots.append(TileSnapshot(key: key, image: base))
            bytes += 64 + (base.map { $0.height * $0.bytesPerRow } ?? 0)
        }
        if !snapshots.isEmpty {
            undoHistory.append(UndoEntry(sequence: sequence, snapshots: snapshots, bytes: bytes))
            undoBytes += bytes
            while undoHistory.count > 1, undoHistory.count > 128 || undoBytes > 32 * 1024 * 1024 {
                let expired = undoHistory.removeFirst()
                undoBytes -= expired.bytes
                retiredSequence = max(retiredSequence, expired.sequence)
            }
        }
        self.active = nil
        return damage([active.geometry.tip], spread: active.palette.spread)
    }

    func undo() -> [CGRect] {
        let invalidated = finish()
        guard let entry = undoHistory.popLast() else { return invalidated }
        undoBytes -= entry.bytes
        redoHistory.append(exchange(entry))
        return entry.snapshots.map { $0.key.bounds }
    }

    func redo() -> [CGRect] {
        guard active == nil, let entry = redoHistory.popLast() else { return [] }
        let previous = exchange(entry)
        undoHistory.append(previous)
        undoBytes += previous.bytes
        return entry.snapshots.map { $0.key.bounds }
    }

    func discardRedo() { redoHistory.removeAll() }

    private func exchange(_ entry: UndoEntry) -> UndoEntry {
        var snapshots: [TileSnapshot] = []
        var bytes = 0
        for snapshot in entry.snapshots {
            let image = completed[snapshot.key]
            snapshots.append(TileSnapshot(key: snapshot.key, image: image))
            bytes += 64 + (image.map { $0.height * $0.bytesPerRow } ?? 0)
            completed[snapshot.key] = snapshot.image
        }
        return UndoEntry(sequence: entry.sequence, snapshots: snapshots, bytes: bytes)
    }

    func clear() -> [CGRect] {
        var affected = Set(completed.keys)
        if let active { affected.formUnion(active.keys) }
        active = nil
        completed.removeAll()
        undoHistory.removeAll()
        redoHistory.removeAll()
        undoBytes = 0
        retiredSequence = 0
        return affected.map(\.bounds)
    }

    func draw(in context: CGContext, dirtyRect: CGRect, includes: (CGRect) -> Bool = { _ in true }) {
        context.saveGState()
        context.clip(to: dirtyRect)
        for key in TileKey.intersecting(dirtyRect) where includes(key.bounds) {
            if let image = completed[key] {
                context.interpolationQuality = image.width == pixels ? .none : .low
                context.draw(image, in: key.bounds)
            }
            if let image = activeImage(for: key) {
                context.interpolationQuality = .none
                context.draw(image, in: key.bounds)
            }
        }
        context.restoreGState()
    }

    private func activeImage(for key: TileKey) -> CGImage? {
        guard let active else { return nil }
        if let image = active.images[key] { return image }

        let pending = active.pending.removeValue(forKey: key)
        let tip = active.tip[key]
        guard pending != nil || tip != nil || active.coverage[key] != nil else { return nil }
        guard let tile = active.coverage[key] ?? CoverageTile(key: key, size: pixels) else { return nil }
        active.coverage[key] = tile
        if let pending { tile.add(pending, palette: active.palette) }

        let image = tile.image(withTip: tip, palette: active.palette)
        active.images[key] = image
        return image
    }

    private func damage(_ segments: [LaserSegment], spread: CGFloat) -> [CGRect] {
        pieces(of: segments).compactMap { segment in
            let rect = segment.bounds.insetBy(dx: -spread, dy: -spread)
            let visible = drawingBounds.map { rect.intersection($0) } ?? rect
            return visible.isEmpty ? nil : visible
        }
    }

    private func distribute(_ segments: [LaserSegment], spread: CGFloat) -> [TileKey: [LaserSegment]] {
        var result: [TileKey: [LaserSegment]] = [:]
        for segment in pieces(of: segments) {
            let rect = segment.bounds.insetBy(dx: -spread, dy: -spread)
            let visible = drawingBounds.map { rect.intersection($0) } ?? rect
            for key in TileKey.intersecting(visible) {
                result[key, default: []].append(segment)
            }
        }
        return result
    }

    // Large cursor jumps invalidate a strip along the line.
    private func pieces(of segments: [LaserSegment]) -> [LaserSegment] {
        segments.flatMap { segment in
            guard case let .line(start, end) = segment else { return [segment] }
            let count = max(1, Int(ceil(start.distance(to: end) / 96)))
            guard count > 1 else { return [segment] }
            return (0..<count).map { index in
                .line(start.interpolated(toward: end, fraction: CGFloat(index) / CGFloat(count)),
                      start.interpolated(toward: end, fraction: CGFloat(index + 1) / CGFloat(count)))
            }
        }
    }
}
