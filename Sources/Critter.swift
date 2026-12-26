// Kevin's name, look and drawings are not under the MIT licence: see "Licence" in README.md.
// Claude's news without opening the island: Kevin the cat comes out of the notch.
// Done = he lands, his glasses slip, he pushes them up. Needs your OK = he looks at you over them. A task over 10 minutes = he takes the lift.
// He stays, moving now and then, until you click him or go back to Claude.
// He also announces a meeting (5 minutes before) and the end of the timer: then he says it by himself for a few seconds.
// Mouse on him = what it is about; click on that text = open it.
import AppKit
import SwiftUI

enum Kevin {
    enum Show { case drop, ask, lift, meeting, timer, plain   // the last three = drop with another badge, or none
        var enters: Double { self == .lift ? 2 : 2.25 }          // how long the entrance takes
        var leaves: Double { switch self { case .drop, .meeting, .timer, .plain: 0.54; case .ask: 0.8; case .lift: 1.45 } }   // how long the exit takes
    }
    static let floor: CGFloat = 46.5   // his box: 96 wide under the notch, its middle under the camera
    static let navy = Color(hex: 0x16255A), white = Color(hex: 0xFBF8F1), yellow = Color(hex: 0xF4CF62)

    // The head, traced from Kevin's logo in its own coordinates (1200 wide, centre 603, 405).
    static let head = svg("M449 440C446 380 456 315 473 276C477 268 485 268 490 275C508 298 526 326 543 350C566 338 602 333 628 337C642 306 658 276 676 253C681 247 688 248 692 255C710 288 720 330 727 365C752 384 762 412 758 440C750 505 680 558 590 558C505 556 450 510 449 440Z")
    static let glasses = svg("M470 433C468 424 475 416 484 412C520 396 566 390 596 402C602 405 612 404 621 398C630 386 690 372 728 375C742 376 740 384 735 398C733 440 706 467 676 466C648 465 630 446 623 418C615 414 608 415 601 419C600 458 578 488 545 487C513 486 492 466 485 440C478 441 472 440 470 433Z")
    static let shine = svg("M522 452L560 410M541 458L575 420M656 432L690 394M674 438L706 402")
    static let torso = svg("M44.2 27C43 32 42.8 36 43.3 40L43 46.3H47.3L47.7 41H48.3L48.7 46.3H53L52.7 40C53.2 36 53 32 51.8 27Z")
    static let left = svg("M43.7 31C41.3 33.5 40.7 36 41 38.7"), right = svg("M52.3 31C54.7 33.5 55.3 36 55 38.7")

    struct Pose: Equatable {
        var up: CGFloat = 0, wide: CGFloat = 1, tall: CGFloat = 1   // above the floor, squash
        var low: CGFloat = 0, arm: CGFloat = 0                      // glasses down the nose, right arm up to them
        var sign: CGFloat = 0, blink = false, doors: CGFloat = 0    // doors: 0 closed, 1 open
        var tilt: CGFloat = 0, wave: CGFloat = 0, reach: CGFloat = 0   // in degrees: head to a side, right arm out, left arm out
        var fog: CGFloat = 0                                        // steam on his glasses
        var wink = false, shadow = true                             // one eye open while the other sleeps
    }
    /// 0 → 1 between two moments, soft at both ends.
    static func ramp(_ t: Double, _ a: Double, _ b: Double) -> CGFloat { let x = min(max((t - a) / (b - a), 0), 1); return CGFloat(x * x * (3 - 2 * x)) }

    // While he stays: looks around, looks at you over his glasses, waves, hops. Still in between, so hours of him cost the Mac little.
    static let round = 16.0, moves: [ClosedRange<Double>] = [1...3.5, 5...8.1, 9.8...12.1, 13.8...14.6]
    /// u = seconds since the entrance ended.
    static func idle(_ u: Double, _ p: inout Pose, hop: Bool) {
        guard u > 0 else { return }
        let x = u.truncatingRemainder(dividingBy: round)
        p.tilt = 9 * (2 * ramp(x, 1.9, 2.4) - ramp(x, 1, 1.4) - ramp(x, 3, 3.4))
        p.low = ramp(x, 5, 5.35) - ramp(x, 7.3, 7.55)
        p.blink = [1.7, 2.8, 5.9, 6.3, 10.8].contains { x > $0 && x < $0 + 0.15 }   // seen only over the glasses
        p.arm = ramp(x, 7, 7.3) - ramp(x, 7.65, 8)
        let out = ramp(x, 9.8, 10.15) - ramp(x, 11.65, 12)
        p.wave = out * (100 + 16 * CGFloat(sin((x - 10.15) * 2 * .pi / 0.5))); p.tilt += 5 * out
        guard hop else { return }
        if x > 13.8, x < 14.2 { p.up = 7 * CGFloat(sin((x - 13.8) / 0.4 * .pi)); p.tall = 1.03 }
        else if x >= 14.2, x < 14.5 { let k = CGFloat(sin((x - 14.2) / 0.3 * .pi)); p.wide = 1 + 0.06 * k; p.tall = 1 - 0.08 * k }
    }
    /// When to draw him: every frame while he comes or goes, half of them for a move, none while he is still.
    struct Clock: TimelineSchedule {
        var idle: Date, stays: Bool, still: Bool, act: Act?, actAt: Date   // idle = when his small moves start
        func entries(from start: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
            var next: Date? = start
            return AnyIterator { let d = next; next = still ? nil : d.map(after); return d }
        }
        func after(_ d: Date) -> Date {
            if stays, let act { return d.addingTimeInterval(1 / act.rate(d.timeIntervalSince(actAt))) }
            let u = d.timeIntervalSince(idle)
            guard stays, u > 0 else { return d.addingTimeInterval(1 / 60) }
            let x = u.truncatingRemainder(dividingBy: Kevin.round)
            if Kevin.moves.contains(where: { $0.contains(x) }) { return d.addingTimeInterval(1 / 30) }
            return d.addingTimeInterval(max((Kevin.moves.first { $0.lowerBound > x }?.lowerBound ?? Kevin.round + Kevin.moves[0].lowerBound) - x, 1 / 60))
        }
    }

    static func resting(_ u: Double) -> Bool { u > 0 && !moves.contains { $0.contains(u.truncatingRemainder(dividingBy: round)) } }

    /// t = seconds since he came, left = seconds until he is gone, idle = seconds of small moves.
    static func pose(_ t: Double, left: Double, _ show: Show, idle u: Double) -> Pose {
        var p = Pose()
        if show == .lift {
            p.up = 54 * (1 - ramp(t, 0, 0.7)) + 54 * (1 - ramp(left, 0, 0.7))
            p.doors = min(ramp(t, 0.95, 1.45), ramp(left, 0.95, 1.4)); p.sign = min(ramp(t, 1.8, 2), ramp(left, 1.2, 1.4))
            idle(u, &p, hop: false)
            return p
        }
        if t < 0.42 { p.up = CGFloat(1 - (t / 0.42) * (t / 0.42)) * 50; p.tall = 1.03 }
        else if t < 0.62 { let k = CGFloat(sin((t - 0.42) / 0.2 * .pi)); p.wide = 1 + 0.08 * k; p.tall = 1 - 0.11 * k }
        if show != .ask {
            p.low = ramp(t, 0.85, 1.05) - ramp(t, 1.5, 1.75)
            p.arm = ramp(t, 1.2, 1.5) - ramp(t, 1.85, 2.15)
            p.sign = ramp(t, 2.05, 2.25)
            if t > show.enters, u > 0 { idle(u, &p, hop: true) }
        } else {
            p.sign = ramp(t, 1.5, 1.7)
            if t > show.enters, u > 0 { idle(u, &p, hop: true) }
            p.low = min(ramp(t, 0.95, 1.3), ramp(left, 0.55, 0.8)); p.arm = 0   // glasses stay down: he is waiting for you
        }
        if left < 0.36 { let x = 1 - max(left, 0) / 0.36; p.up = CGFloat(x * x) * 52; p.tall = 1.04 }
        else if left < 0.54 { let k = CGFloat(sin((0.54 - left) / 0.18 * .pi)); p.wide = 1 + 0.07 * k; p.tall = 1 - 0.1 * k }
        return p
    }

    static func draw(_ g: GraphicsContext, _ p: Pose, _ show: Show) {
        if show == .lift { lift(g, p) }
        else {
            let s = max(0, 1 - p.up / 20)   // the pencil shadow of the logo, on his left
            if s > 0, p.shadow { g.stroke(svg("M42 47.2H\(42 - 12 * s)M40 48.6H\(40 - 13 * s)M44 45.9H\(44 - 9 * s)"), with: .color(navy.opacity(0.7 * s)), style: StrokeStyle(lineWidth: 0.9, lineCap: .round)) }
            var c = g; c.translateBy(x: 48, y: floor - p.up); c.scaleBy(x: p.wide, y: p.tall); c.translateBy(x: -48, y: -floor)
            body(c, p)
        }
        badge(g, show, x: show == .lift ? 74 : 70, y: 12 - (show == .lift ? 0 : p.up), size: p.sign)
    }
    static func badge(_ g: GraphicsContext, _ show: Show, x: CGFloat, y: CGFloat, size: CGFloat) {
        guard size > 0, show != .plain else { return }
        var b = g; b.translateBy(x: x, y: y); b.scaleBy(x: size, y: size)
        let disc = Path(ellipseIn: CGRect(x: -6.3, y: -6.3, width: 12.6, height: 12.6))
        b.fill(disc, with: .color(show == .ask || show == .timer ? yellow : white)); b.stroke(disc, with: .color(navy), lineWidth: 1.3)
        let sign = switch show {
        case .ask: "M0 -3.3V0.7M0 3.2V3.25"
        case .meeting: "M-3 -2.2H3V2.8H-3ZM-1.6 -3.6V-2.4M1.6 -3.6V-2.4M-3 -0.4H3"   // a calendar page
        case .timer: "M0 -3V0.2L2.2 1.6"                                                // the hands of a clock
        case .drop, .lift, .plain: "M-2.8 0.3L-0.7 2.5L3 -2.2"
        }
        b.stroke(svg(sign), with: .color(navy), style: StrokeStyle(lineWidth: show == .meeting ? 1.2 : 2, lineCap: .round, lineJoin: .round))
    }
    static func limb(_ g: GraphicsContext, _ d: Path) {
        g.stroke(d, with: .color(navy), style: StrokeStyle(lineWidth: 5, lineCap: .round)); g.stroke(d, with: .color(white), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
    }
    static func body(_ g: GraphicsContext, _ p: Pose) {
        if p.reach == 0 { limb(g, left) }
        g.fill(torso, with: .color(white)); g.stroke(torso, with: .color(navy), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
        if p.arm == 0, p.wave == 0 { limb(g, right) }
        face(g, p)
        if p.reach > 0 { var a = g; a.translateBy(x: 43.7, y: 31); a.rotate(by: .degrees(p.reach)); a.scaleBy(x: 1.15, y: 1.15); a.translateBy(x: -43.7, y: -31); limb(a, left) }
        if p.wave > 0 { var a = g; a.translateBy(x: 52.3, y: 31); a.rotate(by: .degrees(-p.wave)); a.scaleBy(x: 1.15, y: 1.15); a.translateBy(x: -52.3, y: -31); limb(a, right) }
        if p.arm > 0 {   // in front of the face
            var a = g; a.translateBy(x: 52.3, y: 31); a.rotate(by: .degrees(-150 * p.arm)); a.scaleBy(x: 1 + 0.25 * p.arm, y: 1 + 0.25 * p.arm); a.translateBy(x: -52.3, y: -31)
            limb(a, right)
        }
    }
    static func face(_ g: GraphicsContext, _ p: Pose) {
        var h = g; h.translateBy(x: 48, y: 27); h.rotate(by: .degrees(p.tilt)); h.translateBy(x: 0, y: -8.8); h.scaleBy(x: 0.0735, y: 0.0735); h.translateBy(x: -603, y: -405)
        h.fill(head, with: .color(white)); h.stroke(head, with: .color(navy), style: StrokeStyle(lineWidth: 25, lineJoin: .round))
        for i in 0..<5 { h.stroke(svg("M\(466 + i * 3) \(470 + i * 13)L\(500 + i * 7) \(436 + i * 15)"), with: .color(navy.opacity(0.55)), style: StrokeStyle(lineWidth: 7, lineCap: .round)) }
        for (x, y) in [(543, 428), (676, 408)] as [(CGFloat, CGFloat)] { let r: CGFloat = p.blink && !(p.wink && x < 600) ? 3 : 20; h.fill(Path(ellipseIn: CGRect(x: x - 13, y: y - r, width: 26, height: 2 * r)), with: .color(navy)) }
        h.fill(Path(ellipseIn: CGRect(x: 608, y: 477, width: 34, height: 18)), with: .color(navy))
        var l = h; l.translateBy(x: 603, y: 420 + 62 * p.low); l.rotate(by: .degrees(-3 * p.low)); l.translateBy(x: -603, y: -420)
        l.fill(glasses, with: .color(navy)); if p.fog > 0 { l.fill(glasses, with: .color(white.opacity(p.fog))); l.stroke(glasses, with: .color(navy), lineWidth: 12) }; l.stroke(shine, with: .color(white.opacity(0.75)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
    }
    private static func lift(_ g: GraphicsContext, _ p: Pose) {
        var c = g; c.translateBy(x: 0, y: -p.up)
        c.stroke(svg("M44 -54V2M52 -54V2"), with: .color(navy), lineWidth: 1)
        let cab = Path(roundedRect: CGRect(x: 31.5, y: 1, width: 33, height: 48.5), cornerRadius: 3)
        c.fill(cab, with: .color(Color(hex: 0x2A3C7C)))
        var k = c; k.translateBy(x: 6.3, y: 6.6); k.scaleBy(x: 0.87, y: 0.87)
        body(k, p)
        for side in [0, 1] {   // doors slide into the walls
            let w = 15.7 * (1 - 0.92 * p.doors), x = side == 0 ? 32.3 : 63.7 - w, door = Path(CGRect(x: x, y: 5.6, width: w, height: 43.1))
            c.fill(door, with: .color(white)); c.stroke(door, with: .color(navy), lineWidth: 1)
            if p.doors < 0.6 { let h = side == 0 ? x + w - 3.5 : x + 3.5; c.stroke(svg("M\(h) 26V31"), with: .color(navy), style: StrokeStyle(lineWidth: 1.2, lineCap: .round)) }
        }
        c.fill(Path(roundedRect: CGRect(x: 43, y: 2.2, width: 10, height: 2.6), cornerRadius: 1.3), with: .color(yellow))
        c.stroke(cab, with: .color(navy), lineWidth: 1.5)
    }
}

struct CritterView: View {
    let n: News
    @ObservedObject var s: Island
    let pill: CGFloat   // width of the notch or pill now
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        let width = pill + 2 * Kevin.side, height = s.notch.height + Kevin.below, under = Path(CGRect(x: 0, y: s.notch.height, width: width, height: Kevin.below))
        ZStack(alignment: .top) {
            TimelineView(Kevin.Clock(idle: s.idleAt, stays: !s.leaving, still: reduce, act: s.act, actAt: s.actAt)) { c in
                Canvas { g, _ in
                    var o = g
                    let t = c.date.timeIntervalSince(s.shownAt), left = s.shownUntil.timeIntervalSince(c.date)
                    if let a = s.act {   // clicked in the middle of a number: he fades where he is
                        o.translateBy(x: width / 2, y: s.notch.height)
                        if s.leaving { o.opacity = min(max(left / 0.4, 0), 1) }
                        Kevin.play(o, a, (s.leaving ? s.shownUntil.addingTimeInterval(-0.4) : c.date).timeIntervalSince(s.actAt), half: pill / 2, notch: s.notch.height, look: s.look, near: s.near)
                    } else {
                        o.clip(to: under)   // above the edge he is inside the notch
                        o.translateBy(x: width / 2 - 48, y: s.notch.height)
                        let still = Kevin.Pose(low: n.show == .ask ? 1 : 0, sign: 1, doors: 1)
                        Kevin.draw(o, reduce ? still : Kevin.pose(t, left: left, s.look, idle: c.date.timeIntervalSince(s.idleAt)), s.look)
                    }
                }
            }
            .frame(width: width, height: height)
            .contentShape(under).onTapGesture { s.leave() }   // on him, not on the whole view: the text beside him has its own click
            if s.onCritter, s.act == nil || s.act == .nap {
                Bubble(n: n, s: s)
                    .offset(x: Bubble.x + n.bubble.width / 2 + (s.act == .nap ? 26 : 0), y: s.notch.height + 7)
                .transition(.opacity)
            }
        }
        .frame(width: width, height: height, alignment: .top)
        .animation(.easeOut(duration: 0.15), value: s.onCritter)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(n.title). \(n.text)").accessibilityAddTraits(.isButton)
        .accessibilityAction { s.leave() }.accessibilityAction(named: "Open") { n.open(s) }
    }
}

extension News {
    /// Size of the words beside him; the mouse can go there from him.
    var bubble: CGSize { request.map { CGSize(width: Request.width, height: $0.height) } ?? CGSize(width: speaks ? 256 : 220, height: 44) }
    /// A click on the words.
    @MainActor func open(_ s: Island) {
        switch kind {
        case .done, .ask: Claude.open(self)
        case .meeting: Cards.todos.openCalendar()
        case .timer, .hello: break
        }
        s.leave()
    }
}

/// The words beside Kevin, always white on black.
struct Bubble: View {
    static let x: CGFloat = 36   // from the middle of the notch
    let n: News, s: Island
    private let soft = Color(white: 0.75)
    var body: some View {
        Group {
            if let r = n.request { RequestView(n: n, r: r, s: s) }
            else {
                HStack(spacing: 10) {
                    TimelineView(.periodic(from: .now, by: 1)) { c in
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 4) {
                                Text(head).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                                if n.kind != .timer, n.kind != .hello { Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold)).foregroundStyle(soft) }
                            }
                            if let l = line(c.date) { Text(l).font(.system(size: 11)).monospacedDigit().foregroundStyle(soft) }
                        }
                    }
                    if let t = n.event, t.link != nil { Pill(text: "Join") { Meetings.join(t, s) } }
                    if n.kind == .timer { Pill(text: "+5 min") { s.startTimer(5) } }
                }
                .lineLimit(1).padding(.horizontal, 11).padding(.vertical, 6).background(.black, in: RoundedRectangle(cornerRadius: 11))
                .contentShape(Rectangle()).onTapGesture { n.open(s) }
            }
        }
        .frame(width: n.bubble.width, alignment: .leading)   // as wide as its text, no wider than this
    }
    private var head: String { switch n.kind { case .done: "Finished: \(n.project)"; case .ask: "Needs your OK: \(n.project)"; case .meeting, .timer, .hello: n.text } }
    private func line(_ now: Date) -> String? {
        switch n.kind {
        case .done: n.text
        case .ask: nil
        case .hello: "Click me and I go back in"
        case .meeting: n.event.map { Meetings.when($0, now) }
        case .timer: { let m = Int(now.timeIntervalSince(s.shownAt) / 60); return m < 1 ? "Just now" : "\(m) min ago" }()
        }
    }
}
struct Pill: View {
    let text: String, strong: Bool, action: () -> Void
    init(text: String, strong: Bool = true, action: @escaping () -> Void) { self.text = text; self.strong = strong; self.action = action }
    var body: some View {
        Button(action: action) {
            Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(strong ? .black : .white).fixedSize()
                .padding(.horizontal, 12).frame(height: 26).background(strong ? Color.white : Color(white: 0.25), in: Capsule())
        }.buttonStyle(Press())
    }
}
