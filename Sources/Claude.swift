// "Claude is done": Claude Code runs one small command when it finishes or needs an OK (a hook in ~/.claude/settings.json).
// The command drops its message in a folder; the island reads it, deletes it and Kevin tells you (Critter.swift).
import AppKit
import SwiftUI

/// Everything Kevin comes out for: Claude, a meeting, the timer.
struct News: Equatable {
    enum Kind { case done, ask, meeting, timer, hello }   // hello = at the end of the tour
    var kind: Kind, project: String, text: String, app = "", long = false   // app = where Claude runs: its bundle id; long = over 10 minutes
    var cli = "", session: String?, cloud = false            // its session, by Claude Code's id and by the app's; cloud = Cowork or Chat, known from the app's notification
    var event: Todo?, request: Request?                      // the meeting; what Claude asks to do (Answers.swift)
    /// The higher one goes first. An interrupted one comes back afterwards.
    var rank: Int { switch kind { case .done: 0; case .timer: 1; case .ask: 2; case .meeting, .hello: 3 } }
    /// Says it by himself for a few seconds, without the mouse on him.
    var speaks: Bool { [.meeting, .timer, .hello].contains(kind) }
    var show: Kevin.Show { switch kind { case .ask: .ask; case .done: long ? .lift : .drop; case .meeting: .meeting; case .timer: .timer; case .hello: .plain } }
    var title: String { switch kind {
        case .done: "Claude finished: \(project)"
        case .ask: "Claude needs your OK: \(project)"
        case .meeting, .timer, .hello: text } }
}

@MainActor enum Claude {
    static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("MiniIsland/claude")
    private static var watch: DispatchSourceFileSystemObject?

    static func start(_ s: Island) {
        let fm = FileManager.default
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        for f in waiting() { try? fm.removeItem(at: f) }   // old news from when the app was closed
        let fd = Darwin.open(folder.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let w = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
        w.setEventHandler { MainActor.assumeIsolated { read(s) } }
        w.setCancelHandler { Darwin.close(fd) }
        w.resume(); watch = w
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { note in
            let id = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { if id != Desk.app { back(s, id) } }   // the Claude app: its log says which session, a moment later (tick)
        }
    }
    /// Are you looking at the session this news is about? In the Claude app that means that very session, not only the app.
    static func looking(_ n: News, front: String?, focus: @MainActor () -> Desk.Focus) -> Bool {
        guard front == n.app else { return false }
        if n.cloud { return focus() == .none }   // Cowork or Chat is on screen, which one can't be told
        guard let id = n.session else { return true }
        let f = focus(); return f == .unknown || f == .session(id)
    }
    /// You went to what he is telling you about: Kevin leaves, and the rest of that news is old.
    static func back(_ s: Island, _ front: String?, focus: @MainActor () -> Desk.Focus = { Desk.focus() }) {
        guard s.shown != nil || !s.news.isEmpty else { s.elsewhere = false; return }
        let cloud = (s.shown?.cloud ?? false) || s.news.contains { $0.cloud }
        if cloud, !(front == Desk.app && focus() == .none) { s.elsewhere = true }   // it finished while you were in another chat: only going away and back counts
        func old(_ n: News) -> Bool { looking(n, front: front, focus: focus) && (!n.cloud || s.elsewhere) }
        if s.news.contains(where: { old($0) }) { s.news.removeAll { old($0) } }
        if let c = s.shown, old(c) { s.leave() }
    }
    /// Once a second from the island's timer.
    private static var ticked = Date.distantPast
    static func tick(_ s: Island) {
        let now = Date()
        guard now.timeIntervalSince(ticked) >= 1 else { return }
        ticked = now
        if pref("claudeDone") || pref("claudeAsk") { for n in Desk.notifications() { hear(n.title, n.text, s) } }
        back(s, NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        Answers.sweep(s)
    }
    /// A notification of the Claude app. A Code session on this Mac tells us itself when it finishes (the hook), but not when it waits for your OK or an answer.
    static func hear(_ title: String, _ text: String, _ s: Island, wait: Double = 3, local: @MainActor (String) -> (id: String, cli: String)? = { Desk.named($0) }) {
        let words = text.isEmpty ? "Click to open Claude" : text
        if let d = local(title) {
            guard pref("claudeAsk") else { return }
            let came = Date()
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { MainActor.assumeIsolated {
                if let t = told[d.cli], abs(t.timeIntervalSince(came)) < 10 { return }   // the hook has said it
                let n = News(kind: .ask, project: title, text: words, app: Desk.app, cli: d.cli, session: d.id)
                if !looking(n, front: NSWorkspace.shared.frontmostApplication?.bundleIdentifier, focus: { Desk.focus() }) { put(n, s) }
            } }
            return
        }
        let ask = text.range(of: #"waiting for|needs your|permission|wants to|approv"#, options: [.regularExpression, .caseInsensitive]) != nil
        guard pref(ask ? "claudeAsk" : "claudeDone") else { return }
        s.elsewhere = false
        put(News(kind: ask ? .ask : .done, project: title, text: words, app: Desk.app, cloud: true), s)
    }
    static var told: [String: Date] = [:]   // when each session's hook last spoke, even if it was nothing worth showing
    static func put(_ n: News, _ s: Island) {
        if n.kind == .ask, n.request == nil, (s.news + [s.shown].compactMap { $0 }).contains(where: { $0.request != nil && $0.cli == n.cli }) { return }   // he already shows the request itself
        s.news.removeAll { $0.project == n.project && $0.app == n.app && $0.request == nil }
        s.news.append(n)
    }
    private static func waiting() -> [URL] { (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? [] }
    private static func read(_ s: Island) {
        for f in waiting() {
            let data = try? Data(contentsOf: f)
            try? FileManager.default.removeItem(at: f)
            if let data { note(data) }
            guard let data, var n = parse(data, now: Date()), pref(n.kind == .done ? "claudeDone" : "claudeAsk") else { continue }
            if n.app == Desk.app, let d = Desk.find(n.cli) { n.session = d.id; if !d.title.isEmpty { n.project = d.title } }
            guard !looking(n, front: NSWorkspace.shared.frontmostApplication?.bundleIdentifier, focus: { Desk.focus() }) else { continue }
            put(n, s)
        }
    }

    /// First line = the app Claude runs in, then the hook's JSON. nil = nothing worth saying.
    static func parse(_ data: Data, now: Date) -> News? {
        guard let cut = data.firstIndex(of: 10), let j = try? JSONSerialization.jsonObject(with: data[data.index(after: cut)...]) as? [String: Any] else { return nil }
        let app = String(decoding: data[..<cut], as: UTF8.self), project = name(j["cwd"] as? String ?? ""), cli = j["session_id"] as? String ?? ""
        switch j["hook_event_name"] as? String {
        case "Notification": return News(kind: .ask, project: project, text: "It's waiting in \(project)", app: app, cli: cli)
        case "Stop":
            let busy = (j["background_tasks"] as? [[String: Any]] ?? []).contains { ["subagent", "workflow", "teammate"].contains($0["type"] as? String) }
            guard !busy else { return nil }   // paused, not finished: its helpers will wake it up
            let path = (j["transcript_path"] as? String ?? "") as NSString, took = asked(path as String).map { now.timeIntervalSince($0) }
            return News(kind: .done, project: project, text: firstLine(j["last_assistant_message"] as? String ?? ""), app: app,
                              long: took.map { $0 > 600 } ?? FileManager.default.fileExists(atPath: path.expandingTildeInPath), cli: cli)   // question no longer in the last 2 MB: a long one
        default: return nil
        }
    }
    /// The project's folder; a worktree counts as the project it belongs to.
    static func name(_ cwd: String) -> String {
        let p = cwd.components(separatedBy: "/.claude/worktrees/")[0]
        return p.isEmpty ? "your project" : (p as NSString).lastPathComponent
    }
    /// First sentence line, without markdown.
    static func firstLine(_ s: String) -> String {
        var code = false
        for raw in s.components(separatedBy: .newlines) {
            var l = raw.trimmingCharacters(in: .whitespaces)
            if l.hasPrefix("```") { code.toggle(); continue }
            if code || l.isEmpty || l.hasPrefix("|") || l.hasPrefix("---") { continue }
            l = l.replacingOccurrences(of: #"!?\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
                .replacingOccurrences(of: #"^(#+|[-*>]|\d+\.)\s+"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: "[*`]", with: "", options: .regularExpression)
            if !l.isEmpty { return String(l.prefix(200)) }
        }
        return "Click to read the answer"
    }
    /// When the last question was asked, from the end of the transcript. nil = not found there, so a long time ago.
    static func asked(_ path: String) -> Date? {
        guard let h = FileHandle(forReadingAtPath: (path as NSString).expandingTildeInPath) else { return nil }
        defer { try? h.close() }
        let end = (try? h.seekToEnd()) ?? 0
        try? h.seek(toOffset: end > 2_000_000 ? end - 2_000_000 : 0)
        guard let data = try? h.readToEnd() else { return nil }
        let iso = ISO8601DateFormatter(); iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        for line in data.split(separator: 10).reversed() where line.range(of: Data(#""type":"user""#.utf8)) != nil {
            guard let j = try? JSONSerialization.jsonObject(with: line) as? [String: Any], j["type"] as? String == "user",
                  j["isMeta"] as? Bool != true, j["isSidechain"] as? Bool != true, j["toolUseResult"] == nil else { continue }
            if let parts = (j["message"] as? [String: Any])?["content"] as? [[String: Any]], parts.contains(where: { $0["type"] as? String == "tool_result" }) { continue }
            return (j["timestamp"] as? String).flatMap(iso.date)
        }
        return nil
    }
    // MARK: still working? (for the eye: "Until Claude finishes")

    private static var helpers = Set<String>()   // sessions that stopped but left something running in the background
    private static func note(_ data: Data) {
        guard let cut = data.firstIndex(of: 10), let j = try? JSONSerialization.jsonObject(with: data[data.index(after: cut)...]) as? [String: Any] else { return }
        if let id = j["session_id"] as? String { told[id] = Date() }
        guard j["hook_event_name"] as? String == "Stop", let p = j["transcript_path"] as? String else { return }
        if (j["background_tasks"] as? [Any] ?? []).isEmpty { helpers.remove(p) } else { helpers.insert(p) }
    }
    /// Claude Code sessions at work now, from their transcripts. Silent for 30 minutes = not counted.
    static func working(_ root: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects"), now: Date = Date()) -> Int {
        let fm = FileManager.default
        var n = 0
        for dir in (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [] {
            for f in (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] where f.pathExtension == "jsonl" {
                let changed = (try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast, age = now.timeIntervalSince(changed)
                if age < 2 * 3600 && helpers.contains(f.path) || age < 30 * 60 && busy(f.path) { n += 1 }
            }
        }
        return n
    }
    /// The last word decides: a finished answer = done; a question, a tool or its result = at work.
    static func busy(_ path: String) -> Bool {
        guard let h = FileHandle(forReadingAtPath: path) else { return false }
        defer { try? h.close() }
        let end = (try? h.seekToEnd()) ?? 0
        try? h.seek(toOffset: end > 1_000_000 ? end - 1_000_000 : 0)
        guard let data = try? h.readToEnd() else { return false }
        for line in data.split(separator: 10).reversed() {
            guard line.range(of: Data(#""type":"user""#.utf8)) != nil || line.range(of: Data(#""type":"assistant""#.utf8)) != nil,
                  let j = try? JSONSerialization.jsonObject(with: line) as? [String: Any], j["isSidechain"] as? Bool != true, j["isMeta"] as? Bool != true,
                  let m = j["message"] as? [String: Any] else { continue }
            switch j["type"] as? String {
            case "assistant": let r = m["stop_reason"] as? String; return r == nil || r == "tool_use" || r == "pause_turn"
            case "user":
                let text = m["content"] as? String ?? (m["content"] as? [[String: Any]])?.compactMap { $0["text"] as? String }.first ?? ""
                if text.hasPrefix("<command-") || text.hasPrefix("<local-command") { continue }   // /model and the like
                return !text.hasPrefix("[Request interrupted")
            default: continue
            }
        }
        return true   // one very long step fills the end of the file
    }
    static func open(_ n: News) {
        if let id = n.session { Desk.open(id); return }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: n.app) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
    // The two hooks that bring the news. The command drops the message in `folder`, with the app Claude runs in on the first line.
    nonisolated static let command = #"d="$HOME/Library/Application Support/MiniIsland/claude"; if [ -d "$d" ]; then t=$(mktemp "$d/.XXXXXXXX") && { echo "$__CFBundleIdentifier"; cat; } > "$t" && mv "$t" "$d/n${t##*.}"; else cat >/dev/null; fi; exit 0"#
    nonisolated private static let marks = ["MiniIsland/claude"]
    static var connected: Bool { connected(Hooks.settings) }
    nonisolated static func connected(_ file: URL) -> Bool { Hooks.has("Stop", marks, file) && Hooks.has("Notification", marks, file) }
    nonisolated static func connect(_ on: Bool, _ file: URL = Hooks.settings) throws {
        try Hooks.set(on, [Hooks.Hook(event: "Stop", matcher: nil, command: command, timeout: 5), Hooks.Hook(event: "Notification", matcher: "permission_prompt", command: command, timeout: 5)], marks, file)
    }
    /// Is Claude Code on this Mac?
    static var here: Bool {
        FileManager.default.fileExists(atPath: Hooks.settings.deletingLastPathComponent().path) || NSWorkspace.shared.urlForApplication(withBundleIdentifier: Desk.app) != nil
    }
}
