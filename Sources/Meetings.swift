// Five minutes before a calendar event Kevin comes out with its name, a countdown and Join when it has a video link.
// Until 5 minutes after the start it stays as a small pill, also without Kevin; hover = the same row. Events come from the to-do card's calendars.
import AppKit
import SwiftUI

@MainActor enum Meetings {
    static let before = 5 * 60.0, after = 5 * 60.0
    private static var told = Set<String>(), last = Date.distantPast

    /// Once a second from the island's timer.
    static func tick(_ s: Island) {
        let now = Date()
        guard now.timeIntervalSince(last) >= 1 else { return }
        last = now
        guard pref("meetings") else { if s.meeting != nil { s.meeting = nil }; hush(s) { _ in true }; return }
        let gone = { (m: Todo) in now > m.start!.addingTimeInterval(after) || !Cards.todos.items.contains { $0.id == m.id && $0.start == m.start && !$0.done } }   // over, moved, cancelled or ticked
        if let m = s.meeting, gone(m) { s.meeting = nil }
        hush(s, gone)
        for t in due(Cards.todos.items, now) where told.insert("\(t.id)\(t.start!)").inserted {
            s.meeting = t; s.news.append(News(kind: .meeting, project: t.id, text: t.text, event: t))
        }
    }
    /// Kevin stops talking about these meetings.
    static func hush(_ s: Island, _ which: (Todo) -> Bool) {
        if s.news.contains(where: { $0.event.map(which) ?? false }) { s.news.removeAll { $0.event.map(which) ?? false } }
        if let t = s.shown?.event, which(t) { s.leave() }
    }
    /// Events that start within 5 minutes, or started less than a minute ago (the Mac was asleep).
    nonisolated static func due(_ items: [Todo], _ now: Date) -> [Todo] {
        items.filter { t in t.remind && !t.done && t.start.map { $0.timeIntervalSince(now) <= 5 * 60 && $0.timeIntervalSince(now) > -60 } == true }
    }
    nonisolated static func left(_ t: Todo, _ now: Date) -> Int { Int((t.start!.timeIntervalSince(now) / 60).rounded(.up)) }
    nonisolated static func when(_ t: Todo, _ now: Date) -> String { let m = left(t, now); return m > 0 ? "In \(m) min, at \(t.time)" : m == 0 ? "Starting now" : "Started at \(t.time)" }

    /// The first video-call link of an event. Anyone can write in an invitation, so only the real sites count, and only https.
    nonisolated static func link(_ texts: [String?]) -> URL? {
        for text in texts.compactMap({ $0 }) {
            for m in text.replacingOccurrences(of: "&amp;", with: "&").matches(of: #/https:\/\/[^\s<>"'\\)\]]+/#) {
                guard let u = URL(string: String(m.0).trimmingCharacters(in: CharacterSet(charactersIn: ".,;"))), let h = u.host()?.lowercased(), u.user() == nil else { continue }
                let p = u.path()
                func on(_ site: String) -> Bool { h == site || h.hasSuffix("." + site) }
                if h == "meet.google.com" && p.count > 1 || on("zoom.us") && ["/j/", "/my/", "/w/", "/s/"].contains(where: p.hasPrefix)
                    || h == "teams.microsoft.com" && (p.hasPrefix("/l/meetup-join") || p.hasPrefix("/meet/")) || h == "teams.live.com" && p.hasPrefix("/meet/") || on("webex.com") && p.count > 1 { return u }
            }
        }
        return nil
    }
    static func join(_ t: Todo, _ s: Island) { if let u = t.link { NSWorkspace.shared.open(u) }; s.meeting = nil; hush(s) { $0.id == t.id } }
}

private struct Join: View {
    let theme: Theme, action: () -> Void
    var body: some View {
        Button(action: action) {
            Text("Join").font(.system(size: 13, weight: .semibold)).foregroundStyle(theme == .light ? .white : .black)
                .padding(.horizontal, 14).frame(height: 28).background(theme == .light ? .black : .white, in: Capsule())
        }.buttonStyle(Press())
    }
}
private func calendarTint(_ t: Todo, _ theme: Theme) -> Color { theme == .light ? theme.ink : t.color?.usingColorSpace(.sRGB)?.blended(withFraction: 0.4, of: .white).map(Color.init(nsColor:)) ?? .white }

/// The meeting in the hover card, one line.
struct MeetingRow: View {
    let t: Todo, s: Island, theme: Theme
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { c in
            HStack(spacing: 8) {
                Image(systemName: "calendar").foregroundStyle(calendarTint(t, theme))
                Text(t.text).font(.system(size: 13, weight: .medium)).foregroundStyle(theme.ink).lineLimit(1)
                Text(Meetings.left(t, c.date) > 0 ? "\(Meetings.left(t, c.date)) min" : "now").font(.system(size: 12)).monospacedDigit().foregroundStyle(theme.muted).fixedSize()
                Spacer(minLength: 0)
                if t.link != nil { Join(theme: theme) { Meetings.join(t, s) } }
                Button { s.meeting = nil; Meetings.hush(s) { $0.id == t.id } } label: {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(theme.ink).frame(width: 26, height: 26).background(theme.chip, in: Circle())
                }.buttonStyle(Press()).accessibilityLabel("Hide")
            }
            .frame(height: 30).padding(.horizontal, 16)
        }
    }
}
