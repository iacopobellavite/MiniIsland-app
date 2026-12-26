// Kevin's name, look and drawings are not under the MIT licence: see "Licence" in README.md.
// Kevin's numbers around the whole notch, while he waits for you. Here: a ladder and peeking from the sides, pushing the circle beside it,
// skiing under the notch, a nap in a hammock (after 5 minutes); the others in Sides.swift. About one a minute, in random order. All drawn from the time alone.
// Coordinates here: 0,0 = middle of the notch's bottom edge, y down, `half` = half its width (the pill's, when music plays).
import SwiftUI

extension Kevin {
    enum Act: CaseIterable { case ladder, push, ski, nap, long, plane, fish, balloon, coffee, sneeze, peekaboo, change   // change = leaves the lift and comes back on foot, once
        var lasts: Double { switch self { case .ladder: 10.3; case .push: 8; case .ski: 7.4; case .nap: 120.3; case .change: 3.7
            case .long: 7.8; case .plane: 8.6; case .fish: 8.9; case .balloon: 8.8; case .coffee: 8.5; case .sneeze: 7.4; case .peekaboo: 7.8 } }
        /// Frames a second: a sleeping cat needs few.
        func rate(_ t: Double) -> Double { self == .nap && t > 3.2 && t < 117 ? 15 : 60 }
    }
    static let side: CGFloat = 76, below: CGFloat = 78   // room for the numbers beside and under the notch

    /// How far the circles beside the notch are pushed to the right.
    static func pushed(_ a: Act?, _ t: Double) -> CGFloat {
        switch a {
        case .ladder: return 22 * peek(t, 5.7)
        case .long: return 22 * gone(t, 1, 1.4, 5.05, 5.2) + 5 * (ramp(t, 3.5, 4.1) - ramp(t, 4.7, 4.8))
        case .plane: return 24 * gone(t, 3.3, 3.7, 5.7, 6)
        case .coffee: return 27 * gone(t, 1, 1.4, 5.6, 5.9)
        case .sneeze: return 22 * ramp(t, 1, 1.4) + 25 * ramp(t, 2.74, 3) - 47 * ramp(t, 3.9, 4.5) - 4 * CGFloat(t > 4.5 ? sin((t - 4.5) * 14) * exp(-(t - 4.5) * 5) : 0)
        case .peekaboo: return 22 * (gone(t, boo[1], boo[1] + 0.14, boo[1] + 0.55, boo[1] + 0.68) + gone(t, boo[4], boo[4] + 0.14, boo[4] + 0.55, boo[4] + 0.68))
        case .push:
            let effort = 4 * ramp(t, 1.7, 1.9) + 1.5 * CGFloat(sin(t * 38)) * (ramp(t, 1.8, 2) - ramp(t, 2.6, 2.7))
            let away = effort + 28 * ramp(t, 2.7, 3.3)
            if t < 4 { return away }
            if t < 4.22 { let k = CGFloat((t - 4) / 0.22); return 32 - 37 * k * k }   // comes back and knocks him in
            return -5 * CGFloat(cos((t - 4.22) * 14) * exp(-(t - 4.22) * 5))
        default: return 0
        }
    }
    /// 0 → 1 → 0: out of the side of the notch and back in, two seconds.
    private static func peek(_ t: Double, _ from: Double) -> CGFloat { ramp(t, from, from + 0.4) - ramp(t, from + 1.75, from + 2.05) }

    /// Where the mouse can touch him, nil = he is in the notch or beside it (clicks there go to the menu bar).
    static func spot(_ a: Act?, _ t: Double, half: CGFloat) -> CGRect? {
        let mid = CGRect(x: -18, y: 0, width: 40, height: 48)
        switch a {
        case nil, .change: return mid
        case .long, .plane, .fish, .balloon, .coffee, .sneeze, .peekaboo: return t < 0.6 || t > a!.lasts - 2 ? mid : nil
        case .ladder: return t < 2.3 || t > 8.3 ? mid : nil
        case .push: return t < 0.6 || t > 6 ? mid : nil
        case .ski: return t < 0.6 ? mid : t < 1.3 ? nil : mid.offsetBy(dx: skier(t, half).x, dy: 0)
        case .nap: return t < 0.6 || t > 118.3 ? mid : t < 1.4 || t > 117.4 ? nil : CGRect(x: -38, y: 0, width: 76, height: 46)
        }
    }

    // MARK: drawing

    /// g: 0,0 = middle of the notch's bottom edge. near = the mouse is close (he opens an eye).
    static func play(_ g: GraphicsContext, _ a: Act, _ t: Double, half: CGFloat, notch: CGFloat, look: Show, near: Bool) {
        var out = g   // the notch hides him
        var hole = Path(CGRect(x: -half - side, y: -notch, width: 2 * (half + side), height: notch + below))
        hole.addPath(Path(roundedRect: CGRect(x: -half, y: -notch - 40, width: 2 * half, height: notch + 40), cornerRadius: 12, style: .continuous))
        out.clip(to: hole, style: FillStyle(eoFill: true))
        var under = out; under.clip(to: Path(CGRect(x: -half - side, y: 0, width: 2 * (half + side), height: below)))
        var beside = out; beside.clip(to: Path(CGRect(x: -half - side, y: -notch, width: 2 * (half + side), height: notch)))
        switch a {
        case .change:
            if t < 1.45 { stand(under, pose(99, left: 1.45 - t, .lift, idle: 0), .lift) } else { enter(under, t - 1.45, .drop) }
        case .ladder: ladder(under, beside, t, half, notch, look)
        case .push: push(under, beside, t, half, notch, look)
        case .ski: ski(under, t, half, look)
        case .nap: nap(under, t, look, near)
        default: sides(out, beside, under, a, t, half, notch, look)
        }
    }
    private static func stand(_ g: GraphicsContext, _ p: Pose, _ s: Show, x: CGFloat = 0) { var c = g; c.translateBy(x: x - 48, y: 0); draw(c, p, s) }
    static func enter(_ g: GraphicsContext, _ t: Double, _ s: Show) { if t >= 0 { stand(g, pose(t, left: .infinity, s, idle: 0), s) } }
    static func leap(_ g: GraphicsContext, _ t: Double, _ s: Show) { if t < s.leaves { stand(g, pose(99, left: s.leaves - t, s, idle: 0), s) } }
    /// Cream with a navy edge: seen on dark windows and on light ones.
    static func line(_ g: GraphicsContext, _ d: Path, _ w: CGFloat, _ c: Color = white) {
        g.stroke(d, with: .color(navy), style: StrokeStyle(lineWidth: w + 2, lineCap: .round, lineJoin: .round))
        g.stroke(d, with: .color(c), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
    }

    private static func ladder(_ g: GraphicsContext, _ beside: GraphicsContext, _ t: Double, _ half: CGFloat, _ notch: CGFloat, _ look: Show) {
        let y = -56 * (1 - ramp(t, 0, 0.5) + ramp(t, 2.6, 3))
        if t < 3 {
            var l = g; l.translateBy(x: 0, y: y)
            line(l, svg((0..<7).map { "M-9 \($0 * 9 - 8)H9" }.joined()), 1.6); line(l, svg("M-9 -16V46.5M9 -16V46.5"), 2.2)
        }
        if t < 2.7 {
            let k = min(max((t - 0.8) / 1.7 * 5, 0), 5), step = Int(k), climbing = k > 0 && k < 5
            var p = pose(99, left: .infinity, look, idle: 0)
            p.up = 12 * (CGFloat(step) + ramp(k - Double(step), 0, 0.7))
            if climbing { let r = step % 2 == 0; p.wave = r ? 165 : 120; p.reach = r ? 120 : 165; p.tilt = r ? 5 : -5 } else { p.wave = 140 * ramp(t, 0.55, 0.8); p.reach = p.wave }
            stand(g, p, look)
        }
        for (from, dir) in [(3.2, CGFloat(-1)), (5.7, 1)] {   // left, then right
            let o = peek(t, from); guard o > 0 else { continue }
            let x = t - from
            var p = Pose(); p.low = look == .ask ? 1 : ramp(x, 0.55, 0.75) - ramp(x, 1.35, 1.55); p.blink = x > 0.95 && x < 1.1
            peeking(beside, p, x: dir * (half - 15 + 26 * o), notch: notch, tilt: dir * (16 + 7 * CGFloat(sin(x * 5))), paw: dir * half, o)
        }
        enter(g, t - 8, look)
    }
    /// Only his head, out of the side of the notch, and a paw on the edge.
    static func peeking(_ g: GraphicsContext, _ p: Pose, x: CGFloat, notch: CGFloat, tilt: CGFloat, paw: CGFloat?, _ o: CGFloat = 1) {
        var h = g; h.translateBy(x: x, y: -notch / 2 + 1); h.rotate(by: .degrees(tilt)); h.scaleBy(x: 0.95, y: 0.95); h.translateBy(x: -48, y: -18.2)
        face(h, p)
        if let paw, o > 0.6 { let d: CGFloat = paw > 0 ? 1 : -1; var c = g; c.translateBy(x: paw, y: 0); limb(c, svg("M\(-4 * d) -5H\(3 * d)")) }
    }

    private static func push(_ g: GraphicsContext, _ beside: GraphicsContext, _ t: Double, _ half: CGFloat, _ notch: CGFloat, _ look: Show) {
        leap(g, t, look)
        let moved = pushed(.push, t)
        if t > 1.1, t < 4.4 {   // his head follows his arm, the arm stays on the circle until it rolls away
            let o = ramp(t, 1.1, 1.6), hit = ramp(t, 4.15, 4.28)
            let x = half - 16 + 11 * o + min(moved, 18) * 0.75 - 34 * hit
            var p = Pose(); p.low = look == .ask ? 1 : 0.55 * (ramp(t, 1.7, 2) - ramp(t, 3.35, 3.55))
            let hand = min(half + 5 + moved, half + 24) - 30 * hit
            limb(beside, svg("M\(x + 2) -7L\(hand) \(-notch / 2 + 6)"))
            peeking(beside, p, x: x, notch: notch, tilt: 14 + 1.5 * CGFloat(sin(t * 38)) * (ramp(t, 1.8, 2) - ramp(t, 2.6, 2.7)) - 10 * ramp(t, 3.3, 3.6), paw: nil)
        }
        enter(g, t - 5.7, look)
    }

    /// Feet, turn (180 = upside down) and lean of the skier.
    static func skier(_ t: Double, _ half: CGFloat) -> (x: CGFloat, y: CGFloat, turn: Double) {
        let a = -half + 26, b = half - 22, k = CGFloat(min(max((t - 1.7) / 2, 0), 1))
        if t < 3.7 { return (a + (b - a) * pow(k, 1.6), 23.3 - 52 * (1 - ramp(t, 1.1, 1.5)), 180) }
        if t < 4.7 {   // off the corner, half a turn, lands
            let j = CGFloat((t - 3.7) / 1), x = (1 - j) * (1 - j) * b + 2 * j * (1 - j) * (half + 62) + j * j * 30, y = (1 - j) * (1 - j) * 23.3 + 2 * j * (1 - j) * 58 + j * j * 23.3
            return (x, y, 180 + 180 * Double(j * j * (3 - 2 * j)))
        }
        let s = CGFloat(min((t - 4.7) / 0.7, 1)); return (30 * (1 - s) * (1 - s), 23.3, 360)
    }
    private static func ski(_ g: GraphicsContext, _ t: Double, _ half: CGFloat, _ look: Show) {
        leap(g, t, look)
        guard t > 1.1 else { return }
        for i in 0..<34 {   // snow: from the skis on the way, and a last spray when he brakes
            let born = i < 24 ? 1.75 + Double(i) * 0.082 : 4.72 + Double(i - 24) * 0.035, age = t - born
            guard age > 0, age < 0.7 else { continue }
            let at = skier(born, half), r = CGFloat(i * 37 % 10) / 10
            let x = i < 24 ? at.x - 10 - CGFloat(age) * (14 + 20 * r) : at.x - 14 - CGFloat(age) * (20 + 34 * r)
            let y = i < 24 ? 3 + CGFloat(age) * (6 + 14 * r) + 30 * CGFloat(age * age) : 46 - CGFloat(age) * (40 + 30 * r) + 85 * CGFloat(age * age)
            let d = (2.4 + 2 * r) * CGFloat(1 - age / 0.8), dot = Path(ellipseIn: CGRect(x: x - d / 2, y: y - d / 2, width: d, height: d))
            g.fill(dot, with: .color(white)); g.stroke(dot, with: .color(navy.opacity(0.6)), lineWidth: 0.5)
        }
        let at = skier(t, half)
        var p = pose(99, left: .infinity, look, idle: 0)
        let done = ramp(t, 6.9, 7.2), gone = ramp(t, 5.7, 6.1)
        p.sign = done
        p.wave = 75 * (ramp(t, 1.7, 2) - ramp(t, 5.3, 5.6)); p.reach = p.wave   // arms out for balance
        if look != .ask { p.low = ramp(t, 4.7, 4.85) - ramp(t, 6.5, 6.75); p.arm = ramp(t, 6.2, 6.5) - ramp(t, 6.8, 7.1) }
        let land = t > 4.7 && t < 4.95 ? CGFloat(sin((t - 4.7) / 0.25 * .pi)) : 0; p.wide = 1 + 0.08 * land; p.tall = 1 - 0.11 * land
        let lean = t < 3.7 ? -11 * Double(ramp(t, 1.7, 2.1)) + 5 * sin((t - 1.7) * 7) * Double(ramp(t, 1.9, 2.2)) : -13 * Double(ramp(t, 4.6, 4.75) - ramp(t, 5.2, 5.5))
        var c = g; c.translateBy(x: at.x, y: at.y); c.rotate(by: .degrees(at.turn)); c.translateBy(x: 0, y: 23.2)   // now 0,0 = his feet
        if gone < 1 { for dx in [CGFloat(3), 0] { var s = c; s.translateBy(x: dx, y: -dx * 0.6 - 50 * gone)
            let flat = s; line(flat, svg(t < 3.7 ? "M15 -1H-14C-17 -1 -19 -2 -20 -4" : "M-15 -1H14C17 -1 19 -2 20 -4"), 1.8, yellow) } }
        c.rotate(by: .degrees(lean)); c.translateBy(x: -48, y: -floor - (gone < 1 ? 2.5 * (1 - gone) : 0))
        if t < 3.7 || t > 4.7 && t < 5.6 || t >= 3.7 && t <= 4.7 { p.shadow = false } else { p.shadow = t > 6.1 }
        draw(c, p, look)
    }

    private static func nap(_ g: GraphicsContext, _ t: Double, _ look: Show, _ near: Bool) {
        leap(g, t, look)
        if t > 0.9, t < 117.8 {
            let drop = -62 * (1 - ramp(t, 0.9, 1.5) + ramp(t, 117.2, 117.7)), calm = exp(-max(t - 1.5, 0) * 0.9)
            let bounce = 5 * CGFloat(sin(max(t - 1.5, 0) * 9) * calm), sway = 2.6 * sin(t * 1.7) + 7 * sin((t - 1.5) * 3.4) * calm * (t > 1.5 ? 1 : 0)
            var c = g; c.translateBy(x: 0, y: -8); c.rotate(by: .degrees(sway)); c.translateBy(x: 0, y: 8 + drop + bounce)
            line(c, svg("M-37 -20L-31 17M37 -20L31 17"), 1.3)
            c.fill(svg("M-31 17C-22 30 22 30 31 17C24 24 -24 24 -31 17Z"), with: .color(Color(hex: 0x2A3C7C)))   // the far side of the cloth
            limb(c, svg("M12 24L19 11")); limb(c, svg("M17 25L25 13"))   // feet up
            var k = c; k.translateBy(x: -10, y: 13.5); k.rotate(by: .degrees(-16)); k.translateBy(x: -48, y: -18.2)
            var p = Pose(); p.blink = true; p.wink = near; p.low = 1
            face(k, p)
            let cloth = svg("M-31 17C-20 27 20 27 31 17C27 43 -27 43 -31 17Z")
            c.fill(cloth, with: .color(yellow)); c.stroke(svg("M-23 25C-20 31 -17 34 -14 35M-8 26C-7 31 -6 34 -5 36.4M8 26C7 31 6 34 5 36.4M23 25C20 31 17 34 14 35"), with: .color(navy.opacity(0.35)), lineWidth: 1)
            c.stroke(cloth, with: .color(navy), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            if t > 3, !near {   // z z z
                for i in 0..<3 {
                    let a = ((t - 3) / 3.6 + Double(i) / 3).truncatingRemainder(dividingBy: 1), size = 1.6 + 2 * CGFloat(a)
                    guard t - 3 > 3.6 * (1 - Double(i) / 3) || i == 0 else { continue }
                    var z = c; z.translateBy(x: -42 - 9 * CGFloat(a) + 2 * CGFloat(sin(a * 9)), y: 34 - 28 * CGFloat(a)); z.opacity = min(a * 6, (1 - a) * 3, 1)
                    line(z, svg("M\(-size) \(-size)H\(size)L\(-size) \(size)H\(size)"), 1.2)
                }
            }
        }
        if t > 2, t < 117.2 { badge(g, look, x: 50, y: 14, size: ramp(t, 2, 2.2) - ramp(t, 117, 117.2)) }
        enter(g, t - 118, look)
    }
}

// MARK: - when

extension Island {
    var look: Kevin.Show { walked ? .drop : shown?.show ?? .drop }
    /// From the island's timer: starts the next number when he is still, ends the one that is over.
    func tickAct(_ now: Date, calm: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion) {
        guard let c = shown, c.request == nil, !leaving else { return }   // a request waits still: its buttons must stay put
        if let a = act {
            guard now.timeIntervalSince(actAt) >= a.lasts else { return }
            if a == .change { walked = true }
            idleAt = now; act = nil; near = false; nextAct = now.addingTimeInterval(a == .change ? 6 : .random(in: 40...70))
            return
        }
        guard !calm, !onCritter, now >= nextAct, [.idle, .live].contains(mode), Kevin.resting(now.timeIntervalSince(idleAt)) else { return }
        let waited = now.timeIntervalSince(shownAt) > 5 * 60
        if look == .lift { act = .change }
        else if waited, !napped { napped = true; act = .nap }
        else {
            if !bag.contains(where: { $0 != .push || !circles.isEmpty }) { bag = Kevin.Act.allCases.filter { $0 != .change && ($0 != .nap || waited) }.shuffled() }   // each once, then again; no circle = nothing to push
            let can = bag.indices.filter { bag[$0] != .push || !circles.isEmpty }
            act = (can.first { bag[$0] != last } ?? can.first).map { bag.remove(at: $0) }   // not the same twice in a row, if there is another
        }
        last = act; actAt = now
    }
}
