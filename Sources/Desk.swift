// The Claude app on this Mac: which Code session is on screen, what a session is called, how to open it, and the notifications it posts
// when a session waits for you. Finished Cowork tasks and chats can't be heard: they run in the cloud and the app shows no banner for them. It only reads: the app's session list, the "focused session"
// lines of its log, and Claude's own notifications while they are on screen. An update of Claude can change all three.
import AppKit
import ApplicationServices

@MainActor enum Desk {
    static let app = "com.anthropic.claudefordesktop"
    enum Focus: Equatable { case unknown, none, session(String) }   // none = the app shows something that isn't a Code session

    // MARK: the session on screen

    private static var offset: UInt64 = 0, last = Focus.unknown
    static func focus(_ log: String = NSHomeDirectory() + "/Library/Logs/Claude/main.log") -> Focus {
        guard let h = FileHandle(forReadingAtPath: log) else { return .unknown }
        defer { try? h.close() }
        let end = (try? h.seekToEnd()) ?? 0
        if end < offset { offset = 0 }   // a new log file began: the last answer still holds
        if end == offset { return last }
        let from = offset == 0 && end > 6_000_000 ? end - 6_000_000 : offset
        try? h.seek(toOffset: from)
        guard var d = try? h.readToEnd(), let cut = d.lastIndex(of: 10) else { return last }
        d = d[...cut]; offset = from + UInt64(d.count)   // whole lines only
        if let f = latest(d) { last = f }
        return last
    }
    nonisolated static func latest(_ d: Data) -> Focus? {
        let mark = Data("LocalSessions.setFocusedSession: sessionId=".utf8)
        guard let r = d.range(of: mark, options: .backwards) else { return nil }
        let id = String(decoding: d[r.upperBound...].prefix { $0 != 10 && $0 != 13 && $0 != 32 }, as: UTF8.self)
        return id == "null" ? Focus.none : .session(id)
    }

    // MARK: names and links

    /// The app's own id and title of a Claude Code session.
    static func find(_ cli: String, _ root: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Claude/claude-code-sessions")) -> (id: String, title: String)? {
        guard !cli.isEmpty, let all = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { return nil }
        for case let f as URL in all where f.lastPathComponent.hasPrefix("local_") && f.pathExtension == "json" {
            guard let d = try? Data(contentsOf: f), d.range(of: Data(cli.utf8)) != nil, let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                  j["cliSessionId"] as? String == cli, let id = j["sessionId"] as? String else { continue }
            return (id, j["title"] as? String ?? "")
        }
        return nil
    }
    /// A notification's title is the session's: which Code session of this Mac is it?
    static func named(_ title: String, _ root: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Claude/claude-code-sessions")) -> (id: String, cli: String)? {
        guard let all = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { return nil }
        var best: (id: String, cli: String, at: Double)?   // two sessions with one name: the one used last
        for case let f as URL in all where f.lastPathComponent.hasPrefix("local_") && f.pathExtension == "json" {
            guard let d = try? Data(contentsOf: f), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let t = j["title"] as? String, !t.isEmpty,
                  title == t || title.hasPrefix(t + " \u{00B7} "), let id = j["sessionId"] as? String else { continue }
            let at = (j["lastActivityAt"] as? NSNumber)?.doubleValue ?? 0
            if at >= best?.at ?? -1 { best = (id, j["cliSessionId"] as? String ?? "", at) }
        }
        return best.map { ($0.id, $0.cli) }
    }
    static func open(_ session: String) {
        guard session.range(of: #"^local_[0-9a-fA-F-]+$"#, options: .regularExpression) != nil, let u = URL(string: "claude://code/continue?session=\(session)") else { return }
        NSWorkspace.shared.open(u)
    }

    // MARK: its notifications (needs Accessibility, like the window chips)

    private static var seen = Set<String>()
    /// Once a second. Other apps' notifications are skipped without reading their text.
    static func notifications() -> [(title: String, text: String)] {
        guard AXIsProcessTrusted(), let p = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first else { return [] }
        let windows = value(AXUIElementCreateApplication(p.processIdentifier), kAXWindowsAttribute) as? [AXUIElement] ?? []
        guard !windows.isEmpty else { seen = []; return [] }
        var found: [(String, String)] = []
        func walk(_ e: AXUIElement, _ depth: Int) {
            let sub = value(e, kAXSubroleAttribute) as? String ?? "", stack = value(e, "AXStackingIdentifier") as? String ?? ""
            if sub.hasPrefix("AXNotificationCenter") || !stack.isEmpty {
                let mine = stack.contains(app) || stack.isEmpty && (value(e, kAXDescriptionAttribute) as? String ?? "").hasPrefix("Claude,")
                guard mine else { return }
                var t: [String] = []; texts(e, &t, 0)
                let key = (value(e, kAXIdentifierAttribute) as? String ?? "") + t.joined(separator: "|")
                if !t.isEmpty, seen.insert(key).inserted { found.append((t[0], t.dropFirst().joined(separator: " "))) }
                return
            }
            if depth < 12 { for c in value(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] { walk(c, depth + 1) } }
        }
        for w in windows { walk(w, 0) }
        return found
    }
    private static func texts(_ e: AXUIElement, _ out: inout [String], _ depth: Int) {
        if value(e, kAXRoleAttribute) as? String == kAXStaticTextRole, let s = value(e, kAXValueAttribute) as? String, !s.isEmpty { out.append(s) }
        if depth < 8 { for c in value(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] { texts(c, &out, depth + 1) } }
    }
    private static func value(_ e: AXUIElement, _ a: String) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil }
}
