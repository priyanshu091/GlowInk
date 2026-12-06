import CoreGraphics

enum LaserSegment {
    case line(CGPoint, CGPoint)
    case curve(CGPoint, control: CGPoint, end: CGPoint)

    var bounds: CGRect {
        switch self {
        case let .line(start, end):
            return Self.bounds(containing: start, end)
        case let .curve(start, control, end):
            return Self.bounds(containing: start, control, end)
        }
    }

    func append(to path: CGMutablePath) {
        switch self {
        case let .line(start, end):
            if path.isEmpty || path.currentPoint != start { path.move(to: start) }
            path.addLine(to: end)
        case let .curve(start, control, end):
            if path.isEmpty || path.currentPoint != start { path.move(to: start) }
            path.addQuadCurve(to: end, control: control)
        }
    }

    private static func bounds(containing first: CGPoint, _ second: CGPoint, _ third: CGPoint? = nil) -> CGRect {
        let third = third ?? second
        let minX = min(first.x, second.x, third.x)
        let minY = min(first.y, second.y, third.y)
        return CGRect(
            x: minX,
            y: minY,
            width: max(first.x, second.x, third.x) - minX,
            height: max(first.y, second.y, third.y) - minY
        )
    }
}

struct StrokeGeometry {
    private var previous: CGPoint?
    private var latest: CGPoint
    private var settledEnd: CGPoint

    init(at point: CGPoint) {
        latest = point
        settledEnd = point
    }

    var tip: LaserSegment { .line(settledEnd, latest) }

    mutating func append(_ point: CGPoint) -> [LaserSegment]? {
        let outgoing = latest.distance(to: point)
        guard outgoing >= 0.15 else { return nil }

        defer {
            previous = latest
            latest = point
        }
        guard let previous else { return [] }

        // Trim only a small part of each edge so tight corners keep their shape.
        let incoming = latest.distance(to: previous)
        let trim = min(incoming / 2, outgoing / 2, 4.5)
        let start = latest.interpolated(toward: previous, fraction: trim / incoming)
        let end = latest.interpolated(toward: point, fraction: trim / outgoing)
        let curve = LaserSegment.curve(start, control: latest, end: end)
        let segments: [LaserSegment] = settledEnd == start ? [curve] : [.line(settledEnd, start), curve]
        settledEnd = end
        return segments
    }
}

extension CGPoint {
    func distance(to other: Self) -> CGFloat {
        hypot(other.x - x, other.y - y)
    }

    func interpolated(toward other: Self, fraction: CGFloat) -> Self {
        Self(x: x + (other.x - x) * fraction, y: y + (other.y - y) * fraction)
    }
}

struct TileKey: Hashable {
    static let side: CGFloat = 128

    let column: Int
    let row: Int

    var bounds: CGRect {
        CGRect(
            x: CGFloat(column) * Self.side, y: CGFloat(row) * Self.side,
            width: Self.side, height: Self.side
        )
    }

    static func intersecting(_ rect: CGRect) -> [Self] {
        guard !rect.isEmpty, !rect.isInfinite,
              rect.minX.isFinite, rect.minY.isFinite,
              rect.maxX.isFinite, rect.maxY.isFinite else { return [] }
        let left = Int(floor(rect.minX / side))
        let right = Int(ceil(rect.maxX / side)) - 1
        let bottom = Int(floor(rect.minY / side))
        let top = Int(ceil(rect.maxY / side)) - 1
        return (bottom...top).flatMap { row in
            (left...right).map { column in Self(column: column, row: row) }
        }
    }
}
