import SwiftUI

/// Live weather behind the forecast. Layered, soft and parallaxed: volumetric clouds, sun rays and flares,
/// moon and shooting stars, depth rain, soft snow, drifting fog, procedural lightning. Static under Reduce Motion.
struct WeatherFX: View {
    let code: Int
    let day: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// `-calm YES` (UI tests) holds the sky still, so a slow simulator has time to answer taps.
    private var reduce: Bool { reduceMotion || UserDefaults.standard.bool(forKey: "calm") }

    var body: some View {
        let p = Painter(code: code, day: day)
        TimelineView(.animation(paused: reduce)) { tl in
            let t = reduce ? 5 : tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 100_000)
            Canvas { g, s in p.draw(&g, s, t) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct Painter {
    let code: Int
    let day: Bool

    var clouds: Int { switch code { case 0: 0; case 1: 2; case 2: 4; case 45, 48: 4; default: 7 } }
    var rain: Double {
        switch code {
        case 51, 56, 61, 66, 68, 80: 0.45
        case 53, 57, 63, 67, 69, 81: 0.8
        case 55, 65, 82, 95, 96, 99: 1.25
        default: 0
        }
    }
    var snow: Double { switch code { case 71, 77, 85: 0.6; case 73, 86: 1.0; case 75: 1.5; default: 0 } }
    var fog: Bool { code == 45 || code == 48 }
    var storm: Bool { code >= 95 }
    var dark: Bool { rain > 0 }

    var palette: (tone: Color, shade: Color, a: Double) {
        if dark { return (Color(red: 0.5, green: 0.56, blue: 0.66), Color(red: 0.12, green: 0.15, blue: 0.22), 0.55) }
        if !day { return (Color(red: 0.42, green: 0.5, blue: 0.66), Color(red: 0.06, green: 0.09, blue: 0.18), 0.5) }
        if code == 3 || fog || snow > 0 { return (Color(red: 0.9, green: 0.92, blue: 0.95), Color(red: 0.42, green: 0.48, blue: 0.56), 0.5) }
        return (.white, Color(red: 0.55, green: 0.68, blue: 0.86), 0.5)
    }

    func h(_ i: Int, _ k: Double) -> Double {
        let v = sin(Double(i) * 12.9898 + k * 78.233) * 43758.5453
        return v - v.rounded(.down)
    }
    func pm(_ a: Double, _ b: Double) -> Double { let r = a.truncatingRemainder(dividingBy: b); return r < 0 ? r + b : r }
    func disc(_ c: CGPoint, _ r: Double) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)) }
    func soft(_ c: Color, _ a: Double) -> Gradient {
        Gradient(stops: [.init(color: c.opacity(a), location: 0), .init(color: c.opacity(a * 0.55), location: 0.55), .init(color: c.opacity(0), location: 1)])
    }

    func draw(_ g: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        if day { if code <= 2 { sun(&g, s, t) } } else if code <= 2 { stars(&g, s, t); moon(&g, s); shooting(&g, s, t) }
        if code >= 3 { haze(&g, s) }
        if clouds > 0 { cloudLayer(&g, s, t) }
        if fog { mist(&g, s, t) }
        if rain > 0 { rainLayer(&g, s, t) }
        if snow > 0 { snowLayer(&g, s, t) }
        if storm { lightning(&g, s, t) }
    }

    // MARK: sky

    func sun(_ g: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        let c = CGPoint(x: s.width * 0.8, y: s.height * 0.14), m = max(s.width, s.height)
        let breathe = 1 + 0.03 * sin(t * 0.7)
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .radialGradient(
            Gradient(colors: [Color(red: 1, green: 0.93, blue: 0.7).opacity(0.3), Color(red: 1, green: 0.8, blue: 0.45).opacity(0.1), .clear]),
            center: c, startRadius: 0, endRadius: m * 0.95 * breathe))
        for i in 0..<16 {
            let a = t * 0.03 + Double(i) * .pi / 8
            let w = 0.05 + 0.03 * sin(t * 0.5 + Double(i) * 1.7)
            let al = 0.05 + 0.04 * (0.5 + 0.5 * sin(t * 0.4 + Double(i) * 2.3))
            var p = Path(); p.move(to: c)
            p.addLine(to: CGPoint(x: c.x + cos(a - w) * m * 1.2, y: c.y + sin(a - w) * m * 1.2))
            p.addLine(to: CGPoint(x: c.x + cos(a + w) * m * 1.2, y: c.y + sin(a + w) * m * 1.2))
            p.closeSubpath()
            g.fill(p, with: .radialGradient(Gradient(colors: [.white.opacity(al * 2), .clear]), center: c, startRadius: 0, endRadius: m * 0.9))
        }
        g.fill(disc(c, 80 * breathe), with: .radialGradient(
            Gradient(colors: [.white, Color(red: 1, green: 0.95, blue: 0.72).opacity(0.85), .clear]), center: c, startRadius: 0, endRadius: 80 * breathe))
        let mid = CGPoint(x: s.width / 2, y: s.height / 2)
        for (f, r) in [(0.25, 26.0), (0.45, 14.0), (0.7, 40.0)] {
            let p = CGPoint(x: c.x + (mid.x - c.x) * f, y: c.y + (mid.y - c.y) * f)
            g.fill(disc(p, r), with: .radialGradient(
                Gradient(stops: [.init(color: .clear, location: 0), .init(color: .white.opacity(0.06), location: 0.7), .init(color: .clear, location: 1)]),
                center: p, startRadius: 0, endRadius: r))
        }
    }

    func moon(_ g: inout GraphicsContext, _ s: CGSize) {
        let c = CGPoint(x: s.width * 0.3, y: s.height * 0.17), m = max(s.width, s.height)
        g.fill(disc(c, m * 0.35), with: .radialGradient(
            Gradient(colors: [.white.opacity(0.26), Color(red: 0.6, green: 0.7, blue: 1).opacity(0.08), .clear]), center: c, startRadius: 0, endRadius: m * 0.35))
        g.fill(disc(c, 26), with: .color(Color(white: 0.95)))
        for (dx, dy, r) in [(-8.0, -6.0, 6.0), (7.0, 4.0, 8.0), (-4.0, 11.0, 4.0)] {
            g.fill(disc(CGPoint(x: c.x + dx, y: c.y + dy), r), with: .color(.black.opacity(0.09)))
        }
    }

    func stars(_ g: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        for i in 0..<90 {
            let tw = 0.3 + 0.7 * abs(sin(t * (0.4 + h(i, 3)) + Double(i)))
            let r = 0.6 + h(i, 4) * 1.4
            let p = CGPoint(x: pm(h(i, 1) * s.width + t * 1.5, s.width), y: h(i, 2) * s.height * 0.75)
            g.fill(disc(p, r), with: .color(.white.opacity(tw * 0.85)))
            if h(i, 6) > 0.92 { g.fill(disc(p, r * 5), with: .radialGradient(Gradient(colors: [.white.opacity(0.25 * tw), .clear]), center: p, startRadius: 0, endRadius: r * 5)) }
        }
    }

    func shooting(_ g: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        let period = 13.0, idx = Int(t / period), local = t - Double(idx) * period
        let start = 3 + h(idx, 1) * 6, dur = 0.9
        guard local > start, local < start + dur else { return }
        let p = (local - start) / dur, dir = h(idx, 4) > 0.5 ? 1.0 : -1.0
        let head = CGPoint(x: s.width * (0.2 + 0.6 * h(idx, 2)) + dir * 0.3 * s.width * p, y: s.height * (0.03 + 0.15 * h(idx, 3)) + 0.14 * s.height * p)
        let tail = CGPoint(x: head.x - dir * s.width * 0.09, y: head.y - s.height * 0.04)
        var path = Path(); path.move(to: tail); path.addLine(to: head)
        g.stroke(path, with: .linearGradient(Gradient(colors: [.clear, .white.opacity(sin(p * .pi))]), startPoint: tail, endPoint: head),
                 style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
    }

    func haze(_ g: inout GraphicsContext, _ s: CGSize) {
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(
            Gradient(colors: [palette.shade.opacity(0.35), .clear]), startPoint: .zero, endPoint: CGPoint(x: 0, y: s.height * 0.6)))
    }

    // MARK: clouds

    func cloudLayer(_ g: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        for i in 0..<clouds {
            let depth = Double(i) / Double(max(clouds - 1, 1))
            let w = s.width * (0.45 + 0.35 * depth + 0.2 * h(i, 1))
            let span = s.width + w * 1.4
            let x = pm(t * (3 + 9 * depth + h(i, 2) * 3) + h(i, 3) * span, span) - w * 0.7
            let y = s.height * (0.05 + 0.12 * depth + 0.12 * h(i, 4)) + sin(t * 0.15 + Double(i)) * 4
            puffs(&g, CGPoint(x: x + w / 2, y: y), w, i, 0.5 + 0.4 * depth)
        }
    }

    func puffs(_ g: inout GraphicsContext, _ c: CGPoint, _ w: Double, _ seed: Int, _ alpha: Double) {
        let pal = palette, n = 9
        func puff(_ j: Int) -> (CGPoint, Double) {
            let u = (Double(j) + 0.5) / Double(n), dome = sin(u * .pi), id = seed * 31 + j
            let r = w * (0.10 + 0.13 * dome * (0.7 + 0.6 * h(id, 5)))
            return (CGPoint(x: c.x + (u - 0.5) * w, y: c.y - dome * w * 0.09 + (h(id, 6) - 0.5) * w * 0.03), r)
        }
        for j in 0..<n {
            let (p, r) = puff(j), q = CGPoint(x: p.x, y: p.y + r * 0.28)
            g.fill(disc(q, r), with: .radialGradient(soft(pal.shade, alpha * pal.a), center: q, startRadius: 0, endRadius: r))
        }
        for j in 0..<n {
            let (p, r0) = puff(j), r = r0 * 0.82, q = CGPoint(x: p.x, y: p.y - r0 * 0.18)
            g.fill(disc(q, r), with: .radialGradient(soft(pal.tone, alpha * pal.a), center: q, startRadius: 0, endRadius: r))
        }
    }

    func mist(_ g: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        for i in 0..<7 {
            let w = s.width * (0.9 + 0.5 * h(i, 1)), span = s.width + w
            let x = pm(t * (6 + 8 * h(i, 2)) * (i % 2 == 0 ? 1 : -1) + h(i, 3) * span, span) - w / 2
            let y = s.height * (0.12 + 0.8 * Double(i) / 7) + sin(t * 0.2 + Double(i)) * 10
            g.drawLayer { l in
                l.translateBy(x: x, y: y)
                l.scaleBy(x: 1, y: 0.22)
                l.fill(disc(.zero, w / 2), with: .radialGradient(Gradient(colors: [.white.opacity(0.14), .clear]), center: .zero, startRadius: 0, endRadius: w / 2))
            }
        }
    }

    // MARK: precipitation

    func rainLayer(_ g: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        let wind = 0.2 + 0.06 * sin(t * 0.35)
        for (layer, z) in [0.45, 0.75, 1.0].enumerated() {
            let n = Int([46.0, 36, 22][layer] * rain)
            for i in 0..<n {
                let id = layer * 1000 + i
                let speed = (650 + 420 * z) * (0.85 + 0.3 * h(id, 1)), len = (14 + 26 * z) * (0.8 + 0.4 * h(id, 2))
                let cycle = s.height + len + 40
                let y = pm(t * speed + h(id, 3) * cycle, cycle) - len
                let x0: Double = h(id, 4) * (Double(s.width) + Double(s.height) * wind + 40) - Double(s.height) * wind - 20
                let head = CGPoint(x: x0 + y * wind, y: y), tail = CGPoint(x: head.x - len * wind, y: head.y - len)
                var p = Path(); p.move(to: tail); p.addLine(to: head)
                g.stroke(p, with: .linearGradient(Gradient(colors: [.white.opacity(0), .white.opacity(0.1 + 0.4 * z)]), startPoint: tail, endPoint: head),
                         style: StrokeStyle(lineWidth: 0.6 + z, lineCap: .round))
            }
        }
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(
            Gradient(colors: [.clear, .white.opacity(0.08)]), startPoint: CGPoint(x: 0, y: s.height * 0.75), endPoint: CGPoint(x: 0, y: s.height)))
    }

    func snowLayer(_ g: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        for (layer, z) in [0.4, 0.7, 1.0].enumerated() {
            let n = Int([50.0, 36, 20][layer] * snow)
            for i in 0..<n {
                let id = layer * 1000 + i
                let cycle = s.height + 30
                let y = pm(t * (18 + 38 * z) * (0.8 + 0.4 * h(id, 1)) + h(id, 2) * cycle, cycle) - 15
                let sway = sin(t * (0.5 + h(id, 3) * 0.8) + h(id, 4) * 6.28) * (8 + 18 * z)
                let x = pm(h(id, 5) * s.width + sway + t * 4 * z, s.width + 20) - 10
                let r = (1.2 + 3.6 * z * (0.7 + 0.6 * h(id, 6))) * 1.6, c = CGPoint(x: x, y: y)
                g.fill(disc(c, r), with: .radialGradient(soft(.white, 0.55 + 0.4 * z), center: c, startRadius: 0, endRadius: r))
            }
        }
    }

    // MARK: lightning

    func jag(_ a: CGPoint, _ b: CGPoint, _ j: Double, _ d: Int, _ seed: Int) -> [CGPoint] {
        if d == 0 { return [a, b] }
        let m = CGPoint(x: (a.x + b.x) / 2 + (h(seed, 1) - 0.5) * j, y: (a.y + b.y) / 2 + (h(seed, 2) - 0.5) * j * 0.3)
        return Array(jag(a, m, j / 2, d - 1, seed * 2 + 1).dropLast()) + jag(m, b, j / 2, d - 1, seed * 2 + 2)
    }

    func lightning(_ g: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        let period = 7.0, idx = Int(t / period)
        let dt = t - Double(idx) * period - (1.2 + h(idx, 1) * 3.5)
        guard dt >= 0, dt < 0.9 else { return }
        let e = max(exp(-dt * 10), dt > 0.16 ? 0.75 * exp(-(dt - 0.16) * 12) : 0)
        g.fill(Path(CGRect(origin: .zero, size: s)), with: .color(Color(red: 0.85, green: 0.9, blue: 1).opacity(0.38 * e)))
        guard idx % 3 != 2 else { return }
        let x0 = s.width * (0.1 + 0.8 * h(idx, 2))
        let pts = jag(CGPoint(x: x0, y: -10), CGPoint(x: x0 + (h(idx, 3) - 0.5) * s.width * 0.25, y: s.height * 0.6), s.width * 0.18, 6, idx + 7)
        var bolt = Path(); bolt.addLines(pts)
        var branch = Path()
        if pts.count > 4 {
            let b = pts[pts.count / 2]
            branch.addLines(jag(b, CGPoint(x: b.x + (h(idx, 4) - 0.5) * s.width * 0.3, y: b.y + s.height * 0.2), s.width * 0.08, 4, idx + 99))
        }
        for p in [bolt, branch] {
            g.stroke(p, with: .color(.white.opacity(0.25 * e)), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
            g.stroke(p, with: .color(Color(red: 0.8, green: 0.85, blue: 1).opacity(0.5 * e)), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            g.stroke(p, with: .color(.white.opacity(0.95 * e)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        }
    }
}
