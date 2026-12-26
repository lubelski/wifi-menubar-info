import AppKit
import WiFiMenuBarInfoCore

/// Draws the menu bar text: the network name, and smaller, fainter details below it.
enum MenuBarDrawing {
    /// The size of the network name. docs/name-sizes.png compares the choices.
    static let nameSize: CGFloat = 7.5
    static let detailsSize: CGFloat = 7
    static let detailsOpacity: CGFloat = 0.75
    /// Only a very long network name reaches this width. It is then cut off with an ellipsis.
    static let maximumWidth: CGFloat = 110
    /// The height of an item in the standard menu bar. A taller menu bar centers it.
    static let height: CGFloat = 22

    static func image(for text: MenuBarText, nameSize: CGFloat = nameSize) -> NSImage {
        let nameFont = NSFont.monospacedDigitSystemFont(ofSize: nameSize, weight: .medium)
        let detailsFont = NSFont.monospacedDigitSystemFont(ofSize: detailsSize, weight: .medium)

        let fullName = line(text.name, nameFont)
        let nameWidth = min(width(fullName), maximumWidth)
        // The longest form that fits under the name, or else the shortest one.
        let details = text.details.first { width(line($0.widest, detailsFont)) <= nameWidth } ?? text.details.last
        let detailsLine = line(details?.text ?? "", detailsFont)
        let detailsWidth = max(width(detailsLine), width(line(details?.widest ?? "", detailsFont)))

        let size = NSSize(width: ceil(max(nameWidth, detailsWidth)), height: height)
        let name = CTLineCreateTruncatedLine(fullName, size.width, .end, line("…", nameFont)) ?? fullName

        // The menu bar tints a template image to suit its background. That would turn an emoji
        // into a solid blob, so a name with one keeps its colors, and labelColor follows the
        // menu bar's light or dark appearance each time the image is drawn.
        let isTemplate = !hasColorGlyphs(name)
        let image = NSImage(size: size, flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            // The baselines are on whole Retina pixels.
            (isTemplate ? NSColor.black : .labelColor).setFill()
            context.textPosition = CGPoint(x: size.width - width(name), y: 12)
            CTLineDraw(name, context)
            context.setAlpha(detailsOpacity)
            context.textPosition = CGPoint(x: size.width - width(detailsLine), y: 3.5)
            CTLineDraw(detailsLine, context)
            return true
        }
        image.isTemplate = isTemplate
        if !isTemplate { image.cacheMode = .never }
        return image
    }

    private static func line(_ text: String, _ font: NSFont) -> CTLine {
        CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            .font: font,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ]))
    }

    private static func width(_ line: CTLine) -> CGFloat {
        CTLineGetTypographicBounds(line, nil, nil, nil)
    }

    private static func hasColorGlyphs(_ line: CTLine) -> Bool {
        (CTLineGetGlyphRuns(line) as? [CTRun] ?? []).contains { run in
            let attributes = CTRunGetAttributes(run) as NSDictionary
            guard let font = attributes[kCTFontAttributeName] else { return false }
            return CTFontGetSymbolicTraits(font as! CTFont).contains(.traitColorGlyphs)
        }
    }
}
