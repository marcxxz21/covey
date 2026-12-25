import AppKit

/// The days Covey dresses up its menu bar icon and its bird for. Worked out on this Mac, nothing is looked up.
enum Holiday: String, CaseIterable {
    case newYear, chineseNewYear, valentines, holyWeek, pride, upGraduation, halloween, christmas

    /// For trying it out: `open Covey.app --args --pretend-holiday=halloween`.
    static let pretend = CommandLine.arguments.first { $0.hasPrefix("--pretend-holiday=") }
        .flatMap { Holiday(rawValue: String($0.dropFirst("--pretend-holiday=".count))) }

    static var today: Holiday? {
        guard Setting.holidayLooks.isOn else { return nil }
        return pretend ?? on(Date())
    }

    /// What the bird says: one thing on the day itself, something lighter around it. Short, as it has to fit in its label.
    func greeting(on date: Date = Date()) -> String {
        let calendar = Calendar.gregorian, month = calendar.component(.month, from: date), isTheDay = isTheDay(date)
        return switch self {
        case .newYear: isTheDay || month == 1 ? "Happy New Year!" : "Almost \(season(on: date))!"
        case .chineseNewYear: isTheDay || Self.isChineseNewYear(date, calendar, daysAhead: -1...0) ? "Kung Hei Fat Choi!" : "Lucky days ahead!"
        case .valentines: isTheDay ? "Happy Valentine’s!" : "Happy love month!"
        case .holyWeek: isTheDay ? "Happy Easter!" : "Blessed Holy Week"
        case .pride: "Happy Pride!"
        case .upGraduation: "Congrats, grads!"
        case .halloween: isTheDay ? "Happy Halloween!" : month == 11 ? "Hello!" : "Spooky season!"   // in November people visit their dead
        case .christmas: isTheDay ? "Merry Christmas!" : "It’s Christmas time!"
        }
    }

    /// The day it is all about. For Holy Week that is Easter.
    func isTheDay(_ date: Date = Date()) -> Bool {
        if Self.pretend != nil { return true }
        let calendar = Calendar.gregorian, day = calendar.dateComponents([.year, .month, .day], from: date)
        switch self {
        case .newYear: return (day.month, day.day) == (1, 1)
        case .chineseNewYear: return Self.isChineseNewYear(date, calendar, daysAhead: 0...0)
        case .valentines: return (day.month, day.day) == (2, 14)
        case .holyWeek: return day.year.map(Self.easter).map { ($0.month, $0.day) == (day.month, day.day) } ?? false
        case .pride, .upGraduation: return false
        case .halloween: return (day.month, day.day) == (10, 31)
        case .christmas: return (day.month, day.day) == (12, 25)
        }
    }

    /// Which bird comes out. Easter Sunday has its own.
    func outfit(on date: Date = Date()) -> String { self == .holyWeek && isTheDay(date) ? "easter" : rawValue }

    /// The days before Easter are no time for dancing.
    func isQuiet(on date: Date = Date()) -> Bool { self == .holyWeek && !isTheDay(date) }

    /// The year this holiday belongs to. The New Year look starts in December, but is one holiday.
    func season(on date: Date) -> Int {
        let calendar = Calendar.gregorian, year = calendar.component(.year, from: date)
        return self == .newYear && calendar.component(.month, from: date) == 12 ? year + 1 : year
    }

    static func on(_ date: Date, timeZone: TimeZone = .current) -> Holiday? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let today = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = today.year, let month = today.month, let day = today.day else { return nil }
        guard (year, month, day) >= (2027, 1, 7) else { return nil }   // the first season starts after New Year 2027

        if (month, day) == (2, 14) { return .valentines }   // even in the middle of Chinese New Year
        if month <= 2, isChineseNewYear(date, calendar) { return .chineseNewYear }
        switch (month, day) {
        case (1, 1...6): return .newYear   // to Epiphany
        case (2, 8...20): return .valentines
        case (6, _): return .pride
        case (7, _) where year == 2027, (8, ...15) where year == 2027: return .upGraduation
        case (10, 15...), (11, ...15): return .halloween
        case (12, _): return day <= lastDayOfChristmas(year, calendar) ? .christmas : .newYear
        default: break
        }
        let easter = easter(year)
        if let sunday = calendar.date(from: DateComponents(year: year, month: easter.month, day: easter.day)),
           let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: sunday).day,
           (0...7).contains(days) { return .holyWeek }   // Palm Sunday to Easter
        return nil
    }

    /// The Sunday of Christmas week, but never New Year's Eve.
    private static func lastDayOfChristmas(_ year: Int, _ calendar: Calendar) -> Int {
        guard let christmas = calendar.date(from: DateComponents(year: year, month: 12, day: 25)) else { return 25 }
        return min(25 + (8 - calendar.component(.weekday, from: christmas)) % 7, 30)
    }

    /// By itself: from 12 days before until the day after.
    private static func isChineseNewYear(_ date: Date, _ calendar: Calendar, daysAhead: ClosedRange<Int> = -1...12) -> Bool {
        var chinese = Calendar(identifier: .chinese)
        chinese.timeZone = calendar.timeZone
        return daysAhead.contains { offset in
            guard let other = calendar.date(byAdding: .day, value: offset, to: date) else { return false }
            let day = chinese.dateComponents([.month, .day], from: other)
            return day.month == 1 && day.day == 1
        }
    }

    /// The usual Gregorian formula (Meeus, Jones and Butcher).
    private static func easter(_ year: Int) -> (month: Int, day: Int) {
        let a = year % 19, b = year / 100, c = year % 100
        let h = (19 * a + b - b / 4 - (b - (b + 8) / 25 + 1) / 3 + 15) % 30
        let l = (32 + 2 * (b % 4) + 2 * (c / 4) - h - c % 4) % 7
        let n = h + l - 7 * ((a + 11 * h + 22 * l) / 451) + 114
        return (n / 31, n % 31 + 1)
    }
}

private extension Calendar {
    /// Not `.current`, which may count its years differently.
    static let gregorian = Calendar(identifier: .gregorian)
}

/// The app icon's bird-shaped sound wave, simplified to four bars and a beak, with something on for the holidays.
enum MenuBarIcon {
    static func image(for holiday: Holiday?) -> NSImage {
        let isInColor = holiday == .pride || holiday == .upGraduation
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            (isInColor ? NSColor.labelColor : .black).set()
            draw(holiday)
            return true
        }
        if isInColor {
            image.cacheMode = .never   // it has to follow light and dark by itself
        } else {
            image.isTemplate = true
        }
        image.accessibilityDescription = "Covey"
        return image
    }

    private static func draw(_ holiday: Holiday?) {
        let low = 2.4   // how far the bird moves down to make room above it
        switch holiday {
        case nil:
            body(); head()
        case .newYear:
            body(low); head(low)
            for (x, y, size) in [(1.7, 9.6, 1.6), (5.2, 10.2, 1.6), (3.5, 12.3, 1.5), (8.7, 11.6, 1.6), (6.9, 14.0, 1.5), (9.2, 16.2, 1.4)] {
                oval(x, y, size, size).fill()
            }
        case .chineseNewYear:
            head(); lantern()
        case .valentines:
            body(low); head(low); heart()
        case .holyWeek:
            head(low); candles()
        case .pride:
            prideBird()
        case .upGraduation:
            upBird()
        case .halloween:
            body(low); head(low)
            tilted(x: 11.8, y: 13.1, degrees: -5) {
                bar(-0.7, 0, 6.6, 1.2, 0.6).fill()
                fillSoft(polygon([(-2.0, 1.5), (1.8, 1.5), (0.4, 3.5), (-1.4, 4.5), (-0.9, 3.4)]), 0.35)
            }
        case .christmas:
            body(low); head(low)
            tilted(x: 11.9, y: 13.6, degrees: 5) {
                bar(0, 0, 5.6, 1.6, 0.8).fill()
                let hat = NSBezierPath()
                hat.move(to: NSPoint(x: 2.3, y: 1.35))
                hat.curve(to: NSPoint(x: -4.2, y: 2.2), controlPoint1: NSPoint(x: 1.7, y: 5.2), controlPoint2: NSPoint(x: -3.2, y: 5.4))
                hat.curve(to: NSPoint(x: -2.3, y: 1.35), controlPoint1: NSPoint(x: -3.4, y: 2.9), controlPoint2: NSPoint(x: -2.6, y: 2.4))
                hat.close()
                hat.fill()
                oval(-4.6, 1.3, 1.9, 1.9).fill()
            }
        }
    }

    private static func body(_ low: Double = 0) {
        for (x, bottom, top) in [(1.7, 7.0, 10.0), (5.2, 4.0, 10.5), (8.7, 2.5, 12.0)] {
            bar(x, (bottom + top) / 2 - low, 2.4, top - bottom, 1.2).fill()
        }
    }

    private static func head(_ low: Double = 0) {
        bar(12.2, 10 - low, 2.4, 11, 1.2).fill()
        polygon([(14.3, 14.8 - low), (17.3, 13.1 - low), (14.3, 12.2 - low)]).fill()
    }

    /// The body as one lantern; its ribs are cut out in a layer of their own.
    private static func lantern() {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        line([(5, 17.6), (5, 14)], 0.8)
        bar(5, 13.2, 4.6, 1.3, 0.4).fill()
        oval(5, 8.4, 9.6, 7.6).fill()
        bar(5, 3.6, 4.6, 1.3, 0.4).fill()
        line([(5, 3), (5, 0.8)], 1)
        context.setBlendMode(.clear)
        for side in [-1.0, 1.0] {
            let rib = NSBezierPath()
            rib.move(to: NSPoint(x: 5 + side * 1.1, y: 12.6))
            rib.curve(to: NSPoint(x: 5 + side * 1.1, y: 4.2),
                      controlPoint1: NSPoint(x: 5 + side * 2.2, y: 10), controlPoint2: NSPoint(x: 5 + side * 2.2, y: 6.8))
            rib.lineWidth = 0.8
            rib.stroke()
        }
        context.setBlendMode(.normal)
        context.endTransparencyLayer()
    }

    private static func heart() {
        let x = 12.2, y = 14.1, heart = NSBezierPath()
        heart.move(to: NSPoint(x: x, y: y))
        heart.curve(to: NSPoint(x: x, y: y + 2.8), controlPoint1: NSPoint(x: x - 3.6, y: y + 2.3), controlPoint2: NSPoint(x: x - 1.7, y: y + 4.9))
        heart.curve(to: NSPoint(x: x, y: y), controlPoint1: NSPoint(x: x + 1.7, y: y + 4.9), controlPoint2: NSPoint(x: x + 3.6, y: y + 2.3))
        fillSoft(heart, 0.5)
    }

    private static func candles() {
        for (x, bottom, top) in [(1.7, 4.6, 7.6), (5.2, 1.6, 8.1), (8.7, 0.1, 9.6)] {
            bar(x, (bottom + top) / 2, 2.4, top - bottom, 0.4).fill()
            let y = top + 1.1, flame = NSBezierPath()
            flame.move(to: NSPoint(x: x, y: y + 3.4))
            flame.curve(to: NSPoint(x: x, y: y), controlPoint1: NSPoint(x: x + 1.7, y: y + 1.4), controlPoint2: NSPoint(x: x + 1.3, y: y))
            flame.curve(to: NSPoint(x: x, y: y + 3.4), controlPoint1: NSPoint(x: x - 1.3, y: y), controlPoint2: NSPoint(x: x - 1.7, y: y + 1.4))
            flame.fill()
        }
    }

    private static var isDark: Bool { NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }

    private static func color(_ hex: Int) -> NSColor {
        NSColor(srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: 1)
    }

    /// All six bars of the app icon, one for each colour of the flag.
    private static func prideBird() {
        let flag = isDark ? [0xFF453A, 0xFF9F0A, 0xFFD60A, 0x30D158, 0x4A90FF, 0xC26BF0] : [0xE0201B, 0xF57C00, 0xE8B400, 0x0A8F3A, 0x1F5BFF, 0x8A25B5]
        let bars = [(6.4, 9.4), (3.9, 9.4), (2.0, 10.0), (1.0, 11.0), (1.1, 12.6), (3.1, 16.4)]
        for (index, (bottom, top)) in bars.enumerated() {
            color(flag[index]).set()
            bar(1 + 2.6 * Double(index), (bottom + top) / 2, 2, top - bottom, 1).fill()
        }
        polygon([(15.4, 15.4), (17.9, 13.8), (15.4, 12.7)]).fill()
    }

    /// The bird as the letters UP, for the University of the Philippines: the body is the U, wearing
    /// the graduates' sash, and the neck and head are the P.
    private static func upBird() {
        bar(0.95, 7.6, 1.9, 3, 0.95).fill()
        let u = NSBezierPath()
        u.move(to: NSPoint(x: 3.9, y: 9.4))
        u.line(to: NSPoint(x: 3.9, y: 5.4))
        u.appendArc(withCenter: NSPoint(x: 5.85, y: 5.4), radius: 1.95, startAngle: 180, endAngle: 360)
        u.line(to: NSPoint(x: 7.8, y: 11.2))
        let p = open([(10.9, 3.6), (10.9, 15.2), (12.4, 15.2)])
        p.appendArc(withCenter: NSPoint(x: 12.4, y: 12.95), radius: 2.25, startAngle: 90, endAngle: -90, clockwise: true)
        p.line(to: NSPoint(x: 10.9, y: 10.7))
        for letter in [u, p] {
            letter.lineWidth = 2
            letter.lineCapStyle = .round
            letter.lineJoinStyle = .round
            letter.stroke()
        }
        polygon([(16.1, 14.5), (18, 12.9), (16.1, 11.6)]).fill()

        let maroon = isDark ? NSColor(srgbRed: 0.87, green: 0.16, blue: 0.36, alpha: 1) : NSColor(srgbRed: 0.66, green: 0.07, blue: 0.24, alpha: 1)
        let gold = isDark ? NSColor(srgbRed: 1, green: 0.72, blue: 0.22, alpha: 1) : NSColor(srgbRed: 0.93, green: 0.55, blue: 0.08, alpha: 1)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(cgPath: u.cgPath.copy(strokingWithWidth: 2, lineCap: .round, lineJoin: .round, miterLimit: 1)).addClip()
        for (color, from, to) in [(gold, -2.2, 2.2), (maroon, -1.4, 1.4)] {
            color.set()
            polygon([(1, 0.6 + from), (10, 9.6 + from), (10, 9.6 + to), (1, 0.6 + to)]).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    // MARK: Shapes, placed by their centre

    private static func bar(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ radius: Double) -> NSBezierPath {
        NSBezierPath(roundedRect: NSRect(x: x - width / 2, y: y - height / 2, width: width, height: height), xRadius: radius, yRadius: radius)
    }

    private static func oval(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> NSBezierPath {
        NSBezierPath(ovalIn: NSRect(x: x - width / 2, y: y - height / 2, width: width, height: height))
    }

    private static func polygon(_ points: [(Double, Double)]) -> NSBezierPath {
        let path = open(points)
        path.close()
        return path
    }

    private static func open(_ points: [(Double, Double)]) -> NSBezierPath {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: points[0].0, y: points[0].1))
        points.dropFirst().forEach { path.line(to: NSPoint(x: $0.0, y: $0.1)) }
        return path
    }

    private static func line(_ points: [(Double, Double)], _ width: Double) {
        let path = open(points)
        path.lineWidth = width
        path.lineCapStyle = .round
        path.stroke()
    }

    /// Filled, with the corners rounded off by a thin outline.
    private static func fillSoft(_ path: NSBezierPath, _ width: Double) {
        path.lineWidth = width
        path.lineJoinStyle = .round
        path.stroke()
        path.fill()
    }

    private static func tilted(x: Double, y: Double, degrees: Double, _ draw: () -> Void) {
        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: x, yBy: y)
        transform.rotate(byDegrees: degrees)
        transform.concat()
        draw()
        NSGraphicsContext.restoreGraphicsState()
    }
}
