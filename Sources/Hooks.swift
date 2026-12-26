// MiniIsland's own hooks in Claude Code's settings (~/.claude/settings.json). Only a click in Settings or in the tour adds or removes them;
// everything else in the file stays as it is, and a copy of the file from before is kept beside it.
import AppKit
import SwiftUI

enum Hooks {
    struct Hook { var event: String, matcher: String?, command: String, timeout: Int }
    enum Trouble: LocalizedError { case unreadable
        var errorDescription: String? { "~/.claude/settings.json couldn't be read, so nothing was changed." }
    }
    static let settings = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")

    /// A hook of ours is known by the words in its command.
    private static func ours(_ entry: Any, _ marks: [String]) -> Bool {
        ((entry as? [String: Any])?["hooks"] as? [[String: Any]] ?? []).contains { h in let c = h["command"] as? String ?? ""; return marks.allSatisfy(c.contains) }
    }
    static func has(_ event: String, _ marks: [String], _ file: URL = settings) -> Bool {
        guard let d = try? Data(contentsOf: file), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return false }
        return ((j["hooks"] as? [String: Any])?[event] as? [Any] ?? []).contains { ours($0, marks) }
    }
    static func set(_ on: Bool, _ mine: [Hook], _ marks: [String], _ link: URL = settings) throws {
        let file = link.resolvingSymlinksInPath(), fm = FileManager.default
        var j: [String: Any] = [:]
        if fm.fileExists(atPath: file.path) {
            guard let d = try? Data(contentsOf: file), let k = try? JSONSerialization.jsonObject(with: d) as? [String: Any], k["hooks"] == nil || k["hooks"] is [String: Any] else { throw Trouble.unreadable }
            j = k
            let copy = file.deletingLastPathComponent().appendingPathComponent("settings.json.before-miniisland")
            if !fm.fileExists(atPath: copy.path) { try fm.copyItem(at: file, to: copy) }
        } else if !on { return } else { try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true) }
        var hooks = j["hooks"] as? [String: Any] ?? [:]
        for h in mine {
            guard hooks[h.event] == nil || hooks[h.event] is [Any] else { throw Trouble.unreadable }
            var list = (hooks[h.event] as? [Any] ?? []).filter { !ours($0, marks) }
            if on {
                var entry: [String: Any] = ["hooks": [["type": "command", "command": h.command, "timeout": h.timeout] as [String: Any]]]
                if let m = h.matcher { entry["matcher"] = m }
                list.append(entry)
            }
            hooks[h.event] = list.isEmpty ? nil : list
        }
        j["hooks"] = hooks.isEmpty ? nil : hooks
        try JSONSerialization.data(withJSONObject: j, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]).write(to: file, options: .atomic)
    }
}

/// Connect Claude: Kevin hears when a session finishes or needs you.
struct ClaudeRow: View {
    @State private var on = Claude.connected
    @State private var trouble = ""
    var body: some View {
        LabeledContent {
            if on { Button("Disconnect") { change(false) } } else { Button("Connect") { change(true) }.disabled(!Claude.here) }
        } label: {
            Text(on ? "Connected to Claude Code" : "Connect Claude Code")
            Text(!trouble.isEmpty ? trouble : on ? "Kevin hears when a session finishes or needs you" : Claude.here ? "Adds two hooks to Claude Code's settings, so Kevin hears when a session finishes or needs you" : "Claude Code isn't on this Mac")
        }
    }
    private func change(_ want: Bool) {
        do { try Claude.connect(want); trouble = "" } catch { trouble = error.localizedDescription }
        on = Claude.connected
    }
}
