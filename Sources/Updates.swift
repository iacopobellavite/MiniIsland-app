// New versions from inside the app. A small public page says which one is the latest; the app looks once a day and updates only when you click.
import AppKit
import CryptoKit
import SwiftUI

struct Release: Codable, Equatable { var version: String, sha256: String, notes: String? }

@MainActor final class Updates: ObservableObject {
    static let shared = Updates()
    enum State: Equatable { case quiet, looking, latest, found(Release), working, trouble(String) }
    @Published var state = State.quiet
    /// version.json and MiniIsland.zip at the root of the public repository (publish.sh writes both).
    let feed: URL
    init(feed: URL = URL(string: "https://raw.githubusercontent.com/iacopobellavite/MiniIsland-app/main/")!) { self.feed = feed }
    nonisolated static var mine: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }
    nonisolated static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("MiniIsland/update")
    struct Trouble: LocalizedError { var errorDescription: String?; init(_ s: String) { errorDescription = s } }

    func start() {
        let t = Timer(timeInterval: 3600, repeats: true) { _ in MainActor.assumeIsolated { self.daily() } }
        t.tolerance = 300
        RunLoop.main.add(t, forMode: .common)
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { MainActor.assumeIsolated { self.daily() } }
    }
    private func daily() {
        guard pref("updates"), Date().timeIntervalSince1970 - UserDefaults.standard.double(forKey: "updateLooked") > 86400 else { return }
        Task { await look(); if case .trouble = state { state = .quiet } }   // on its own it never complains
    }
    var found: Release? { if case .found(let r) = state { r } else { nil } }

    func look() async {
        guard state != .looking, state != .working else { return }
        state = .looking
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "updateLooked")
        do {
            let r = try JSONDecoder().decode(Release.self, from: try await get("version.json", 100_000))
            state = Self.newer(r.version, Self.mine) ? .found(r) : .latest
        } catch { state = .trouble((error as? Trouble)?.errorDescription ?? "Couldn't check. Try again later.") }
    }
    private func get(_ name: String, _ most: Int) async throws -> Data {
        var q = URLRequest(url: feed.appendingPathComponent(name)); q.cachePolicy = .reloadIgnoringLocalCacheData; q.timeoutInterval = 60
        let (d, a) = try await URLSession(configuration: .ephemeral).data(for: q)
        let code = (a as? HTTPURLResponse)?.statusCode ?? 0
        if code == 404 { throw Trouble("No updates have been published yet.") }
        guard code == 200, d.count <= most else { throw Trouble("Couldn't reach the update page.") }
        return d
    }
    /// 0.10 is newer than 0.9.
    nonisolated static func newer(_ a: String, _ b: String) -> Bool {
        guard a.wholeMatch(of: #/\d+(\.\d+)*/#) != nil else { return false }
        return a.compare(b, options: .numeric) == .orderedDescending
    }

    func install(_ r: Release) async {
        guard state == .found(r) else { return }
        if Awake.shared.lid { state = .trouble("The lid timer is running. Update after it ends."); return }
        state = .working
        do {
            let zip = try await get("MiniIsland.zip", 100_000_000), app = Bundle.main.bundleURL
            guard app.pathExtension == "app", FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path) else { throw Trouble("MiniIsland can't replace itself where it is now. Move it to Applications.") }
            let new = try await Task.detached { try Self.unpack(zip, r) }.value
            if Awake.shared.lid { throw Trouble("The lid timer is running. Update after it ends.") }
            try Self.swap(app, new)
            NSApp.terminate(nil)
        } catch { state = .trouble((error as? Trouble)?.errorDescription ?? "The update didn't work. This version stays.") }
    }
    /// The new app, checked: the announced file, whole, really MiniIsland, really that version.
    nonisolated static func unpack(_ zip: Data, _ r: Release, in folder: URL = folder) throws -> URL {
        guard SHA256.hash(data: zip).map({ String(format: "%02x", $0) }).joined() == r.sha256.lowercased() else { throw Trouble("The download is damaged. This version stays.") }
        let fm = FileManager.default, box = folder.appendingPathComponent("new"), file = folder.appendingPathComponent("new.zip")
        try? fm.removeItem(at: box)
        try fm.createDirectory(at: box, withIntermediateDirectories: true)
        try zip.write(to: file); defer { try? fm.removeItem(at: file) }
        let app = box.appendingPathComponent("MiniIsland.app")
        guard run("/usr/bin/ditto", ["-x", "-k", file.path, box.path]), let b = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")),
              b["CFBundleIdentifier"] as? String == "com.iacopobellavite.MiniIsland", b["CFBundleShortVersionString"] as? String == r.version,
              run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path]) else { throw Trouble("The download isn't a good MiniIsland. This version stays.") }
        return app
    }
    nonisolated private static func run(_ tool: String, _ args: [String]) -> Bool {
        let p = Process(); p.executableURL = URL(fileURLWithPath: tool); p.arguments = args
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return false }
        p.waitUntilExit(); return p.terminationStatus == 0
    }
    /// Waits until this app has quit, puts the new one in its place, opens it. The old one stays in the update folder; if anything fails it goes back.
    nonisolated static let script = #"""
    n=0; while kill -0 "$1" 2>/dev/null; do n=$((n+1)); [ $n -gt 150 ] && exit 1; sleep 0.2; done
    rm -rf "$4"; mv "$2" "$4" || { "$5" "$2"; exit 1; }
    mv "$3" "$2" || { rm -rf "$2"; mv "$4" "$2"; }
    "$5" "$2"
    """#
    nonisolated static func swap(_ app: URL, _ new: URL) throws {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", script, "sh", "\(getpid())", app.path, new.path, folder.appendingPathComponent("previous.app").path, "/usr/bin/open"]
        try p.run()
    }
}

struct UpdateRow: View {
    @ObservedObject var u = Updates.shared
    var body: some View {
        LabeledContent {
            if let r = u.found { Button("Update to \(r.version)") { Task { await u.install(r) } } }
            else { Button("Check now") { Task { await u.look() } }.disabled(u.state == .looking || u.state == .working) }
        } label: { Text("Updates"); Text(line) }
    }
    private var line: String {
        switch u.state {
        case .quiet: "You have \(Updates.mine)"
        case .looking: "Checking…"
        case .latest: "\(Updates.mine) is the latest version"
        case .found(let r): r.notes ?? "MiniIsland closes and opens again by itself"
        case .working: "Downloading…"
        case .trouble(let t): t
        }
    }
}
