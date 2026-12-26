// Allow or Deny Claude from the notch. Claude Code runs `MiniIsland --ask` when it is about to ask for a permission (a PermissionRequest hook);
// that small process hands the request to the app over a private socket and waits. The Claude app asks at the same time: the first answer counts.
// Only a real click on Allow allows. No answer, the app closed, anything unclear = nothing is said and Claude's own question stands.
import AppKit
import SwiftUI

/// What Claude wants to do, all of it. If it doesn't fit beside Kevin, there is no Allow.
struct Request: Equatable {
    static let width: CGFloat = 270, font = NSFont.monospacedSystemFont(ofSize: 10.5, weight: .regular), lines = 10
    var id = UUID(), what: String, words: String, fits: Bool, text: CGFloat   // text = height of the words
    var height: CGFloat { (fits ? text : 28) + 78 }

    init?(_ tool: String, _ input: [String: Any]) {
        guard !tool.isEmpty, !["AskUserQuestion", "ExitPlanMode"].contains(tool) else { return nil }   // those need more than yes or no
        what = switch tool { case "Bash": "Run a command"; case "Edit", "MultiEdit": "Edit a file"; case "Write": "Write a file"; default: Self.plain(tool) }
        let first = ["command", "file_path", "url", "old_string", "new_string", "content"]
        var parts: [String] = []
        for k in first where input[k] is String { let v = input[k] as! String; parts.append(k == "old_string" ? "− " + v : k == "new_string" ? "+ " + v : v) }
        for k in input.keys.sorted() where !(first.contains(k) && input[k] is String) {   // everything else too: an option can change what a command does
            if k == "description" || k == "timeout" { continue }
            let v = input[k]!
            let s = v as? String ?? (try? JSONSerialization.data(withJSONObject: v, options: [.fragmentsAllowed, .sortedKeys, .withoutEscapingSlashes])).map { String(decoding: $0, as: UTF8.self) } ?? "\(v)"
            parts.append("\(k): \(s)")
        }
        let all = Self.plain(parts.joined(separator: "\n"))
        let line = ceil(Self.font.ascender - Self.font.descender + Self.font.leading)
        text = all.count > 2000 ? .infinity : ceil((all as NSString).boundingRect(with: CGSize(width: Self.width - 26, height: .infinity), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: Self.font]).height)
        fits = !all.isEmpty && text <= line * CGFloat(Self.lines) + 1
        words = all
    }
    /// Invisible and direction-changing characters are written out, so what you read is what runs.
    static func plain(_ s: String) -> String {
        var o = ""
        for u in s.unicodeScalars {
            switch u.properties.generalCategory {
            case .control where u != "\n" && u != "\t", .format, .privateUse, .surrogate, .unassigned, .lineSeparator, .paragraphSeparator: o += "\\u{\(String(u.value, radix: 16))}"
            default: o.unicodeScalars.append(u)
            }
        }
        return o
    }
}

/// Beside Kevin: what Claude wants, Deny, Allow.
struct RequestView: View {
    let n: News, r: Request, s: Island
    @State private var since = Date()
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(r.what) · \(n.project)").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
            Group {
                if r.fits { Text(r.words).font(Font(Request.font)).foregroundStyle(Color(white: 0.85)).fixedSize(horizontal: false, vertical: true) }
                else { Text("Too long to show here. Read it in Claude.").font(.system(size: 11)).foregroundStyle(Color(white: 0.75)) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) {
                Pill(text: "Open", strong: false) { n.open(s) }
                Spacer(minLength: 0)
                Pill(text: "Deny", strong: false) { answer(false) }
                if r.fits { Pill(text: "Allow") { answer(true) } }
            }
        }
        .padding(13).frame(width: Request.width, alignment: .leading).background(.black, in: RoundedRectangle(cornerRadius: 14))
        .onAppear { since = Date() }
    }
    private func answer(_ yes: Bool) {
        guard Date().timeIntervalSince(since) > 0.5 else { return }   // it just appeared under the mouse
        if yes, !Answers.byHand(NSApp.currentEvent) { n.open(s); return }   // a program pressed it, not you: answer in Claude
        Answers.say(yes, r.id)
        s.leave()
    }
}

@MainActor enum Answers {
    nonisolated static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("MiniIsland/ask")
    nonisolated static var path: String { folder.appendingPathComponent("s").path }
    private static var door: DispatchSourceRead?, open: [UUID: DispatchSourceRead] = [:]   // requests that still wait
    static var waiting: Int { open.count }

    /// Clicks made by programs carry the number of the program; those of the trackpad and the mouse carry 0.
    static func byHand(_ e: NSEvent?) -> Bool {
        guard let e, e.type == .leftMouseUp, let c = e.cgEvent else { return false }
        return c.getIntegerValueField(.eventSourceUnixProcessID) == 0
    }

    static func start(_ s: Island) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        unlink(path)
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return }
        guard address({ bind(fd, $0, $1) }) == 0, chmod(path, 0o600) == 0, listen(fd, 8) == 0 else { close(fd); return }
        let d = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        d.setEventHandler { MainActor.assumeIsolated { let c = accept(fd, nil, nil); if c >= 0 { take(c, s) } } }
        d.setCancelHandler { close(fd) }
        d.resume(); door = d
    }
    private static func take(_ fd: Int32, _ s: Island) {
        guard sameApp(fd) else { close(fd); return }
        var one: Int32 = 1; setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, 4)
        _ = fcntl(fd, F_SETFL, O_NONBLOCK)
        let id = UUID(), r = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        var got = Data(), told = false
        r.setCancelHandler { close(fd) }
        r.setEventHandler { MainActor.assumeIsolated {
            var b = [UInt8](repeating: 0, count: 65536)
            let n = read(fd, &b, b.count)
            if n < 0, errno == EAGAIN || errno == EINTR { return }
            if n <= 0 || got.count > 4_000_000 { r.cancel(); gone(id, s); return }   // answered in Claude, or Claude stopped
            if told { return }
            got.append(contentsOf: b[..<n])
            guard got.last == 0 else { return }
            told = true
            open[id] = r
            if let news = parse(got.dropLast(), id), hear(news, s) { return }
            open[id] = nil; r.cancel()
        } }
        r.resume()
    }
    /// First line = the app Claude runs in, then the hook's JSON, like the other hooks.
    static func parse(_ data: Data, _ id: UUID) -> News? {
        guard let cut = data.firstIndex(of: 10), let j = try? JSONSerialization.jsonObject(with: data[data.index(after: cut)...]) as? [String: Any],
              j["hook_event_name"] as? String == "PermissionRequest", var r = Request(j["tool_name"] as? String ?? "", j["tool_input"] as? [String: Any] ?? [:]) else { return nil }
        r.id = id
        return News(kind: .ask, project: Claude.name(j["cwd"] as? String ?? ""), text: "\(r.what): \(r.words.prefix(200))", app: String(decoding: data[..<cut], as: UTF8.self), cli: j["session_id"] as? String ?? "", request: r)
    }
    /// false = not worth showing: you are looking at that session, or it is switched off.
    private static func hear(_ news: News, _ s: Island) -> Bool {
        var n = news
        guard n.app == Desk.app, pref("claudeAsk") else { return false }
        if let d = Desk.find(n.cli) { n.session = d.id; if !d.title.isEmpty { n.project = d.title } }
        guard !Claude.looking(n, front: NSWorkspace.shared.frontmostApplication?.bundleIdentifier, focus: { Desk.focus() }) else { return false }
        Claude.told[n.cli] = Date()
        Claude.put(n, s)
        return true
    }
    static func say(_ yes: Bool, _ id: UUID) {
        guard let r = open.removeValue(forKey: id) else { return }
        let w = Array((yes ? "allow" : "deny").utf8)
        _ = write(Int32(r.handle), w, w.count)
        r.cancel()
    }
    private static func gone(_ id: UUID, _ s: Island) {
        open[id] = nil
        s.news.removeAll { $0.request?.id == id }
        if s.shown?.request?.id == id { s.leave() }
    }
    /// Once a second: requests nobody shows any more (you clicked Kevin away, or went to the session) are let go without an answer.
    static func sweep(_ s: Island) {
        guard !open.isEmpty else { return }
        let live = Set((s.news + [s.shown].compactMap { $0 }).compactMap { $0.request?.id })
        for (id, r) in open where !live.contains(id) { open[id] = nil; r.cancel() }
    }

    // MARK: the other side, `MiniIsland --ask`

    /// Runs inside Claude Code's hook. Prints a decision only after a click in the notch.
    nonisolated static func ask() -> Never {
        let input = FileHandle.standardInput.readDataToEndOfFile(), app = ProcessInfo.processInfo.environment["__CFBundleIdentifier"] ?? ""
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0, address({ Darwin.connect(fd, $0, $1) }) == 0, sameApp(fd) else { exit(0) }
        var one: Int32 = 1; setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, 4)
        let out = Data((app + "\n").utf8) + input + Data([0])
        var sent = 0
        while sent < out.count {
            let n = out.withUnsafeBytes { write(fd, $0.baseAddress! + sent, out.count - sent) }
            if n <= 0 { if n < 0, errno == EINTR { continue }; exit(0) }
            sent += n
        }
        var said = Data(), b = [UInt8](repeating: 0, count: 16)
        while true {
            var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let k = poll(&p, 1, 5000)
            if getppid() == 1 { exit(0) }   // Claude is no longer there
            if k <= 0 { continue }
            let n = read(fd, &b, b.count)
            if n < 0, errno == EINTR { continue }
            if n <= 0 { break }
            said.append(contentsOf: b[..<n])
        }
        if let d = decision(String(decoding: said, as: UTF8.self)) { print(d) }
        exit(0)
    }
    nonisolated static func decision(_ said: String) -> String? {
        switch said {
        case "allow": #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}"#
        case "deny": #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"deny","message":"The user said no, from the notch."}}}"#
        default: nil
        }
    }
    nonisolated private static func address(_ use: (UnsafePointer<sockaddr>, socklen_t) -> Int32) -> Int32 {
        var a = sockaddr_un(); a.sun_family = sa_family_t(AF_UNIX)
        let p = Array(path.utf8CString)
        guard p.count <= MemoryLayout.size(ofValue: a.sun_path) else { return -1 }
        withUnsafeMutableBytes(of: &a.sun_path) { b in p.withUnsafeBytes { b.copyMemory(from: $0) } }
        return withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { use($0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }
    }
    /// Both ends must be this very program, so nothing else can answer for you.
    nonisolated private static func sameApp(_ fd: Int32) -> Bool {
        var pid: pid_t = 0, n = socklen_t(MemoryLayout<pid_t>.size)
        guard getsockopt(fd, SOL_LOCAL, LOCAL_PEERPID, &pid, &n) == 0 else { return false }
        func file(_ p: pid_t) -> String { var b = [CChar](repeating: 0, count: 4096); return proc_pidpath(p, &b, 4096) > 0 ? String(cString: b) : "" }
        let other = file(pid)
        return !other.isEmpty && other == file(getpid())
    }

    // MARK: the hook in ~/.claude/settings.json (Settings switch)

    nonisolated static let command = #"m="/Applications/MiniIsland.app/Contents/MacOS/MiniIsland"; if [ -x "$m" ]; then "$m" --ask; else cat >/dev/null; fi; exit 0"#
    nonisolated private static let marks = ["MiniIsland", "--ask"]
    nonisolated static func connected(_ file: URL = Hooks.settings) -> Bool { Hooks.has("PermissionRequest", marks, file) }
    nonisolated static func connect(_ on: Bool, _ file: URL = Hooks.settings) throws {
        try Hooks.set(on, [Hooks.Hook(event: "PermissionRequest", matcher: nil, command: command, timeout: 86400)], marks, file)
    }
}

/// Off until you turn it on: it lets a click in the notch answer for you.
struct AnswerSwitch: View {
    @State private var on = Answers.connected()
    @State private var trouble = ""
    var body: some View {
        Toggle(isOn: Binding(get: { on }, set: { want in
            do { try Answers.connect(want); trouble = "" } catch { trouble = error.localizedDescription }
            on = Answers.connected()
        })) {
            Text("Allow or Deny from the notch")
            Text(trouble.isEmpty ? "Mouse on Kevin when he waits: you read what Claude wants to do and answer there. Turning this on adds a hook to Claude Code's settings. Sessions in the Claude app only" : trouble)
        }
    }
}
