import CoreGraphics
import Foundation

struct LaserPalette {
    struct Band {
        let width: CGFloat
        let level: CGFloat
    }

    let bands: [Band]
    let pixels: [UInt32]
    let spread: CGFloat

    init(_ appearance: LaserAppearance) {
        struct Sample {
            let width: Double
            let color: LaserColor
            let alpha: Double
        }

        let body = appearance.thickness
        let glow = appearance.glowRadius
        let haloRadius = appearance.haloWidth / 2
        var samples = [Sample(width: 0, color: .white, alpha: 0)]
        if appearance.glowIntensity > 0 {
            let extent = haloRadius + glow * 2.4
            let sigma = haloRadius * 0.48 + glow * 0.53
            let outside = exp(-0.5 * pow(extent / sigma, 2))
            let inside = exp(-0.5 * pow((body / 2) / sigma, 2))
            let opacity = 0.50 * appearance.glowIntensity
            // Space bands by visible opacity. The faint Gaussian tail needs
            // fewer passes than the region where opacity changes quickly.
            let alphaSteps = (inside - outside) * opacity * appearance.opacity * 255
            let count = max(5, Int(ceil(alphaSteps / 3)))
            for index in 0..<count {
                let fraction = Double(index) / Double(count)
                let strength = outside + (inside - outside) * fraction
                let radius = sigma * sqrt(-2 * log(strength))
                samples.append(Sample(
                    width: radius * 2,
                    color: appearance.glowColor,
                    alpha: strength * opacity
                ))
            }
        }

        samples.append(Sample(width: body, color: appearance.color, alpha: 1))
        let core = appearance.effectiveCoreThickness
        if core > 0, appearance.coreBrightness > 0 {
            samples.append(Sample(width: core, color: appearance.coreColor, alpha: 1))
        }

        let levels = samples.indices.map { Int((Double($0) * 255 / Double(samples.count - 1)).rounded()) }
        bands = samples.indices.dropFirst().map { index in
            Band(width: samples[index].width, level: CGFloat(levels[index]) / 255)
        }
        spread = appearance.spread

        // Store premultiplied sRGB. Interpolating premultiplied channels keeps the
        // antialiased edges consistent on both light and dark backgrounds.
        func channels(_ sample: Sample) -> [Double] {
            let alpha = sample.alpha * appearance.opacity
            return [sample.color.blue * alpha, sample.color.green * alpha, sample.color.red * alpha, alpha]
        }
        let colors = samples.map(channels)
        var lookup = Array(repeating: UInt32(0), count: 256)
        for index in 1..<samples.count {
            let from = levels[index - 1]
            let to = levels[index]
            for level in from...to {
                let fraction = Double(level - from) / Double(to - from)
                for channel in 0..<4 {
                    let start = colors[index - 1][channel]
                    let end = colors[index][channel]
                    let value = UInt32(((start + (end - start) * fraction) * 255).rounded())
                    lookup[level] |= value << (channel * 8)
                }
            }
        }
        pixels = lookup
    }
}

enum TileRaster {
    static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    static let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue)
        .union(.byteOrder32Little)

    static func composite(_ images: [CGImage]) -> CGImage? {
        guard let last = images.last else { return nil }
        guard images.count > 1 else { return last }
        let pixels = last.width
        guard let context = CGContext(
            data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: pixels * 4,
            space: colorSpace, bitmapInfo: bitmapInfo.rawValue
        ) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: pixels, height: pixels)
        for image in images {
            context.interpolationQuality = image.width == pixels ? .none : .low
            context.draw(image, in: rect)
        }
        return context.makeImage()
    }
}

final class CoverageTile {
    private let context: CGContext
    private let key: TileKey
    private let size: Int
    private let scale: CGFloat
    private var paintedBounds = CGRect.null

    var isEmpty: Bool { paintedBounds.isNull }

    init?(key: TileKey, size: Int) {
        let stride = (size + 15) & ~15
        guard let context = CGContext(
            data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: stride,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        self.context = context
        self.key = key
        self.size = size
        scale = CGFloat(size) / TileKey.side
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -key.bounds.minX, y: -key.bounds.minY)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.setBlendMode(.lighten)
    }

    func resampled(to size: Int) -> CoverageTile? {
        guard let image = context.makeImage(), let tile = CoverageTile(key: key, size: size) else { return nil }
        tile.context.saveGState()
        tile.context.setBlendMode(.copy)
        tile.context.interpolationQuality = .low
        tile.context.draw(image, in: key.bounds)
        tile.context.restoreGState()
        tile.paintedBounds = paintedBounds
        return tile
    }

    func add(_ segments: [LaserSegment], palette: LaserPalette) {
        let path = CGMutablePath()
        var dots: [CGPoint] = []
        var geometryBounds = CGRect.null
        for segment in segments {
            geometryBounds = geometryBounds.union(segment.bounds)
            if case let .line(start, end) = segment, start == end {
                dots.append(start)
            } else {
                segment.append(to: path)
            }
        }
        guard !geometryBounds.isNull else { return }
        paintedBounds = paintedBounds.union(geometryBounds.insetBy(dx: -palette.spread, dy: -palette.spread))
        let bounds = key.bounds
        let gap = hypot(max(0, geometryBounds.minX - bounds.maxX, bounds.minX - geometryBounds.maxX),
                        max(0, geometryBounds.minY - bounds.maxY, bounds.minY - geometryBounds.maxY))

        // The brightest coverage wins inside one stroke, including self-intersections.
        // Color and opacity are applied after coverage is assembled.
        for band in palette.bands {
            if band.width / 2 + 1 <= gap { break }
            if !path.isEmpty {
                context.setStrokeColor(gray: band.level, alpha: 1)
                context.setLineWidth(band.width)
                context.addPath(path)
                context.strokePath()
            }
            if !dots.isEmpty {
                context.setFillColor(gray: band.level, alpha: 1)
                let radius = band.width / 2
                for dot in dots {
                    context.fillEllipse(in: CGRect(
                        x: dot.x - radius, y: dot.y - radius, width: band.width, height: band.width
                    ))
                }
            }
        }
    }

    func image(withTip tip: [LaserSegment]?, palette: LaserPalette) -> CGImage? {
        guard let tip, let data = context.data else { return image(palette: palette) }
        let damage = tip.reduce(CGRect.null) { $0.union($1.bounds) }
            .insetBy(dx: -palette.spread, dy: -palette.spread)
        guard let (columns, rows) = pixelRanges(for: damage) else { return image(palette: palette) }
        let stride = context.bytesPerRow
        let savedBounds = paintedBounds
        let width = columns.count
        var saved = Data(count: width * rows.count)
        return saved.withUnsafeMutableBytes { buffer in
            guard let bytes = buffer.baseAddress else { return image(palette: palette) }
            for (index, row) in rows.enumerated() {
                bytes.advanced(by: index * width).copyMemory(
                    from: data.advanced(by: row * stride + columns.lowerBound), byteCount: width
                )
            }
            // Paint the live tip into the existing mask and restore only its
            // damage, so we can reuse the same bitmap for the settled stroke.
            add(tip, palette: palette)
            let result = image(palette: palette)
            for (index, row) in rows.enumerated() {
                data.advanced(by: row * stride + columns.lowerBound).copyMemory(
                    from: bytes.advanced(by: index * width), byteCount: width
                )
            }
            paintedBounds = savedBounds
            return result
        }
    }

    private func pixelRanges(for rect: CGRect) -> (Range<Int>, Range<Int>)? {
        let bounds = rect.intersection(key.bounds)
        guard !bounds.isEmpty else { return nil }
        let x0 = max(0, Int(floor((bounds.minX - key.bounds.minX) * scale)))
        let x1 = min(size, Int(ceil((bounds.maxX - key.bounds.minX) * scale)))
        let y0 = max(0, Int(floor((key.bounds.maxY - bounds.maxY) * scale)))
        let y1 = min(size, Int(ceil((key.bounds.maxY - bounds.minY) * scale)))
        return (x0..<x1, y0..<y1)
    }

    private func image(palette: LaserPalette) -> CGImage? {
        guard let mask = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        guard let (columns, rows) = pixelRanges(for: paintedBounds) else { return nil }
        let stride = context.bytesPerRow
        var data = Data(count: size * size * 4)
        data.withUnsafeMutableBytes { bytes in
            let output = bytes.bindMemory(to: UInt32.self)
            for row in rows {
                let inputRow = mask.advanced(by: row * stride)
                let outputRow = row * size
                for column in columns {
                    output[outputRow + column] = palette.pixels[Int(inputRow[column])]
                }
            }
        }
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(
            width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
            space: TileRaster.colorSpace, bitmapInfo: TileRaster.bitmapInfo, provider: provider,
            decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )
    }
}
