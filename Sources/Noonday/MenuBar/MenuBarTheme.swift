import AppKit

enum MenuBarTheme: String, CaseIterable, Identifiable, Sendable {
    case refined, rounded, serif, swiss, stacked, tile, dial, mono, plain
    var id: String { rawValue }
    var name: String {
        switch self {
        case .refined: "Refined"
        case .rounded: "Rounded"
        case .serif: "Serif"
        case .swiss: "Swiss"
        case .stacked: "Stacked"
        case .tile: "Tile"
        case .dial: "Dial"
        case .mono: "Mono"
        case .plain: "Time only"
        }
    }
}

/// The text of one tick, formatted in the user's locale. Equal faces draw equal images, so unchanged ones are skipped.
struct ClockFace: Equatable {
    var weekday: String, day: String, month: String, dayMonth: String, numeric: String, time: String
    var hour: Int, minute: Int
    var next: String?
    /// "Tokyo 23:05", when a second time zone is on.
    var elsewhere: String?

    @MainActor private static var cache: [String: DateFormatter] = [:]
    @MainActor static func resetFormatters() { cache = [:] }

    @MainActor static func format(_ date: Date, _ template: String, locale: Locale = .autoupdatingCurrent, zone: TimeZone = .autoupdatingCurrent) -> String {
        let key = locale.identifier + template + zone.identifier
        let f = cache[key] ?? {
            let f = DateFormatter()
            f.locale = locale
            f.timeZone = zone
            f.setLocalizedDateFormatFromTemplate(template)
            cache[key] = f
            return f
        }()
        return f.string(from: date)
    }

    @MainActor init(date: Date, seconds: Bool, next: String? = nil, elsewhere: City? = nil, locale: Locale = .autoupdatingCurrent) {
        weekday = Self.format(date, "EEE", locale: locale)
        day = Self.format(date, "d", locale: locale).filter(\.isNumber)
        month = Self.format(date, "MMM", locale: locale)
        dayMonth = Self.format(date, "dMMM", locale: locale)
        numeric = Self.format(date, "ddMM", locale: locale)
        time = Self.format(date, seconds ? "jmmss" : "jmm", locale: locale)
        let parts = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: date)
        hour = parts.hour ?? 0
        minute = parts.minute ?? 0
        self.next = next
        self.elsewhere = elsewhere.map { "\($0.name) \(Self.format(date, "jmm", locale: locale, zone: $0.timeZone))" }
    }
}

/// Draws each theme as a template image. Only alpha matters, so macOS colours it for light, dark and tinted
/// menu bars, for the pressed state, and dims it on inactive displays.
@MainActor enum MenuBarRenderer {
    static let height: CGFloat = 22

    private struct Piece {
        var width: CGFloat
        var draw: (CGContext, CGFloat) -> Void
    }

    static func image(_ theme: MenuBarTheme, _ face: ClockFace) -> NSImage {
        var pieces: [Piece] = []
        if let next = face.next {
            pieces += [symbol("video.fill", size: 10), gap(4), text(next, .systemFont(ofSize: 13).tabular), gap(10)]
        }
        if let elsewhere = face.elsewhere { pieces += [text(elsewhere, .systemFont(ofSize: 13).tabular), gap(12)] }
        pieces += body(theme, face)
        let width = pieces.reduce(0) { $0 + $1.width }.rounded(.up)
        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            var x: CGFloat = 0
            for p in pieces { p.draw(ctx, x); x += p.width }
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func body(_ theme: MenuBarTheme, _ f: ClockFace) -> [Piece] {
        switch theme {
        case .refined:
            // Apple's slim weight, one size up. Heavier text of the same size looks shorter next to Apple's clock.
            return [text("\(f.weekday) \(f.dayMonth)", .systemFont(ofSize: 14).tabular), gap(8),
                    text(f.time, .systemFont(ofSize: 14, weight: .medium).tabular)]
        case .rounded, .serif:
            let design: NSFontDescriptor.SystemDesign = theme == .serif ? .serif : .rounded
            return [text("\(f.weekday) \(f.dayMonth)", .system(14, theme == .serif ? .regular : .medium, design).tabular), gap(8),
                    text(f.time, .system(14, .semibold, design).tabular)]
        case .dial:
            return [dial(f.hour, f.minute), gap(7), text("\(f.weekday) \(f.dayMonth)", .systemFont(ofSize: 14, weight: .medium).tabular)]
        case .plain:
            return [text(f.time, .systemFont(ofSize: 14, weight: .medium).tabular)]
        case .swiss:
            let regular = NSFont(name: "HelveticaNeue", size: 14) ?? .systemFont(ofSize: 14)
            let heavy = NSFont(name: "HelveticaNeue-Bold", size: 15.5) ?? .boldSystemFont(ofSize: 15.5)
            return [text(f.weekday, regular, like: heavy), gap(4), text(f.day, heavy), gap(7), rule(), gap(7), text(f.time, regular, like: heavy)]
        case .stacked:
            let top = line(f.time, .systemFont(ofSize: 12, weight: .bold).tabular)
            let bottom = line("\(f.weekday) \(f.dayMonth)", .systemFont(ofSize: 9.5, weight: .semibold).tabular)
            let w = max(width(top), width(bottom))
            return [Piece(width: w) { ctx, x in
                draw(top, ctx, x + w - width(top), 12)
                draw(bottom, ctx, x + w - width(bottom), 2)
            }]
        case .tile:
            return [tile(f.day), gap(6), text(f.time, .systemFont(ofSize: 14, weight: .medium).tabular)]
        case .mono:
            let date = line(f.numeric, .monospacedSystemFont(ofSize: 12, weight: .medium))
            let time = line(f.time, .monospacedSystemFont(ofSize: 12, weight: .bold))
            let w = width(date) + width(time) + 7 + 16
            return [Piece(width: w) { ctx, x in
                ctx.setFillColor(NSColor.black.withAlphaComponent(0.15).cgColor)
                ctx.addPath(CGPath(roundedRect: CGRect(x: x, y: 3, width: w, height: 18), cornerWidth: 9, cornerHeight: 9, transform: nil))
                ctx.fillPath()
                let y = baseline(.monospacedSystemFont(ofSize: 12, weight: .medium))
                draw(date, ctx, x + 8, y)
                draw(time, ctx, x + 8 + width(date) + 7, y)
            }]
        }
    }

    // MARK: Pieces

    /// Text is always at full strength: weight separates date from time, never grey, which loses against Apple's clock.
    private static func line(_ s: String, _ font: NSFont) -> CTLine {
        CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: NSColor.black]))
    }
    private static func width(_ l: CTLine) -> CGFloat { CGFloat(CTLineGetTypographicBounds(l, nil, nil, nil)) }
    private static func draw(_ l: CTLine, _ ctx: CGContext, _ x: CGFloat, _ y: CGFloat) {
        ctx.textPosition = CGPoint(x: x, y: y)
        CTLineDraw(l, ctx)
    }

    /// One point above centre, where Apple's own clock sits, and on a half point so the digits stay sharp on Retina.
    private static func baseline(_ font: NSFont) -> CGFloat { ((height - font.capHeight) + 2).rounded() / 2 }

    /// Text on the shared baseline. `like` shares another font's baseline, so mixed sizes sit on one line.
    private static func text(_ s: String, _ font: NSFont, like: NSFont? = nil) -> Piece {
        let l = line(s, font)
        let y = baseline(like ?? font)
        return Piece(width: width(l)) { ctx, x in draw(l, ctx, x, y) }
    }
    private static func gap(_ w: CGFloat) -> Piece { Piece(width: w) { _, _ in } }
    private static func rule() -> Piece {
        Piece(width: 1) { ctx, x in
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.5).cgColor)
            ctx.fill(CGRect(x: x, y: 6, width: 1, height: 12))
        }
    }
    private static func symbol(_ name: String, size: CGFloat) -> Piece {
        let config = NSImage.SymbolConfiguration(pointSize: size, weight: .medium)
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) else { return gap(0) }
        return Piece(width: image.size.width) { _, x in
            image.draw(in: CGRect(x: x, y: ((height - image.size.height) / 2).rounded() + 1, width: image.size.width, height: image.size.height))
        }
    }

    /// A small analog clock with real hands.
    private static func dial(_ hour: Int, _ minute: Int) -> Piece {
        Piece(width: 17) { ctx, x in
            let c = CGPoint(x: x + 8.5, y: 12)
            ctx.setStrokeColor(NSColor.black.cgColor)
            ctx.setLineCap(.round)
            ctx.setLineWidth(1.5)
            ctx.strokeEllipse(in: CGRect(x: c.x - 7.75, y: c.y - 7.75, width: 15.5, height: 15.5))
            func hand(_ turn: Double, _ length: CGFloat) {
                ctx.move(to: c)
                ctx.addLine(to: CGPoint(x: c.x + length * sin(turn * 2 * .pi), y: c.y + length * cos(turn * 2 * .pi)))
                ctx.strokePath()
            }
            ctx.setLineWidth(1.3)
            hand(Double(minute) / 60, 5.7)
            ctx.setLineWidth(2)
            hand((Double(hour % 12) + Double(minute) / 60) / 12, 3.3)
        }
    }

    /// A calendar leaf with the day cut out, so the menu bar shows through the digits.
    private static func tile(_ day: String) -> Piece {
        let l = line(day, .systemFont(ofSize: 11.5, weight: .bold).tabular)
        return Piece(width: 19) { ctx, x in
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.addPath(CGPath(roundedRect: CGRect(x: x, y: 3.5, width: 19, height: 17), cornerWidth: 4.5, cornerHeight: 4.5, transform: nil))
            ctx.fillPath()
            ctx.setBlendMode(.destinationOut)
            ctx.fill(CGRect(x: x, y: 16.5, width: 19, height: 1))
            draw(l, ctx, x + (19 - width(l)) / 2, 6)
            ctx.endTransparencyLayer()
        }
    }
}

extension NSFont {
    static func system(_ size: CGFloat, _ weight: Weight, _ design: NSFontDescriptor.SystemDesign) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        return base.fontDescriptor.withDesign(design).flatMap { NSFont(descriptor: $0, size: size) } ?? base
    }

    /// Digits of equal width, so a ticking minute never moves its neighbours.
    var tabular: NSFont {
        let d = fontDescriptor.addingAttributes([.featureSettings: [[NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType,
                                                                    .selectorIdentifier: kMonospacedNumbersSelector]]])
        return NSFont(descriptor: d, size: pointSize) ?? self
    }
}
