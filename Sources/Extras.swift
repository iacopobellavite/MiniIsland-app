// Small things around the notch: new screenshots on the shelf, battery and headphones pop-ups, quick to-do.
import AppKit
import SwiftUI
import Carbon.HIToolbox
import CoreAudio
import IOKit.ps
import QuickLookThumbnailing

@MainActor enum Extras {
    static func start(_ s: Island) { Shots.start(s); Power.start(s); Headphones.start(s); Quick.start(s) }
}

// MARK: - Screenshots → shelf

/// Spotlight marks every screenshot, wherever it is saved; those copied to the clipboard carry a mark inside, whatever the shortcut. New ones go on the shelf; unused ones leave after an hour, five at most.
@MainActor enum Shots {
    static let stay = 3600.0, most = 5
    private static var query: NSMetadataQuery?, began = Date()
    private static var dates: [String: Double] {
        get { UserDefaults.standard.dictionary(forKey: "shotDates") as? [String: Double] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "shotDates") }
    }
    static func start(_ s: Island) {
        let q = NSMetadataQuery()
        q.predicate = NSPredicate(format: "kMDItemIsScreenCapture == 1"); q.searchScopes = [NSMetadataQueryLocalComputerScope]
        NotificationCenter.default.addObserver(forName: .NSMetadataQueryDidUpdate, object: q, queue: .main) { note in
            let new = (note.userInfo?[NSMetadataQueryUpdateAddedItemsKey] as? [NSMetadataItem] ?? []).compactMap { i in
                (i.value(forAttribute: NSMetadataItemPathKey) as? String).map { ($0, i.value(forAttribute: NSMetadataItemFSCreationDateKey) as? Date ?? Date()) } }
            MainActor.assumeIsolated { for (p, d) in new { add(p, d, s) } }
        }
        query = q; began = Date(); q.start()
        seen = NSPasteboard.general.changeCount; done = seen   // what was copied before is not news
        let c = Timer(timeInterval: 0.4, repeats: true) { _ in MainActor.assumeIsolated { copied(NSPasteboard.general, s) } }
        c.tolerance = 0.1
        RunLoop.main.add(c, forMode: .common)
        let t = Timer(timeInterval: 60, repeats: true) { _ in MainActor.assumeIsolated { tidy(s, Date()); sweep(s, Date()) } }
        t.tolerance = 20
        RunLoop.main.add(t, forMode: .common)
    }
    // Screenshots that go to the clipboard, not to a file (⌃⌘⇧4, or your own shortcut). They are recognised by the mark macOS writes in the picture.
    nonisolated static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("MiniIsland/screenshots")
    private static var seen = 0, done = 0
    static func copied(_ pb: NSPasteboard, _ s: Island) {
        let n = pb.changeCount
        if let c = clip, c.count != n || !s.shelf.contains(where: { $0.path == c.path }) { listen(nil, s) }   // something else was copied, or it left the shelf
        guard n == seen else { seen = n; return }   // changed now: look at the next turn, when it is complete
        guard n != done else { return }
        done = n
        guard pref("shots"), let d = screenshot(pb) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let url = folder.appendingPathComponent("Screenshot \(f.string(from: Date())).png")
        if (try? d.write(to: url, options: .atomic)) != nil { add(url.path, Date(), s); listen((n, url.path), s) }
    }
    /// macOS doesn't say when something is pasted, so the app looks for ⌘V, only while a copied screenshot is on the shelf and still on the clipboard.
    /// Every other key is ignored, nothing is kept. Needs Accessibility, like the window chips.
    private static var clip: (count: Int, path: String)?, keys: Any?
    private static func listen(_ c: (count: Int, path: String)?, _ s: Island) {
        if let k = keys { NSEvent.removeMonitor(k); keys = nil }
        clip = c
        if c != nil { keys = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { e in MainActor.assumeIsolated { key(e, NSPasteboard.general, s) } } }
    }
    static func key(_ e: NSEvent, _ pb: NSPasteboard, _ s: Island, after wait: Double = 30) {
        guard !e.isARepeat, !e.modifierFlags.isDisjoint(with: [.command, .control]), e.charactersIgnoringModifiers?.lowercased() == "v", let c = clip, c.count == pb.changeCount else { return }   // ⌃V = paste a picture in Terminal
        listen(nil, s)
        leave(c.path, s, wait)
    }
    /// Not while you are looking at the shelf: it waits until the mouse is gone.
    private static func leave(_ path: String, _ s: Island, _ wait: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { MainActor.assumeIsolated { s.hovering || s.draggingOut ? leave(path, s, 2) : s.shelf.removeAll { $0.path == path } } }
    }
    /// The kinds are checked first: anything that isn't only a picture (text, files, passwords) is never read.
    static func screenshot(_ pb: NSPasteboard) -> Data? {
        let only: Set = ["public.png", "Apple PNG pasteboard type", "public.tiff", "NeXT TIFF v4.0 pasteboard type"]
        guard let t = pb.types, t.contains(.png), t.allSatisfy({ only.contains($0.rawValue) }), let d = pb.data(forType: .png), let i = CGImageSourceCreateWithData(d as CFData, nil),
              let p = CGImageSourceCopyPropertiesAtIndex(i, 0, nil) as? [CFString: Any], (p[kCGImagePropertyExifDictionary] as? [CFString: Any])?[kCGImagePropertyExifUserComment] as? String == "Screenshot" else { return nil }
        return d
    }
    /// The copies in our own folder go after a day, once off the shelf: an app you dropped one in may still be reading it.
    static func sweep(_ s: Island, _ now: Date, _ folder: URL = folder) {
        for f in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] where f.pathExtension == "png" && !s.shelf.contains(where: { $0.lastPathComponent == f.lastPathComponent }) {
            if let m = try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, now.timeIntervalSince(m) > 24 * 3600 { try? FileManager.default.removeItem(at: f) }
        }
    }
    static func add(_ path: String, _ made: Date, _ s: Island) {
        let url = URL(fileURLWithPath: path)
        guard pref("shots"), made > began.addingTimeInterval(-5), !s.shelf.contains(url) else { return }   // not old ones that Spotlight finds late
        dates[path] = Date().timeIntervalSince1970
        s.shelf.append(url); tidy(s, Date())
    }
    /// Only screenshots that came by themselves; files you put there stay.
    static func tidy(_ s: Island, _ now: Date) {
        var d = dates.filter { p, _ in s.shelf.contains { $0.path == p } }
        let old = d.filter { now.timeIntervalSince1970 - $0.value > stay }.keys, extra = d.sorted { $0.value > $1.value }.dropFirst(most).map(\.key), out = Set(old).union(extra)
        out.forEach { d[$0] = nil }
        if !out.isEmpty { s.shelf.removeAll { out.contains($0.path) } }
        if d != dates { dates = d }
    }
}

/// What is in the file, or its icon.
struct Thumb: View {
    let url: URL
    @State private var image: NSImage?
    var body: some View {
        Image(nsImage: image ?? NSWorkspace.shared.icon(forFile: url.path)).resizable().aspectRatio(contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: image == nil ? 0 : 5)).frame(width: 48, height: 48)
            .task(id: url) {
                guard UserDefaults.standard.dictionary(forKey: "shotDates")?[url.path] != nil else { return }   // screenshots all look the same by icon
                let r = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 48, height: 48), scale: 2, representationTypes: .thumbnail)
                if let c = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: r).cgImage { image = NSImage(cgImage: c, size: NSSize(width: c.width / 2, height: c.height / 2)) }
            }
    }
}

// MARK: - Battery and headphones

@MainActor enum Power {
    private static weak var s: Island?
    private static var was: (plugged: Bool, percent: Int)?
    static func start(_ island: Island) {
        s = island
        if let src = IOPSNotificationCreateRunLoopSource({ _ in MainActor.assumeIsolated { Power.changed() } }, nil)?.takeRetainedValue() { CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes) }
        was = read()
    }
    static func read() -> (plugged: Bool, percent: Int)? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for p in list {
            guard let d = IOPSGetPowerSourceDescription(info, p)?.takeUnretainedValue() as? [String: Any], d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType, let c = d[kIOPSCurrentCapacityKey] as? Int else { continue }
            return (d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue, c)
        }
        return nil
    }
    private static func changed() {
        guard let now = read() else { return }
        if let was, pref("battery"), let f = news(was, now) { s?.show(f, for: 3) }
        was = now
    }
    nonisolated static func news(_ was: (plugged: Bool, percent: Int), _ now: (plugged: Bool, percent: Int)) -> Flash? {
        if now.plugged { return was.plugged ? nil : .note("bolt.fill", "\(now.percent)%") }
        return [10, 20].contains { was.percent > $0 && now.percent <= $0 } ? .note("battery", "\(now.percent)% left", warn: true) : nil
    }
}

/// Drawn here: Apple's battery symbol ignores the colour it is given.
struct LowBattery: View {
    var body: some View {
        HStack(spacing: 1.5) {
            RoundedRectangle(cornerRadius: 3).strokeBorder(lineWidth: 1.3).frame(width: 21, height: 11).overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 1.2).frame(width: 4, height: 6.4).padding(.leading, 2.5) }
            Capsule().frame(width: 1.6, height: 4)
        }
    }
}

/// When the sound moves to Bluetooth headphones. Asks CoreAudio, so no Bluetooth permission.
@MainActor enum Headphones {
    private static var last: String?
    private static func get<T>(_ id: AudioObjectID, _ sel: AudioObjectPropertySelector, _ start: T) -> T? {
        var a = AudioObjectPropertyAddress(mSelector: sel, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain), v = start, n = UInt32(MemoryLayout<T>.size)
        return withUnsafeMutablePointer(to: &v) { AudioObjectGetPropertyData(id, &a, 0, nil, &n, $0) } == noErr ? v : nil
    }
    /// Name of the output in use if it is Bluetooth.
    static func current() -> String? {
        guard let id = get(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, AudioObjectID(0)), id != 0,
              let kind = get(id, kAudioDevicePropertyTransportType, UInt32(0)), kind == kAudioDeviceTransportTypeBluetooth || kind == kAudioDeviceTransportTypeBluetoothLE,
              let name = get(id, kAudioObjectPropertyName, nil as Unmanaged<CFString>?) else { return nil }
        return name?.takeRetainedValue() as String?
    }
    static func start(_ s: Island) {
        last = current()
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, .main) { [weak s] _, _ in
            MainActor.assumeIsolated {
                let now = current()
                if let now, now != last, pref("headphones") { s?.show(note(now), for: 3) }
                last = now
            }
        }
    }
    nonisolated static func note(_ name: String) -> Flash {
        let n = name.lowercased(), icon = n.contains("airpods max") ? "airpodsmax" : n.contains("airpods pro") ? "airpodspro" : n.contains("airpods") ? "airpods" : "headphones"
        return .note(icon, n.contains("airpods") ? (n.contains("max") ? "AirPods Max" : n.contains("pro") ? "AirPods Pro" : "AirPods") : name)   // not "Anna's AirPods Pro": no room
    }
}

// MARK: - Quick to-do

/// ⌃⌥T, right-click → New task…, or + in the open island. Return adds it to the to-do card, Esc or a click elsewhere closes.
@MainActor enum Quick {
    static weak var panel: NSPanel?
    private static weak var s: Island?
    private static var key: EventHotKeyRef?
    static func start(_ island: Island) {
        s = island
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in MainActor.assumeIsolated { Quick.toggle() }; return noErr }, 1, &spec, nil, nil)
        hotkey()
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { hotkey() } }
        if let panel { NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { _ in MainActor.assumeIsolated { s?.typing = false } } }
    }
    private static func hotkey() {
        if pref("quickTask"), key == nil { RegisterEventHotKey(UInt32(kVK_ANSI_T), UInt32(controlKey | optionKey), EventHotKeyID(signature: 0x4D49_534C, id: 1), GetApplicationEventTarget(), 0, &key) }
        else if !pref("quickTask"), let k = key { UnregisterEventHotKey(k); key = nil }
    }
    static func toggle() { if s?.typing == true { close() } else { open() } }
    static func open(timer: Bool = false) {
        guard let s else { return }
        s.typingTimer = timer; s.typing = true
        panel?.ignoresMouseEvents = false; panel?.makeKey()
    }
    /// Gives the keyboard back to the app in front.
    static func close() {
        guard s?.typing == true else { return }
        s?.typing = false
        panel?.orderOut(nil); panel?.orderFrontRegardless()
    }
    /// false = not a length of time.
    static func time(_ text: String) -> Bool {
        guard let n = TimerRules.seconds(text, Date()) else { return false }
        close(); s?.startTimer(seconds: n)
        return true
    }
    static func add(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespaces)
        close()
        guard !t.isEmpty else { return }
        Cards.todos.add(t)
        let time = TodoRules.split(t).time
        s?.show(.note("checkmark", time.isEmpty ? "Added" : "At \(time)"), for: 1.8)
    }
}
enum TimerRules {
    /// "40" = minutes, "1h30", "90 min", "45s", or a time of day: "17:30". A minute less than a day at most.
    static func seconds(_ text: String, _ now: Date, _ cal: Calendar = .current) -> Double? {
        let t = text.lowercased().trimmingCharacters(in: .whitespaces)
        if let m = t.wholeMatch(of: #/(?:until |at )?(\d{1,2}):(\d{2})/#), let h = Int(m.1), let min = Int(m.2), h < 24, min < 60 {
            return cal.nextDate(after: now, matching: DateComponents(hour: h, minute: min, second: 0), matchingPolicy: .nextTime)?.timeIntervalSince(now)
        }
        guard let m = t.wholeMatch(of: #/(?:(\d+(?:[.,]\d+)?)\s*h(?:ours?)?)?\s*(?:(\d+)\s*(?:m(?:in(?:utes?)?)?|$))?\s*(?:(\d+)\s*s(?:ec(?:onds?)?)?)?/#) else { return nil }
        let n = (m.1.flatMap { Double($0.replacing(",", with: ".")) } ?? 0) * 3600 + (m.2.flatMap { Double($0) } ?? 0) * 60 + (m.3.flatMap { Double($0) } ?? 0)
        return n >= 1 && n < 86400 ? n : nil
    }
}
struct QuickView: View {
    let notch: CGFloat, theme: Theme, timer: Bool
    @State private var text = ""
    @State private var wrong = false
    @FocusState private var on: Bool
    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: timer ? "timer" : "plus.circle").font(.system(size: 17)).foregroundStyle(theme.ink).frame(width: 22)
            TextField("", text: $text, prompt: Text(timer ? "40, 1h30 or 17:30" : "New task \\ 17:30").foregroundStyle(theme == .light ? Color(white: 0.4) : Color(white: 0.66)))
                .textFieldStyle(.plain).font(.system(size: 14)).foregroundStyle(theme.ink).focused($on)
                .onSubmit { if !timer { Quick.add(text) } else { wrong = !Quick.time(text) } }.onExitCommand { Quick.close() }.accessibilityLabel(timer ? "Timer" : "New task")
                .onChange(of: text) { wrong = false }
            if wrong { Text("Try 40, 1h30 or 17:30").font(.system(size: 11)).foregroundStyle(theme == .light ? theme.ink : amber).fixedSize() }
        }
        .padding(.horizontal, 18).frame(height: 46).padding(.top, notch)
        .environment(\.colorScheme, theme == .light ? .light : .dark)   // the hint and the cursor follow the island, not macOS
        .onAppear { DispatchQueue.main.async { on = true } }
    }
}
