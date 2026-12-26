// Redraws the app icon's artwork: white Wi-Fi arcs above two bars, which stand for the network
// name and the details below it. Run it through scripts/render-icon.sh.
//
// The arcs are drawn here because Apple does not allow SF Symbols in app icons.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let context = CGContext(
    data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let centerX: CGFloat = 512
/// Every stroke has the same thickness. Two thick arcs stay separate at 16 px, and three do not.
let thickness: CGFloat = 88

func white(_ alpha: CGFloat) -> CGColor { CGColor(srgbRed: 1, green: 1, blue: 1, alpha: alpha) }

func bar(y: CGFloat, width: CGFloat, alpha: CGFloat) {
    let rect = CGRect(x: centerX - width / 2, y: y, width: width, height: thickness)
    context.addPath(CGPath(roundedRect: rect, cornerWidth: thickness / 2, cornerHeight: thickness / 2, transform: nil))
    context.setFillColor(white(alpha))
    context.fillPath()
}

context.setStrokeColor(white(1))
context.setLineWidth(thickness)
context.setLineCap(.round)
for radius: CGFloat in [190, 350] {
    context.addArc(center: CGPoint(x: centerX, y: 424), radius: radius,
                   startAngle: .pi / 4, endAngle: .pi * 3 / 4, clockwise: false)
    context.strokePath()
}
bar(y: 366, width: 540, alpha: 1)
bar(y: 218, width: 320, alpha: 0.6)

let output = URL(fileURLWithPath: CommandLine.arguments[1])
let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, context.makeImage()!, nil)
guard CGImageDestinationFinalize(destination) else { fatalError("couldn't write \(output.path)") }
