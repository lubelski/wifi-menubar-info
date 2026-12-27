// Redraws the app icon's artwork: two bars, which stand for the network name and the details
// below it, to the left of a Wi-Fi symbol, as in the menu bar. Run it through
// scripts/render-icon.sh.
//
// The Wi-Fi symbol is drawn here because Apple does not allow SF Symbols in app icons.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let context = CGContext(
    data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
func white(_ alpha: CGFloat) -> CGColor { CGColor(srgbRed: 1, green: 1, blue: 1, alpha: alpha) }

// The bars, right-aligned like the menu bar text, and centered vertically.
func bar(y: CGFloat, width: CGFloat, alpha: CGFloat) {
    let right: CGFloat = 396, height: CGFloat = 96
    let rect = CGRect(x: right - width, y: y, width: width, height: height)
    context.addPath(CGPath(roundedRect: rect, cornerWidth: height / 2, cornerHeight: height / 2, transform: nil))
    context.setFillColor(white(alpha))
    context.fillPath()
}
bar(y: 552, width: 268, alpha: 1)
bar(y: 376, width: 164, alpha: 0.6)

// The Wi-Fi symbol. The arcs are a little narrower than a quarter circle, which leaves room for
// thick strokes with gaps that survive at 16 px.
let dot = CGPoint(x: 672, y: 372), dotRadius: CGFloat = 56
let halfAngle = 40 * CGFloat.pi / 180
context.setFillColor(white(1))
context.fillEllipse(in: CGRect(x: dot.x - dotRadius, y: dot.y - dotRadius, width: 2 * dotRadius, height: 2 * dotRadius))
context.setStrokeColor(white(1))
context.setLineWidth(88)
context.setLineCap(.round)
for radius: CGFloat in [152, 292] {
    context.addArc(center: dot, radius: radius,
                   startAngle: .pi / 2 - halfAngle, endAngle: .pi / 2 + halfAngle, clockwise: false)
    context.strokePath()
}

let output = URL(fileURLWithPath: CommandLine.arguments[1])
let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, context.makeImage()!, nil)
guard CGImageDestinationFinalize(destination) else { fatalError("couldn't write \(output.path)") }
