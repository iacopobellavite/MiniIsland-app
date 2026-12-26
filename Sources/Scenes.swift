// The drawn themes of the desktop cards. Each one = a land under the weather, a land under the to-dos where five "guests"
// arrive as tasks get done, and its own glass and accent colours. Everything is drawn in code, no image files.
import AppKit
import SwiftUI

enum Landscape: String, CaseIterable, Identifiable {
    case steppe, alps, sea, lyon, gold
    var id: Self { self }
    var label: String { rawValue.capitalized }
    var tint: Color { Color(hex: [.steppe: 0x174A45, .alps: 0x223F63, .sea: 0x0F4560, .lyon: 0x4B3048, .gold: 0x141516][self]!) }   // over the blur, dark enough for the text
    var accent: Color { Color(hex: [.steppe: 0xF0B48A, .alps: 0xF6B7A0, .sea: 0xF7C79A, .lyon: 0xF5CB7C, .gold: 0xE8C57C][self]!) }
    var glass: Double { self == .gold ? 0.7 : 0.52 }   // theme colour over the blur, keeps the text readable
    /// Dates and big numbers. Gold has its own letters.
    func display(_ size: CGFloat, _ w: Font.Weight) -> Font { self == .gold ? .custom("Futura-Medium", size: size) : .system(size: size, weight: w) }

    enum Every: String, CaseIterable, Identifiable {
        case never, hour, day
        var id: Self { self }
        var label: String { switch self { case .never: "Never"; case .hour: "Every hour"; case .day: "Every day" } }
    }
    /// Which one is on at `now`.
    static func on(_ now: Date, every: Every, picked: Landscape, _ cal: Calendar = .current) -> Landscape {
        let start = cal.date(from: DateComponents(year: 2026, month: 12, day: 23))!, all = allCases
        let n: Int
        switch every {
        case .never: return picked
        case .day: n = cal.dateComponents([.day], from: start, to: cal.startOfDay(for: now)).day ?? 0
        case .hour: n = Int((now.timeIntervalSince(start) / 3600).rounded(.down))
        }
        return all[((n % all.count) + all.count) % all.count]
    }
}

@MainActor final class Scenery: ObservableObject {
    static let shared = Scenery()
    @Published private(set) var now: Landscape = .steppe
    private init() {
        update()
        let t = Timer(timeInterval: 30, repeats: true) { _ in MainActor.assumeIsolated { self.update() } }
        t.tolerance = 10
        RunLoop.main.add(t, forMode: .common)
    }
    /// How each card looks, remembered theme by theme.
    func weather(_ l: Landscape) -> WeatherStyle { UserDefaults.standard.string(forKey: "weatherStyle.\(l)").flatMap(WeatherStyle.init) ?? .now }
    func todo(_ l: Landscape) -> TodoStyle { UserDefaults.standard.string(forKey: "todoStyle.\(l)").flatMap(TodoStyle.init) ?? .list }
    func set(_ s: WeatherStyle, all: Bool = false) { keep(s.rawValue, "weatherStyle", all) }
    func set(_ s: TodoStyle, all: Bool = false) { keep(s.rawValue, "todoStyle", all) }
    private func keep(_ s: String, _ key: String, _ all: Bool) {
        objectWillChange.send()
        for l in all ? Landscape.allCases : [now] { UserDefaults.standard.set(s, forKey: "\(key).\(l)") }
    }
    func update() {
        let d = UserDefaults.standard
        let next = Landscape.on(Date(), every: d.string(forKey: "sceneEvery").flatMap(Landscape.Every.init) ?? .day, picked: d.string(forKey: "scene").flatMap(Landscape.init) ?? .steppe)
        if next != now { now = next }
    }
}

// MARK: - Things in the landscapes. (x, y) = where they stand, s = size.

extension GraphicsContext {
    func at(_ x: CGFloat, _ y: CGFloat, _ s: CGFloat, flip: Bool = false) -> GraphicsContext {
        var c = self; c.translateBy(x: x, y: y); c.scaleBy(x: flip ? -s : s, y: s); return c
    }
    func fill(_ d: String, _ hex: UInt32, _ o: Double = 1) { fill(svg(d), with: .color(Color(hex: hex).opacity(o))) }
    func line(_ d: String, _ hex: UInt32, _ w: CGFloat, _ o: Double = 1) {
        stroke(svg(d), with: .color(Color(hex: hex).opacity(o)), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
    }
    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ hex: UInt32, _ o: Double = 1) { fill(Path(CGRect(x: x, y: y, width: w, height: h)), with: .color(Color(hex: hex).opacity(o))) }
    func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ hex: UInt32) { fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(Color(hex: hex))) }
}

enum Draw {
    static func ger(_ g: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat) {
        let c = g.at(x, y, s)
        c.fill("M0 0V-13H40V0Z", 0xF3ECDD); c.fill("M-2 -13Q7 -23 20 -25Q33 -23 42 -13Z", 0xDCD2BD); c.fill("M0 -11H40V-8.5H0ZM16 -10H24V0H16Z", 0xB9633D)
    }
    static func pine(_ g: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat) {
        let c = g.at(x, y, s)
        c.box(-1.2, -4, 2.4, 4, 0x5A4030); c.fill("M0 -26L6 -15H-6ZM0 -19L8 -8H-8ZM0 -13L9.5 -3H-9.5Z", 0x34574D)
    }
    static func chalet(_ g: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat) {
        let c = g.at(x, y, s)
        c.fill("M2 0V-12L16 -21L30 -12V0Z", 0x8F5737); c.box(2, -6, 28, 6, 0xE9DFCF)
        c.fill("M-3 -9L16 -23L35 -9L33 -6.500L16 -18.500L-1 -6.500Z", 0xF6F8F7); c.box(13, -7, 6, 7, 0x6B3B25); c.box(6, -12, 4, 4, 0xFFDF9E); c.box(22, -12, 4, 4, 0xFFDF9E)
    }
    static func skier(_ g: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat, _ jacket: UInt32, flip: Bool = false) {
        let c = g.at(x, y, s, flip: flip)
        c.line("M-6 -4C-22 -12 -14 -20 -30 -26", 0x9FB4C4, 1.1, 0.8)   // the track behind
        c.line("M-12 -2.500L13 3.500", 0x2B3A4A, 1.6)
        c.line("M0 0L4 -6L-2 -10", 0x2F3F52, 3.4); c.line("M-2 -10.500L4 -17.500", jacket, 4.6); c.line("M4 -17L9.500 -12.500", jacket, 2.4); c.line("M9.500 -12.500L3 -1", 0x2B3A4A, 0.9)
        c.dot(7, -21.5, 3, 0xF1D2B6); c.line("M4.400 -23.200Q7 -26 9.600 -23.200", jacket, 1.8)
    }
    static func lighthouse(_ g: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat) {
        let c = g.at(x, y, s)
        c.fill("M-6 0L-4 -32H4L6 0Z", 0xF6F1E6); c.fill("M-5.500 -8L-5 -15H5L5.500 -8ZM-4.600 -22L-4.200 -28H4.200L4.600 -22Z", 0xC8533F)
        c.box(-5.5, -34, 11, 2, 0x2F4A57); c.box(-3, -40, 6, 6, 0xFFDF9E); c.fill("M-4.500 -40L0 -45L4.500 -40Z", 0xC8533F)
    }
    static func boat(_ g: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat, _ sail: UInt32, flip: Bool = false) {
        let c = g.at(x, y, s, flip: flip)
        c.line("M-17 6.500H-6M4 8H18", 0xBFE0E0, 1, 0.7)
        c.line("M0 0V-31", 0x4A3A30, 1.2); c.fill("M1.200 -3V-30Q13 -16 15 -3Z", sail); c.fill("M-1.200 -3V-26Q-9 -13 -11 -3Z", 0xF8F3E8); c.fill("M-15 0H16Q13 6.500 9 6.500H-9Q-13 6 -15 0Z", 0x2E4656)
    }
    static func basilica(_ g: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat) {   // Fourvière and its little iron tower
        let c = g.at(x, y, s)
        c.fill("M8 0V-16H36V0Z", 0xEDE3CF); c.fill("M12 -16L22 -23L32 -16Z", 0xDCCFB6); c.box(18, -9, 8, 9, 0xA98F78)
        for t in [2, 11, 27, 36] as [CGFloat] { let h: CGFloat = t == 2 || t == 36 ? 25 : 21; c.box(t, -h, 6, h, 0xF6EEDD); c.box(t - 1, -h - 2, 8, 2.5, 0xDCCFB6); c.box(t + 2, -h + 5, 2, 5, 0xA98F78) }
        c.line("M54 0L58 -30L62 0M55.500 -10H60.500M56.500 -19H59.500", 0x55606B, 1.1)
    }
    static func car(_ g: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat) {   // the funicular up to Fourvière
        let c = g.at(x, y, s)
        c.fill("M-15 -3V-17Q-15 -20 -12 -20H12Q15 -20 15 -17V-3Z", 0xC8533F); c.box(-15, -9, 30, 2, 0xF3E3C2)
        for wx in [-12, -3.5, 5] as [CGFloat] { c.box(wx, -17, 7, 6.5, 0xFFE3A1) }
        c.dot(-8, -2, 2.2, 0x2B2430); c.dot(8, -2, 2.2, 0x2B2430)
    }
    // Gold: lines and facets
    static let gold: UInt32 = 0xE8C57C
    static func peak(_ g: GraphicsContext, _ x: CGFloat, _ top: CGFloat, _ l: CGFloat, _ r: CGFloat, _ base: CGFloat, _ light: UInt32, _ dark: UInt32) {
        g.fill("M\(x) \(top)L\(l) \(base)H\(x)Z", light); g.fill("M\(x) \(top)L\(r) \(base)H\(x)Z", dark); g.line("M\(l) \(base)L\(x) \(top)L\(r) \(base)", gold, 1, 0.75)
    }
    static func rays(_ g: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ n: Int, _ long: CGFloat, _ short: CGFloat, _ o: Double) {
        for i in 0...n {
            let a = Double.pi * Double(i) / Double(n), e = i % 2 == 0 ? long : short
            var p = Path(); p.move(to: CGPoint(x: x + r * cos(a), y: y - r * sin(a))); p.addLine(to: CGPoint(x: x + e * cos(a), y: y - e * sin(a)))
            g.stroke(p, with: .color(Color(hex: gold).opacity(o)), lineWidth: 1)
        }
    }
    /// Gold's sun behind the peaks; an outline when clouds hide it, a crescent at night.
    static func sunrise(_ g: GraphicsContext, day: Bool, hidden: Bool) {
        let disc = Path(ellipseIn: CGRect(x: 56, y: 62, width: 84, height: 84)), c = Color(hex: gold)
        if hidden { g.fill(disc, with: .color(c.opacity(0.22))) }
        else if day { rays(g, 98, 104, 50, 12, 92, 76, 0.55); g.fill(disc, with: .color(c)) }
        else { g.fill(disc.subtracting(Path(ellipseIn: CGRect(x: 78, y: 50, width: 80, height: 80))), with: .color(c)) }
        g.stroke(Path(ellipseIn: CGRect(x: 51.5, y: 57.5, width: 93, height: 93)), with: .color(c), lineWidth: 1)
    }
    /// One fifth of the sunburst under the to-dos.
    static func fan(_ g: GraphicsContext, _ i: Int, lit: Bool) {
        let c = CGPoint(x: 172, y: 322), step = Double.pi / 5, a = .pi + Double(i) * step + 0.035, b = .pi + Double(i + 1) * step - 0.035
        for (r, e, o) in [(42, 60, 1), (64, 84, 0.72), (88, 106, 0.46)] as [(CGFloat, CGFloat, Double)] {
            var p = Path()
            p.addArc(center: c, radius: r, startAngle: .radians(a), endAngle: .radians(b), clockwise: false)
            p.addArc(center: c, radius: e, startAngle: .radians(b), endAngle: .radians(a), clockwise: true); p.closeSubpath()
            if lit { g.fill(p, with: .color(Color(hex: gold).opacity(o))) } else { g.stroke(p, with: .color(Color(hex: gold).opacity(0.38)), lineWidth: 1) }
        }
    }
    static let walls: [(CGFloat, UInt32)] = [(50, 0xD9825F), (58, 0xEBC98D), (46, 0xC96F5A), (55, 0xE8AE7E), (60, 0xD8956B), (48, 0xEFD7A6), (56, 0xCB7A62), (51, 0xE3B27C)]
    /// Façade i of the row on the river, 43 wide.
    static func house(_ g: GraphicsContext, _ i: Int, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat, snow: Bool = false) {
        let (h, wall) = walls[i % walls.count], c = g.at(x, y, s)
        c.box(0, -h, 43.4, h, wall)
        var roof = c; roof.translateBy(x: 0, y: -h); roof.fill("M-1 0.500H44.400L41 -6.500H3Z", snow ? 0xEEF1EF : 0x9E4F39)
        c.box(0, -9, 43.4, 9, 0x5B3F3F, 0.35)
        windows(c, h, 0x4B4A5E, 0.75)
    }
    static func windows(_ c: GraphicsContext, _ h: CGFloat, _ hex: UInt32, _ o: Double) {
        var y = -h + 6
        while y < -16 { for x in [6, 18.5, 31] as [CGFloat] { c.box(x, y, 6.4, 8.5, hex, o) }; y += 13.5 }
    }
    /// The same façade with the lights on, and their reflection in the river.
    static func lights(_ g: GraphicsContext, _ i: Int, _ x: CGFloat, _ y: CGFloat) {
        let c = g.at(x, y, 1)
        windows(c, walls[i].0, 0xFFE3A1, 1); c.box(6, -7, 31, 6, 0xFFD98A, 0.9)
        for (rx, w) in [(8, 9), (22, 13), (14, 8)] as [(CGFloat, CGFloat)] { let ry: CGFloat = rx == 8 ? 8 : rx == 22 ? 13 : 19; c.line("M\(rx) \(ry)H\(rx + w)", 0xFFDF9E, 1.6, 0.8) }
    }
}

// MARK: - Landscapes

extension Landscape {
    /// 344 × 164. The sky above y ≈ 60 is left to the weather. Only the picture style shows the right half.
    func weatherLand(_ g: GraphicsContext, snow: Bool) {
        switch self {
        case .steppe:
            g.fill("M0 92C30 80 52 74 84 82C104 87 118 66 140 58C160 66 178 86 210 84C250 80 290 88 344 84V164H0Z", 0x739896)
            g.fill("M0 108C40 94 80 100 120 98C170 94 220 104 344 98V164H0Z", 0x5F7F78)
            g.fill("M0 124C60 116 130 122 200 118C260 116 300 120 344 118V164H0Z", snow ? 0xDDE3DC : 0x8D8B4B)
            g.fill("M0 144C60 138 140 146 344 138V164H0Z", snow ? 0xC6D0CB : 0x6D6A37)
            Draw.ger(g, 18, 126, 0.72)
            g.fill(Horse.path(Horse.left, x: 92, y: 146, w: 46), with: .color(Color(hex: 0x6B3420)))
            g.fill(Horse.path(Horse.left, x: 226, y: 131, w: 26, flip: true), with: .color(Color(hex: 0x54301F))); Draw.ger(g, 292, 124, 0.5)
        case .alps:
            g.fill("M-10 164L28 84L46 104L78 66L104 98L128 78L160 118L200 96L260 130L344 110V164Z", 0x6F8AA8)
            g.fill("M28 84L20 101L27 96L33 99L37 94ZM78 66L64.500 82L72 79L78 86L85 79L90 81ZM128 78L115.500 88.500L122 88L128 94L133 88L138 90.500Z", 0xF6F8F8)
            g.fill("M0 120C50 106 110 118 160 112C220 106 300 116 344 112V164H0Z", 0x4C6E62)
            g.fill("M0 134C60 124 140 136 344 126V164H0Z", 0xEAF0F0); g.fill("M0 151C60 145 150 153 344 145V164H0Z", 0xD2DEE4)
            for (x, y, s) in [(70, 133, 0.9), (82, 135, 1.1), (150, 133, 1.0), (262, 131, 0.8), (276, 132, 1.1), (318, 130, 0.9)] as [(CGFloat, CGFloat, CGFloat)] { Draw.pine(g, x, y, s) }
            Draw.chalet(g, 18, 138, 0.95); Draw.skier(g, 118, 148, 0.9, 0xD9573F); Draw.skier(g, 226, 150, 0.7, 0x2F7E9B, flip: true)
        case .sea:
            g.fill("M60 101C84 84 112 76 138 84C160 90 178 98 210 101Z", 0x6C9490)
            g.box(0, 100, 344, 64, 0x4C94A3); g.fill("M0 118C50 113 110 122 170 117C230 113 290 120 344 116V164H0Z", 0x3C8193); g.fill("M0 138C60 133 120 142 344 135V164H0Z", 0x2F7086)
            g.fill("M0 128C18 118 40 126 54 140C64 150 84 158 104 164H0Z", snow ? 0xE9EEEC : 0xDCC592); g.fill("M0 146C20 142 38 152 52 164H0Z", snow ? 0xD5DEDD : 0xC3A975)
            Draw.lighthouse(g, 26, 130, 0.95); Draw.boat(g, 116, 130, 0.9, 0xE9785A); Draw.boat(g, 236, 121, 0.5, 0xF3C06B, flip: true); Draw.boat(g, 292, 138, 0.75, 0xF6EBD6)
        case .lyon:
            g.fill("M0 112C30 92 70 84 110 90C150 96 190 104 344 100V164H0Z", snow ? 0xC9D3CE : 0x64806D)
            Draw.basilica(g, 66, 91, 0.86)
            g.box(0, 146, 344, 18, 0x6E9C9F)
            for i in 0..<14 { Draw.house(g, i, CGFloat(i) * 26 - 4, 146, 0.6, snow: snow) }
            g.line("M0 146.500H344", 0xCDBFA6, 2); g.line("M14 153H40M70 157H108M128 152H150M196 156H240M280 153H316", 0xB5D3D2, 1.3, 0.8)
        case .gold:
            let a: [UInt32] = snow ? [0x8FA09C, 0x5E7272] : [0x3F5653, 0x25373A]
            Draw.peak(g, 262, 92, 200, 330, 164, a[0], a[1]); Draw.peak(g, 150, 72, 80, 226, 164, a[0], a[1]); Draw.peak(g, 46, 82, -14, 110, 164, 0x4A625D, 0x2A3E3F)
            Draw.peak(g, 98, 96, 34, 168, 164, 0x5B746B, 0x30474A); Draw.peak(g, 214, 116, 164, 270, 164, 0x4A625D, 0x2A3E3F); Draw.peak(g, 312, 108, 256, 372, 164, 0x5B746B, 0x30474A)
        }
    }

    /// 344 × 344, below y ≈ 212; the tasks are above.
    func todoLand(_ g: GraphicsContext) {
        switch self {
        case .steppe:
            g.fill("M0 246C40 232 74 234 112 240C150 246 170 240 206 236C228 233 238 220 258 214C280 222 296 236 344 232V344H0Z", 0x6F928D, 0.75)
            g.fill("M0 256C60 246 130 252 200 248C260 245 300 250 344 246V344H0Z", 0x4F6F69)
            g.fill("M0 264C80 258 200 264 344 258V344H0Z", 0x96934F); g.fill("M0 288C90 278 210 290 344 280V344H0Z", 0x7F7B40)
            let bank = "M0 324C70 316 120 328 190 322C250 317 300 326 344 320"
            g.fill(bank + "V344H0Z", 0x6FA09B); g.line(bank, 0x5F3A24, 3); g.line("M40 335H104M206 333H262M286 338H330", 0xA9CDC4, 1.5)
            Draw.ger(g, 292, 266, 0.5)
        case .alps:
            g.fill("M0 258L38 228L60 246L104 214L142 248L168 234L206 256L252 218L292 250L318 236L344 252V344H0Z", 0x6E89A9)
            g.fill("M38 228L25.500 238L33 237L39 242L46 235ZM104 214L87.500 226L97 225L104 232L112 225L119 227.500ZM252 218L236.500 230.500L246 229L252 236L260 229L266 230ZM318 236L309 241L316 242L322 245L327 240.500Z", 0xF6F8F8)
            g.fill("M0 268C70 256 150 268 220 260C270 255 310 262 344 258V344H0Z", 0x47695D)
            g.fill("M0 278C90 270 200 284 344 270V344H0Z", 0xEEF3F3); g.fill("M0 314C90 302 210 320 344 306V344H0Z", 0xDAE5EA)
            for (x, y, s) in [(14, 282, 1.0), (28, 285, 1.25), (250, 279, 0.9), (330, 279, 1.15)] as [(CGFloat, CGFloat, CGFloat)] { Draw.pine(g, x, y, s) }
            Draw.chalet(g, 280, 281, 1)
        case .sea:
            g.fill("M196 254C226 232 262 222 296 226C318 228 334 234 344 238V256H190Z", 0x628A86)
            for (x, h, c) in [(262, 13, 0xE39A6B), (271, 17, 0xF0D6A2), (281, 12, 0xD9735C), (290, 16, 0xF3E9D6), (300, 11, 0xE8B577)] as [(CGFloat, CGFloat, UInt32)] { g.box(x, 252 - h, 9, h, c); g.box(x + 2, 252 - h + 3, 2, 3, 0x4B4A5E); g.box(x + 5.5, 252 - h + 3, 2, 3, 0x4B4A5E) }
            g.box(0, 252, 344, 92, 0x4C94A3); g.fill("M0 276C70 270 140 282 210 275C270 270 310 278 344 274V344H0Z", 0x3C8193); g.fill("M0 304C70 297 160 310 344 300V344H0Z", 0x2F7086)
            g.fill("M0 246C16 240 38 246 52 262C58 268 50 272 0 272Z", 0x7A7460); Draw.lighthouse(g, 24, 250, 0.82)
            g.line("M88 262H112M150 290H176M20 292H48M296 288H326", 0x9CCBD0, 1.3, 0.7)
            g.fill("M0 334C80 326 180 340 344 330V344H0Z", 0xDCC592)
        case .lyon:
            g.fill("M0 262C60 244 130 236 190 240C250 244 300 252 344 250V344H0Z", 0x5D7968)
            Draw.basilica(g, 130, 241, 0.98)
            g.box(0, 318, 344, 26, 0x5C8B92)
            for i in 0..<8 { Draw.house(g, i, CGFloat(i) * 43, 318, 1) }
            g.line("M0 319H344", 0xCDBFA6, 2.5)
        case .gold:
            for i in 0..<5 { Draw.fan(g, i, lit: false) }
            let sun = Path { $0.addArc(center: CGPoint(x: 172, y: 322), radius: 36, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false) }
            g.fill(sun, with: .color(Color(hex: Draw.gold).opacity(0.16))); g.stroke(sun, with: .color(Color(hex: Draw.gold)), lineWidth: 1)
            g.line("M30 322.500H314", Draw.gold, 1); g.line("M58 327.500H286", Draw.gold, 1, 0.6); g.line("M96 332.500H248", Draw.gold, 1, 0.35)
        }
    }

    /// Who arrives when the i-th fifth of the day's tasks is done. `farFirst` is the drawing order.
    static let farFirst = [4, 3, 1, 0, 2]
    func guest(_ i: Int, _ g: GraphicsContext) {
        switch self {
        case .steppe:
            let h: (Path, UInt32) = [(Horse.path(Horse.right, x: 26, y: 318, w: 88), 0xA2532C), (Horse.path(Horse.left, x: 160, y: 301, w: 56, flip: true), 0x5A2A1B),
                                     (Horse.path(Horse.left, x: 230, y: 316, w: 80), 0x6B3420), (Horse.path(Horse.left, x: 117, y: 275, w: 33), 0x7A3E24), (Horse.path(Horse.right, x: 212, y: 268, w: 25), 0x54301F)][i]
            g.fill(h.0, with: .color(Color(hex: h.1)))
        case .alps:
            let s: (CGFloat, CGFloat, CGFloat, UInt32, Bool) = [(76, 326, 1.55, 0xD9573F, false), (164, 316, 1.2, 0x2F7E9B, true), (264, 328, 1.5, 0xE7A33C, false), (112, 293, 0.8, 0x7A4E8C, false), (212, 292, 0.72, 0x3C8C69, true)][i]
            Draw.skier(g, s.0, s.1, s.2, s.3, flip: s.4)
        case .sea:
            let s: (CGFloat, CGFloat, CGFloat, UInt32, Bool) = [(70, 316, 1.6, 0xE9785A, false), (170, 297, 1.1, 0xF3C06B, true), (268, 319, 1.5, 0xF6EBD6, false), (122, 271, 0.62, 0xE9785A, false), (212, 268, 0.5, 0xF6EBD6, true)][i]
            Draw.boat(g, s.0, s.1, s.2, s.3, flip: s.4)
        case .lyon:
            for h in [[1], [5], [3], [0, 6], [2, 4, 7]][i] { Draw.lights(g, h, CGFloat(h) * 43, 318) }
        case .gold: Draw.fan(g, i, lit: true)
        }
    }

    // MARK: the drawn styles (Styles.swift)

    /// Hill of the day: far = the temperature, ground = under the hours (dark, text on it).
    var hill: (far: UInt32, ground: UInt32) {
        switch self {
        case .steppe: (0x6F928D, 0x53572B); case .alps: (0x7C97B5, 0x2F4A45); case .sea: (0x4C94A3, 0x17495A); case .lyon: (0x8C7488, 0x43303F); case .gold: (0x4A625D, 0x1D2627)
        }
    }
    /// Who stands at "now" on the hill and climbs the trail. About 34 wide at s = 1, feet on y, x = its middle.
    func walker(_ g: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat) {
        switch self {
        case .steppe: g.fill(Horse.path(Horse.right, x: x - 19 * s, y: y, w: 38 * s), with: .color(Color(hex: 0xC0693C)))
        case .alps: Draw.skier(g, x + 3 * s, y - 2 * s, s * 0.95, 0xE8694F)
        case .sea: Draw.boat(g, x, y - 5 * s, s * 0.85, 0xE9785A)
        case .lyon: Draw.car(g, x, y, s)
        case .gold: g.dot(x, y - 11 * s, 8 * s, Draw.gold); g.stroke(Path(ellipseIn: CGRect(x: x - 11 * s, y: y - 22 * s, width: 22 * s, height: 22 * s)), with: .color(Color(hex: Draw.gold)), lineWidth: 1)
        }
    }
    /// 344 × 344, the land the trail climbs. Text stands on it, so every ground is dark (4.5:1 with Look.muted).
    var slopes: [UInt32] {   // far, near, upper ground, lower ground, path
        switch self {
        case .steppe: [0x4C706B, 0x3C5C56, 0x565A2E, 0x494A24, 0xC9B27C]
        case .alps: [0x5F7C9A, 0x3A5872, 0x2F5248, 0x27443D, 0xEAF0F0]
        case .sea: [0x4F7F86, 0x26606F, 0x1C5365, 0x154656, 0x9FD0D4]
        case .lyon: [0x6E5A70, 0x5A4860, 0x523C50, 0x422F42, 0xE0B878]
        case .gold: [0x33403F, 0x28393A, 0x202B2D, 0x1A2224, 0xE8C57C]
        }
    }
    func trailLand(_ g: GraphicsContext) {
        let c = slopes
        g.dot(286, 76, 14, self == .gold ? Draw.gold : 0xDDD0AE)
        switch self {
        case .alps:
            g.fill("M0 116L44 84L70 100L112 72L150 104L196 86L230 102L262 60L300 92L344 78V344H0Z", c[0])
            g.fill("M44 84L30 94L38 93L45 98L54 90ZM112 72L96 84L105 83L112 90L121 83L128 85ZM262 60L247 73L256 72L262 80L271 72L277 73Z", 0xF6F8F8)
        case .gold:
            Draw.rays(g, 286, 76, 18, 8, 34, 27, 0.5)
            Draw.peak(g, 262, 74, 180, 356, 130, 0x4A625D, 0x2A3E3F); Draw.peak(g, 120, 84, 40, 210, 130, 0x3F5653, 0x25373A)
        default: g.fill("M0 104C40 88 74 92 112 98C150 104 170 98 206 92C228 88 238 72 258 64C280 74 296 92 344 88V344H0Z", c[0])
        }
        let near = "M0 116C60 104 130 112 200 106C260 102 300 108 344 104", up = "M0 178C80 164 200 182 344 168", low = "M0 258C90 244 210 264 344 248"
        g.fill(near + "V344H0Z", c[1]); g.fill(up + "V344H0Z", c[2]); g.fill(low + "V344H0Z", c[3])
        if self == .gold { for l in [near, up, low] { g.line(l, Draw.gold, 1, 0.45) } }
        switch self {
        case .steppe: Draw.ger(g, 292, 110, 0.6)
        case .alps: Draw.chalet(g, 286, 110, 0.7); for (x, y, s) in [(12, 116, 0.8), (24, 118, 1), (326, 108, 0.9)] as [(CGFloat, CGFloat, CGFloat)] { Draw.pine(g, x, y, s) }
        case .sea: Draw.lighthouse(g, 312, 108, 0.7)
        case .lyon: Draw.basilica(g, 262, 106, 0.7)
        case .gold: break
        }
        g.line(Trail.path, c[4], self == .gold ? 2 : self == .sea ? 4 : 7, 0.9)
    }
}
