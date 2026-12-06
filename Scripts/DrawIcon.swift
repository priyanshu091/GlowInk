import AppKit
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                        bytesPerRow: 0, space: colorSpace,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: alpha)
}

let bounds = CGRect(x: 79, y: 79, width: 866, height: 866)
let bezel = CGPath(roundedRect: bounds, cornerWidth: 193, cornerHeight: 193, transform: nil)
context.setShadow(offset: CGSize(width: 0, height: -12), blur: 31, color: color(0, 0, 0, 0.52))
context.setFillColor(color(0.075, 0.08, 0.12))
context.addPath(bezel)
context.fillPath()
context.setShadow(offset: .zero, blur: 0)
context.saveGState()
context.addPath(bezel)
context.clip()
let background = CGGradient(colorsSpace: colorSpace,
                            colors: [color(0.135, 0.15, 0.21), color(0.033, 0.041, 0.071)] as CFArray,
                            locations: [0, 1])!
context.drawLinearGradient(background, start: CGPoint(x: 160, y: 945),
                           end: CGPoint(x: 820, y: 79), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
context.setStrokeColor(color(0.66, 0.71, 0.85, 0.25))
context.setLineWidth(4)
context.addPath(CGPath(roundedRect: bounds.insetBy(dx: 3, dy: 3), cornerWidth: 190, cornerHeight: 190, transform: nil))
context.strokePath()

let stroke = CGMutablePath()
stroke.move(to: CGPoint(x: 238, y: 333))
stroke.addCurve(to: CGPoint(x: 526, y: 602), control1: CGPoint(x: 393, y: 571), control2: CGPoint(x: 447, y: 740))
stroke.addCurve(to: CGPoint(x: 652, y: 485), control1: CGPoint(x: 573, y: 521), control2: CGPoint(x: 585, y: 437))
stroke.addCurve(to: CGPoint(x: 784, y: 686), control1: CGPoint(x: 701, y: 521), control2: CGPoint(x: 738, y: 602))
context.setLineCap(.round)
context.setLineJoin(.round)
for (width, tint, blur) in [
    (98.0, color(1, 0.08, 0.14, 0.16), 102.0),
    (67.0, color(1, 0.08, 0.14, 0.35), 53.0),
    (42.0, color(1, 0.14, 0.23), 29.0),
    (15.0, color(1, 0.88, 0.9), 0.0)
] {
    context.setShadow(offset: .zero, blur: blur, color: color(1, 0.04, 0.17, 0.9))
    context.setStrokeColor(tint)
    context.setLineWidth(width)
    context.addPath(stroke)
    context.strokePath()
}
context.restoreGState()

let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL,
                                                  UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, context.makeImage()!, nil)
if !CGImageDestinationFinalize(destination) { exit(1) }
