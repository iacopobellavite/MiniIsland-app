// First launch: Kevin shows you around. Each permission is asked where it is needed, and only if you turn that thing on.
// Again anytime: Settings → Show again. Click him and he does another of his numbers.
import SwiftUI

struct TourView: View {
    enum Page: CaseIterable { case hello, music, files, day, claude
        /// What he does here: first one, then the next ones.
        var acts: [Kevin.Act] { switch self {
            case .hello: [.peekaboo, .coffee, .sneeze]
            case .music: [.ski, .fish]
            case .files: [.plane, .long]
            case .day: [.balloon, .ladder]
            case .claude: [.ladder, .peekaboo] } }
        var look: Kevin.Show { switch self { case .day: .meeting; case .claude: .ask; default: .plain } }
        var sky: Color { switch self { case .hello: Color(hex: 0xBFD7EA); case .music: Color(hex: 0xD9CCE8); case .files: Color(hex: 0xF2D9B8); case .day: Color(hex: 0xC4DFC9); case .claude: Color(hex: 0xF0CDBF) } }
        var title: String { switch self {
            case .hello: "Hi, I'm Kevin"
            case .music: "Music and windows"
            case .files: "Gestures, files, timer"
            case .day: "Your day"
            case .claude: "Claude Code" } }
    }
    @ObservedObject var s: Island
    @State var page = Page.hello
    @State private var since = Date()
    @State private var number = 0
    @State private var trusted = AXIsProcessTrusted()
    @State private var clash = MacSwipes.clash()
    @AppStorage("musicApp") private var musicApp: MusicApp = .spotify
    @AppStorage("weatherCard") private var weather = true
    @AppStorage("todoCard") private var todo = true
    @AppStorage("meetings") private var meetings = true
    private var pages: [Page] { Page.allCases.filter { $0 != .claude || Claude.here } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Stage(page: page, since: since, number: number)
                .frame(height: 176).contentShape(Rectangle())
                .onTapGesture { number += 1; since = Date() }
                .accessibilityElement().accessibilityLabel("Kevin the cat").accessibilityAddTraits(.isButton)
            VStack(alignment: .leading, spacing: 16) {
                Text(page.title).font(.system(size: 22, weight: .bold))
                content
            }
            .padding(.horizontal, 28).padding(.top, 22)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                HStack(spacing: 6) { ForEach(pages, id: \.self) { p in Circle().fill(p == page ? Color.white : Color(white: 0.3)).frame(width: 6, height: 6) } }
                    .accessibilityElement().accessibilityLabel("Page \((pages.firstIndex(of: page) ?? 0) + 1) of \(pages.count)")
                Spacer()
                if page != .hello { Button("Back") { go(-1) }.buttonStyle(.plain).foregroundStyle(.secondary).padding(.trailing, 6) }
                else { Button("Skip") { AppWindows.welcome?.close() }.buttonStyle(.plain).foregroundStyle(.secondary).padding(.trailing, 6) }
                Button(page == pages.last ? "Done" : page == .hello ? "Show me" : "Next") { go(1) }.keyboardShortcut(.defaultAction)
            }
            .padding(28)
        }
        .frame(width: 460, height: 580, alignment: .top)
        .background(Color(white: 0.11))
        .environment(\.colorScheme, .dark)
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in let t = AXIsProcessTrusted(); if t != trusted { trusted = t } }
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .hello:
            Text("I live in your notch. Most of the time you won't notice: it only grows when there is something to tell you.\n\nI'll show you around. It takes a minute, and you choose what to turn on.")
                .font(.system(size: 14)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("Click me, I know a few tricks.").font(.system(size: 13)).foregroundStyle(.secondary)
        case .music:
            row("music.note", "Music", "When a song plays, the notch widens a little. Put the mouse on it for the controls. macOS will ask if MiniIsland may control your music app.") {
                Picker("Music app", selection: $musicApp) { ForEach(MusicApp.allCases) { Text($0.label).tag($0) } }.labelsHidden().fixedSize()
            }
            row("macwindow.on.rectangle", "Windows", "Mouse on the notch: one click for each window of the app you're using. Needs Accessibility, to see and switch them.") {
                if trusted { done } else { Button("Allow…") { AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) } }
            }
        case .files:
            row("hand.raised.fingers.spread", "4 fingers on the trackpad", "Up or down for the volume, left or right to skip a song, tap to pause.") {
                if clash { Button("Set up…") { MacSwipes.ask(); clash = MacSwipes.clash() } } else { done }
            }
            row("arrow.up.doc", "Drag a file to the notch", "On the left it goes by AirDrop. On the right it stays on the shelf until you need it. New screenshots go there too.") { EmptyView() }
            row("timer", "Timer", "Right-click the notch. I'll tell you when time's up.") { EmptyView() }
        case .day:
            row("cloud.sun", "Weather card", "On your desktop. Needs your location.") { toggle("Weather card", $weather) }
            row("checklist", "To-do card", "Today's events and your own tasks, on your desktop. Needs your calendar.") { toggle("To-do card", $todo) }
            row("calendar", "Meetings", "I come out 5 minutes before, with a Join button. Needs your calendar.") { toggle("Meetings", $meetings) }
        case .claude:
            Text("When a session finishes or needs you, I come out and wait until you've seen it.")
                .font(.system(size: 14)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ClaudeRow().fixedSize(horizontal: false, vertical: true)
            AnswerSwitch().toggleStyle(.switch).fixedSize(horizontal: false, vertical: true)
        }
    }
    private var done: some View { Image(systemName: "checkmark.circle.fill").font(.system(size: 17)).foregroundStyle(Color(hex: 0x9CCFA5)).accessibilityLabel("On") }
    private func toggle(_ name: String, _ on: Binding<Bool>) -> some View { Toggle(name, isOn: on).labelsHidden().toggleStyle(.switch) }
    private func row<C: View>(_ icon: String, _ title: String, _ text: String, @ViewBuilder _ control: () -> C) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.system(size: 14)).frame(width: 30, height: 30).background(Color(white: 0.2), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(text).font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            control()
        }
    }
    private func go(_ by: Int) {
        if page == .music { AppWindows.music?() }
        let i = (pages.firstIndex(of: page) ?? 0) + by
        guard pages.indices.contains(i) else {   // done: he shows where he really lives
            AppWindows.welcome?.close()
            s.news.append(News(kind: .hello, project: "tour", text: "This is where I live"))
            return
        }
        page = pages[i]; since = Date(); number = 0
    }
}

/// A drawn notch with Kevin around it, a bit larger than life.
struct Stage: View {
    let page: TourView.Page, since: Date, number: Int
    @Environment(\.accessibilityReduceMotion) private var still
    static let scale: CGFloat = 1.35, notch: CGFloat = 32, pause = 7.0

    /// What he does t seconds into a page: a number, or his small moves for u seconds.
    static func plan(_ page: TourView.Page, _ t: Double, _ number: Int) -> (act: Kevin.Act?, at: Double, idle: Double) {
        let first = page == .hello && number == 0 ? 2.25 + 6.4 : 0.5   // hello: he drops in, waves, hops
        guard t >= first else { return (nil, 0, page == .hello && number == 0 ? t - 2.25 + 9.6 : 0) }
        var x = t - first, i = number
        while true {
            let a = page.acts[i % page.acts.count]
            if x < a.lasts { return (a, x, 0) }
            x -= a.lasts
            if x < pause { return (nil, 0, x) }
            x -= pause; i += 1
        }
    }
    var body: some View {
        TimelineView(.animation(paused: still)) { c in
            Canvas { g, size in
                let t = still ? 60 : c.date.timeIntervalSince(since), wide = page == .music, half: CGFloat = wide ? 122 : 92
                var o = g; o.translateBy(x: size.width / 2, y: Self.notch * Self.scale); o.scaleBy(x: Self.scale, y: Self.scale)
                o.fill(Path(roundedRect: CGRect(x: -half, y: -Self.notch - 30, width: 2 * half, height: Self.notch + 30), cornerRadius: 12, style: .continuous), with: .color(.black))
                if wide {   // a song is on
                    o.draw(Text(Image(systemName: "music.note")).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white), at: CGPoint(x: -half + 18, y: -Self.notch / 2))
                    for i in 0..<4 { let h = still ? 7 : 4 + 9 * abs(sin(t * (2.1 + Double(i) * 0.7) + Double(i))); o.fill(Path(roundedRect: CGRect(x: half - 28 + CGFloat(i) * 4.5, y: -Self.notch / 2 - h / 2, width: 3, height: h), cornerRadius: 1.5), with: .color(Kevin.yellow)) }
                }
                let now = still ? (act: nil, at: 0, idle: 0) : Self.plan(page, t, number)
                if let a = now.act { Kevin.play(o, a, now.at, half: half, notch: Self.notch, look: page.look, near: false) }
                else {
                    o.clip(to: Path(CGRect(x: -half - Kevin.side, y: 0, width: 2 * (half + Kevin.side), height: Kevin.below)))
                    o.translateBy(x: -48, y: 0)
                    Kevin.draw(o, Kevin.pose(page == .hello && number == 0 ? t : 99, left: .infinity, page.look, idle: now.idle), page.look)
                }
            }
        }
        .background(page.sky)
    }
}
