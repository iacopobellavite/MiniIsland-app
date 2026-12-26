// The eye in the menu bar: keep the Mac on for a while, screen locked or lid closed.
// Lid open: a normal macOS request, gone when the app quits. Lid closed: only an administrator can ask (pmset disablesleep), so macOS
// asks for the password each time, and a small root loop puts everything back by itself, even if MiniIsland is no longer running.
import AppKit
import IOKit.pwr_mgt

@MainActor final class Awake: NSObject, NSMenuDelegate {
    static let shared = Awake()
    static let times = [10, 30, 60, 120], lowBattery = 20
    static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("MiniIsland/awake")
    private(set) var until: Date?, lid = false, claude = false   // claude = ends when Claude does, `until` is the latest
    private var item: NSStatusItem?, assertion: IOPMAssertionID = 0, stuck = false, asking = false, ticks = 0, idle = 0

    func start() {
        let fm = FileManager.default
        try? fm.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        if UserDefaults.standard.double(forKey: "awakeUntil") > Date().timeIntervalSince1970, Self.sleepIsOff() {   // reopened while the lid timer runs
            until = Date(timeIntervalSince1970: UserDefaults.standard.double(forKey: "awakeUntil")); lid = true; claude = UserDefaults.standard.bool(forKey: "awakeClaude")
        } else {
            stuck = Self.sleepIsOff()
            if !stuck { for f in (try? fm.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)) ?? [] { try? fm.removeItem(at: f) } }   // stop files of finished runs
        }
        layout()
        let t = Timer(timeInterval: 1, repeats: true) { _ in MainActor.assumeIsolated { self.tick() } }
        t.tolerance = 0.3
        RunLoop.main.add(t, forMode: .common)
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { self.layout() } }
    }
    /// Shows or hides the eye (Settings). It stays while something is on.
    private func layout() {
        let want = pref("eye") || until != nil
        if want, item == nil {
            let i = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength), m = NSMenu()
            m.delegate = self; m.autoenablesItems = false; i.menu = m; i.button?.imagePosition = .imageLeading
            item = i
            draw()
        } else if !want, let i = item { NSStatusBar.system.removeStatusItem(i); item = nil }
    }
    private func draw() {
        guard let b = item?.button else { return }
        let on = until != nil, image = NSImage(systemSymbolName: on ? "eye" : stuck ? "eye.trianglebadge.exclamationmark" : "eye.slash", accessibilityDescription: on ? "The Mac stays on" : "Keep the Mac on")
        image?.isTemplate = true
        let text = until.map { claude ? " Claude" : " " + Self.short($0.timeIntervalSinceNow) } ?? ""
        if b.title != text || b.image == nil || b.tag != (on ? 1 : stuck ? 2 : 0) { b.image = image; b.title = text; b.tag = on ? 1 : stuck ? 2 : 0; b.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium) }
    }
    static func short(_ s: Double) -> String { let m = max(1, Int((s / 60).rounded(.up))); return m < 60 ? "\(m)m" : m % 60 == 0 ? "\(m / 60)h" : "\(m / 60)h\(String(format: "%02d", m % 60))" }

    private func tick() {
        guard let u = until else { return }
        ticks += 1
        if u <= Date() { end() }
        else if lid, ticks % 15 == 0, !Self.sleepIsOff() { end() }   // the loop stopped early: low battery
        else if claude, ticks % 15 == 0 { idle = Claude.working() == 0 ? idle + 1 : 0; if idle >= 3 { end() } }   // quiet for half a minute: really done
        draw()
    }

    // MARK: menu

    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        if let u = until {
            let t = u.formatted(date: .omitted, time: .shortened)
            info(m, (claude ? "On until Claude finishes, \(t) at the latest" : "On until \(t)") + (lid ? ", even with the lid closed" : ""))
            add(m, "Turn off", #selector(turnOff)); m.addItem(.separator())
        } else if stuck {
            info(m, "Sleep is switched off on this Mac"); add(m, "Switch sleep back on…", #selector(repair)); m.addItem(.separator())
        }
        let working = Claude.working() > 0
        m.addItem(.sectionHeader(title: "Keep the Mac on, lid open or locked"))
        add(m, "Until Claude finishes", #selector(open(_:)), 0, working)
        for n in Self.times { add(m, Self.label(n), #selector(open(_:)), n) }
        m.addItem(.separator())
        m.addItem(.sectionHeader(title: "Also with the lid closed"))
        add(m, "Until Claude finishes…", #selector(closed(_:)), 0, working)
        for n in Self.times { add(m, Self.label(n) + "…", #selector(closed(_:)), n) }
        m.addItem(.separator())
        if !working { info(m, "Claude Code isn't working on anything now") }
        info(m, "Lid closed: asks for your password, stops at \(Self.lowBattery)% battery")
    }
    static func label(_ n: Int) -> String { n < 60 ? "\(n) minutes" : n == 60 ? "1 hour" : "\(n / 60) hours" }
    private func info(_ m: NSMenu, _ s: String) { let i = NSMenuItem(title: s, action: nil, keyEquivalent: ""); i.isEnabled = false; m.addItem(i) }
    private func add(_ m: NSMenu, _ s: String, _ a: Selector, _ tag: Int = 0, _ on: Bool = true) { let i = NSMenuItem(title: s, action: a, keyEquivalent: ""); i.target = self; i.tag = tag; i.isEnabled = on && !asking; m.addItem(i) }

    @objc private func open(_ i: NSMenuItem) { keep(i.tag) }
    @objc private func closed(_ i: NSMenuItem) { keepClosed(i.tag) }
    @objc private func turnOff() { end() }
    @objc private func repair() { admin("/usr/bin/pmset -a disablesleep 0", "MiniIsland wants to switch sleep back on.") { _ in self.stuck = Self.sleepIsOff(); self.draw() } }

    // MARK: on and off

    /// 0 minutes = until Claude finishes, 2 hours at most.
    func keep(_ minutes: Int) {
        end()
        IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleSystemSleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "MiniIsland: keep the Mac on" as CFString, &assertion)
        begin(minutes, lid: false)
    }
    func keepClosed(_ minutes: Int) {
        end()
        let id = UUID().uuidString   // each run has its own stop file: starting a new one never confuses the old one
        // The time starts after the password, so a slow answer doesn't shorten it.
        admin("(" + Self.loop(seconds: (minutes == 0 ? 120 : minutes) * 60, stop: Self.folder.appendingPathComponent(id).path) + ") >/dev/null 2>&1 &", "MiniIsland wants to keep this Mac on \(minutes == 0 ? "until Claude finishes (2 hours at most)" : "for " + Self.label(minutes)), even with the lid closed.") { ok in
            guard ok else { return }
            self.begin(minutes, lid: true)
            UserDefaults.standard.set(self.until!.timeIntervalSince1970, forKey: "awakeUntil"); UserDefaults.standard.set(id, forKey: "awakeRun"); UserDefaults.standard.set(minutes == 0, forKey: "awakeClaude")
        }
    }
    private func begin(_ minutes: Int, lid: Bool) { until = Date().addingTimeInterval(Double((minutes == 0 ? 120 : minutes) * 60)); claude = minutes == 0; self.lid = lid; stuck = false; ticks = 0; idle = 0; layout(); draw() }
    func end() {
        if assertion != 0 { IOPMAssertionRelease(assertion); assertion = 0 }
        if lid, let id = UserDefaults.standard.string(forKey: "awakeRun") { FileManager.default.createFile(atPath: Self.folder.appendingPathComponent(id).path, contents: nil); UserDefaults.standard.removeObject(forKey: "awakeUntil") }   // the loop sees it within 3 s
        until = nil; lid = false; claude = false; layout(); draw()
    }

    static func sleepIsOff() -> Bool { MacSwipes.run("/usr/bin/pmset", ["-g"]).range(of: #"SleepDisabled\s+1"#, options: .regularExpression) != nil }

    /// What runs as root, whole and inline: nothing on disk that another program could change. It only looks whether `stop` exists.
    /// Ends at the time, at `stop`, on low battery or when killed; always puts sleep back, and if the lid is then closed the Mac sleeps at once.
    static func loop(seconds: Int, stop: String, pmset: String = "/usr/bin/pmset", ioreg: String = "/usr/sbin/ioreg", pause: Int = 3) -> String {
        """
        lid() { \(ioreg) -r -k AppleClamshellState -d 1 | /usr/bin/grep -q '"AppleClamshellState" = Yes'; }
        back() { trap - EXIT; \(pmset) -a disablesleep 0; /bin/sleep 2; if lid && \(ioreg) -r -k AppleClamshellState -d 1 | /usr/bin/grep -q '"AppleClamshellCausesSleep" = Yes'; then \(pmset) sleepnow; fi; exit 0; }
        trap back EXIT; trap back HUP INT TERM
        end=$(( $(/bin/date +%s) + \(seconds) )); dark=0
        while [ $(/bin/date +%s) -lt $end ] && [ ! -e '\(stop)' ]; do
        \(pmset) -g | /usr/bin/grep -q 'SleepDisabled.*1' || \(pmset) -a disablesleep 1
        b=$(\(pmset) -g batt); case "$b" in *"'Battery Power'"*) n=$(echo "$b" | /usr/bin/sed -n 's/.*[^0-9]\\([0-9][0-9]*\\)%.*/\\1/p' | /usr/bin/head -1); if [ "${n:-100}" -le \(lowBattery) ]; then break; fi;; esac
        if lid; then if [ $dark = 0 ]; then \(pmset) displaysleepnow; dark=1; fi; else dark=0; fi
        /bin/sleep \(pause)
        done
        """
    }
    /// macOS shows its own password window; MiniIsland never sees the password.
    private func admin(_ script: String, _ why: String, _ done: @escaping @MainActor (Bool) -> Void) {
        func quote(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\"" }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", "do shell script \(quote(script)) with prompt \(quote(why)) with administrator privileges"]
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        p.terminationHandler = { q in let ok = q.terminationStatus == 0; DispatchQueue.main.async { MainActor.assumeIsolated { self.asking = false; done(ok) } } }
        asking = true
        if (try? p.run()) == nil { asking = false; done(false) }
    }
}
