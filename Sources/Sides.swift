// Kevin's name, look and drawings are not under the MIT licence: see "Licence" in README.md.
// More of Kevin's numbers, at the sides of the notch: long cat, paper plane, fishing, balloon, coffee, sneeze, peekaboo.
// Same rules as Acts.swift: drawn from the time alone, 0,0 = middle of the notch's bottom edge; each starts and ends with him standing.
import SwiftUI

extension Kevin {
    /// `out` = everywhere but the notch, `beside` = the menu bar strip, `under` = below it.
    static func sides(_ out: GraphicsContext, _ beside: GraphicsContext, _ under: GraphicsContext, _ a: Act, _ t: Double, _ half: CGFloat, _ notch: CGFloat, _ look: Show) {
        leap(under, t, look)
        enter(under, t - (a.lasts - 2.3), look)
        let rest: CGFloat = look == .ask ? 1 : 0   // where his glasses sit
        func head(_ p: Pose, _ dir: CGFloat, _ o: CGFloat, _ tilt: CGFloat, paw: Bool = true, dx: CGFloat = 0, _ g: GraphicsContext? = nil) {
            guard o > 0 else { return }
            var q = p; q.low = max(p.low, rest)
            peeking(g ?? beside, q, x: dir * (half - 15 + 26 * o + dx), notch: notch, tilt: dir * tilt, paw: paw ? dir * half : nil, o)
        }
        var p = Pose()
        switch a {
        case .long:   // his head on the right, his feet on the left: how long is he?
            let o = gone(t, 1, 1.4, 5.05, 5.2), stretch = ramp(t, 3.5, 4.1) - ramp(t, 4.7, 4.8), feet = gone(t, 1.7, 2, 4.85, 4.98)
            p.low = ramp(t, 2.5, 2.75) - ramp(t, 4.75, 4.9); p.blink = t > 3 && t < 3.15
            head(p, 1, o, 12 + 4 * CGFloat(sin(t * 4)) + 6 * stretch, dx: 5 * stretch)
            if feet > 0 {
                var f = beside; f.translateBy(x: -half + 16 - 30 * feet - 14 * stretch, y: -notch / 2 + 1); f.rotate(by: .degrees(90))
                for (x, k) in [(CGFloat(-4.6), 0.0), (4.6, Double.pi)] {
                    let kick = 3.2 * CGFloat(sin(t * 13 + k)) * (1 - stretch)
                    line(f, svg("M\(x) -40V-4L\(x + kick) 0"), 5)
                }
            }
        case .plane:   // throws it on the left, catches it on the right with his forehead
            let l = gone(t, 1, 1.4, 2.5, 2.8), r = gone(t, 3.3, 3.7, 5.7, 6), hit = ramp(t, 4.4, 4.46) - ramp(t, 4.7, 5)
            let back = ramp(t, 1.6, 1.9) - ramp(t, 1.95, 2.05)
            head(p, -1, l, 10 - 10 * back)
            p.low = ramp(t, 4.42, 4.55) - ramp(t, 5.3, 5.5); p.blink = t > 4.75 && t < 4.9 || t > 5.05 && t < 5.2
            head(p, 1, r, 12 - 22 * hit, dx: -4 * hit)
            if t > 1.05, t < 2 {
                let x = -half - 40 * l + 9 * back; limb(beside, svg("M\(-half + 2) -3.5L\(-half - 22 * l) -4L\(x + 3) \(-12 - 5 * back)")); paper(beside, x, -14 - 6 * back, 180 + 14)
            } else if t >= 2, t < 4.42 {
                let k = CGFloat((t - 2) / 2.42), at = flight(k, half), next = flight(min(k + 0.01, 1), half), was = flight(max(k - 0.01, 0), half)
                paper(out, at.x, at.y, atan2(next.y - was.y, next.x - was.x) * 180 / .pi)
                for i in 1...4 { let s = flight(max(k - 0.035 * CGFloat(i) - 0.03, 0), half); out.fill(Path(ellipseIn: CGRect(x: s.x - 0.9, y: s.y - 0.9, width: 1.8, height: 1.8)), with: .color(Color(white: 0.6).opacity(0.8 - 0.17 * Double(i)))) }
            } else if t >= 4.42, r > 0 { paper(beside, half + 14 - 26 * (1 - r) - 4 * hit, -notch / 2 - 5, 205 - 12 * hit) }
        case .fish:   // no water, still catches one
            let o = gone(t, 1, 1.4, 6, 6.3), cast = ramp(t, 1.7, 2.3), tug = ramp(t, 3.7, 3.8) - ramp(t, 4.5, 4.7), up = ramp(t, 4.5, 4.95)
            p.low = ramp(t, 3.75, 3.95) - ramp(t, 5.4, 5.6)
            head(p, -1, o, 6 + 5 * tug - 6 * up)
            let bx = -half + 76 * (1 - o), shake = 1.4 * CGFloat(sin(t * 45)) * tug
            let tip = CGPoint(x: bx - 50 + 4 * tug, y: -26 + 10 * tug + shake), hook = CGPoint(x: tip.x - 1 - 6 * sin(CGFloat(t) * 3) * (cast - ramp(t, 2.3, 3)), y: tip.y + 4 + (32 + 24 * (1 - tug) * 0.5) * cast * (1 - up * 0.72) + shake * 2 - (t > 5 ? 26 * (1 - o) : 0))
            guard o > 0 else { break }
            if t > 2.3, t < 4.6 { for (w, d) in [(CGFloat(6), 0.0), (11, 0.5)] { let q = CGFloat((t * 1.1 + d).truncatingRemainder(dividingBy: 1)); out.stroke(Path(ellipseIn: CGRect(x: hook.x - w * (0.5 + q), y: 20 - 1.6, width: 2 * w * (0.5 + q), height: 3.2)), with: .color(Color(white: 0.65).opacity(Double(1 - q))), lineWidth: 0.9) } }
            var cord = Path(); cord.move(to: tip); cord.addLine(to: hook); out.stroke(cord, with: .color(navy), lineWidth: 1.8); out.stroke(cord, with: .color(white), lineWidth: 0.8)
            line(out, svg("M\(bx - 20) -3L\(bx - 27) -7Q\(bx - 40) \(-17 + 3 * tug) \(tip.x) \(tip.y)"), 1.6, yellow); limb(beside, svg("M\(bx + 4) -3.5H\(bx - 23)"))
            if t > 4.5 {
                var f = out; f.translateBy(x: hook.x, y: hook.y); f.rotate(by: .degrees(-90 + 16 * sin(t * 16) * (1 - 0.5 * Double(ramp(t, 5, 6)))))
                let body = svg("M0 0C-3 -5 -11 -5.5 -15 0L-21 -4.5V4.5L-15 0C-11 5.5 -3 5 0 0Z"); f.fill(body, with: .color(yellow)); f.stroke(body, with: .color(navy), style: StrokeStyle(lineWidth: 1.4, lineJoin: .round))
                f.fill(Path(ellipseIn: CGRect(x: -5, y: -2.4, width: 1.9, height: 1.9)), with: .color(navy))
            } else { let b = Path(ellipseIn: CGRect(x: hook.x - 2.6, y: hook.y - 2.6, width: 5.2, height: 5.2)); out.fill(b, with: .color(yellow)); out.stroke(b, with: .color(navy), lineWidth: 1.2) }
        case .balloon:   // one breath too many
            let o = gone(t, 1, 1.4, 5.9, 6.2), pop = 4.35
            var r: CGFloat = 0; for at in [1.6, 2.2, 2.8, 3.4] { r += 4.6 * ramp(t, at, at + 0.35) }
            r += 1.6 * ramp(t, 3.95, 4.3) + (t > 3.9 ? 0.4 * CGFloat(sin(t * 60)) : 0)
            let puff = [1.6, 2.2, 2.8, 3.4, 3.95].contains { t > $0 && t < $0 + 0.3 }, boom = t > pop ? ramp(t, pop, pop + 0.06) - ramp(t, 4.8, 5.1) : 0
            p.low = t > pop ? 1 - ramp(t, 5.3, 5.55) : 0; p.blink = t > pop && t < pop + 0.35 || t > 5 && t < 5.12
            head(p, -1, o, (puff ? 9 : 4) - 24 * boom, dx: -7 * boom)
            let mouth = -half - 22 * o
            if t > 1.5, t < pop {
                let c = CGPoint(x: mouth - 4 - r, y: -11 + max(r - 13, 0)), ball = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r * 0.92, width: 2 * r, height: 1.84 * r))
                line(out, svg("M\(mouth + 1) -10L\(mouth - 4) \(c.y * 0.4 - 6)"), 1.6, yellow)
                out.fill(ball, with: .color(yellow)); out.stroke(ball, with: .color(navy), lineWidth: 1.5)
                if r > 6 { out.stroke(Path { $0.addArc(center: c, radius: r * 0.62, startAngle: .degrees(195), endAngle: .degrees(250), clockwise: false) }, with: .color(white), style: StrokeStyle(lineWidth: 1.6, lineCap: .round)) }
            } else if t >= pop, t < pop + 0.7 {
                let k = CGFloat((t - pop) / 0.7), c = CGPoint(x: mouth - 24, y: -5)
                for i in 0..<9 {
                    let n = Double(i) / 9 * 2 * .pi + 0.3, far = 8 + 26 * sqrt(k), x = c.x + far * CGFloat(cos(n)), y = c.y + far * CGFloat(sin(n)) + 26 * k * k
                    var s = out; s.opacity = Double(1 - k * k); s.translateBy(x: x, y: y); s.rotate(by: .degrees(n * 57 + Double(k) * 260))
                    let bit = svg(i % 3 == 0 ? "M-3 0L3 0" : "M-3 -2L3 -1L1 3Z"); s.fill(bit, with: .color(yellow)); s.stroke(bit, with: .color(navy), style: StrokeStyle(lineWidth: 1, lineJoin: .round))
                }
            }
        case .coffee:   // steam on his glasses
            let o = gone(t, 1, 1.4, 5.6, 5.9), sip = gone(t, 2, 2.4, 3.1, 3.4) + gone(t, 4.2, 4.5, 4.9, 5.2)
            p.fog = min(1, ramp(t, 2.2, 2.7)) * (1 - ramp(t, 4.9, 5.5)) * 0.85
            head(p, 1, o, 6 - 15 * sip, paw: false)
            guard o > 0 else { break }
            let x = half - 26 * (1 - o) + 15 - 1 * sip, y = -5.5 - 5.5 * sip
            limb(beside, svg("M\(half - 3) -4L\(x - 5) \(y + 2)"))
            var m = beside; m.translateBy(x: x, y: y); m.rotate(by: .degrees(-24 * sip))
            m.stroke(svg("M5 -2.6C9.5 -3 9.5 3 5 2.6"), with: .color(navy), lineWidth: 1.8)
            let cup = svg("M-5.2 -4.6H5.2L4.4 4.4H-4.4Z"); m.fill(cup, with: .color(yellow)); m.stroke(cup, with: .color(navy), style: StrokeStyle(lineWidth: 1.4, lineJoin: .round))
            if sip < 0.5 { for i in 0..<2 {   // steam, beside his face
                let k = CGFloat((t * 0.7 + Double(i) * 0.5).truncatingRemainder(dividingBy: 1)), sx = x + 8 + 4 * CGFloat(i), w = 1.6 * CGFloat(sin(t * 5 + Double(i)))
                var s = beside; s.opacity = Double((1 - k) * o * min(k * 5, 1)); let sy = y - 5 - 11 * k
                line(s, svg("M\(sx) \(sy)Q\(sx + 2 + w) \(sy - 2.5) \(sx) \(sy - 5)"), 1)
            } }
        case .sneeze:   // ah... ah... the circle flies
            let o = gone(t, 1, 1.4, 3.9, 4.2), ah = 8 * ramp(t, 1.7, 1.85) + 10 * ramp(t, 2.15, 2.35), choo = ramp(t, 2.7, 2.76), after = ramp(t, 3.05, 3.3)
            p.low = 0.5 * ramp(t, 1.7, 1.85) + 0.5 * ramp(t, 2.15, 2.35) - ramp(t, 3.5, 3.7); p.blink = t > 2.2 && t < 3.05
            head(p, 1, o, 6 - ah * (1 - choo) + 20 * choo * (1 - after), dx: 5 * choo * (1 - after) - 3 * ramp(t, 2.15, 2.35) * (1 - choo))
            if t > 2.72, t < 3.4 {
                let k = CGFloat((t - 2.72) / 0.68)
                for i in 0..<7 { let r = CGFloat(i * 37 % 10) / 10, d = 1.6 + 1.6 * r, x = half + 25 + (16 + 26 * r) * sqrt(k), y = -8 + (CGFloat(i) - 3) * 3.4 * k + 9 * k * k
                    var s = beside; s.opacity = Double(1 - k * k); let dot = Path(ellipseIn: CGRect(x: x - d, y: y - d, width: 2 * d, height: 2 * d)); s.fill(dot, with: .color(white)); s.stroke(dot, with: .color(navy), lineWidth: 0.8) }
            }
        case .peekaboo:   // now here, now there
            for (i, at) in boo.enumerated() {
                let o = gone(t, at, at + 0.14, at + 0.55, at + 0.68); guard o > 0 else { continue }
                if i % 3 == 2 {   // upside down, from under the notch
                    var h = under; h.translateBy(x: (i == 2 ? -0.55 : 0.5) * half, y: -14 + 27 * o); h.rotate(by: .degrees(180 + 7 * sin(t * 14))); h.translateBy(x: -48, y: -18.2); face(h, Pose(low: rest))
                } else { head(p, i % 3 == 0 ? -1 : 1, o, 14 + 5 * CGFloat(sin(t * 14))) }
            }
        default: break
        }
    }
    static let boo = [1.0, 1.75, 2.5, 3.25, 3.9, 4.55]   // left, right, under, left, right, under
    /// 0 → 1 between a and b, back to 0 between c and d.
    static func gone(_ t: Double, _ a: Double, _ b: Double, _ c: Double, _ d: Double) -> CGFloat { ramp(t, a, b) - ramp(t, c, d) }

    /// The paper plane's way: out on the left, a loop under the notch, in on the right.
    private static func flight(_ k: CGFloat, _ half: CGFloat) -> CGPoint {
        func curve(_ t: CGFloat, _ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint) -> CGPoint {
            let u = 1 - t, w = (u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t)
            return CGPoint(x: w.0 * a.x + w.1 * b.x + w.2 * c.x + w.3 * d.x, y: w.0 * a.y + w.1 * b.y + w.2 * c.y + w.3 * d.y)
        }
        let mid = CGPoint(x: 0, y: 44)   // both halves meet here, going right
        return k < 0.5 ? curve(k * 2, CGPoint(x: -half - 40, y: -14), CGPoint(x: -half - 96, y: -22), CGPoint(x: -half - 40, y: 66), mid)
            : curve(k * 2 - 1, mid, CGPoint(x: half + 40, y: 22), CGPoint(x: half + 100, y: 8), CGPoint(x: half + 14, y: -20))
    }
    private static func paper(_ g: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ turn: CGFloat) {
        var c = g; c.translateBy(x: x, y: y); c.rotate(by: .degrees(turn))
        let d = svg("M10 0L-8 -6L-4 0L-8 6Z"); c.fill(d, with: .color(white)); c.stroke(d, with: .color(navy), style: StrokeStyle(lineWidth: 1.4, lineJoin: .round)); c.stroke(svg("M9 0H-4"), with: .color(navy), lineWidth: 1)
    }
}
