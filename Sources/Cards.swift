// Desktop cards (the drawn themes are in Scenes.swift): weather and to-dos at the right edge of the desktop,
// under every window, in the size of Apple's widgets. The horses are traced from the author's own photo.
// Google Calendar = the Google account in System Settings → Internet Accounts; when there is one, only its calendars count.
// Weather = Open-Meteo for the Mac's position (rounded to ~1 km). To-dos = today's calendar events + tasks added with "+".
import AppKit
import SwiftUI
import EventKit
import CoreLocation
import os

// MARK: - Look (tune here)

enum Look {
    static let ink = Color(hex: 0xFBF7EE), muted = Color(hex: 0xD9DED6)
    static let width: CGFloat = 344, weather: CGFloat = 164, todo: CGFloat = 344   // Apple's medium and large widgets
    static let gap: CGFloat = 16, radius: CGFloat = 24
}

extension Color {
    init(hex: UInt32) { self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
}

/// SVG path data → Path. Absolute M L H V C Q Z only, what the design uses.
func svg(_ d: String) -> Path {
    var p = Path(), nums: [CGFloat] = [], cmd: Character = "M"
    func flush() {
        var i = 0
        func pt() -> CGPoint { defer { i += 2 }; return CGPoint(x: nums[i], y: nums[i + 1]) }
        let at = p.currentPoint ?? .zero
        switch cmd {
        case "M": if nums.count >= 2 { p.move(to: pt()) }
        case "L": while i + 1 < nums.count { p.addLine(to: pt()) }
        case "H": nums.forEach { p.addLine(to: CGPoint(x: $0, y: at.y)) }
        case "V": nums.forEach { p.addLine(to: CGPoint(x: at.x, y: $0)) }
        case "C": while i + 5 < nums.count { let a = pt(), b = pt(); p.addCurve(to: pt(), control1: a, control2: b) }
        case "Q": while i + 3 < nums.count { let a = pt(); p.addQuadCurve(to: pt(), control: a) }
        default: p.closeSubpath()
        }
        nums = []
    }
    var num = ""
    func end() { if let v = Double(num) { nums.append(v) }; num = "" }
    for c in d {
        if c.isLetter { end(); if p.currentPoint != nil || !nums.isEmpty { flush() }; cmd = c }
        else if c == " " || c == "," { end() }
        else if c == "-" { end(); num = "-" }
        else { num.append(c) }
    }
    end(); flush()
    return p
}

/// The two horses in the photo, traced. 100 wide, feet on y = 0.
enum Horse {
    static let left = svg("M1.1 -21.1Q0.0 -23.5 2.0 -22.3Q4.1 -21.1 5.5 -24.6Q7.0 -28.1 7.9 -31.9Q8.9 -35.7 10.8 -38.9Q12.7 -42.0 15.2 -45.5Q17.7 -49.0 20.4 -51.8Q23.0 -54.7 26.6 -56.5Q30.1 -58.2 33.4 -57.6Q36.7 -57.0 40.5 -56.3Q44.3 -55.7 50.0 -56.3Q55.7 -57.0 60.8 -57.5Q65.8 -58.1 69.6 -58.5Q73.4 -58.9 76.6 -57.7Q79.7 -56.6 82.3 -55.6Q84.8 -54.7 86.4 -55.1Q88.0 -55.4 90.5 -54.1Q93.0 -52.8 95.1 -50.3Q97.2 -47.7 98.5 -44.6Q99.7 -41.4 99.9 -37.3Q100.0 -33.2 99.2 -29.4Q98.5 -25.6 97.7 -21.8Q96.8 -18.0 95.3 -15.1Q93.7 -12.3 92.1 -11.6Q90.5 -11.0 88.8 -12.6Q87.1 -14.2 88.5 -16.4Q89.9 -18.6 91.0 -20.8Q92.2 -23.0 92.6 -26.2Q93.0 -29.4 92.6 -32.2Q92.2 -35.1 91.0 -37.0Q89.9 -38.9 88.9 -39.5Q88.0 -40.1 87.0 -37.3Q86.1 -34.4 84.8 -32.2Q83.5 -30.0 82.8 -28.1Q82.0 -26.2 83.1 -24.0Q84.2 -21.8 85.1 -20.2Q86.1 -18.6 85.9 -15.8Q85.7 -12.9 86.2 -6.6Q86.7 -0.3 84.8 -0.1Q82.9 0.0 82.7 -6.5Q82.5 -12.9 82.0 -13.2Q81.5 -13.5 80.5 -10.1Q79.5 -6.6 79.4 -3.4Q79.2 -0.3 77.2 -0.3Q75.2 -0.3 76.1 -4.7Q77.0 -9.1 77.1 -13.5Q77.2 -18.0 76.3 -21.8Q75.3 -25.6 73.7 -28.1Q72.2 -30.6 71.0 -31.9Q69.9 -33.2 67.2 -31.8Q64.6 -30.4 61.4 -29.2Q58.2 -28.1 55.1 -27.5Q51.9 -26.8 48.1 -27.0Q44.3 -27.1 41.0 -26.6Q37.7 -26.2 38.0 -23.0Q38.2 -19.9 38.9 -17.0Q39.5 -14.2 40.3 -11.0Q41.1 -7.8 42.3 -4.7Q43.5 -1.5 41.8 -1.2Q40.0 -0.9 38.7 -4.4Q37.3 -7.8 35.9 -11.6Q34.4 -15.4 34.3 -12.3Q34.2 -9.1 34.3 -5.0Q34.4 -0.9 32.7 -0.8Q30.9 -0.6 30.8 -4.9Q30.6 -9.1 30.0 -12.9Q29.4 -16.7 28.6 -20.8Q27.8 -24.9 25.9 -25.9Q24.1 -26.8 22.3 -27.2Q20.6 -27.5 18.9 -25.3Q17.1 -23.0 15.8 -20.8Q14.6 -18.6 14.2 -16.4Q13.9 -14.2 14.1 -11.6Q14.2 -9.1 12.5 -6.9Q10.8 -4.7 10.3 -3.0Q9.9 -1.3 6.5 -1.3Q3.0 -1.3 2.9 -4.2Q2.8 -7.2 1.7 -9.4Q0.6 -11.6 0.6 -13.2Q0.5 -14.8 1.4 -16.7Q2.3 -18.6 1.1 -21.1Z")
    static let right = svg("M97.7 -27.1Q100.0 -29.1 97.7 -28.9Q95.4 -28.8 94.4 -28.9Q93.4 -29.1 93.1 -32.9Q92.8 -36.6 91.8 -40.6Q90.8 -44.6 89.1 -48.4Q87.3 -52.1 84.8 -55.6Q82.2 -59.0 78.7 -62.2Q75.3 -65.4 71.2 -67.1Q67.2 -68.8 64.3 -68.1Q61.4 -67.4 58.0 -66.9Q54.5 -66.3 49.4 -66.5Q44.2 -66.7 38.4 -67.3Q32.7 -67.9 27.6 -68.2Q22.6 -68.6 19.0 -67.5Q15.4 -66.5 12.5 -64.9Q9.7 -63.3 6.8 -62.0Q3.9 -60.8 2.3 -57.9Q0.7 -55.0 0.3 -51.6Q0.0 -48.1 0.5 -44.1Q1.0 -40.0 2.0 -34.3Q3.0 -28.5 3.7 -22.8Q4.5 -17.0 5.2 -11.0Q6.0 -4.9 8.4 -4.7Q10.8 -4.4 12.0 -5.5Q13.1 -6.7 12.7 -11.9Q12.2 -17.0 11.5 -21.6Q10.8 -26.2 10.7 -32.0Q10.6 -37.7 11.6 -37.5Q12.5 -37.2 13.4 -34.0Q14.3 -30.8 13.7 -28.0Q13.1 -25.1 13.8 -21.1Q14.5 -17.0 15.7 -12.4Q16.8 -7.8 16.8 -4.9Q16.8 -2.1 18.2 -2.6Q19.6 -3.2 19.8 -5.5Q20.0 -7.8 20.6 -6.1Q21.2 -4.4 22.6 -2.2Q24.1 0.0 26.8 -0.7Q29.5 -1.5 27.6 -3.5Q25.8 -5.5 24.6 -9.0Q23.5 -12.4 23.0 -17.0Q22.6 -21.6 23.3 -26.2Q24.1 -30.8 25.5 -34.0Q26.9 -37.2 28.1 -38.5Q29.2 -39.8 32.1 -37.9Q35.0 -36.0 38.4 -35.0Q41.9 -34.1 45.9 -33.6Q49.9 -33.1 53.1 -33.5Q56.3 -33.8 55.9 -31.2Q55.5 -28.5 54.4 -24.5Q53.4 -20.5 51.7 -16.5Q49.9 -12.4 48.7 -10.1Q47.4 -7.8 47.6 -6.2Q47.9 -4.6 50.2 -4.8Q52.5 -4.9 52.9 -8.1Q53.4 -11.3 54.8 -15.3Q56.3 -19.3 58.4 -22.8Q60.5 -26.2 60.8 -20.5Q61.0 -14.7 60.4 -9.0Q59.7 -3.2 61.2 -2.1Q62.6 -0.9 65.2 -1.4Q67.8 -1.8 66.5 -3.7Q65.1 -5.5 64.9 -10.1Q64.7 -14.7 65.4 -19.9Q66.1 -25.1 67.7 -29.7Q69.3 -34.3 72.8 -35.2Q76.4 -36.0 78.4 -33.4Q80.4 -30.8 81.6 -28.0Q82.7 -25.1 81.9 -22.2Q81.0 -19.3 81.1 -16.7Q81.2 -14.2 82.4 -12.4Q83.5 -10.7 84.3 -7.5Q85.0 -4.4 85.9 -2.6Q86.8 -0.9 90.2 -1.2Q93.7 -1.5 94.0 -5.2Q94.2 -9.0 95.1 -13.0Q96.0 -17.0 96.4 -18.8Q96.9 -20.5 96.1 -22.8Q95.4 -25.1 97.7 -27.1Z")
    static func path(_ p: Path, x: CGFloat, y: CGFloat, w: CGFloat, flip: Bool = false) -> Path {
        p.applying(CGAffineTransform(translationX: x + (flip ? w : 0), y: y).scaledBy(x: (flip ? -w : w) / 100, y: w / 100))
    }
}

// MARK: - Card shell

/// macOS's own blur of whatever is behind the window, so it works with any wallpaper.
struct Blur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView(), r = Look.radius
        v.material = .fullScreenUI; v.blendingMode = .behindWindow; v.state = .active
        v.appearance = NSAppearance(named: .darkAqua)
        let mask = NSImage(size: NSSize(width: 2 * r + 1, height: 2 * r + 1), flipped: false) {
            NSColor.black.setFill(); NSBezierPath(roundedRect: $0, xRadius: r, yRadius: r).fill(); return true
        }
        mask.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r); mask.resizingMode = .stretch
        v.maskImage = mask
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}

struct Card<Content: View>: View {
    let height: CGFloat, look: Landscape
    @ViewBuilder let content: Content
    @Environment(\.cardPreview) private var preview   // the small ones in the editor: no blur behind
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Look.radius)
        ZStack(alignment: .topLeading) { look.tint.opacity(preview ? 1 : look.glass); content }
            .frame(width: Look.width, height: height)
            .clipShape(shape)
            .overlay { if look == .gold { RoundedRectangle(cornerRadius: Look.radius - 7).strokeBorder(look.accent.opacity(0.42)).padding(7).allowsHitTesting(false) } }
            .overlay(shape.strokeBorder(.white.opacity(0.2)))
            .background { if !preview { Blur() } }
            .foregroundStyle(Look.ink)
            .environment(\.colorScheme, .dark)
            .animation(.easeInOut(duration: 0.8), value: look)
    }
}

// MARK: - Weather

enum Sky: CaseIterable {
    case clear, partly, cloudy, fog, rain, snow, storm
    init(code: Int) {   // WMO weather codes
        switch code {
        case 0: self = .clear
        case 1, 2: self = .partly
        case 45, 48: self = .fog
        case 51...67, 80...82: self = .rain
        case 71...77, 85, 86: self = .snow
        case 95...: self = .storm
        default: self = .cloudy
        }
    }
    var label: String {
        switch self {
        case .clear: "Clear"; case .partly: "Some clouds"; case .cloudy: "Cloudy"; case .fog: "Fog"
        case .rain: "Rain"; case .snow: "Snow"; case .storm: "Storm"
        }
    }
}

struct Forecast: Codable {
    struct Hour: Codable { var at: Date, temp: Int, code: Int? }
    var city: String, temp: Int, code: Int, isDay: Bool, high: Int, low: Int, hours: [Hour], updated: Date   // hours = today and tomorrow, from midnight

    /// No network for a while: say so instead of showing it as current.
    func old(_ now: Date) -> String? { now.timeIntervalSince(updated) > 2 * 3600 ? "At \(updated.formatted(date: .omitted, time: .shortened))" : nil }

    /// Open-Meteo's answer (timeformat=unixtime).
    static func parse(_ data: Data, city: String, now: Date = Date()) throws -> Forecast {
        struct Reply: Decodable {
            struct Current: Decodable { var temperature_2m: Double, weather_code: Int, is_day: Int }
            struct Hourly: Decodable { var time: [Double], temperature_2m: [Double?], weather_code: [Int?] }
            struct Daily: Decodable { var temperature_2m_max: [Double?], temperature_2m_min: [Double?] }
            var current: Current, hourly: Hourly, daily: Daily
        }
        let r = try JSONDecoder().decode(Reply.self, from: data)
        let round = { (d: Double) in Int(d.rounded()) }
        let hours = zip(zip(r.hourly.time, r.hourly.temperature_2m), r.hourly.weather_code).compactMap { h, code in h.1.map { Hour(at: Date(timeIntervalSince1970: h.0), temp: round($0), code: code) } }
        let t = r.current.temperature_2m
        return Forecast(city: city, temp: round(t), code: r.current.weather_code, isDay: r.current.is_day == 1,
                        high: round((r.daily.temperature_2m_max.first ?? nil) ?? t), low: round((r.daily.temperature_2m_min.first ?? nil) ?? t),
                        hours: hours, updated: now)
    }
}

@MainActor final class Weather: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var now: Forecast? = UserDefaults.standard.data(forKey: "cardForecast").flatMap { try? JSONDecoder().decode(Forecast.self, from: $0) }
    @Published var denied = false
    private let location = CLLocationManager()
    private var started = false

    func start() {
        guard !started else { return }
        started = true
        location.delegate = self   // the first delegate call asks for permission or the position
        location.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        let t = Timer(timeInterval: 15 * 60, repeats: true) { _ in MainActor.assumeIsolated { self.refresh() } }
        t.tolerance = 60
        RunLoop.main.add(t, forMode: .common)
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { MainActor.assumeIsolated { self.refresh() } }   // Wi-Fi needs a moment
        }
    }
    func refresh() {
        guard pref("weatherCard") else { return }
        switch location.authorizationStatus {
        case .notDetermined: location.requestWhenInUseAuthorization()
        case .denied, .restricted: denied = true
        default: denied = false; location.requestLocation()
        }
    }
    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) { MainActor.assumeIsolated { refresh() } }
    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) {
        guard let here = l.last else { return }
        Task { @MainActor in await self.load(here) }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError e: Error) { MainActor.assumeIsolated { retry() } }

    private func retry() { DispatchQueue.main.asyncAfter(deadline: .now() + 120) { MainActor.assumeIsolated { self.refresh() } } }

    private func load(_ here: CLLocation) async {
        let place = try? await CLGeocoder().reverseGeocodeLocation(here).first
        let city = place?.locality ?? now?.city ?? "Here"
        let url = String(format: "https://api.open-meteo.com/v1/forecast?latitude=%.2f&longitude=%.2f", here.coordinate.latitude, here.coordinate.longitude)
            + "&current=temperature_2m,weather_code,is_day&hourly=temperature_2m,weather_code&daily=temperature_2m_max,temperature_2m_min&forecast_days=2&timezone=auto&timeformat=unixtime"
        do {
            let (data, _) = try await URLSession.shared.data(from: URL(string: url)!)
            now = try Forecast.parse(data, city: city)
            UserDefaults.standard.set(try? JSONEncoder().encode(now), forKey: "cardForecast")
        } catch { retry() }
    }
}

struct WeatherCard: View {
    @ObservedObject var w: Weather
    var look: Landscape?, style: WeatherStyle?   // set in the editor's previews, else what is on now
    @ObservedObject private var scenery = Scenery.shared
    var body: some View {
        let l = look ?? scenery.now, st = style ?? scenery.weather(l)
        TimelineView(.everyMinute) { t in
            Card(height: Look.weather, look: l) {
                if let f = w.now {
                    switch st {
                    case .now:
                        WeatherScene(look: l, sky: Sky(code: f.code), day: f.isDay).id(l)
                        details(f, t.date, l).padding(.leading, 192).padding(.trailing, 20).padding(.vertical, 16)
                    case .words: WeatherWords(f: f, now: t.date, look: l)
                    case .day: WeatherDay(f: f, now: t.date, look: l)
                    case .picture: WeatherPicture(f: f, now: t.date, look: l)
                    }
                } else {
                    WeatherScene(look: l, sky: .partly, day: true).id(l)
                    Text(w.denied ? "Location is off" : "Getting the weather…").font(.system(size: 13))
                        .padding(.leading, 192).padding(.trailing, 16).frame(maxHeight: .infinity)
                }
            }
        }
        .cardClicks(.weather) {
            NSWorkspace.shared.open(w.denied ? URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")!
                                             : URL(fileURLWithPath: "/System/Applications/Weather.app"))
        }
        .accessibilityElement(children: .combine)
    }
    func details(_ f: Forecast, _ now: Date, _ l: Landscape) -> some View {
        return VStack(alignment: .leading, spacing: 0) {
            Text(f.city).font(.system(size: 13, weight: .medium)).lineLimit(1)
            Text("\(f.temp)°").font(l.display(44, .light)).tracking(l == .gold ? -4 : -1).frame(height: 47)
            Text(f.old(now) ?? "\(Sky(code: f.code).label), \(f.high)° / \(f.low)°")
                .font(.system(size: 12)).foregroundStyle(Look.muted).lineLimit(1).minimumScaleFactor(0.85)
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                ForEach(Array(f.hours.filter { $0.at > now }.prefix(4).enumerated()), id: \.offset) { i, h in
                    if i > 0 { Spacer(minLength: 0) }
                    VStack(spacing: 1) {
                        Text("\(Calendar.current.component(.hour, from: h.at))h").font(.system(size: 11)).foregroundStyle(Look.muted)
                        Text("\(h.temp)°").font(.system(size: 13))
                    }
                }
            }
        }
        .monospacedDigit()
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The theme's land under today's sky. Drawn once, nothing moves, so it costs no battery.
struct WeatherScene: View {
    let look: Landscape, sky: Sky, day: Bool
    enum Side { case left, right, full }
    var side = Side.left
    var body: some View {
        Canvas { full, size in
            var g = full
            if side == .right { g.translateBy(x: 180, y: 0) }
            let all = Path(CGRect(x: -180, y: 0, width: size.width + 180, height: size.height)), gold = look == .gold
            let grey = sky == .rain || sky == .storm || sky == .cloudy
            if !gold { g.fill(all, with: .color(Color(hex: Self.air(sky, day)))) }   // Gold has the glass as its sky
            if !day && !grey && sky != .fog && sky != .snow {
                for (x, y, r) in [(20, 26, 1.1), (44, 60, 0.8), (98, 22, 1.2), (118, 50, 0.8), (142, 30, 1.0), (30, 68, 0.7)] as [(CGFloat, CGFloat, CGFloat)] {
                    g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(Color(hex: 0xF4F1E6)))
                }
            }
            if gold { Draw.sunrise(g, day: day, hidden: grey || sky == .snow) }
            else if !grey && sky != .snow {
                let disc = Path(ellipseIn: CGRect(x: 51, y: 33, width: 38, height: 38))
                if day { g.fill(disc, with: .color(Color(hex: 0xF6E3BD))) }
                else { g.fill(disc.subtracting(Path(ellipseIn: CGRect(x: 61, y: 27, width: 36, height: 36))), with: .color(Color(hex: 0xF3E9CF))) }
            }
            // land
            look.weatherLand(g, snow: sky == .snow)
            if !day && !gold { g.fill(all, with: .color(Color(hex: 0x0E2029).opacity(0.42))) }
            // weather
            let pale = Color(hex: day ? 0xF4F1E6 : 0xA9BBBD), dark = Color(hex: day ? 0xC3CFCA : 0x5F7579)
            switch sky {
            case .clear: break
            case .partly: Self.cloud(g, 78, 62, 0.9, pale)
            case .cloudy: Self.cloud(g, 92, 46, 1.0, dark); Self.cloud(g, 22, 62, 1.15, pale)
            case .fog:
                for (x, y, w, h, o) in [(-14, 84, 104, 9, 0.6), (58, 97, 124, 8, 0.65), (-20, 109, 84, 7, 0.55), (104, 112, 66, 7, 0.5)] as [(CGFloat, CGFloat, CGFloat, CGFloat, Double)] {
                    g.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: h / 2), with: .color(pale.opacity(o)))
                }
            case .rain, .storm:
                Self.cloud(g, 92, 42, 1.0, dark); Self.cloud(g, 24, 54, 1.15, sky == .storm ? dark : pale)
                var drops = Path()
                for (x, y) in [(36, 66), (56, 74), (76, 66), (30, 90), (50, 98), (70, 90), (104, 56), (124, 64), (98, 82), (118, 90), (138, 78)] as [(CGFloat, CGFloat)] {
                    drops.move(to: CGPoint(x: x, y: y)); drops.addLine(to: CGPoint(x: x - 4, y: y + 12))
                }
                if side == .full { drops.addPath(drops, transform: CGAffineTransform(translationX: 176, y: 30)) }
                g.stroke(drops, with: .color(Color(hex: 0xDCEBE8).opacity(0.85)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                if sky == .storm { g.fill(svg("M88 50L74 78H85L78 100L102 70H90L98 50Z"), with: .color(Color(hex: 0xF6D98F))) }
            case .snow:
                Self.cloud(g, 92, 42, 1.0, dark); Self.cloud(g, 24, 54, 1.15, pale)
                for (x, y, r) in [(34, 70, 2), (56, 78, 1.6), (78, 68, 2), (28, 96, 1.6), (48, 104, 2), (72, 96, 1.6), (104, 60, 1.8), (124, 70, 2), (100, 86, 1.6), (120, 98, 1.8), (142, 82, 1.6)] as [(CGFloat, CGFloat, CGFloat)] {
                    g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(.white))
                    if side == .full { g.fill(Path(ellipseIn: CGRect(x: x + 176 - r, y: y + 26 - r, width: 2 * r, height: 2 * r)), with: .color(.white)) }
                }
            }
        }
        .mask(LinearGradient(stops: side == .left ? [.init(color: .black, location: 0.36), .init(color: .clear, location: 0.54)]
                             : side == .right ? [.init(color: .clear, location: 0.56), .init(color: .black, location: 0.74)] : [.init(color: .black, location: 0)],
                             startPoint: .leading, endPoint: .trailing))
        .accessibilityHidden(true)
    }
    static func air(_ sky: Sky, _ day: Bool) -> UInt32 {
        if !day { return [.rain, .storm, .cloudy].contains(sky) ? 0x24393F : 0x1B3340 }
        return sky == .storm ? 0x4F696B : sky == .rain ? 0x769896 : sky == .cloudy ? 0x86A9A3 : sky == .snow ? 0x9DB8B8 : 0x8FBAB1
    }
    /// Flat cloud, 56 wide at s = 1, its base on y.
    static func cloud(_ g: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat, _ c: Color) {
        var p = Path(roundedRect: CGRect(x: 0, y: -14, width: 56, height: 14), cornerRadius: 7)
        p = p.union(Path(ellipseIn: CGRect(x: 8, y: -25, width: 22, height: 22))).union(Path(ellipseIn: CGRect(x: 21, y: -32, width: 27, height: 27)))
        g.fill(p.applying(CGAffineTransform(translationX: x, y: y).scaledBy(x: s, y: s)), with: .color(c))
    }
}

// MARK: - To-dos

struct Todo: Identifiable, Equatable { var id: String, text: String, time: String, done: Bool, own: Bool, color: NSColor? = nil, start: Date? = nil, end: Date? = nil, link: URL? = nil, remind = false }   // color = its calendar's; start = nil without a time

/// Pure rules, apart from the calendar, so they can be tested.
enum TodoRules {
    struct Own: Codable, Equatable { var id: String, text: String, time: String, doneOn: String?, day: String? }   // day = planned for later this week

    /// "Beers \ 17:30" → a task at 17:30. Also "Beers \ 17", "Beers / 17:30" and "17:30 Beers".
    static func split(_ s: String) -> (time: String, text: String) {
        let t = s.trimmingCharacters(in: .whitespaces)
        func at(_ h: Substring, _ m: Substring?) -> String? {
            guard let h = Int(h), h < 24, let m = Int(m ?? "0"), m < 60 else { return nil }
            return String(format: "%d:%02d", h, m)
        }
        if let m = t.wholeMatch(of: #/(.*\S)\s*\\\s*(\d{1,2})(?:\s*[:h.]\s*(\d{2}))?h?/#), let time = at(m.2, m.3) { return (time, String(m.1)) }
        if let m = t.wholeMatch(of: #/(.*\S)\s*\/\s*(\d{1,2})[:h.](\d{2})/#), let time = at(m.2, m.3) { return (time, String(m.1)) }   // minutes needed: "chapter 1/2" is no time
        if let m = t.wholeMatch(of: #/(\d{1,2})[:h.](\d{2})\s+(.+)/#), let time = at(m.1, m.2) { return (time, String(m.3)) }
        return ("", t)
    }
    /// Own tasks stay until done, and go the day after.
    static func keep(_ own: [Own], today: String) -> [Own] { own.filter { $0.doneOn == nil || $0.doneOn == today } }

    static func order(_ a: Todo, _ b: Todo) -> Bool { rank(a) < rank(b) }
    private static func rank(_ t: Todo) -> Int {   // all-day events, then by time, then tasks without a time
        let p = t.time.split(separator: ":").compactMap { Int($0) }
        return p.count == 2 ? 1 + p[0] * 60 + p[1] : t.own ? 9999 : 0
    }
    static func isGoogle(_ account: String) -> Bool { let a = account.lowercased(); return a.contains("google") || a.contains("gmail") }
    /// Calendars to read, from (id, account). Until the user picks: Google's if there are any, else all. Then all but the ones turned off.
    static func shown(_ all: [(id: String, account: String)], off: [String]?) -> Set<String> {
        if let off { return Set(all.map(\.id)).subtracting(off) }
        let google = all.filter { isGoogle($0.account) }
        return Set((google.isEmpty ? all : google).map(\.id))
    }
    /// An online account of any kind (iCloud, Google, Outlook…). Birthdays, holidays and the Mac's own calendars don't count.
    static func online(_ types: [EKSourceType]) -> Bool { types.contains { [.calDAV, .exchange, .mobileMe].contains($0) } }
    /// What the card says on a day with nothing on it.
    static func empty(_ access: Todos.Access, online: Bool, today: Bool) -> String {
        switch access {
        case .asking: "Waiting for Calendar access"
        case .off: "Turn on Calendar access to see today's events"
        case .on: !online ? "Connect a calendar" : today ? "Nothing planned today" : "Nothing planned"
        }
    }
    /// Where a click on the card goes: that day in Google Calendar, or Apple's app when Google isn't connected.
    static func page(google: Bool, _ day: Date, _ cal: Calendar = .current) -> URL {
        let c = cal.dateComponents([.year, .month, .day], from: day)
        return google ? URL(string: "https://calendar.google.com/calendar/r/day/\(c.year!)/\(c.month!)/\(c.day!)")! : URL(fileURLWithPath: "/System/Applications/Calendar.app")
    }
    /// A calendar added by link can be named after the whole link: show the site.
    static func name(_ title: String) -> String { title.hasPrefix("http") ? URL(string: title)?.host() ?? title : title }
    static func guests(done: Int, of n: Int) -> Int { n == 0 ? 5 : Int((Double(done) / Double(n) * 5).rounded()) }
}

@MainActor final class Todos: ObservableObject {
    @Published var days: [[Todo]] = Array(repeating: [], count: 7)   // today and the next six
    var items: [Todo] { days[0] }
    enum Access { case asking, on, off }
    @Published var access = Access.asking
    @Published var calendars: [EKCalendar] = []
    var google: [EKCalendar] { calendars.filter { TodoRules.isGoogle($0.source?.title ?? "") } }
    var online: Bool { TodoRules.online(calendars.compactMap { $0.source?.sourceType }) }
    var shown: Set<String> { TodoRules.shown(calendars.map { ($0.calendarIdentifier, $0.source?.title ?? "") }, off: d.stringArray(forKey: "cardCalendarsOff")) }
    private var store = EKEventStore()
    private let d = UserDefaults.standard
    private var started = false
    private var own: [TodoRules.Own] {
        get { d.data(forKey: "cardTasks").flatMap { try? JSONDecoder().decode([TodoRules.Own].self, from: $0) } ?? [] }
        set { d.set(try? JSONEncoder().encode(newValue), forKey: "cardTasks") }
    }
    private var ticks: [String] {   // calendar events ticked today
        get { d.string(forKey: "cardTicksDay") == today ? d.stringArray(forKey: "cardTicks") ?? [] : [] }
        set { d.set(newValue, forKey: "cardTicks"); d.set(today, forKey: "cardTicksDay") }
    }
    private var today: String { key(0) }
    private func key(_ i: Int) -> String { let c = Calendar.current.dateComponents([.year, .month, .day], from: Self.day(i)); return "\(c.year!)-\(c.month!)-\(c.day!)" }
    static func day(_ i: Int) -> Date { let cal = Calendar.current; return cal.date(byAdding: .day, value: i, to: cal.startOfDay(for: Date()))! }

    func start() {
        guard !started else { return }
        started = true
        for n in [Notification.Name.EKEventStoreChanged, .NSCalendarDayChanged] {
            NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { _ in MainActor.assumeIsolated { self.reload() } }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { self.reload() } }
        reload()
        Task { @MainActor in
            let ok = (try? await store.requestFullAccessToEvents()) ?? false
            access = ok ? .on : .off
            store = EKEventStore()   // start fresh now that access is given
            reload()
            Logger(subsystem: "com.iacopobellavite.MiniIsland", category: "cards")
                .notice("calendar access \(ok), calendars \(self.calendars.count), google \(self.google.count), today \(self.items.filter { !$0.own }.count), week \(self.days.joined().filter { !$0.own }.count), with a video link \(self.days.joined().filter { $0.link != nil }.count)")
        }
        let t = Timer(timeInterval: 5 * 60, repeats: true) { _ in MainActor.assumeIsolated { self.store.refreshSourcesIfNecessary(); self.reload() } }   // asks Google for news
        t.tolerance = 60
        RunLoop.main.add(t, forMode: .common)
    }
    func reload() {
        let kept = TodoRules.keep(own, today: today)
        if kept != own { own = kept }
        let cal = Calendar.current, keys = (0..<7).map(key)
        var week = [[Todo]](repeating: [], count: 7)
        for o in kept {
            let i = o.day.flatMap(keys.firstIndex) ?? 0, p = o.time.split(separator: ":").compactMap { Int($0) }   // a day that has passed = today
            week[i].append(Todo(id: o.id, text: o.text, time: o.time, done: o.doneOn != nil, own: true,
                                start: p.count == 2 ? cal.date(bySettingHour: p[0], minute: p[1], second: 0, of: Self.day(i)) : nil))
        }
        if EKEventStore.authorizationStatus(for: .event) == .fullAccess {
            calendars = store.calendars(for: .event).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            let on = shown, use = calendars.filter { on.contains($0.calendarIdentifier) }, ticked = ticks
            // No calendar left on = no events (an empty list would mean "all" to EventKit).
            let events = use.isEmpty ? [] : store.events(matching: store.predicateForEvents(withStart: Self.day(0), end: Self.day(7), calendars: use)).filter { $0.status != .canceled }
            for i in 0..<7 {
                let from = Self.day(i), to = Self.day(i + 1)
                var seen = Set<String>()
                for e in events where e.startDate < to && (e.endDate > from || e.startDate >= from) {
                    let title = (e.title ?? "").trimmingCharacters(in: .whitespaces), c = cal.dateComponents([.hour, .minute], from: e.startDate)
                    let timed = !e.isAllDay && e.startDate >= from, time = timed ? String(format: "%d:%02d", c.hour!, c.minute!) : ""
                    guard !title.isEmpty, seen.insert(time + title.lowercased()).inserted else { continue }   // same event in two calendars
                    let id = time + "|" + title
                    week[i].append(Todo(id: id, text: title, time: time, done: i == 0 && ticked.contains(id), own: false, color: e.calendar.color,
                                        start: timed ? e.startDate : nil, end: timed ? e.endDate : nil, link: timed ? Meetings.link([e.url?.absoluteString, e.location, e.notes]) : nil,
                                        remind: timed && e.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } != true))
                }
            }
        }
        for i in 0..<7 { week[i].sort(by: TodoRules.order) }
        if week != days { days = week }
    }
    func show(_ c: EKCalendar, _ on: Bool) {
        var s = shown
        if on { s.insert(c.calendarIdentifier) } else { s.remove(c.calendarIdentifier) }
        d.set(calendars.map(\.calendarIdentifier).filter { !s.contains($0) }, forKey: "cardCalendarsOff")
        reload(); objectWillChange.send()
    }
    static var open: (URL) -> Void = { NSWorkspace.shared.open($0) }   // replaced in tests
    var calendarName: String { google.isEmpty ? "Calendar" : "Google Calendar" }
    func openCalendar(_ i: Int = 0) { Self.open(TodoRules.page(google: !google.isEmpty, Self.day(i))) }
    /// Calendars by account, Google first.
    var accounts: [(name: String, calendars: [EKCalendar])] {
        Dictionary(grouping: calendars) { $0.source?.title ?? "Other" }.map { (name: $0.key, calendars: $0.value) }
            .sorted { (TodoRules.isGoogle($0.name) ? 0 : 1, $0.name) < (TodoRules.isGoogle($1.name) ? 0 : 1, $1.name) }
    }
    static func openAccounts() { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Internet-Accounts-Settings.extension")!) }
    static func openPrivacy() { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!) }

    func toggle(_ t: Todo) {
        if t.own { own = own.map { var o = $0; if o.id == t.id { o.doneOn = t.done ? nil : today }; return o } }
        else { ticks = t.done ? ticks.filter { $0 != t.id } : ticks + [t.id] }
        reload()
    }
    func add(_ s: String, day i: Int = 0) {
        let (time, text) = TodoRules.split(s)
        guard !text.isEmpty else { return }
        own.append(.init(id: UUID().uuidString, text: text, time: time, doneOn: nil, day: i == 0 ? nil : key(i)))
        reload()
    }
    func remove(_ t: Todo) { own.removeAll { $0.id == t.id }; reload() }
}

struct TodoCard: View {
    @ObservedObject var s: Todos
    var look: Landscape?, style: TodoStyle?   // set in the editor's previews, else what is on now
    @ObservedObject private var scenery = Scenery.shared
    @State private var adding = false
    @State private var draft = ""
    @State private var day = 0   // the day picked in the week style
    @FocusState private var typing: Bool
    var body: some View {
        let l = look ?? scenery.now, st = style ?? scenery.todo(l), d = st == .week ? day : 0
        let items = s.days[d], done = items.filter(\.done).count
        Card(height: Look.todo, look: l) {
            if st == .trail { TrailScene(look: l, here: Trail.here(items)).id(l) }
            else { TodoScene(look: l, guests: d > 0 ? 0 : TodoRules.guests(done: done, of: items.count)).id(l) }
            VStack(alignment: .leading, spacing: 6) {
                header(l, d, items, done).frame(height: 30).padding(.leading, 20).padding(.trailing, 16)
                if st == .week { WeekStrip(s: s, look: l, day: $day) }
                if items.isEmpty { note(d) }
                else {
                    switch st {
                    case .list: rows(items, l, 0, 155)   // 5 rows, the rest scrolls
                    case .week: rows(items, l, d, 93)    // 3 rows
                    case .day: TimelineView(.everyMinute) { t in TodoDay(s: s, look: l, now: t.date) }
                    case .trail: TrailStops(s: s, look: l)
                    }
                }
            }
            .padding(.top, 14)
        }
        .cardClicks(.todo) { if !adding { s.openCalendar(d) } }   // date, landscape, empty space; tasks and buttons keep their own click
        .accessibilityAction(named: Text("Open \(s.calendarName)")) { s.openCalendar(d) }
        .task(id: day) {   // back to today after a while
            guard day != 0, (try? await Task.sleep(for: .seconds(90))) != nil, !adding else { return }
            day = 0
        }
    }
    func header(_ l: Landscape, _ d: Int, _ items: [Todo], _ done: Int) -> some View {
        HStack(spacing: 10) {
            if adding {
                TextField("", text: $draft, prompt: Text("New task \\ 17:30").foregroundStyle(Look.muted))
                    .textFieldStyle(.plain).font(.system(size: 14)).tint(l.accent).focused($typing)
                    .onSubmit { if draft.trimmingCharacters(in: .whitespaces).isEmpty { adding = false } else { s.add(draft, day: d); draft = ""; typing = true } }
                    .onExitCommand { adding = false; draft = "" }
                    .overlay(alignment: .bottom) { l.accent.frame(height: 1).offset(y: 4) }
            } else {
                TimelineView(.everyMinute) { _ in
                    Text(Todos.day(d), format: Date.FormatStyle(locale: Locale(identifier: "en_GB")).weekday(.wide).day()).font(l.display(17, .semibold))
                }
                .help("Open \(s.calendarName)")
            }
            Spacer(minLength: 0)
            if !items.isEmpty {
                Text(d > 0 ? "\(items.count) planned" : done == items.count ? "All done" : "\(done) of \(items.count)")
                    .font(.system(size: 13)).foregroundStyle(Look.muted).fixedSize()
            }
            Button {
                adding.toggle(); draft = ""
                CardPanel.todo?.makeKey()   // the panel only takes the keyboard for this
                DispatchQueue.main.async { typing = adding }
            } label: {
                Image(systemName: adding ? "xmark" : "plus").font(.system(size: 12, weight: .semibold)).foregroundStyle(l.accent)
                    .frame(width: 28, height: 28).background(.white.opacity(0.14), in: Circle()).contentShape(Circle())
            }
            .buttonStyle(.plain).accessibilityLabel(adding ? "Cancel" : "Add a task")
        }
    }
    func note(_ d: Int) -> some View {
        Button {
            if s.access == .off { Todos.openPrivacy() } else if s.access == .on && !s.online { Todos.openAccounts() } else { s.openCalendar(d) }
        } label: {
            Text(TodoRules.empty(s.access, online: s.online, today: d == 0))
                .font(.system(size: 14)).foregroundStyle(Look.muted)
        }
        .buttonStyle(.plain).padding(.horizontal, 20).padding(.top, 6)
    }
    func rows(_ items: [Todo], _ l: Landscape, _ d: Int, _ height: CGFloat) -> some View {
        ScrollViewReader { r in
            ScrollView {
                VStack(spacing: 0) { ForEach(items) { TodoRow(s: s, t: $0, look: l, later: d > 0).padding(.horizontal, 20).id($0.id) } }
            }
            .scrollIndicators(.never).frame(height: height)
            .onAppear { show(r, items, height) }
            .onChange(of: items.count) { show(r, items, height) }
        }
        .id(d)
    }
    /// With more than fit, start from the first one still open.
    func show(_ r: ScrollViewProxy, _ items: [Todo], _ height: CGFloat) {
        if CGFloat(items.count) * 31 > height, let t = items.first(where: { !$0.done }) { r.scrollTo(t.id, anchor: .top) }
    }
}

/// The circle (a square in Gold) in front of a task: its calendar's colour, lightened so it shows on the glass.
struct Tick: View {
    let t: Todo, look: Landscape
    var later = false   // another day: nothing to tick yet
    var body: some View {
        let ring = t.color?.usingColorSpace(.sRGB)?.blended(withFraction: 0.4, of: .white).map(Color.init(nsColor:)) ?? Color(hex: 0xE6ECE2).opacity(0.75)
        ZStack {
            if t.done {
                if look == .gold { RoundedRectangle(cornerRadius: 4).fill(look.accent) } else { Circle().fill(look.accent) }
                Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Color(hex: 0x33190D))
            } else if later { Circle().fill(ring).frame(width: 8, height: 8) } 
            else if look == .gold { RoundedRectangle(cornerRadius: 4).strokeBorder(ring, lineWidth: 1.6) } else { Circle().strokeBorder(ring, lineWidth: 1.6) }
        }
        .frame(width: 16.5, height: 16.5)
    }
}

struct TodoRow: View {
    let s: Todos, t: Todo, look: Landscape
    var later = false, height: CGFloat = 31
    var body: some View {
        Button { if !later { s.toggle(t) } } label: {
            HStack(spacing: 10) {
                Tick(t: t, look: look, later: later)
                Text(t.text).strikethrough(t.done).foregroundStyle(t.done ? Look.muted : Look.ink).lineLimit(1)
                Spacer(minLength: 0)
                Text(t.time).font(.system(size: 13)).monospacedDigit().foregroundStyle(Look.muted)
            }
            .font(.system(size: 14)).frame(height: height).contentShape(Rectangle())
        }
        .buttonStyle(.plain).todoItem(s, t)
    }
}
extension View {
    /// Tooltip, VoiceOver and right-click of a task, the same in every style.
    func todoItem(_ s: Todos, _ t: Todo) -> some View {
        help(t.text).accessibilityLabel("\(t.text) \(t.time)").accessibilityValue(t.done ? "Done" : "To do")
            .contextMenu {
                if t.own { Button("Remove") { s.remove(t) } } else { Button("Open \(s.calendarName)") { s.openCalendar() } }
                Button("Edit card…") { CardEditor.open(.todo) }
            }
    }
}

/// The theme's land under the tasks. More guests arrive as they get done.
struct TodoScene: View {
    let look: Landscape, guests: Int
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        ZStack {
            Canvas { g, _ in look.todoLand(g) }
            ForEach(Landscape.farFirst, id: \.self) { i in Canvas { g, _ in look.guest(i, g) }.opacity(i < guests ? 1 : 0) }
        }
        .animation(reduce ? nil : .easeInOut(duration: 0.6), value: guests)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

// MARK: - Windows on the desktop

final class CardPanel: NSPanel {
    static weak var todo: CardPanel?
    override var canBecomeKey: Bool { true }
}
final class CardHost<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }   // one click is enough, whatever app is in front
}

@MainActor enum Cards {
    static let weather = Weather(), todos = Todos()
    static var live = true   // off = no calendar, location or network, for tests with sample data
    private(set) static var panels: [String: CardPanel] = [:]

    static func start() {
        layout()
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { if Set(panels.keys) != wanted { layout() } else if live && pref("meetings") { todos.start() }; Scenery.shared.update() }
        }
    }
    private static var wanted: Set<String> { Set(["weatherCard", "todoCard"].filter(pref)) }

    /// Right edge of the notch screen, below the menu bar, 16 pt margins like Apple's widgets. One card off = the other moves up.
    static func layout() {
        guard let sc = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main else { return }
        for k in panels.keys where !wanted.contains(k) { panels.removeValue(forKey: k)?.orderOut(nil) }
        var top = sc.visibleFrame.maxY - Look.gap
        for (key, h) in [("weatherCard", Look.weather), ("todoCard", Look.todo)] where wanted.contains(key) {
            let p = panels[key] ?? make(key)
            panels[key] = p
            p.setFrame(NSRect(x: sc.visibleFrame.maxX - Look.gap - Look.width, y: top - h, width: Look.width, height: h), display: true)
            p.orderFrontRegardless()
            top -= h + Look.gap
        }
        if live && wanted.contains("weatherCard") { weather.start() }
        if live && (wanted.contains("todoCard") || pref("meetings")) { todos.start() }
    }
    private static func make(_ key: String) -> CardPanel {
        let p = CardPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)) + 2)   // same level as Apple's widgets, under every window
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false   // its shadow draws a hard dark rim
        p.becomesKeyOnlyIfNeeded = true; p.hidesOnDeactivate = false; p.isReleasedWhenClosed = false
        if key == "todoCard" { p.contentView = CardHost(rootView: TodoCard(s: todos)); CardPanel.todo = p }
        else { p.contentView = CardHost(rootView: WeatherCard(w: weather)) }
        return p
    }
}

/// Settings → Desktop cards and Calendars.
struct CardSettings: View {
    @AppStorage("weatherCard") private var weather = true
    @AppStorage("todoCard") private var todo = true
    @AppStorage("sceneEvery") private var every: Landscape.Every = .day
    @ObservedObject private var s = Cards.todos
    @ObservedObject private var scenery = Scenery.shared
    var body: some View {
        Section("Desktop cards") {
            Toggle(isOn: $weather) { Text("Weather card"); Text("Where you are now, from Open-Meteo") }
            Toggle(isOn: $todo) { Text("To-do card"); Text("Today's events, plus the tasks you add with +") }
            if weather || todo {
                Picker("Change theme", selection: $every) { ForEach(Landscape.Every.allCases) { Text($0.label).tag($0) } }.pickerStyle(.segmented)
                ThemeThumbs()
                LabeledContent("Card styles") { Text("Double-click a card on the desktop") }
            }
        }
        if todo {
            Section {
                if s.access == .off {
                    LabeledContent { Button("Allow…") { Todos.openPrivacy() } } label: { Text("Calendar access is off"); Text("MiniIsland can't see your events") }
                }
                ForEach(s.accounts, id: \.name) { a in
                    DisclosureGroup {
                        ForEach(a.calendars, id: \.calendarIdentifier) { c in
                            Toggle(isOn: Binding(get: { s.shown.contains(c.calendarIdentifier) }, set: { s.show(c, $0) })) {
                                HStack(spacing: 8) { Circle().fill(Color(nsColor: c.color)).frame(width: 9, height: 9); Text(TodoRules.name(c.title)).lineLimit(1) }
                            }
                        }
                    } label: {
                        LabeledContent(a.name) { Text("\(a.calendars.filter { s.shown.contains($0.calendarIdentifier) }.count) of \(a.calendars.count)").monospacedDigit() }
                    }
                }
                LabeledContent {
                    Button("Add account…") { Todos.openAccounts() }
                } label: { Text("Accounts"); Text("Google, iCloud, Outlook and others, added in System Settings") }
            } header: { Text("Calendars in the to-do card") }
        }
    }
}

/// Click = keep this one. While themes rotate, the ring shows the one on now.
struct ThemeThumbs: View {
    @AppStorage("scene") private var scene: Landscape = .steppe
    @AppStorage("sceneEvery") private var every: Landscape.Every = .day
    @ObservedObject private var scenery = Scenery.shared
    var width: CGFloat = 86
    var body: some View { HStack(spacing: 8) { ForEach(Landscape.allCases) { thumb($0) } } }
    func thumb(_ l: Landscape) -> some View {
        Button { scene = l; every = .never; scenery.update() } label: {
            VStack(spacing: 5) {
                TodoScene(look: l, guests: 5).frame(width: 344, height: 344).scaleEffect(width / 344, anchor: .bottom)
                    .frame(width: width, height: 44, alignment: .bottom).background(l.tint).clipShape(RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(scenery.now == l ? Color.accentColor : .clear, lineWidth: 2.5))
                Text(l.label).font(.system(size: 11))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel("Theme \(l.label)").accessibilityAddTraits(scenery.now == l ? .isSelected : [])
    }
}
