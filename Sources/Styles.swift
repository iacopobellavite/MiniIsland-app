// How the desktop cards can look inside a theme, and the editor that picks it (double-click a card).
import AppKit
import SwiftUI

enum WeatherStyle: String, CaseIterable, Identifiable {
    case now, words, day, picture
    var id: Self { self }
    var label: String { switch self { case .now: "Now"; case .words: "In words"; case .day: "Day"; case .picture: "Picture" } }
}
enum TodoStyle: String, CaseIterable, Identifiable {
    case list, day, week, trail
    var id: Self { self }
    var label: String { rawValue.capitalized }
}
enum CardKind { case weather, todo }

private struct PreviewKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var cardPreview: Bool { get { self[PreviewKey.self] } set { self[PreviewKey.self] = newValue } } }

extension View {
    /// One click = `single`, two = the editor. Also under right-click.
    func cardClicks(_ kind: CardKind, _ single: @escaping () -> Void) -> some View {
        contentShape(Rectangle())
            .onTapGesture(count: 2) { CardEditor.open(kind) }
            .onTapGesture(perform: single)
            .contextMenu { Button("Edit card…") { CardEditor.open(kind) } }
    }
}

// MARK: - Weather: words

/// Pure rules, so they can be tested.
enum WeatherRules {
    static func wet(_ s: Sky) -> Bool { s == .rain || s == .storm || s == .snow }
    static func hour(_ d: Date) -> Int { Calendar.current.component(.hour, from: d) }
    /// The next wet spell from `now` until midnight: [from, to). `on` = it's falling already.
    static func spell(_ f: Forecast, _ now: Date) -> (sky: Sky, from: Date, to: Date, on: Bool)? {
        let cal = Calendar.current, midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now))!, sky = Sky(code: f.code)
        let ahead = f.hours.filter { $0.at > now && $0.at < midnight }.map { ($0.at, Sky(code: $0.code ?? 3)) }
        if wet(sky) { return (sky, now, ahead.first { !wet($0.1) }?.0 ?? midnight, true) }
        guard let i = ahead.firstIndex(where: { wet($0.1) }) else { return nil }
        return (ahead[i].1, ahead[i].0, ahead[i...].first { !wet($0.1) }?.0 ?? midnight, false)
    }
    private static func until(_ to: Date) -> String { hour(to) == 0 ? "midnight" : "\(hour(to))h" }
    /// "Fog now,\nrain from 18h"
    static func sentence(_ f: Forecast, _ now: Date) -> String {
        guard let s = spell(f, now) else { return "\(Sky(code: f.code).label) now,\nno rain today" }
        return s.on ? "\(s.sky.label) now,\nuntil \(until(s.to))" : "\(Sky(code: f.code).label) now,\n\(s.sky.label.lowercased()) from \(hour(s.from))h"
    }
    /// "Rain\n18h to 21h"
    static func headline(_ f: Forecast, _ now: Date) -> String {
        guard let s = spell(f, now) else { return "No rain\ntoday" }
        return s.on ? "\(s.sky.label)\nuntil \(until(s.to))" : "\(s.sky.label)\n\(hour(s.from))h to \(until(s.to))"
    }
    /// What to do about it, for the first event it falls on.
    static func advice(_ f: Forecast, _ now: Date, _ items: [Todo]) -> String {
        guard let s = spell(f, now) else {
            guard let cold = f.hours.filter({ $0.at > now }).prefix(12).min(by: { $0.temp < $1.temp }), cold.temp < f.temp else { return "No umbrella needed" }
            return "No umbrella needed, down to \(cold.temp)° at \(hour(cold.at))h"
        }
        let what = s.sky == .snow ? "Boots" : "Umbrella"
        if let e = items.first(where: { t in !t.done && t.start.map { $0 < s.to && max(t.end ?? $0, $0.addingTimeInterval(60)) > max(s.from, now) } == true }) { return "\(what) for \(e.text) at \(e.time)" }
        return hour(s.to) == 0 ? "\(what) if you go out tonight" : "\(what) if you go out before \(hour(s.to))h"
    }
}

struct WeatherWords: View {
    let f: Forecast, now: Date, look: Landscape
    @ObservedObject private var todos = Cards.todos
    var body: some View {
        WeatherScene(look: look, sky: Sky(code: f.code), day: f.isDay, side: .right).id(look)
        VStack(alignment: .leading, spacing: 0) {
            (Text("\(f.city), \(f.temp)°  ").fontWeight(.medium) + Text(f.old(now) ?? "\(f.high)° / \(f.low)°").foregroundStyle(Look.muted)).font(.system(size: 13)).lineLimit(1)
            Spacer(minLength: 0)
            Text(WeatherRules.sentence(f, now)).font(look.display(look == .gold ? 20 : 22, .semibold)).lineLimit(2).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            Text(WeatherRules.advice(f, now, todos.items)).font(.system(size: 13)).lineLimit(2)
        }
        .monospacedDigit().frame(width: 174, alignment: .leading).padding(.leading, 20).padding(.vertical, 16)
    }
}

// MARK: - Weather: the day as a hill

struct WeatherDay: View {
    let f: Forecast, now: Date, look: Landscape
    @State private var hover: CGFloat?
    var body: some View {
        let start = Calendar.current.startOfDay(for: now)
        let hours = Array(f.hours.filter { $0.at >= start && $0.at <= start.addingTimeInterval(24 * 3600) })
        let at = hover.map { h in hours.min { abs(x($0.at, start) - h) < abs(x($1.at, start) - h) } } ?? nil
        ZStack(alignment: .topLeading) {
            Canvas { g, _ in draw(g, hours, start, at) }.accessibilityHidden(true)
            HStack(spacing: 10) {
                Text("\(at?.temp ?? f.temp)°").font(look.display(36, .light)).tracking(look == .gold ? -3 : -0.7)
                VStack(alignment: .leading, spacing: 1) {
                    Text(at.map { "\(WeatherRules.hour($0.at))h" } ?? f.city).font(.system(size: 13, weight: .medium))
                    Text(at.map { Sky(code: $0.code ?? 3).label } ?? f.old(now) ?? "\(Sky(code: f.code).label), \(f.high)° / \(f.low)°").font(.system(size: 12)).foregroundStyle(Look.muted)
                }
                Spacer(minLength: 0)
                Text(WeatherRules.headline(f, now)).font(.system(size: 13, weight: .medium)).multilineTextAlignment(.trailing)
            }
            .lineLimit(2).monospacedDigit().frame(height: 40).padding(.horizontal, 20).padding(.top, 11)
        }
        .onContinuousHover { if case .active(let p) = $0 { hover = p.x } else { hover = nil } }
    }
    func x(_ d: Date, _ start: Date) -> CGFloat { d.timeIntervalSince(start) / 86400 * Look.width }

    func draw(_ g: GraphicsContext, _ hours: [Forecast.Hour], _ start: Date, _ at: Forecast.Hour?) {
        guard hours.count > 1 else { return }
        let lo = hours.map(\.temp).min()!, span = CGFloat(max(hours.map(\.temp).max()! - lo, 4))
        let p = hours.map { CGPoint(x: x($0.at, start), y: 126 - CGFloat($0.temp - lo) / span * 42) }
        func ridge(_ x: CGFloat) -> CGFloat { guard let i = p.firstIndex(where: { $0.x >= x }), i > 0 else { return p[0].y }; let a = p[i - 1], b = p[i]; return a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x) }
        var hill = Path(); hill.move(to: CGPoint(x: p[0].x, y: 164)); hill.addLine(to: p[0])
        for i in 0..<p.count - 1 {   // smooth through every hour
            let a = p[max(i - 1, 0)], b = p[i], c = p[i + 1], d = p[min(i + 2, p.count - 1)]
            hill.addCurve(to: c, control1: CGPoint(x: b.x + (c.x - a.x) / 6, y: b.y + (c.y - a.y) / 6), control2: CGPoint(x: c.x - (d.x - b.x) / 6, y: c.y - (d.y - b.y) / 6))
        }
        hill.addLine(to: CGPoint(x: p.last!.x, y: 164)); hill.closeSubpath()
        let nx = x(now, start), sky = Sky(code: f.code), disc = Path(ellipseIn: CGRect(x: nx - 11, y: ridge(nx) - 23, width: 22, height: 22))
        if sky == .clear || sky == .partly || sky == .fog || look == .gold {
            if f.isDay { g.fill(disc, with: .color(Color(hex: look == .gold ? Draw.gold : 0xF6E3BD))) }
            else { g.fill(disc.subtracting(disc.offsetBy(dx: 7, dy: -4)), with: .color(Color(hex: 0xF3E9CF))) }
        }
        g.fill(hill, with: .color(Color(hex: look.hill.far)))
        if look == .gold { g.stroke(hill, with: .color(Color(hex: Draw.gold).opacity(0.75)), lineWidth: 1) }
        var past = g; past.clip(to: Path(CGRect(x: 0, y: 0, width: nx, height: 164))); past.fill(hill, with: .color(.black.opacity(0.25)))
        // weather at the hours it comes
        var drops = Path(), run: [CGFloat] = []
        func cloud() {
            guard let a = run.first, let b = run.last else { return }
            let w: CGFloat = 36, y = max(66, (run.map(ridge).min() ?? 90) - 20)
            for k in 0...Int((b - a) / 60) { WeatherScene.cloud(g, min(max((a + b) / 2 - w / 2 - (b - a) / 2 + 30 * CGFloat(k * 2) + (b - a < 60 ? (b - a) / 2 : 0), 6), 302), y, 0.62, Color(hex: 0xC3CFCA)) }
            run = []
        }
        for (i, h) in hours.enumerated() where i < 24 {
            let s = Sky(code: h.code ?? 3), hx = p[i].x + 7, top = max(66, ridge(hx) - 20)
            if WeatherRules.wet(s) {
                run.append(hx)
                for (dx, dy) in [(-3, 6), (4, 15)] as [(CGFloat, CGFloat)] {
                    if s == .snow { g.dot(hx + dx, top + dy + 3, 1.7, 0xFFFFFF) } else { drops.move(to: CGPoint(x: hx + dx, y: top + dy)); drops.addLine(to: CGPoint(x: hx + dx - 3, y: top + dy + 8)) }
                }
            } else {
                cloud()
                if s == .fog { let y = min(ridge(hx) + (i % 2 == 0 ? 6 : 14), 132); g.fill(Path(roundedRect: CGRect(x: hx - 12, y: y, width: 26, height: 5), cornerRadius: 2.5), with: .color(Color(hex: 0xF4F1E6).opacity(0.5))) }
            }
        }
        cloud()
        g.stroke(drops, with: .color(Color(hex: 0xDCEBE8).opacity(0.9)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        g.fill("M0 142C60 137 130 144 200 140C260 137 300 142 344 138V164H0Z", look.hill.ground)
        if look != .gold { look.walker(g, min(max(nx, 20), 324), 143, 0.8) }   // in Gold the sun itself is "now"
        for h in [6, 12, 18] { g.draw(Text("\(h)h").font(.system(size: 11)).foregroundStyle(Look.ink), at: CGPoint(x: CGFloat(h) / 24 * 344, y: 152)) }
        if let at, let i = hours.firstIndex(where: { $0.at == at.at }) { g.box(p[i].x - 0.75, 58, 1.5, 82, 0xFBF7EE); g.dot(p[i].x, p[i].y, 4, 0xFBF7EE) }
    }
}

// MARK: - Weather: only the picture

struct WeatherPicture: View {
    let f: Forecast, now: Date, look: Landscape
    var body: some View {
        let sky = Sky(code: f.code), dark = f.isDay && look != .gold && sky != .storm
        WeatherScene(look: look, sky: sky, day: f.isDay, side: .full).id(look)
        VStack(alignment: .trailing, spacing: 0) {
            Text("\(f.temp)°").font(look.display(48, .light)).tracking(look == .gold ? -4 : -1.4).frame(height: 48)
            Text(f.old(now) ?? "\(sky.label), \(f.city)").font(.system(size: 13, weight: .semibold)).lineLimit(1)
        }
        .monospacedDigit().foregroundStyle(dark ? Color(hex: 0x0B2321) : Look.ink)
        .frame(width: 160, alignment: .trailing).padding(.leading, 164).padding(.top, 9)
    }
}

// MARK: - To-dos: the rest of the day

/// The day from now on, as blocks: events, and the free time between them with the tasks that have no hour.
enum Slot: Identifiable {
    case free(minutes: Int?, tasks: [Todo]), event(Todo)
    var id: String { switch self { case .free(let m, let t): "free\(m ?? -1)\(t.first?.id ?? "")"; case .event(let t): t.id } }

    static func plan(_ items: [Todo], _ now: Date) -> [Slot] {
        let ahead = items.filter { t in t.start.map { (t.end ?? $0) > now } ?? false }.sorted { $0.start! < $1.start! }
        var loose = items.filter { t in t.start == nil || (t.own && !t.done && !ahead.contains(t)) }.sorted { !$0.done && $1.done }
        var out: [Slot] = [], at = now
        for e in ahead {
            let free = Int((e.start!.timeIntervalSince(at) / 60).rounded(.up))
            if free >= 20 { out.append(.free(minutes: free, tasks: loose)); loose = [] }
            out.append(.event(e)); at = max(at, e.end ?? e.start!)
        }
        if !loose.isEmpty || ahead.isEmpty { out.append(.free(minutes: nil, tasks: loose)) }
        return out
    }
    static func length(_ m: Int) -> String { m < 60 ? "\(m) min" : m % 60 == 0 ? "\(m / 60) h" : "\(m / 60) h \(String(format: "%02d", m % 60))" }
}

struct TodoDay: View {
    @ObservedObject var s: Todos   // observed, not just passed: else a new task doesn't redraw it
    let look: Landscape, now: Date
    var body: some View {
        ScrollView {
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    Text(now, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute()).font(.system(size: 12, weight: .semibold)).frame(width: 36, alignment: .trailing)
                    Capsule().fill(look.accent).frame(height: 2)
                }
                .frame(height: 15)
                let plan = Slot.plan(s.items, now)
                ForEach(plan) { slot in
                    HStack(alignment: .top, spacing: 6) {
                        switch slot {
                        case .free(let m, let tasks):
                            Color.clear.frame(width: 36, height: 1)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(m.map { "Free for \(Slot.length($0))" + (tasks.contains { !$0.done } ? ", room for" : "") } ?? (plan.count > 1 ? "After that" : "Free for the rest of the day"))
                                    .font(.system(size: 12)).foregroundStyle(Look.muted).padding(.vertical, 2)
                                ForEach(tasks) { TodoRow(s: s, t: $0, look: look, height: 26) }
                            }
                            .padding(.horizontal, 12).padding(.vertical, 5)
                            .frame(maxWidth: .infinity, minHeight: min(90, CGFloat(m ?? 0) / 60 * 23), alignment: .topLeading)
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Look.ink.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [4, 3])).allowsHitTesting(false))
                        case .event(let t):
                            Text(t.time).font(.system(size: 11)).foregroundStyle(Look.muted).frame(width: 36, alignment: .trailing).padding(.top, 9)
                            Button { s.toggle(t) } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Tick(t: t, look: look)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(t.text).font(.system(size: 14, weight: .medium)).strikethrough(t.done).foregroundStyle(t.done ? Look.muted : Look.ink).lineLimit(1)
                                        if let e = t.end, e > t.start! { Text(t.start! <= now ? "Now, until \(clock(e))" : "Until \(clock(e))").font(.system(size: 12)).foregroundStyle(Look.muted) }
                                    }
                                }
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .frame(maxWidth: .infinity, minHeight: min(70, (t.end ?? t.start!).timeIntervalSince(max(now, t.start!)) / 3600 * 23), alignment: .topLeading)
                                .background(.black.opacity(0.32), in: RoundedRectangle(cornerRadius: 12)).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).todoItem(s, t)
                        }
                    }
                }
            }
            .monospacedDigit().padding(.leading, 10).padding(.trailing, 14)
        }
        .scrollIndicators(.never).frame(height: 158)
    }
    func clock(_ d: Date) -> String { let c = Calendar.current.dateComponents([.hour, .minute], from: d); return String(format: "%d:%02d", c.hour!, c.minute!) }
}

// MARK: - To-dos: the week

struct WeekStrip: View {
    @ObservedObject var s: Todos
    let look: Landscape
    @Binding var day: Int
    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<7, id: \.self) { i in
                let d = Todos.day(i)
                Button { day = i } label: {
                    VStack(spacing: 1) {
                        Text(d, format: Date.FormatStyle(locale: Locale(identifier: "en_GB")).weekday(.abbreviated)).font(.system(size: 11)).foregroundStyle(i == day ? Look.ink : Look.muted)
                        Text("\(Calendar.current.component(.day, from: d))").font(.system(size: 14, weight: .medium))
                        HStack(spacing: 3) { ForEach(s.days[i].prefix(4)) { Circle().fill($0.done ? Look.ink.opacity(0.4) : look.accent).frame(width: 4, height: 4) } }.frame(height: 5)
                    }
                    .frame(maxWidth: .infinity).frame(height: 44)
                    .background(.black.opacity(i == day ? 0.34 : 0), in: RoundedRectangle(cornerRadius: 11)).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(d.formatted(.dateTime.weekday(.wide).day())).accessibilityValue("\(s.days[i].count) planned").accessibilityAddTraits(i == day ? .isSelected : [])
            }
        }
        .monospacedDigit().padding(.horizontal, 12)
    }
}

// MARK: - To-dos: the trail

/// Six stops up the hill, in the day's order. With more, the ones around the first still open.
enum Trail {
    static let stops: [CGPoint] = [(62, 312), (98, 270), (56, 228), (92, 190), (66, 154), (96, 122)].map { CGPoint(x: $0.0, y: $0.1) }
    static let path = "M40 344C40 330 62 326 62 312C62 291 98 291 98 270C98 249 56 249 56 228C56 209 92 209 92 190C92 172 66 172 66 154C66 138 96 138 96 122C96 108 128 104 150 100"
    static func window(_ items: [Todo]) -> Range<Int> {
        let open = items.firstIndex { !$0.done } ?? items.count, from = max(0, min(open - 2, items.count - stops.count))
        return from..<min(items.count, from + stops.count)
    }
    /// The stop of the first task still open; the last one when all is done.
    static func here(_ items: [Todo]) -> Int { let w = window(items); return max(0, min(items.firstIndex { !$0.done } ?? items.count - 1, w.upperBound - 1) - w.lowerBound) }
}

struct TrailScene: View {
    let look: Landscape, here: Int
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        let p = Trail.stops[here], s = 1 - CGFloat(here) * 0.08
        ZStack(alignment: .topLeading) {
            Canvas { g, _ in look.trailLand(g) }
            Canvas { g, _ in look.walker(g, 30, 50, 1) }.frame(width: 60, height: 60)
                .scaleEffect(s, anchor: UnitPoint(x: 0.5, y: 50 / 60)).offset(x: p.x - 13 - 19 * s - 30, y: p.y + 9 - 50)
        }
        .animation(reduce ? nil : .easeInOut(duration: 0.9), value: here)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct TrailStops: View {
    @ObservedObject var s: Todos
    let look: Landscape
    var body: some View {
        let w = Trail.window(s.items), here = s.items.firstIndex { !$0.done }, more = s.items.count - w.upperBound
        ZStack(alignment: .topLeading) {
            if more > 0 { Text("\(more) more").font(.system(size: 12)).foregroundStyle(Look.muted).padding(.leading, 160).offset(y: 92 - 50) }
            ForEach(Array(zip(Trail.stops, s.items[w])), id: \.1.id) { p, t in
                Button { s.toggle(t) } label: {
                    HStack(spacing: 10) {
                        Tick(t: t, look: look).background(Color(hex: look.slopes[3]), in: RoundedRectangle(cornerRadius: look == .gold ? 4 : 8.2, style: .circular))
                        Text(t.text).font(.system(size: 14, weight: here.map { s.items[$0].id == t.id } == true ? .semibold : .regular))
                            .strikethrough(t.done).foregroundStyle(t.done ? Look.muted : Look.ink).lineLimit(1)
                        Spacer(minLength: 0)
                        Text(t.time).font(.system(size: 13)).monospacedDigit().foregroundStyle(Look.muted)
                    }
                    .frame(height: 32).contentShape(Rectangle())
                }
                .buttonStyle(.plain).todoItem(s, t)
                .padding(.leading, p.x - 8).padding(.trailing, 18).offset(y: p.y - 16 - 50)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

// MARK: - Editor

/// Opens beside the card. A click on a theme or a style applies at once; a click anywhere else closes it.
final class CardEditor: NSPanel {
    private static var shown: CardEditor?
    private var monitors: [Any] = []
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { Self.close() }   // Esc

    static func open(_ kind: CardKind) {
        close()
        guard let card = Cards.panels[kind == .weather ? "weatherCard" : "todoCard"], let screen = card.screen?.visibleFrame else { return }
        let p = CardEditor(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let host = CardHost(rootView: CardEditorView(kind: kind)), size = host.fittingSize
        p.contentView = host
        p.level = .floating; p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = true; p.isReleasedWhenClosed = false; p.hidesOnDeactivate = false
        p.setFrame(NSRect(x: card.frame.minX - Look.gap - size.width, y: max(screen.minY + 8, card.frame.maxY - size.height), width: size.width, height: size.height), display: true)
        if Cards.live { p.makeKeyAndOrderFront(nil) } else { p.alphaValue = 0; p.orderBack(nil) }   // tests never take the keyboard
        p.monitors = [NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { _ in MainActor.assumeIsolated { close() } },
                      NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { e in MainActor.assumeIsolated { if e.window !== shown { close() } }; return e }].compactMap { $0 }
        shown = p
    }
    static func close() {
        guard let p = shown else { return }
        shown = nil
        p.monitors.forEach(NSEvent.removeMonitor); p.orderOut(nil)
    }
}

struct CardEditorView: View {
    let kind: CardKind
    @ObservedObject private var scenery = Scenery.shared
    @AppStorage("sceneEvery") private var every: Landscape.Every = .day
    var body: some View {
        let l = scenery.now, shape = RoundedRectangle(cornerRadius: 20)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(kind == .weather ? "Weather card" : "To-do card").font(.system(size: 15, weight: .semibold))
                Spacer()
                Button { CardEditor.close() } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).frame(width: 24, height: 24).background(.primary.opacity(0.08), in: Circle()).contentShape(Circle()) }
                    .buttonStyle(.plain).accessibilityLabel("Close")
            }
            Text("Theme, for both cards").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
            ThemeThumbs(width: 66)
            Picker("Change theme", selection: $every) { ForEach(Landscape.Every.allCases) { Text($0.label).tag($0) } }.pickerStyle(.segmented).font(.system(size: 12))
            Text("Style in \(l.label)").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).padding(.top, 4)
            LazyVGrid(columns: [GridItem(.fixed(175), spacing: 12), GridItem(.fixed(175))], spacing: 10) {
                if kind == .weather { ForEach(WeatherStyle.allCases) { st in option(st.label, on: scenery.weather(l) == st, Look.weather) { scenery.set(st) } card: { WeatherCard(w: Cards.weather, look: l, style: st) } } }
                else { ForEach(TodoStyle.allCases) { st in option(st.label, on: scenery.todo(l) == st, Look.todo) { scenery.set(st) } card: { TodoCard(s: Cards.todos, look: l, style: st) } } }
            }
            HStack {
                Text("Each theme keeps its own style.").font(.system(size: 11)).foregroundStyle(.secondary)
                Spacer()
                Button("Use in every theme") { if kind == .weather { scenery.set(scenery.weather(l), all: true) } else { scenery.set(scenery.todo(l), all: true) } }.controlSize(.small)
            }
        }
        .padding(16).frame(width: 394)
        .background(Color(nsColor: .windowBackgroundColor), in: shape).overlay(shape.strokeBorder(.primary.opacity(0.12)))
    }
    /// The real card, small, with today's data.
    func option<C: View>(_ name: String, on: Bool, _ h: CGFloat, pick: @escaping () -> Void, @ViewBuilder card: () -> C) -> some View {
        let k: CGFloat = 169 / Look.width
        return Button(action: pick) {
            VStack(spacing: 5) {
                card().environment(\.cardPreview, true).allowsHitTesting(false).accessibilityHidden(true)
                    .frame(width: Look.width, height: h).scaleEffect(k, anchor: .topLeading).frame(width: 169, height: h * k, alignment: .topLeading)
                    .padding(3).overlay(RoundedRectangle(cornerRadius: Look.radius * k + 3).strokeBorder(on ? Color.accentColor : .clear, lineWidth: 2.5))
                Text(name).font(.system(size: 12, weight: on ? .semibold : .regular))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }
}
