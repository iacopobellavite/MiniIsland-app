// MiniIsland — design A "Compact Pill": a small Dynamic Island around the MacBook notch.
// Spotify or Apple Music. Idle = invisible, playing = pill widens, hover = music beside the notch + window chips under it.
// Right-click = Quit + Theme (dark / light / glass) + Trackpad gestures on/off + Launch at login (on by default). 4 fingers: swipe up/down = Mac volume,
// left/right = next/previous song, tap = play/pause. Tap the song = open the music app.
// Thin progress line across the card: hover = times, click/drag = jump.
// Drag a file to the notch = "wings" open beside it (only during the drag): left AirDrop | right Keep. Kept files = the shelf.
// Timer: right-click → Timer → 5/10/25/45 min or any other; it survives a restart and Kevin tells you when it is over. Ring beside the notch while it runs; hover = pause, +5, stop.
// Two things at once (music + timer/shelf) = the second one gets a small circle right of the pill, like the iPhone.
// Desktop cards (weather, to-dos) live in Cards.swift. "Claude finished" = Claude.swift, Kevin the cat = Critter.swift. The eye in the menu bar (keep the Mac on) = Awake.swift.
// Meetings (Kevin 5 min before, Join) = Meetings.swift. Screenshots, battery, headphones, quick to-do = Extras.swift.
// Allow or Deny Claude from the notch = Answers.swift. New versions = Updates.swift.
// Right-click → Settings…: a switch for every feature. First launch: Kevin gives a tour (Tour.swift). Claude Code's settings = Hooks.swift.
// No notch (older Macs, an external screen): the same island in the middle of the menu bar, invisible until something happens.
import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ServiceManagement

// MARK: - Motion (tune here; calm UI guide §6: short spring with a little bounce in, quicker calm exit)

enum Motion {
    static let open = Animation.spring(duration: 0.55, bounce: 0.32)             // bouncy arrival, Apple's default pace
    static let close = Animation.smooth(duration: 0.70)                          // calm, no bounce
    static let reduced = Animation.easeInOut(duration: 0.2)                      // Reduce Motion on
    static let contentIn = Animation.easeOut(duration: 0.28).delay(0.10)         // content after the shape
    static let contentOut = Animation.easeIn(duration: 0.22)
    static let songRow: CGFloat = 42                                             // song row height (taller than the notch)
    static let press: CGFloat = 0.94                                             // button press scale
    static let side: CGFloat = 140                                               // music area each side of the notch
    static let dropRadius: CGFloat = 22                                          // drop wings: island corner
    static let dropInset: CGFloat = 8                                            // gap island → wings; wing corner = 22 − 8 (concentric)
}

let amber = Color(red: 0.91, green: 0.77, blue: 0.42)                            // calm pastel yellow text (#E8C46A)

/// A Settings switch (UserDefaults key), on unless turned off.
func pref(_ key: String) -> Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

// MARK: - Theme (right-click → Theme). Idle stays black to match the hardware notch. Glass = no background.

enum Theme: String, CaseIterable, Identifiable {
    case dark, light, glass
    var id: Self { self }
    var label: String { rawValue.capitalized }
    var ink: Color { self == .light ? .black : .white }                          // titles, icons
    var muted: Color { self == .light ? Color(white: 0.4) : .gray }              // artist, hints
    var chip: Color { self == .light ? Color(white: 0.88) : Color(white: 0.17, opacity: self == .glass ? 0.6 : 1) }
    var chipHover: Color { self == .light ? Color(white: 0.78) : Color(white: 0.3, opacity: self == .glass ? 0.7 : 1) }
    var chipFront: Color { self == .light ? .black : .white }
    var line: Color { self == .light ? Color(white: 0.35) : Color(white: 0.75) }
}

// MARK: - State

enum Mode { case idle, live, flash, expanded, drop, done, typing }
enum Kind { case meeting, music, timer, shelf }
enum DropSide { case airDrop, keep }   // which wing the dragged file is over   // what the pill / bubble shows, in priority order
enum Flash: Equatable { case volume(Int), skip(next: Bool), play(Bool), note(String, String, warn: Bool = false) }   // brief feedback after a trackpad gesture

@MainActor final class Island: ObservableObject {
    @Published var hovering = false
    @Published var playing = false
    @Published var title = ""
    @Published var artist = ""
    @Published var artwork: NSImage?
    @Published var notch = CGSize(width: 185, height: 32)
    @Published var hasNotch = true                       // else `notch` is a place in the middle of the menu bar
    /// Without a notch there is nothing to see until something happens.
    var bare: Bool { !hasNotch && mode == .idle && shown == nil && circles.isEmpty }
    @Published var palette: [Color] = [.green, .green]   // taken from the cover
    @Published var windows: [Win] = []                   // windows of the app in front
    @Published var front: UUID?                          // window currently in front
    @Published var hoverWin: UUID?                       // chip under the mouse
    @Published var trusted = true                        // Accessibility granted (needed for the chips)
    @Published var flash: Flash?                         // volume / skip feedback, ~1.2 s
    @Published var dragging = false                      // a file is being dragged near the notch
    @Published var dropSide: DropSide?                   // ...and which wing it is over
    // The timer is written down at each change, so it survives a restart. Over for more than an hour = forgotten.
    @Published var timerEnd = (UserDefaults.standard.object(forKey: "timerEnd") as? Date).flatMap { $0.timeIntervalSinceNow > -3600 ? $0 : nil } {   // running timer
        didSet { UserDefaults.standard.set(timerEnd, forKey: "timerEnd") }
    }
    @Published var paused = UserDefaults.standard.object(forKey: "timerPaused") as? Double {   // seconds left while paused
        didSet { UserDefaults.standard.set(paused, forKey: "timerPaused") }
    }
    @Published var timeUp = false                        // "Time's up" for 3 s
    @Published var shelf: [URL] = (UserDefaults.standard.stringArray(forKey: "shelf") ?? [])
        .map { URL(fileURLWithPath: $0) }.filter { FileManager.default.fileExists(atPath: $0.path) } {
        didSet { UserDefaults.standard.set(shelf.map(\.path), forKey: "shelf") }
    }
    @Published var news: [News] = []                     // waiting to be shown
    @Published var shown: News?                          // the one Kevin tells now
    var shownUntil = Date.distantPast, shownAt = Date.distantPast
    @Published var onCritter = false                     // mouse on Kevin, or he is saying it by himself
    @Published var leaving = false                       // Kevin is on his way out
    @Published var act: Kevin.Act?                       // his number on now (Acts.swift)
    var elsewhere = false                                // since cloud news came, you have been away from Cowork and Chat
    @Published var near = false                          // mouse close to him while he naps
    var actAt = Date.distantPast, idleAt = Date.distantPast, nextAct = Date.distantPast, bag: [Kevin.Act] = [], last: Kevin.Act?, walked = false, napped = false
    func leave() {
        guard shown != nil, !leaving else { return }
        leaving = true; shownUntil = Date().addingTimeInterval(act == nil ? look.leaves : 0.4)
    }
    /// Seconds a meeting or the timer is said aloud. After that a meeting makes room for other news: its countdown stays beside the notch.
    static let speech = 12.0
    /// The next news. Kevin can stay for hours, so something more urgent goes before him; he comes back after it.
    func nextNews() {
        let top = news.map(\.rank).max(), said = shown?.kind == .meeting && Date().timeIntervalSince(shownAt) > Self.speech
        guard !(shown != nil && leaving), let i = news.firstIndex(where: { n in
            shown.map { c in said || n.rank > c.rank || n.project == c.project && c.request == nil } ?? (n.rank == top)
        }) else { return }
        let n = news.remove(at: i)
        if let c = shown, n.project != c.project, c.kind != .meeting { news.insert(c, at: 0) }   // newer news from the same project replaces the old one
        leaving = false; act = nil; walked = false; napped = false; near = false; bag = []
        shownAt = Date(); idleAt = shownAt.addingTimeInterval(n.show.enters); nextAct = shownAt.addingTimeInterval(20); shownUntil = .distantFuture; shown = n
    }
    @Published var typing = false                        // the quick to-do field is open...
    @Published var typingTimer = false                   // ...to set a timer
    @Published var meeting: Todo?                        // from 5 min before to 5 min after its start
    var draggingOut = false                              // a file is being dragged out of the shelf
    var timerTotal = max(UserDefaults.standard.double(forKey: "timerTotal"), 1) { didSet { UserDefaults.standard.set(timerTotal, forKey: "timerTotal") } }
    var flashTask: Task<Void, Never>?
    var switcherRow: Bool { (windows.count > 1 || !trusted) && pref("chips") }
    var music: Bool { !title.isEmpty && pref("showMusic") }        // song row shown in the card
    var windowsApp: NSRunningApplication?
    var position = 0.0, positionDate = Date(), duration = 0.0

    var kinds: [Kind] { (meeting != nil ? [.meeting] : []) + (playing && pref("showMusic") ? [.music] : []) + (timerOn ? [.timer] : []) }
    var primary: Kind? { kinds.first }
    /// Small circles right of the notch or pill: the second activity and the shelf (always a circle: it never widens the notch).
    var circles: [Kind] { (kinds.count > 1 ? [kinds[1]] : []) + (shelf.isEmpty ? [] : [.shelf]) }
    var resting: Mode { timeUp ? .done : primary != nil ? .live : .idle }
    var mode: Mode { dragging ? .drop : typing ? .typing : hovering ? .expanded : flash != nil ? .flash : resting }

    /// Song progress 0…1, extrapolated from the player's last notification.
    var fraction: Double {
        guard duration > 0 else { return 0 }
        let t = position + (playing ? Date().timeIntervalSince(positionDate) : 0)
        return min(max(t / duration, 0), 1)
    }
    func seek(_ f: Double) {
        let t = f * duration
        Tunes.ask("set player position to \(t)")
        position = t; positionDate = Date()
    }

    // Timer
    var timerOn: Bool { timerEnd != nil || paused != nil }
    var timerLeft: Double { paused ?? max(timerEnd?.timeIntervalSinceNow ?? 0, 0) }
    var timerFraction: Double { min(timerLeft / timerTotal, 1) }
    func startTimer(_ minutes: Int) { startTimer(seconds: Double(minutes * 60)) }
    func startTimer(seconds: Double) {
        timerTotal = seconds; paused = nil; timerEnd = Date().addingTimeInterval(seconds)
        news.removeAll { $0.kind == .timer }
        if shown?.kind == .timer { leave() }
    }
    func pauseTimer() {
        if let p = paused { timerEnd = Date().addingTimeInterval(p); paused = nil } else { paused = timerLeft; timerEnd = nil }
    }
    func addFive() { timerTotal += 300; if let p = paused { paused = p + 300 } else { timerEnd = timerEnd?.addingTimeInterval(300) } }
    func stopTimer() { timerEnd = nil; paused = nil }
    func tickTimer() {
        guard let e = timerEnd, e <= Date() else { return }
        let took = Awake.short(timerTotal)
        stopTimer(); timeUp = true
        if pref("timerKevin") { news.removeAll { $0.kind == .timer }; news.append(News(kind: .timer, project: "timer", text: "Time's up: \(took)")) }
        if pref("timerSound") { NSSound(named: "Glass")?.play() }
        Task { try? await Task.sleep(for: .seconds(3)); timeUp = false }
    }

    func show(_ f: Flash, for seconds: Double = 1.2) {
        flash = f
        flashTask?.cancel()
        flashTask = Task { try? await Task.sleep(for: .seconds(seconds)); if !Task.isCancelled { flash = nil } }
    }

    var screen = NSRect.zero
    /// On the open island? (screen coordinates)
    func over(_ p: NSPoint) -> Bool { let z = size(.expanded); return NSRect(x: screen.midX - z.width / 2, y: screen.maxY - z.height, width: z.width, height: z.height + 2).contains(p) }
    func size(_ m: Mode) -> CGSize {
        switch m {
        case .idle: return notch
        case .live: return CGSize(width: notch.width + 80, height: notch.height)
        case .flash:
            if case .note = flash { return CGSize(width: notch.width + 230, height: notch.height) }
            return CGSize(width: notch.width + 120, height: notch.height)
        case .done: return CGSize(width: notch.width + 160, height: notch.height)
        case .typing: return CGSize(width: notch.width + 200, height: notch.height + 50)
        case .drop:   // wings: wide and barely taller than the notch; the targets run behind it
            let over = dropSide != nil
            return CGSize(width: notch.width + 376 + (over ? 8 : 0), height: notch.height + 20 + (over ? 4 : 0))
        case .expanded:
            // Music sits left/right of the notch; timer, shelf and window chips stack under it. Sized to what is shown.
            let row = switcherRow
            var w: CGFloat = music ? 2 * (Motion.side + 12) : row && windows.count > 1 ? 180 : 80
            if timerOn { w = max(w, timerLeft < 3600 ? 200 : 220) }
            if meeting != nil { w = max(w, 220) }
            if !shelf.isEmpty { w = max(w, min(CGFloat(shelf.count) * 74 + 70, 2 * (Motion.side + 12))) }
            var h = music ? Motion.songRow + (pref("progressLine") ? 10 : 0) : notch.height
            if timerOn { h += 36 }
            if meeting != nil { h += 36 }
            if !shelf.isEmpty { h += 76 }
            if row { h += 40 } else if timerOn || meeting != nil || !shelf.isEmpty { h += 8 } else { h += music ? 6 : 28 }
            return CGSize(width: notch.width + w, height: h)
        }
    }
}

// MARK: - Music: Spotify and Apple Music (notifications in, AppleScript out)

/// Settings → Music app. Spotify unless changed.
enum MusicApp: String, CaseIterable, Identifiable {
    case spotify, apple, both
    var id: Self { self }
    var label: String { switch self { case .spotify: "Spotify"; case .apple: "Apple Music"; case .both: "Both" } }
    var players: [Player] { switch self { case .spotify: [.spotify]; case .apple: [.apple]; case .both: [.spotify, .apple] } }
    static var chosen: MusicApp { UserDefaults.standard.string(forKey: "musicApp").flatMap(MusicApp.init) ?? .spotify }
}

/// Both take the same AppleScript commands and announce every play, pause and song change.
enum Player: String {
    case spotify = "Spotify", apple = "Music"
    var bundle: String { self == .spotify ? "com.spotify.client" : "com.apple.Music" }
    var news: Notification.Name { .init(self == .spotify ? "com.spotify.client.PlaybackStateChanged" : "com.apple.Music.playerInfo") }
    var isOpen: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: bundle).isEmpty }
}

@MainActor enum Tunes {
    static var now = Player.spotify   // the app the island shows and controls

    static var fake: ((Player, String) -> NSAppleEventDescriptor?)?   // tests only

    /// Only an open player is asked: "tell" would start a closed one (or one that is just quitting).
    @discardableResult static func ask(_ cmd: String, _ p: Player? = nil) -> NSAppleEventDescriptor? {
        if let fake { return fake(p ?? now, cmd) }
        guard cmd == "activate" || (p ?? now).isOpen else { return nil }
        var err: NSDictionary?
        return NSAppleScript(source: "tell application \"\((p ?? now).rawValue)\"\n\(cmd)\nend tell")?.executeAndReturnError(&err)
    }
    /// An open player to control: the current one, else the other if it is allowed.
    static func ready() -> Bool {
        let ok = MusicApp.chosen.players.filter(\.isOpen)
        if !ok.contains(now), let p = ok.first { now = p }
        return ok.contains(now)
    }

    static func watch(_ s: Island) {
        for p in [Player.spotify, .apple] {
            DistributedNotificationCenter.default().addObserver(forName: p.news, object: nil, queue: .main) { note in
                let i = note.userInfo ?? [:]
                MainActor.assumeIsolated { heard(p, i, s) }
            }
        }
        sync(s)
    }
    static func heard(_ p: Player, _ i: [AnyHashable: Any], _ s: Island) {
        let playing = (i["Player State"] as? String) == "Playing"
        guard MusicApp.chosen.players.contains(p), playing || p == now || !s.playing else { return }   // a pause in one doesn't hide the other
        let ms = (i[p == .spotify ? "Duration" : "Total Time"] as? NSNumber)?.doubleValue ?? 0
        let title = i["Name"] as? String ?? ""
        let changed = p != now || title != s.title || (i["Artist"] as? String ?? "") != s.artist
        now = p
        // Apple Music doesn't say where the song is: ask while it plays, else it stays where it was (it may be quitting).
        let at = p == .spotify ? i["Playback Position"] as? Double ?? 0
            : playing ? ask("get player position")?.doubleValue ?? 0 : changed ? 0 : s.fraction * s.duration
        show(s, title: title, artist: i["Artist"] as? String ?? "", playing: playing, position: at, duration: ms / 1000, changed: changed)
    }
    private static func show(_ s: Island, title: String, artist: String, playing: Bool, position: Double, duration: Double, changed: Bool) {
        s.playing = playing; s.position = position; s.duration = duration; s.positionDate = Date()
        s.artist = artist; s.title = title
        if changed { loadArtwork(s) }
    }

    /// At launch and when the setting changes: what is on right now, playing first. Never opens a player.
    static func sync(_ s: Island) {
        let get = "if player state is stopped then return {}\nset t to current track\nreturn {player state is playing, name of t, artist of t, player position, duration of t}"
        let found = MusicApp.chosen.players.filter(\.isOpen).compactMap { p in ask(get, p).flatMap { $0.numberOfItems == 5 ? (p, $0) : nil } }
        guard let (p, d) = found.first(where: { $0.1.atIndex(1)?.booleanValue == true }) ?? found.first else {
            now = MusicApp.chosen.players[0]
            return show(s, title: "", artist: "", playing: false, position: 0, duration: 0, changed: true)
        }
        now = p
        show(s, title: d.atIndex(2)?.stringValue ?? "", artist: d.atIndex(3)?.stringValue ?? "", playing: d.atIndex(1)?.booleanValue ?? false,
             position: d.atIndex(4)?.doubleValue ?? 0, duration: (d.atIndex(5)?.doubleValue ?? 0) / (p == .spotify ? 1000 : 1), changed: true)
    }

    static func loadArtwork(_ s: Island) {
        s.artwork = nil
        s.palette = now == .spotify ? [.green, .green] : [.pink, .pink]
        guard !s.title.isEmpty else { return }
        let title = s.title, p = now
        Task {
            var img: NSImage?
            if p == .spotify {
                if let str = ask("get artwork url of current track", p)?.stringValue, let url = URL(string: str),
                   let (data, _) = try? await URLSession.shared.data(from: url) { img = NSImage(data: data) }
            } else {
                for wait in [0, 1, 3] where img == nil {   // a streamed song's cover arrives a moment after the song
                    try? await Task.sleep(for: .seconds(wait))
                    guard s.title == title, now == p else { return }
                    img = ask("get raw data of artwork 1 of current track", p).flatMap { NSImage(data: $0.data) }
                }
            }
            guard let img, s.title == title, now == p else { return }   // the song may have changed meanwhile
            s.artwork = img
            let c = palette(of: img)
            if !c.isEmpty { s.palette = c }
        }
    }
}

/// Two vivid colours from the cover, for the equaliser.
func palette(of image: NSImage) -> [Color] {
    let n = 16
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8,
                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return [] }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(x: 0, y: 0, width: n, height: n))
    NSGraphicsContext.restoreGraphicsState()
    var px: [NSColor] = []
    for x in 0..<n { for y in 0..<n { if let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) { px.append(c) } } }
    let vivid = px.sorted { $0.saturationComponent * $0.brightnessComponent > $1.saturationComponent * $1.brightnessComponent }
    guard let a = vivid.first else { return [] }
    let b = vivid.first { abs($0.hueComponent - a.hueComponent) > 0.08 } ?? a
    return [a, b].map { Color(nsColor: NSColor(hue: $0.hueComponent, saturation: $0.saturationComponent,
                                               brightness: max($0.brightnessComponent, 0.65), alpha: 1)) }
}

// MARK: - Windows of the front app (needs Accessibility permission)

struct Win: Identifiable {
    let id = UUID()
    let title: String
    let el: AXUIElement
}

@MainActor enum Windows {
    static func refresh(_ s: Island) {
        s.windows = []
        s.trusted = AXIsProcessTrusted()
        guard s.trusted, let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(AXUIElementCreateApplication(app.processIdentifier),
                                            kAXWindowsAttribute as CFString, &value) == .success,
              let list = value as? [AXUIElement] else { return }
        s.windowsApp = app
        s.windows = list.compactMap { w in
            var t: CFTypeRef?
            AXUIElementCopyAttributeValue(w, kAXTitleAttribute as CFString, &t)
            guard let title = t as? String, !title.isEmpty else { return nil }
            return Win(title: title, el: w)
        }
        s.front = s.windows.first?.id   // AX lists windows front to back
    }

    static func focus(_ w: Win, in s: Island) {
        AXUIElementSetAttributeValue(w.el, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        AXUIElementPerformAction(w.el, kAXRaiseAction as CFString)
        s.windowsApp?.activate()
        s.front = w.id
    }
}

// MARK: - Views

struct IslandView: View {
    @ObservedObject var s: Island
    @ObservedObject var updates = Updates.shared
    @State private var pending: Task<Void, Never>?   // hover-to-switch, fires after a short pause
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("theme") private var theme: Theme = .dark
    // Read so the island redraws when a Settings switch changes.
    @AppStorage("showMusic") private var showMusic = true
    @AppStorage("progressLine") private var progressLine = true
    @AppStorage("chips") private var chipsOn = true
    @AppStorage("hoverSwitch") private var hoverSwitch = true
    var body: some View {
        let m = s.mode, size = s.size(m)
        let radius: CGFloat = m == .drop ? Motion.dropRadius : m == .expanded ? 18 : 12
        let shape = UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous)
        ZStack(alignment: .top) {
            ZStack(alignment: .top) {
                if m == .idle || theme == .dark || (theme == .glass && m == .typing) { shape.fill(.black).opacity(s.bare ? 0 : 1) }   // the field must be readable on any wallpaper
                else if theme == .light { shape.fill(.white) }
                // Glass: no background at all, only the content floats beside the notch (idle stays black).
                if m == .live { live.transition(contentTransition) }
                if m == .flash, let f = s.flash { flashView(f).transition(contentTransition) }
                if m == .expanded { card.transition(contentTransition) }
                if m == .drop { dropPill.transition(contentTransition) }
                if m == .done { doneView.transition(contentTransition) }
                if m == .typing { QuickView(notch: s.notch.height, theme: theme, timer: s.typingTimer).transition(contentTransition) }
            }
            .frame(width: size.width, height: size.height)
            .onDrop(of: [.fileURL], delegate: Wings(s: s, mid: size.width / 2))   // the whole island catches the file
            .clipShape(shape)
            .contentShape(shape)   // right-click still works where the glass theme draws nothing
            .contextMenu {
                Button("Quit MiniIsland") { NSApp.terminate(nil) }
                Divider()
                Button("New task…") { Quick.open() }
                Menu("Timer") {
                    ForEach([5, 10, 25, 45], id: \.self) { n in Button("\(n) min") { s.startTimer(n) } }
                    Button("Other…") { Quick.open(timer: true) }
                    if s.timerOn { Divider(); Button("Stop timer") { s.stopTimer() } }
                }
                Picker("Theme", selection: $theme) { ForEach(Theme.allCases) { Text($0.label).tag($0) } }
                Divider()
                Button("Settings…") { AppWindows.openSettings(s) }
                if let r = updates.found { Button("Update to \(r.version)") { Task { await updates.install(r) } } }
            }
            if let c = s.shown, [.idle, .live, .flash, .done].contains(m) { CritterView(n: c, s: s, pill: size.width) }
            // Second activity = small circle right of the pill (iPhone style).
            if m == .live || m == .idle {
                ForEach(Array(s.circles.enumerated()), id: \.element) { i, b in
                    let pushes = s.shown != nil && ![nil, .nap, .ski, .fish, .balloon, .change].contains(s.act)   // Kevin pushes the circles aside
                    TimelineView(Kevin.Clock(idle: s.idleAt, stays: true, still: !pushes, act: s.act, actAt: s.actAt)) { c in
                        let away = pushes ? Kevin.pushed(s.act, c.date.timeIntervalSince(s.actAt)) : 0
                        bubbleView(b).rotationEffect(.degrees(b == .shelf ? away * 4 : 0))
                            .offset(x: size.width / 2 + 6 + (s.notch.height - 4) / 2 + CGFloat(i) * (s.notch.height + 1) + away, y: 2)
                    }
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // The animation is read with the NEW mode: opening bounces, closing settles quickly.
        .animation(reduceMotion ? Motion.reduced : ([.expanded, .flash, .drop, .done, .typing].contains(m) ? Motion.open : Motion.close), value: m)
        .animation(reduceMotion ? Motion.reduced : Motion.open, value: s.dropSide)
        .animation(reduceMotion ? Motion.reduced : Motion.open, value: s.circles)
        .animation(Motion.reduced, value: s.bare)
    }

    /// Content fades in (with a slight grow from the notch) just after the shape opens; leaves fast.
    var contentTransition: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(
            insertion: .opacity.combined(with: .scale(scale: 0.9, anchor: .top)).animation(Motion.contentIn),
            removal: .opacity.animation(Motion.contentOut))
    }

    /// The pill shows its first activity: meeting, music (cover + bars) or timer (ring + time left).
    var live: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            HStack {
                switch s.primary ?? .music {
                case .meeting: Image(systemName: "calendar").foregroundStyle(theme.ink); Spacer(); if let t = s.meeting { let n = Meetings.left(t, Date()); Text(n > 0 ? "\(n)m" : "now").foregroundStyle(theme.ink) }
                case .music: Art(image: s.artwork, size: 18); Spacer(); Bars(colors: s.palette)
                case .timer: Ring(f: s.timerFraction); Spacer(); Text(short(s.timerLeft)).foregroundStyle(theme.ink)
                case .shelf: EmptyView()   // always a circle
                }
            }
            .font(.system(size: 12, weight: .medium).monospacedDigit())
            .padding(.horizontal, 12).frame(height: s.notch.height)
        }
    }

    func bubbleView(_ k: Kind) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            ZStack {
                Circle().fill(theme == .light ? Color.white : theme == .glass ? Color.clear : Color.black)
                if k == .timer { Ring(f: s.timerFraction) } else if k == .music { Art(image: s.artwork, size: 18) }
                else {
                    HStack(spacing: 1.5) { Image(systemName: "doc.on.doc").font(.system(size: s.shelf.count > 1 ? 9 : 11, weight: .medium)); if s.shelf.count > 1 { Text("\(s.shelf.count)").font(.system(size: 9.5, weight: .semibold).monospacedDigit()) } }
                        .foregroundStyle(theme.ink)
                }
            }
            .frame(width: s.notch.height - 4, height: s.notch.height - 4)
        }
    }

    var doneView: some View {
        HStack { Image(systemName: "hourglass"); Spacer(); Text("Time's up") }
            .font(.system(size: 12, weight: .medium)).foregroundStyle(amber)
            .padding(.horizontal, 14).frame(height: s.notch.height)
    }

    func short(_ t: Double) -> String { t >= 60 ? Awake.short(t) : "\(Int(t))s" }
    func clock(_ t: Double) -> String { let n = Int(t); return n < 3600 ? String(format: "%d:%02d", n / 60, n % 60) : String(format: "%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60) }

    /// Volume bar or skip icon, beside the notch, after a 4-finger swipe.
    func flashView(_ f: Flash) -> some View {
        HStack {
            switch f {
            case .volume(let v):
                Image(systemName: v == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill").foregroundStyle(theme.ink)
                Spacer()
                ZStack(alignment: .leading) {
                    Capsule().fill(theme.chip)
                    Capsule().fill(theme.ink).frame(width: 44 * CGFloat(v) / 100)
                }
                .frame(width: 44, height: 5).animation(.easeOut(duration: 0.15), value: v)
            case .skip(let next):
                Image(systemName: next ? "forward.fill" : "backward.fill").foregroundStyle(theme.ink)
                Spacer()
                Art(image: s.artwork, size: 18)
            case .note(let icon, let text, let warn):
                Group { if icon == "battery" { LowBattery() } else { Image(systemName: icon).font(.system(size: 14, weight: .medium)) } }.foregroundStyle(warn && theme != .light ? amber : theme.ink)
                Spacer(minLength: s.notch.width)
                Text(text).font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(warn && theme != .light ? amber : theme.ink).lineLimit(1).frame(maxWidth: 92, alignment: .trailing)
            case .play(let on):
                Image(systemName: on ? "play.fill" : "pause.fill").foregroundStyle(theme.ink)
                Spacer()
                Art(image: s.artwork, size: 18)
            }
        }
        .font(.system(size: 13)).padding(.horizontal, 14).frame(height: s.notch.height)
    }

    /// Shown only while a file is dragged near the notch: two wings from the top edge, behind the notch.
    /// Left = AirDrop, right = Keep; the one under the cursor lights up. Labels sit beside the notch.
    var dropPill: some View {
        let ear = (s.size(.drop).width - s.notch.width) / 2 - Motion.dropInset - 6
        return HStack(spacing: 6) {
            ForEach([true, false], id: \.self) { left in
                let k = Wings.side(left: left)
                if k == .airDrop {
                    wing("square.and.arrow.up", "AirDrop", on: s.dropSide == .airDrop, fill: .blue, text: .white, ear: ear, leading: left)
                } else {
                    wing("tray.and.arrow.down", "Keep", on: s.dropSide == .keep, fill: theme.chipFront,
                         text: theme == .light ? .white : .black, ear: ear, leading: left)
                }
            }
        }
        .padding(.horizontal, Motion.dropInset).padding(.bottom, Motion.dropInset)
    }

    func wing(_ icon: String, _ label: String, on: Bool, fill: Color, text: Color, ear: CGFloat, leading: Bool) -> some View {
        HStack(spacing: 6) { Image(systemName: icon); Text(label) }
            .font(.system(size: 13, weight: on ? .semibold : .medium)).foregroundStyle(on ? text : theme.muted)
            .frame(width: ear).frame(height: s.notch.height)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: leading ? .topLeading : .topTrailing)
            .background(UnevenRoundedRectangle(bottomLeadingRadius: Motion.dropRadius - Motion.dropInset,
                                               bottomTrailingRadius: Motion.dropRadius - Motion.dropInset, style: .continuous)
                .fill(on ? fill : theme.chip))
    }

    /// Running timer in the card: ring, time left, pause/resume, +5 min, stop.
    var timerRow: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            HStack(spacing: 8) {
                Ring(f: s.timerFraction)
                Text(clock(s.timerLeft)).font(.system(size: 15, weight: .medium).monospacedDigit())
                    .foregroundStyle(theme.ink).fixedSize().frame(minWidth: 50)
                roundButton(s.paused != nil ? "play.fill" : "pause.fill") { s.pauseTimer() }
                Button { s.addFive() } label: {
                    Text("+5").font(.system(size: 12, weight: .medium)).foregroundStyle(theme.ink)
                        .padding(.horizontal, 10).frame(height: 26).background(theme.chip, in: Capsule())
                }.buttonStyle(Press())
                roundButton("xmark") { s.stopTimer() }
            }
            .frame(height: 30)
        }
    }

    func roundButton(_ icon: String, _ action: @escaping @MainActor () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(theme.ink)
                .frame(width: 26, height: 26).background(theme.chip, in: Circle())
        }.buttonStyle(Press())
    }

    /// Kept files: click = open, drag out = use it (once dropped it leaves the shelf), right-click = Finder / remove.
    var shelfRow: some View {
        let row = HStack(spacing: 8) {
            ForEach(s.shelf, id: \.self) { tile($0) }
            Button("Clear") { s.shelf = [] }.buttonStyle(.plain)
                .font(.system(size: 11, weight: theme == .glass ? .medium : .regular))
                .foregroundStyle(theme == .glass ? Color.white : theme.muted)
                .padding(.horizontal, theme == .glass ? 10 : 0).frame(height: 24)
                .background(theme == .glass ? Color.black.opacity(0.75) : Color.clear, in: Capsule())   // readable on any wallpaper
                .padding(.leading, 4)
        }
        return ViewThatFits(in: .horizontal) {
            row
            ScrollView(.horizontal, showsIndicators: false) { row }
        }
        .padding(.horizontal, 12).frame(height: 70)
    }

    func tile(_ url: URL) -> some View {
        VStack(spacing: 2) {
            Thumb(url: url)
            Text(url.lastPathComponent).font(.system(size: 11)).foregroundStyle(theme.ink)
                .lineLimit(1).truncationMode(.middle).frame(width: 66)
        }
        .overlay(DragOut(url: url, s: s))
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityAction { NSWorkspace.shared.open(url) }
    }

    var card: some View {
        VStack(spacing: 0) {
            if !s.music {
                Color.clear.frame(height: s.notch.height)   // the physical notch
                if !s.switcherRow && !s.timerOn && s.meeting == nil && s.shelf.isEmpty {
                    HStack(spacing: 8) {
                        Text("Nothing playing")
                        plus
                    }
                    .font(.system(size: 11)).foregroundStyle(theme.muted).frame(height: 24)
                }
            } else {
                // Song on the left of the notch, controls + bars on the right.
                HStack(spacing: 0) {
                    Button { if pref("tapSpotify") { Tunes.ask("activate") } } label: {   // tap the song → open the music app
                        HStack(spacing: 8) {
                            Art(image: s.artwork, size: 34)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(s.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(theme.ink)
                                Text(s.artist).font(.system(size: 12)).foregroundStyle(theme.muted)
                            }
                            .lineLimit(1)
                        }
                        .frame(width: Motion.side, alignment: .leading)
                    }
                    .buttonStyle(Press())
                    Spacer(minLength: s.notch.width)
                    HStack(spacing: 2) {
                        ctrl("backward.fill", 16, "previous track")
                        ctrl(s.playing ? "pause.fill" : "play.fill", 21, "playpause")
                        ctrl("forward.fill", 16, "next track")
                        Bars(colors: s.palette, active: s.playing).scaleEffect(1.6).padding(.leading, 10)
                    }
                    .frame(width: Motion.side, alignment: .trailing)
                }
                .padding(.horizontal, 12).frame(height: Motion.songRow)
                if progressLine { Progress(s: s, theme: theme).padding(.horizontal, 12).frame(height: 10) }
            }
            if let t = s.meeting { MeetingRow(t: t, s: s, theme: theme).padding(.top, 6) }
            if s.timerOn { timerRow.padding(.top, 6) }
            if !s.shelf.isEmpty { shelfRow.padding(.top, 6) }
            if chipsOn { if !s.trusted { axHint.padding(.top, 6) } else if s.windows.count > 1 { chips.padding(.top, 6) } }
        }
    }

    /// Shown when the Accessibility permission is missing (macOS can drop it after an update).
    /// Opens the quick to-do.
    var plus: some View {
        Button { Quick.open() } label: {
            Image(systemName: "plus").font(.system(size: 10, weight: .semibold)).foregroundStyle(theme.ink).frame(width: 22, height: 22).background(theme.chip, in: Circle()).contentShape(Circle())
        }.buttonStyle(Press()).help("New task").accessibilityLabel("New task")
    }
    var axHint: some View {
        Button {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        } label: {
            Text("Turn on Accessibility to switch windows").font(.system(size: 11)).foregroundStyle(theme.muted).underline()
        }
        .buttonStyle(.plain).frame(height: 22)
    }

    /// One chip per window of the app in front (white = in front). Rest 0.3 s on a chip (a thin line fills
    /// meanwhile) or click it to bring that window forward. Centred under the notch; scrolls if too many.
    var chips: some View {
        let row = HStack(spacing: 6) {
            if let icon = s.windowsApp?.icon { Image(nsImage: icon).resizable().frame(width: 18, height: 18) }
            ForEach(s.windows) { w in chip(w) }
            plus
        }
        return ViewThatFits(in: .horizontal) {
            row
            ScrollView(.horizontal, showsIndicators: false) { row }
        }
        .padding(.horizontal, 12).frame(height: 26)
        .animation(.easeOut(duration: 0.15), value: s.hoverWin)
        .animation(.easeOut(duration: 0.15), value: s.front)
    }

    func chip(_ w: Win) -> some View {
        let isFront = w.id == s.front, hovered = w.id == s.hoverWin, filling = hovered && !isFront && hoverSwitch
        return Button { Windows.focus(w, in: s) } label: {
            Text(w.title).font(.system(size: 11)).foregroundStyle(isFront ? (theme == .light ? Color.white : Color.black) : theme.ink).lineLimit(1)
                .padding(.horizontal, 10).frame(maxWidth: 150).frame(height: 26)
                .background(isFront ? theme.chipFront : hovered ? theme.chipHover : theme.chip, in: Capsule())
                .overlay(alignment: .bottom) {
                    Capsule().fill(theme.line).frame(height: 2)
                        .scaleEffect(x: filling ? 1 : 0, anchor: .leading)
                        .animation(filling ? .linear(duration: 0.3) : nil, value: filling)
                        .padding(.horizontal, 10).padding(.bottom, 3)
                }
        }
        .buttonStyle(Press())
        .onHover { inside in
            pending?.cancel()
            if inside { s.hoverWin = w.id } else if s.hoverWin == w.id { s.hoverWin = nil }
            guard inside, !isFront, hoverSwitch else { return }
            pending = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(300))
                if !Task.isCancelled { Windows.focus(w, in: s) }
            }
        }
    }

    func ctrl(_ icon: String, _ size: CGFloat, _ cmd: String) -> some View {
        Button { Tunes.ask(cmd) } label: {
            Image(systemName: icon).font(.system(size: size)).foregroundStyle(theme.ink).frame(width: 27, height: 30)
        }.buttonStyle(Press())
    }
}

/// Thin song progress across the card; hover shows the times, click or drag to jump.
struct Progress: View {
    @ObservedObject var s: Island
    let theme: Theme
    @State private var hover = false
    @State private var scrub: Double?   // 0…1 while dragging
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let f = scrub ?? s.fraction
            HStack(spacing: 6) {
                time(f * s.duration, .leading)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(theme.chip)
                        Capsule().fill(s.palette[0]).frame(width: g.size.width * f)
                    }
                    .frame(height: hover || scrub != nil ? 5 : 3)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { scrub = min(max($0.location.x / max(g.size.width, 1), 0), 1) }
                        .onEnded { _ in if let f = scrub { s.seek(f) }; scrub = nil })
                }
                time(s.duration, .trailing)
            }
            .onHover { hover = $0 }
            .animation(.easeOut(duration: 0.15), value: hover)
        }
    }
    func time(_ t: Double, _ a: Alignment) -> some View {
        Text(String(format: "%d:%02d", Int(t) / 60, Int(t) % 60))
            .font(.system(size: 10).monospacedDigit()).foregroundStyle(theme.muted)
            .frame(width: 30, alignment: a).opacity(hover || scrub != nil ? 1 : 0)
    }
}

/// Timer ring: amber arc for the time left.
struct Ring: View {
    let f: Double
    var body: some View {
        ZStack {
            Circle().stroke(Color(white: 0.3), lineWidth: 2.2)
            Circle().trim(from: 0, to: f).stroke(amber, style: StrokeStyle(lineWidth: 2.2, lineCap: .round)).rotationEffect(.degrees(-90))
        }
        .frame(width: 14, height: 14).animation(.linear(duration: 1), value: f)
    }
}

/// Buttons shrink a little while pressed (calm UI guide §6).
struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? Motion.press : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct Art: View {
    let image: NSImage?, size: CGFloat
    var body: some View {
        ZStack {
            Color(white: 0.2)
            if let image { Image(nsImage: image).resizable().scaledToFill() }
            else { Image(systemName: "music.note").font(.system(size: size * 0.45)).foregroundStyle(.gray) }
        }
        .frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: size * 0.22))
    }
}

struct Bars: View {
    let colors: [Color]
    var active = true   // paused → flat, still bars
    var body: some View {
        if !active {
            HStack(spacing: 2) { ForEach(0..<4) { _ in Capsule().fill(colors[0].opacity(0.6)).frame(width: 3, height: 3) } }
                .frame(height: 14)
        } else {
            MovingBars(colors: colors).frame(width: 18, height: 14)
        }
    }
}

/// Four bars looped by Core Animation, in the window server: the app itself does nothing while they move.
struct MovingBars: NSViewRepresentable {
    let colors: [Color]
    final class V: NSView {
        let bars = (0..<4).map { _ in CAGradientLayer() }
        var colors: [CGColor] = [] { didSet { if colors != oldValue { still { bars.forEach { $0.colors = colors } } } } }
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            for (i, b) in bars.enumerated() {
                b.startPoint = CGPoint(x: 0.5, y: 0); b.endPoint = CGPoint(x: 0.5, y: 1); b.cornerRadius = 1.5; b.masksToBounds = true
                b.bounds = CGRect(x: 0, y: 0, width: 3, height: 4); b.position = CGPoint(x: 1.5 + 5 * CGFloat(i), y: 7)
                layer?.addSublayer(b)
            }
        }
        required init?(coder: NSCoder) { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { return }
            let period = Double.pi / 2.3   // one full wave, so the loop has no seam
            for (i, b) in bars.enumerated() {
                let a = CAKeyframeAnimation(keyPath: "bounds.size.height")
                a.values = (0...24).map { 4 + 10 * abs(sin(Double($0) / 24 * .pi + Double(i))) }
                a.duration = period; a.repeatCount = .infinity; a.isRemovedOnCompletion = false
                b.add(a, forKey: "wave")
            }
        }
        private func still(_ change: () -> Void) { CATransaction.begin(); CATransaction.setDisableActions(true); change(); CATransaction.commit() }
    }
    func makeNSView(context: Context) -> V { V() }
    func updateNSView(_ v: V, context: Context) {
        let c = colors.map { NSColor($0).cgColor }
        v.colors = c.count == 1 ? c + c : c   // a gradient needs two
    }
}

// MARK: - 4-finger swipes (private MultitouchSupport framework, like BetterTouchTool / Jitouch)

// Each finger is a 96-byte C struct; its normalised position (0…1, y up) is two floats at bytes 32 and 36.
typealias MTCallback = @convention(c) (OpaquePointer?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32

@MainActor var gestureTarget: Island?
var mtDevices: CFArray?   // keep the devices alive

final class Swipe {   // runs on the trackpad thread
    var start: (x: Float, y: Float)?, anchorY: Float = 0, axis = 0, fired = false   // axis 1 = horizontal, 2 = vertical
    var downAt = 0.0
    func reset() { start = nil; axis = 0; fired = false }
    /// Fingers left the pad: 4 fingers down and up quickly without sliding = tap → play/pause.
    func lift() {
        if start != nil, axis == 0, CFAbsoluteTimeGetCurrent() - downAt < 0.35 {
            DispatchQueue.main.async { MainActor.assumeIsolated { Media.playPause() } }
        }
        reset()
    }
    func move(_ x: Float, _ y: Float) {
        guard let s = start else { start = (x, y); anchorY = y; downAt = CFAbsoluteTimeGetCurrent(); return }
        let dx = x - s.x, dy = y - s.y
        if axis == 0 {
            guard abs(dx) > 0.05 || abs(dy) > 0.05 else { return }
            axis = abs(dx) > abs(dy) ? 1 : 2
        }
        if axis == 1, !fired, abs(dx) > 0.15 {          // one skip per swipe
            fired = true
            let next = dx > 0
            DispatchQueue.main.async { MainActor.assumeIsolated { Media.skip(next) } }
        }
        if axis == 2, abs(y - anchorY) > 0.08 {          // one volume step every 8% of the pad
            let up = y > anchorY
            anchorY = y
            DispatchQueue.main.async { MainActor.assumeIsolated { Media.volume(up) } }
        }
    }
}
let swipe = Swipe()

let touches: MTCallback = { _, data, n, _, _ in
    guard let data, n == 4 else { swipe.lift(); return 0 }
    var x: Float = 0, y: Float = 0
    for i in 0..<4 {
        x += data.load(fromByteOffset: i * 96 + 32, as: Float.self)
        y += data.load(fromByteOffset: i * 96 + 36, as: Float.self)
    }
    swipe.move(x / 4, y / 4)
    return 0
}

@MainActor enum Media {
    /// Right-click → Trackpad gestures (on by default).
    static var on: Bool { UserDefaults.standard.object(forKey: "gestures") as? Bool ?? true }
    static func volume(_ up: Bool) {
        guard on, pref("gVolume") else { return }
        let src = """
        set v to (output volume of (get volume settings)) + \(up ? 6 : -6)
        if v > 100 then set v to 100
        if v < 0 then set v to 0
        set volume output volume v
        set volume output muted false
        return v
        """
        let v = NSAppleScript(source: src)?.executeAndReturnError(nil).int32Value ?? 0
        gestureTarget?.show(.volume(Int(v)))
    }
    static func skip(_ next: Bool) {
        guard on, pref("gSkip"), Tunes.ready() else { return }
        Tunes.ask(next ? "next track" : "previous track")
        gestureTarget?.show(.skip(next: next))
    }
    static func playPause() {
        guard on, pref("gTap"), Tunes.ready() else { return }
        let wasPlaying = gestureTarget?.playing ?? false
        Tunes.ask("playpause")
        gestureTarget?.show(.play(!wasPlaying))
    }
    static func startGestures() {
        guard let h = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW),
              let list = dlsym(h, "MTDeviceCreateList"), let reg = dlsym(h, "MTRegisterContactFrameCallback"),
              let start = dlsym(h, "MTDeviceStart") else { return }
        let devices = unsafeBitCast(list, to: (@convention(c) () -> Unmanaged<CFArray>).self)().takeRetainedValue()
        let register = unsafeBitCast(reg, to: (@convention(c) (OpaquePointer, MTCallback) -> Void).self)
        let run = unsafeBitCast(start, to: (@convention(c) (OpaquePointer, Int32) -> Void).self)
        mtDevices = devices
        for i in 0..<CFArrayGetCount(devices) {
            guard let d = CFArrayGetValueAtIndex(devices, i) else { continue }
            register(OpaquePointer(d), touches)
            run(OpaquePointer(d), 0)
        }
    }
}

// MARK: - Files dropped on the notch: AirDrop or Keep (shelf)

/// One drop target for the whole island: the side of the cursor picks AirDrop (left) or Keep (right).
struct Wings: DropDelegate {
    let s: Island, mid: CGFloat
    /// What each side does; with one wing turned off in Settings, both sides do the other one.
    static func side(left: Bool) -> DropSide {
        let a = pref("airDropWing"), k = pref("keepWing")
        return left ? (a || !k ? .airDrop : .keep) : (k || !a ? .keep : .airDrop)
    }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        let side = Wings.side(left: info.location.x < mid)
        MainActor.assumeIsolated { if s.dropSide != side { s.dropSide = side } }
        return DropProposal(operation: .copy)
    }
    func dropExited(info: DropInfo) { MainActor.assumeIsolated { s.dropSide = nil } }
    func performDrop(info: DropInfo) -> Bool {
        let providers = info.itemProviders(for: [.fileURL]), keep = Wings.side(left: info.location.x < mid) == .keep
        MainActor.assumeIsolated { if keep { Files.keep(providers, in: s) } else { Files.airDrop(providers) } }
        return true
    }
}

/// A file on the shelf. AppKit does the drag because it says how it ended: the file leaves the shelf only when something took it.
struct DragOut: NSViewRepresentable {
    let url: URL, s: Island
    func makeNSView(context: Context) -> DragOutView { DragOutView() }
    func updateNSView(_ v: DragOutView, context: Context) { v.url = url; v.s = s; v.toolTip = url.lastPathComponent }
}
final class DragOutView: NSView, NSDraggingSource {
    var url: URL!, s: Island!
    private var from: NSPoint?
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
    override func mouseDown(with e: NSEvent) { from = e.locationInWindow }
    override func mouseUp(with e: NSEvent) { if from != nil { NSWorkspace.shared.open(url) }; from = nil }
    override func mouseDragged(with e: NSEvent) {
        guard let f = from, hypot(e.locationInWindow.x - f.x, e.locationInWindow.y - f.y) > 3 else { return }
        from = nil; s.draggingOut = true
        let item = NSDraggingItem(pasteboardWriter: url as NSURL), p = convert(e.locationInWindow, from: nil)
        item.setDraggingFrame(NSRect(x: p.x - 24, y: p.y - 24, width: 48, height: 48), contents: NSWorkspace.shared.icon(forFile: url.path))
        beginDraggingSession(with: [item], event: e, source: self).animatesToStartingPositionsOnCancelOrFail = true
    }
    func draggingSession(_ d: NSDraggingSession, sourceOperationMaskFor c: NSDraggingContext) -> NSDragOperation { [.copy, .generic, .link] }   // never moves the original
    func draggingSession(_ d: NSDraggingSession, endedAt p: NSPoint, operation: NSDragOperation) { Self.ended(url, s, operation, back: window?.frame.contains(p) == true && s.over(p)) }
    static func ended(_ url: URL, _ s: Island, _ operation: NSDragOperation, back: Bool) {
        s.draggingOut = false
        if !operation.isEmpty && !back { s.shelf.removeAll { $0 == url } }
    }
    override func menu(for e: NSEvent) -> NSMenu? {
        let m = NSMenu()
        for (t, a) in [("Show in Finder", #selector(show)), ("Remove from shelf", #selector(remove))] { m.addItem(withTitle: t, action: a, keyEquivalent: "").target = self }
        return m
    }
    @objc private func show() { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    @objc private func remove() { s.shelf.removeAll { $0 == url } }
}

final class Dropped: @unchecked Sendable { var urls: [URL] = [] }

@MainActor enum Files {
    static func airDrop(_ providers: [NSItemProvider]) {
        load(providers) { urls in
            NSApp.activate(ignoringOtherApps: true)   // so the AirDrop window comes to the front
            NSSharingService(named: .sendViaAirDrop)?.perform(withItems: urls)
        }
    }
    static func keep(_ providers: [NSItemProvider], in s: Island) {
        load(providers) { urls in s.shelf += urls.filter { !s.shelf.contains($0) } }
    }
    static func load(_ providers: [NSItemProvider], _ done: @escaping @MainActor ([URL]) -> Void) {
        let box = Dropped(), group = DispatchGroup()
        for p in providers {
            group.enter()
            _ = p.loadObject(ofClass: URL.self) { url, _ in
                DispatchQueue.main.async { if let url { box.urls.append(url) }; group.leave() }
            }
        }
        group.notify(queue: .main) {
            MainActor.assumeIsolated { if !box.urls.isEmpty { done(box.urls) } }
        }
    }
}

// MARK: - Launch at login (macOS Login Items)

@MainActor enum Login {
    static func set(_ on: Bool) {
        if on { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
    }
    /// First run: turn it on. Then keep the menu tick in sync with System Settings → Login Items.
    static func sync() {
        let d = UserDefaults.standard
        if d.object(forKey: "launchAtLogin") == nil { set(true) }
        d.set(SMAppService.mainApp.status == .enabled, forKey: "launchAtLogin")
    }
}

// MARK: - macOS 4-finger swipes (what the user once typed in Terminal, done by the app)

@MainActor enum MacSwipes {
    // Horiz = switch desktops, Vert = Mission Control / App Exposé. 2 = macOS uses them, 0 = free for MiniIsland.
    static let domains = ["com.apple.AppleMultitouchTrackpad", "com.apple.driver.AppleBluetoothMultitouch.trackpad"]

    @discardableResult static func run(_ tool: String, _ args: [String]) -> String {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: tool); p.arguments = args
        p.standardOutput = out; p.standardError = Pipe()
        guard (try? p.run()) != nil else { return "" }
        p.waitUntilExit()
        return String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
    static func macUses(_ axis: String) -> Bool {
        run("/usr/bin/defaults", ["read", domains[0], "TrackpadFourFinger\(axis)SwipeGesture"]) != "0"
    }
    /// A MiniIsland gesture is on but macOS still uses the same swipe.
    static func clash() -> Bool {
        pref("gestures") && ((pref("gVolume") && macUses("Vert")) || (pref("gSkip") && macUses("Horiz")))
    }
    static func set(_ axis: String, _ v: Int) {
        for d in domains { run("/usr/bin/defaults", ["write", d, "TrackpadFourFinger\(axis)SwipeGesture", "-int", "\(v)"]) }
        run("/usr/bin/defaults", ["-currentHost", "write", "NSGlobalDomain", "com.apple.trackpad.fourFinger\(axis)SwipeGesture", "-int", "\(v)"])
    }
    /// Reload trackpad settings without logging out (if this doesn't take, a log out / in does).
    static func apply() {
        run("/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings", ["-u"])
        run("/usr/bin/killall", ["Dock"])
    }
    static func free() { if pref("gVolume") { set("Vert", 0) }; if pref("gSkip") { set("Horiz", 0) }; apply() }
    static func giveBack() { set("Vert", 2); set("Horiz", 2); apply() }

    /// Asked once when a gesture is turned on and macOS still owns that swipe.
    static func ask() {
        guard clash() else { return }
        let a = NSAlert()
        a.messageText = "Use 4-finger swipes for MiniIsland?"
        a.informativeText = "macOS uses them for Mission Control and switching desktops. MiniIsland can turn those off for you. Three-finger swipes keep working. You can switch them back in Settings anytime."
        a.addButton(withTitle: "Turn off macOS 4-finger swipes")
        a.addButton(withTitle: "Not now")
        NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertFirstButtonReturn { free() }
    }
}

// MARK: - Settings and welcome windows

@MainActor enum AppWindows {
    static var settings: NSWindow?, welcome: NSWindow?
    static func make<V: View>(_ title: String, _ view: V, _ style: NSWindow.StyleMask) -> NSWindow {
        let w = NSWindow(contentRect: .zero, styleMask: style, backing: .buffered, defer: false)
        w.title = title; w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: view)
        w.center()
        return w
    }
    static func openSettings(_ s: Island) {
        if settings == nil { settings = make("MiniIsland Settings", SettingsView(s: s), [.titled, .closable]) }
        NSApp.activate(ignoringOtherApps: true)
        settings?.makeKeyAndOrderFront(nil)
    }
    static var music: (() -> Void)?   // first launch: the music app is asked only after the tour has said why
    static func openWelcome(_ s: Island) {
        UserDefaults.standard.set(true, forKey: "welcomed")   // shown once; Settings → Show again
        welcome?.close()
        let w = make("Welcome to MiniIsland", TourView(s: s), [.titled, .closable, .fullSizeContentView])
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak w] _ in
            MainActor.assumeIsolated { w?.contentView = nil; if welcome === w { welcome = nil }; music?() }   // nobody watches: Kevin stops moving there
        }
        w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden
        welcome = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    @ObservedObject var s: Island
    @AppStorage("launchAtLogin") private var launchAtLogin = true
    @AppStorage("theme") private var theme: Theme = .dark
    @AppStorage("showMusic") private var showMusic = true
    @AppStorage("progressLine") private var progressLine = true
    @AppStorage("tapSpotify") private var tapSpotify = true
    @AppStorage("musicApp") private var musicApp: MusicApp = .spotify
    @AppStorage("chips") private var chips = true
    @AppStorage("hoverSwitch") private var hoverSwitch = true
    @AppStorage("gestures") private var gestures = true
    @AppStorage("gVolume") private var gVolume = true
    @AppStorage("gSkip") private var gSkip = true
    @AppStorage("gTap") private var gTap = true
    @AppStorage("airDropWing") private var airDropWing = true
    @AppStorage("keepWing") private var keepWing = true
    @AppStorage("timerSound") private var timerSound = true
    @AppStorage("timerKevin") private var timerKevin = true
    @AppStorage("meetings") private var meetings = true
    @AppStorage("shots") private var shots = true
    @AppStorage("battery") private var battery = true
    @AppStorage("headphones") private var headphones = true
    @AppStorage("quickTask") private var quickTask = true
    @AppStorage("claudeDone") private var claudeDone = true
    @AppStorage("claudeAsk") private var claudeAsk = true
    @AppStorage("eye") private var eye = true
    @AppStorage("updates") private var updates = true
    @State private var clash = MacSwipes.clash()
    @State private var macOwns = MacSwipes.macUses("Vert") && MacSwipes.macUses("Horiz")
    let tan = Color(red: 0.58, green: 0.39, blue: 0), cream = Color(red: 0.98, green: 0.95, blue: 0.86)

    var body: some View {
        Form {
            Section("General") {
                Toggle("Launch at login", isOn: $launchAtLogin)
                UpdateRow()
                Toggle(isOn: $updates) { Text("Look for updates once a day"); Text("It only tells you here and in the right-click menu. Nothing installs without your click") }
                Picker("Theme", selection: $theme) { ForEach(Theme.allCases) { Text($0.label).tag($0) } }.pickerStyle(.segmented)
                LabeledContent {
                    Button("Show again") { AppWindows.openWelcome(s) }
                } label: { Text("Welcome tour"); Text("Kevin shows you around") }
            }
            Section("Music") {
                Picker("Music app", selection: $musicApp) { ForEach(MusicApp.allCases) { Text($0.label).tag($0) } }.pickerStyle(.segmented)
                Toggle("Show music in the island", isOn: $showMusic)
                Toggle(isOn: $progressLine) { Text("Progress line"); Text("Hover for times, click or drag to jump") }
                Toggle("Click the song to open the music app", isOn: $tapSpotify)
            }
            Section("Window switcher") {
                Toggle(isOn: $chips) { Text("Show window chips"); Text("Under the notch when an app has 2+ windows") }
                Toggle(isOn: $hoverSwitch) { Text("Switch on hover"); Text("Rest 0.3 s on a chip. Off = click to switch") }
            }
            Section {
                Toggle("Gestures", isOn: $gestures)
                Group {
                    Toggle(isOn: $gVolume) { Text("Swipe up / down"); Text("Mac volume") }
                    Toggle(isOn: $gSkip) { Text("Swipe left / right"); Text("Next / previous song") }
                    Toggle(isOn: $gTap) { Text("Tap"); Text("Play / pause") }
                }
                .disabled(!gestures).padding(.leading, 16)
                if clash {
                    HStack {
                        Text("macOS still uses 4-finger swipes for Mission Control and desktops, so they clash.")
                            .font(.system(size: 12)).foregroundStyle(tan)
                        Spacer()
                        Button("Fix this") { MacSwipes.free(); refresh() }
                    }
                    .padding(10).background(cream, in: RoundedRectangle(cornerRadius: 8))
                } else if !macOwns {
                    LabeledContent {
                        Button("Give back to macOS") { MacSwipes.giveBack(); refresh() }
                    } label: { Text("macOS 4-finger swipes"); Text("Turned off so MiniIsland can use them") }
                }
            } header: { Text("Trackpad gestures · 4 fingers") } footer: {
                Text("Gestures do nothing for music while the music app is closed.").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Section("Files") {
                Toggle(isOn: $airDropWing) { Text("AirDrop wing"); Text("Drop a file left of the notch") }
                Toggle(isOn: $keepWing) { Text("Keep wing"); Text("Drop a file right of the notch: it stays on the shelf until you take it out") }
                Toggle(isOn: $shots) { Text("New screenshots on the shelf"); Text("The last 5, for an hour, saved as files or copied to the clipboard, with any macOS shortcut. Once pasted, a copied one leaves after 30 seconds") }
                LabeledContent {
                    Button("Clear shelf") { s.shelf = [] }.disabled(s.shelf.isEmpty)
                } label: { Text("Shelf"); Text(s.shelf.count == 1 ? "1 file" : "\(s.shelf.count) files") }
            }
            CardSettings()
            Section("Quick to-do and pop-ups") {
                Toggle(isOn: $quickTask) { Text("New task with ⌃⌥T"); Text("Type it in the notch. \\ 17:30 at the end sets the time") }
                Toggle(isOn: $battery) { Text("Battery"); Text("When you plug in, and at 20% and 10%") }
                Toggle(isOn: $headphones) { Text("Headphones"); Text("When the sound moves to your AirPods or others") }
            }
            Section("Meetings") {
                Toggle(isOn: $meetings) { Text("Tell me 5 minutes before"); Text("Kevin comes out, with the countdown beside the notch. From the to-do card's calendars, with Join for Meet, Zoom, Teams and Webex") }
            }
            Section {
                ClaudeRow()
                Toggle(isOn: $claudeDone) { Text("Tell me when Claude finishes"); Text("Kevin stays by the notch until you click him or open that session. Also when you are in Claude, but in another session. Not for Cowork and Chat") }
                Toggle(isOn: $claudeAsk) { Text("Tell me when Claude needs my OK"); Text("When it waits for a permission or an answer. Kevin stays for this too. In the Claude app it needs Claude's own notifications") }
                AnswerSwitch()
            } header: { Text("Claude Code") }
            Section("Keep the Mac on") {
                Toggle(isOn: $eye) { Text("Eye in the menu bar"); Text("10 min to 2 h, or until Claude finishes. Screen locked or lid closed") }
            }
            Section("Timer") {
                LabeledContent { Button("Set a timer…") { Quick.open(timer: true) } } label: { Text("5 · 10 · 25 · 45 min, or any other"); Text("Right-click the island → Timer. It keeps going if MiniIsland restarts") }
                Toggle("Kevin tells me when time's up", isOn: $timerKevin)
                Toggle("Sound when time's up", isOn: $timerSound)
            }
            Section {
                HStack {
                    Text("MiniIsland \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")").foregroundStyle(.secondary)
                    Spacer()
                    Button("Quit MiniIsland") { NSApp.terminate(nil) }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520, height: 640)
        .onChange(of: launchAtLogin) { _, on in Login.set(on) }
        .onChange(of: musicApp) { Tunes.sync(s) }
        .onChange(of: gestures) { _, on in if on { MacSwipes.ask() }; refresh() }
        .onChange(of: gVolume) { _, on in if on { MacSwipes.ask() }; refresh() }
        .onChange(of: gSkip) { _, on in if on { MacSwipes.ask() }; refresh() }
    }
    func refresh() { clash = MacSwipes.clash(); macOwns = MacSwipes.macUses("Vert") && MacSwipes.macUses("Horiz") }
}

// MARK: - Window over the notch

final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    let s = Island()
    let panel = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    var screen = NSRect.zero
    var restedSince: Date?   // no notch: mouse at the top edge since
    var dragCount = NSPasteboard(name: .drag).changeCount   // drag pasteboard state at the last mouse-up

    func applicationDidFinishLaunching(_ n: Notification) {
        Login.sync()
        let d = UserDefaults.standard, first = !d.bool(forKey: "welcomed")
        if first { for k in ["weatherCard", "todoCard", "meetings"] where d.object(forKey: k) == nil { d.set(false, forKey: k) } }   // a new user turns them on in the tour, where it says what they need
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(NSWindow.Level.mainMenu.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        let host = NSHostingView(rootView: IslandView(s: s))
        host.sizingOptions = []
        panel.contentView = host
        layout()
        panel.orderFrontRegardless()

        Cards.start()
        Claude.start(s)
        Answers.start(s)
        Updates.shared.start()
        Awake.shared.start()
        Quick.panel = panel
        Extras.start(s)

        if first { AppWindows.music = { [s] in AppWindows.music = nil; Tunes.watch(s) } } else { Tunes.watch(s) }
        gestureTarget = s
        Media.startGestures()
        if first { AppWindows.openWelcome(s) } else { AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { self.layout(); Cards.layout() }
        }
        let timer = Timer(timeInterval: 0.05, repeats: true) { _ in MainActor.assumeIsolated { self.hover() } }
        RunLoop.main.add(timer, forMode: .common)
    }

    func applicationWillTerminate(_ n: Notification) { Awake.shared.end() }   // no eye = nothing left on

    /// Finds the notch screen and pins the panel to the top centre of it.
    func layout() {
        let sc = NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main!
        if let l = sc.auxiliaryTopLeftArea, let r = sc.auxiliaryTopRightArea, sc.safeAreaInsets.top > 0 {
            s.notch = CGSize(width: sc.frame.width - l.width - r.width, height: sc.safeAreaInsets.top); s.hasNotch = true
        } else {   // no notch: the same island, as high as the menu bar, seen only when it has something to say
            s.notch = CGSize(width: 150, height: min(max(sc.frame.maxY - sc.visibleFrame.maxY, 24), 37)); s.hasNotch = false
        }
        screen = sc.frame; s.screen = screen
        // Room for the widest card (notch + 2 × (side + 12)) plus the spring's overshoot, so nothing is clipped.
        let w = max(s.notch.width + 2 * (Motion.side + 12) + 160, 2 * (Bubble.x + 256 + 40)), h = s.notch.height + 240   // tallest card ≈ notch + 210
        panel.setFrame(NSRect(x: screen.midX - w / 2, y: screen.maxY - h, width: w, height: h), display: true)
    }

    /// Expands while the mouse is over the island; clicks pass through otherwise.
    /// A file drag (mouse down + new file on the drag pasteboard) near the notch opens the drop pill.
    func hover() {
        let pb = NSPasteboard(name: .drag), mouse = NSEvent.mouseLocation
        let down = NSEvent.pressedMouseButtons & 1 != 0
        if !down { dragCount = pb.changeCount; s.draggingOut = false }
        let fileDrag = down && !s.draggingOut && pb.changeCount != dragCount && (pb.types?.contains(.fileURL) ?? false)
        let near = fileDrag && (pref("airDropWing") || pref("keepWing")) && abs(mouse.x - screen.midX) < 300 && mouse.y > screen.maxY - 160
        if near != s.dragging { s.dragging = near; if !near { s.dropSide = nil } }
        s.tickTimer()

        Meetings.tick(s)
        Claude.tick(s)
        if s.typing, !s.dragging {
            let z = s.size(.typing), on = NSRect(x: screen.midX - z.width / 2, y: screen.maxY - z.height, width: z.width, height: z.height + 2).contains(mouse)
            if panel.ignoresMouseEvents == on { panel.ignoresMouseEvents = !on }
            if s.hovering { s.hovering = false }
            return
        }
        // News waits while you use the notch.
        if !s.news.isEmpty, !s.hovering, !s.dragging { s.nextNews() }
        var on = false
        var says = false   // he tells a meeting or the timer without being asked
        if let c = s.shown, !s.leaving, !s.dragging, !s.hovering {
            says = c.speaks && (c.show.enters...Island.speech).contains(Date().timeIntervalSince(s.shownAt))
            let at = CGPoint(x: mouse.x - screen.midX, y: screen.maxY - s.notch.height - mouse.y), t = Date().timeIntervalSince(s.actAt)
            if var z = Kevin.spot(s.act, t, half: s.size(s.resting).width / 2) {
                if s.act == .nap { let close = z.insetBy(dx: -70, dy: -60).contains(at); if close != s.near { s.near = close } }
                if s.onCritter, s.act == nil || s.act == .nap { z = z.union(CGRect(x: 0, y: 0, width: Bubble.x + c.bubble.width + (s.act == .nap ? 26 : 0), height: c.bubble.height + 10)) }   // and the text beside him
                on = z.contains(at)
            }
        }
        if s.shown != nil, Date() > s.shownUntil { s.shown = nil; s.leaving = false; s.act = nil; on = false; says = false }
        s.tickAct(Date())
        if (on || says) != s.onCritter { s.onCritter = on || says }

        let size = s.size(s.hovering ? .expanded : s.resting)
        let pad: CGFloat = s.hovering ? 10 : 4
        let bubble: CGFloat = !s.hovering && [.live, .idle].contains(s.resting) ? CGFloat(s.circles.count) * (s.notch.height + 1) + (s.circles.isEmpty ? 0 : 5) : 0   // hovering the circle opens too
        let zone = NSRect(x: screen.midX - size.width / 2 - pad, y: screen.maxY - size.height - pad,
                          width: size.width + 2 * pad + bubble, height: size.height + pad + 2)
        var inside = !on && zone.contains(mouse)
        if s.bare, inside {   // the menu bar is there: only resting at the very top of the screen opens it
            if mouse.y < screen.maxY - 3 { inside = false; restedSince = nil }
            else { if restedSince == nil { restedSince = Date() }; inside = Date().timeIntervalSince(restedSince!) > 0.3 }
        } else { restedSince = nil }
        inside = inside || s.draggingOut   // keep the shelf open while a file is dragged out of it
        if inside != s.hovering {
            if inside { Windows.refresh(s) }
            s.hovering = inside
        }
        let ignore = !(s.hovering || s.dragging || on)
        if panel.ignoresMouseEvents != ignore { panel.ignoresMouseEvents = ignore }
    }
}

// MARK: - Entry point

if CommandLine.arguments.contains("--ask") { Answers.ask() }   // started by Claude Code, not by you
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
