// Draws docs/menubar.png, docs/menubar-text.png, and docs/name-sizes.png. Run it through
// scripts/render-menubar-text.sh, which compiles it with the app's drawing code.
import AppKit
import WiFiMenuBarInfoCore

struct Row {
    var label: String
    var image: NSImage
}

func bitmap(_ size: NSSize, scale: CGFloat, draw: () -> Void) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw()
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

/// Draws the image as the menu bar does: a template image is only a mask for the text color.
func drawInMenuBar(_ image: NSImage, at origin: NSPoint, color: NSColor) {
    let rect = NSRect(origin: origin, size: image.size)
    guard image.isTemplate else { image.draw(in: rect); return }
    let context = NSGraphicsContext.current!.cgContext
    context.beginTransparencyLayer(in: rect, auxiliaryInfo: nil)
    image.draw(in: rect)
    color.set()
    rect.fill(using: .sourceAtop)
    context.endTransparencyLayer()
}

let bars: [(NSAppearance.Name, NSColor, NSColor)] = [
    (.aqua, NSColor(white: 0.93, alpha: 1), .black),
    (.darkAqua, NSColor(red: 0.16, green: 0.16, blue: 0.18, alpha: 1), .white),
]

/// The README's picture: one item, centered on a light and a dark menu bar, with smooth edges.
func writeHero(_ image: NSImage, to name: String) throws {
    let bar = NSSize(width: image.size.width + 32, height: 24), gap: CGFloat = 8
    let size = NSSize(width: 2 * bar.width + gap, height: bar.height)
    let picture = bitmap(size, scale: 6) {
        for (column, (appearance, background, foreground)) in bars.enumerated() {
            let rect = NSRect(origin: NSPoint(x: CGFloat(column) * (bar.width + gap), y: 0), size: bar)
            background.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 3, yRadius: 3).fill()
            let origin = NSPoint(x: rect.minX + 16, y: (bar.height - image.size.height) / 2)
            NSAppearance(named: appearance)!.performAsCurrentDrawingAppearance {
                drawInMenuBar(image, at: origin, color: foreground)
            }
        }
    }
    let url = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent(name)
    try picture.representation(using: .png, properties: [:])!.write(to: url)
    print("Wrote \(url.path)")
}

func write(_ rows: [Row], to name: String) throws {
    let labelWidth: CGFloat = 126, barWidth: CGFloat = 130, barHeight: CGFloat = 24, gap: CGFloat = 4
    let size = NSSize(width: labelWidth + 2 * (barWidth + gap), height: CGFloat(rows.count) * (barHeight + gap) + gap)
    let sheet = bitmap(size, scale: 2) {
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        for (index, row) in rows.enumerated() {
            let y = size.height - CGFloat(index + 1) * (barHeight + gap)
            let caption = "\(row.label), \(Int(row.image.size.width)) pt"
            caption.draw(at: NSPoint(x: 4, y: y + 6), withAttributes: [
                .font: NSFont.systemFont(ofSize: 8), .foregroundColor: NSColor.black,
            ])
            for (column, (appearance, background, foreground)) in bars.enumerated() {
                let x = labelWidth + CGFloat(column) * (barWidth + gap)
                background.setFill()
                NSRect(x: x, y: y, width: barWidth, height: barHeight).fill()
                let origin = NSPoint(x: x + barWidth - 10 - row.image.size.width, y: y + (barHeight - row.image.size.height) / 2)
                NSAppearance(named: appearance)!.performAsCurrentDrawingAppearance {
                    drawInMenuBar(row.image, at: origin, color: foreground)
                }
            }
        }
    }
    let pixels = NSSize(width: sheet.pixelsWide, height: sheet.pixelsHigh)
    let enlarged = bitmap(pixels, scale: 3) {
        NSGraphicsContext.current!.imageInterpolation = .none
        NSGraphicsContext.current!.cgContext.interpolationQuality = .none
        NSGraphicsContext.current!.cgContext.draw(sheet.cgImage!, in: CGRect(origin: .zero, size: pixels))
    }
    let url = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent(name)
    try enlarged.representation(using: .png, properties: [:])!.write(to: url)
    print("\nWrote \(url.path)")
    for row in rows { print("  \(row.label): \(Int(row.image.size.width)) pt") }
}

func connected(_ name: String?, signal: Int = -35, rate: Double = 573) -> MenuBarText {
    let snapshot = WiFiSnapshot(isPoweredOn: true, networkName: name, signalDBm: signal, linkRateMbps: rate)
    let state = WiFiState(snapshot)
    var width = RateWidth()
    width.update(for: state)
    return MenuBarText(state: state, rateDigits: width.digits)
}

let usual = "Maple Street Upstairs"
let short = "Den"
let veryLong = "The Quick Brown Fox Guest WiFi 5"

try writeHero(MenuBarDrawing.image(for: connected(usual)), to: "menubar.png")

try write([
    ("Usual", connected(usual)),
    ("Weak and slow", connected(usual, signal: -96, rate: 6)),
    ("Strong and fast", connected(usual, signal: -30, rate: 1201)),
    ("Short name", connected(short)),
    ("Very long name", connected(veryLong)),
    ("No spaces", connected("NETGEAR-5G_Ext.2217")),
    ("Emoji", connected("☕️ Café Guest 👾")),
    ("Japanese", connected("東京の無線ネットワーク")),
    ("Arabic", connected("شبكة المنزل")),
    ("No Location access", connected(nil)),
    ("No readings", MenuBarText(state: .connected(WiFiSnapshot(isPoweredOn: true, networkName: usual)))),
    ("Not connected", MenuBarText(state: .notConnected)),
    ("Wi-Fi off", MenuBarText(state: .off)),
    ("No interface", MenuBarText(state: .unavailable)),
].map { Row(label: $0.0, image: MenuBarDrawing.image(for: $0.1)) }, to: "menubar-text.png")

try write([("Usual", usual), ("Short", short), ("Very long", veryLong)].flatMap { label, name in
    [7, 7.5, 8, 8.5, 9].map { size in
        Row(label: "\(label), \(size.formatted()) pt type", image: MenuBarDrawing.image(for: connected(name), nameSize: size))
    }
}, to: "name-sizes.png")
