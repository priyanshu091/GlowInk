import SwiftUI

struct SampleDocumentView: View {
    private let ink = Color(red: 0.13, green: 0.18, blue: 0.24)
    private let muted = Color(red: 0.27, green: 0.34, blue: 0.41)
    private let accent = Color(red: 0.08, green: 0.39, blue: 0.45)

    var body: some View {
        GeometryReader { proxy in
            VStack(alignment: .leading, spacing: 14) {
                Text("PHYSICS · GEOMETRIC OPTICS")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .tracking(1.5)
                    .foregroundStyle(accent)

                Text("How a converging lens works")
                    .font(.system(size: 29, weight: .semibold, design: .serif))
                    .accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: false, vertical: true)

                Text("A converging lens bends parallel rays toward a single point called the principal focus. The distance from the centre of the lens to that point is its focal length, f.")
                    .font(.system(size: 13))
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)

                rayDiagram
                    .frame(height: 146)
                    .background(Color(red: 0.95, green: 0.97, blue: 0.97),
                                in: RoundedRectangle(cornerRadius: 5))
                    .accessibilityLabel("Diagram of three parallel rays meeting at the principal focus")

                Text("Reading the ray diagram")
                    .font(.system(size: 15, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)

                VStack(alignment: .leading, spacing: 7) {
                    Text("1. The upper and lower rays bend toward the principal axis.")
                    Text("2. The central ray passes through the optical centre.")
                    Text("3. The rays meet at F when the incident rays are parallel.")
                }
                .font(.system(size: 12))
                .fixedSize(horizontal: false, vertical: true)

                Divider()

                Text("Check your understanding")
                    .font(.system(size: 13, weight: .semibold))
                Text("Where would the rays meet if the same lens had a shorter focal length?")
                    .font(.system(size: 12))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 33)
            .padding(.vertical, 25)
            .frame(width: min(610, max(0, proxy.size.width - 36)), alignment: .leading)
            .background(.white)
            .shadow(color: .black.opacity(0.14), radius: 8, y: 3)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var rayDiagram: some View {
        Canvas { context, size in
            func point(_ x: Double, _ y: Double) -> CGPoint {
                CGPoint(x: size.width * x, y: size.height * y)
            }

            func line(_ points: [CGPoint]) -> Path {
                Path { path in path.addLines(points) }
            }

            context.stroke(line([point(0.08, 0.47), point(0.92, 0.47)]),
                           with: .color(muted.opacity(0.55)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

            let lens = Path { path in
                path.move(to: point(0.48, 0.10))
                path.addQuadCurve(to: point(0.48, 0.83), control: point(0.54, 0.47))
                path.addQuadCurve(to: point(0.48, 0.10), control: point(0.42, 0.47))
                path.closeSubpath()
            }
            context.fill(lens, with: .color(accent.opacity(0.12)))
            context.stroke(lens, with: .color(accent), lineWidth: 1.3)

            for y in [0.25, 0.47, 0.69] {
                let ray = line([point(0.10, y), point(0.48, y), point(0.76, 0.47)])
                context.stroke(ray, with: .color(accent), lineWidth: 1.35)
                let arrow = line([point(0.26, y - 0.032), point(0.275, y), point(0.26, y + 0.032)])
                context.stroke(arrow, with: .color(accent), lineWidth: 1.35)
            }
            let focus = point(0.76, 0.47)
            context.fill(Path(ellipseIn: CGRect(x: focus.x - 2.5, y: focus.y - 2.5, width: 5, height: 5)),
                         with: .color(ink))
            context.draw(Text("F").font(.system(size: 12, weight: .semibold)).foregroundStyle(ink),
                         at: point(0.77, 0.57))
            context.draw(Text("Incident rays").font(.system(size: 10)).foregroundStyle(muted),
                         at: point(0.23, 0.86))
            context.draw(Text("Converging lens").font(.system(size: 10)).foregroundStyle(muted),
                         at: point(0.48, 0.94))
            context.draw(Text("Principal focus").font(.system(size: 10)).foregroundStyle(muted),
                         at: point(0.77, 0.86))
        }
    }
}
