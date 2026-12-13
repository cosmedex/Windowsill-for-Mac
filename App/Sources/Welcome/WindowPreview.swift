import SwiftUI
import WindowsillCore

/// A small window onto the weather at the top of the welcome panel: sky, falling weather and, when
/// it's snowing, a lumpy drift on the sill. Particles are pure functions of time (no state), so
/// the view is cheap and can pause instantly under Reduce Motion.
struct WindowPreview: View {
    let condition: WeatherCondition?
    let isDay: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
            Canvas { canvas, size in
                let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
                drawSky(&canvas, size: size)
                switch kind {
                case .snow(let amount): drawSnow(&canvas, size: size, t: t, count: Int(40 + 70 * amount))
                case .rain(let amount): drawRain(&canvas, size: size, t: t, count: Int(30 + 60 * amount))
                case .sun: drawSun(&canvas, size: size, t: t)
                case .fog: drawFog(&canvas, size: size, t: t)
                case .night: drawNight(&canvas, size: size, t: t)
                case .cloud: drawClouds(&canvas, size: size, t: t)
                }
                drawSill(&canvas, size: size, snowy: kind.isSnowy)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.white.opacity(0.25), lineWidth: 0.5)
        }
        .overlay { FrostEdges(strength: kind.isSnowy ? 0.9 : 0.35).clipShape(RoundedRectangle(cornerRadius: 12)) }
        .accessibilityHidden(true)
    }

    // MARK: What to show

    private enum Kind {
        case snow(Double), rain(Double), sun, fog, night, cloud
        var isSnowy: Bool {
            if case .snow = self { return true }
            return false
        }
    }

    private var kind: Kind {
        switch condition {
        case .snow, .freezingRain, nil: .snow(0.5)
        case .heavySnow: .snow(1)
        case .drizzle: .rain(0.2)
        case .rain: .rain(0.55)
        case .heavyRain, .thunderstorm: .rain(1)
        case .fog: .fog
        case .clear, .partlyCloudy: isDay ? .sun : .night
        case .overcast: .cloud
        }
    }

    // MARK: Drawing

    private func drawSky(_ canvas: inout GraphicsContext, size: CGSize) {
        let colors: [Color] =
            switch kind {
            case .sun: [Color(red: 0.45, green: 0.66, blue: 0.86), Color(red: 0.98, green: 0.84, blue: 0.66)]
            case .night: [Color(red: 0.05, green: 0.07, blue: 0.16), Color(red: 0.16, green: 0.2, blue: 0.34)]
            case .rain: [Color(red: 0.27, green: 0.31, blue: 0.38), Color(red: 0.46, green: 0.5, blue: 0.56)]
            case .fog, .cloud: [Color(red: 0.56, green: 0.6, blue: 0.66), Color(red: 0.78, green: 0.8, blue: 0.83)]
            case .snow:
                isDay
                    ? [Color(red: 0.62, green: 0.71, blue: 0.82), Color(red: 0.9, green: 0.88, blue: 0.86)]
                    : [Color(red: 0.13, green: 0.17, blue: 0.3), Color(red: 0.36, green: 0.36, blue: 0.5)]
            }
        canvas.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .linearGradient(
                Gradient(colors: colors), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
    }

    /// A deterministic pseudo-random number in 0..<1 for particle `i`, salt `s`.
    private func rand(_ i: Int, _ s: Double) -> Double {
        let x = sin(Double(i) * 127.1 + s * 311.7) * 43_758.5453
        return x - x.rounded(.down)
    }

    private func drawSnow(_ canvas: inout GraphicsContext, size: CGSize, t: Double, count: Int) {
        for i in 0..<count {
            let depth = rand(i, 1) * rand(i, 1)
            let speed = 0.05 + 0.12 * depth
            let y = (rand(i, 2) + t * speed).truncatingRemainder(dividingBy: 1) * (size.height + 10) - 5
            let sway = sin(t * (0.6 + rand(i, 3)) + rand(i, 4) * 6) * (3 + 6 * depth)
            let x = rand(i, 5) * size.width + sway
            let r = 0.7 + 2.3 * depth
            canvas.fill(
                Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                with: .color(.white.opacity(0.45 + 0.5 * depth)))
        }
    }

    private func drawRain(_ canvas: inout GraphicsContext, size: CGSize, t: Double, count: Int) {
        for i in 0..<count {
            let depth = rand(i, 1)
            let speed = 0.9 + 0.9 * depth
            let y = (rand(i, 2) + t * speed).truncatingRemainder(dividingBy: 1) * (size.height + 30) - 15
            let x = rand(i, 5) * (size.width + 20) - 10 + y * 0.12
            var streak = Path()
            streak.move(to: CGPoint(x: x, y: y))
            streak.addLine(to: CGPoint(x: x - 1.6, y: y - 9 - 9 * depth))
            canvas.stroke(streak, with: .color(.white.opacity(0.18 + 0.32 * depth)), lineWidth: 0.6 + 0.6 * depth)
        }
        // A few drops resting on the glass.
        for i in 0..<9 {
            let r = 1.6 + 2.4 * rand(i, 8)
            let p = CGPoint(x: rand(i, 9) * size.width, y: rand(i, 10) * size.height * 0.85)
            canvas.fill(
                Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                with: .color(.white.opacity(0.12)))
            canvas.fill(
                Path(ellipseIn: CGRect(x: p.x - r * 0.1, y: p.y - r * 0.7, width: r * 0.5, height: r * 0.5)),
                with: .color(.white.opacity(0.7)))
        }
    }

    private func drawSun(_ canvas: inout GraphicsContext, size: CGSize, t: Double) {
        let centre = CGPoint(x: size.width * 0.72, y: size.height * 0.62)
        let breathe = 1 + 0.03 * sin(t * 0.5)
        canvas.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .radialGradient(
                Gradient(colors: [Color(red: 1, green: 0.93, blue: 0.75).opacity(0.95), .clear]), center: centre,
                startRadius: 0, endRadius: size.width * 0.45 * breathe))
        canvas.fill(
            Path(ellipseIn: CGRect(x: centre.x - 13, y: centre.y - 13, width: 26, height: 26)),
            with: .color(Color(red: 1, green: 0.97, blue: 0.88)))
    }

    private func drawFog(_ canvas: inout GraphicsContext, size: CGSize, t: Double) {
        for i in 0..<5 {
            let x =
                (rand(i, 1) + t * 0.008 * (1 + rand(i, 2))).truncatingRemainder(dividingBy: 1) * size.width * 1.6
                - size.width * 0.3
            let y = size.height * (0.3 + 0.6 * rand(i, 3))
            let w = size.width * (0.6 + 0.5 * rand(i, 4))
            canvas.fill(
                Path(ellipseIn: CGRect(x: x - w / 2, y: y - 22, width: w, height: 44)),
                with: .radialGradient(
                    Gradient(colors: [.white.opacity(0.42), .clear]), center: CGPoint(x: x, y: y), startRadius: 0,
                    endRadius: w / 2))
        }
    }

    private func drawNight(_ canvas: inout GraphicsContext, size: CGSize, t: Double) {
        for i in 0..<46 {
            let p = CGPoint(x: rand(i, 1) * size.width, y: rand(i, 2) * size.height * 0.8)
            let twinkle = 0.55 + 0.45 * sin(t * (0.4 + rand(i, 3)) + rand(i, 4) * 40)
            let r = 0.4 + 0.8 * rand(i, 5)
            canvas.fill(
                Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                with: .color(.white.opacity(0.75 * twinkle)))
        }
        let moon = CGRect(x: size.width * 0.76, y: size.height * 0.18, width: 22, height: 22)
        canvas.fill(Path(ellipseIn: moon), with: .color(Color(red: 0.95, green: 0.95, blue: 0.9).opacity(0.85)))
        canvas.fill(
            Path(ellipseIn: moon.offsetBy(dx: 6, dy: -3)), with: .color(Color(red: 0.1, green: 0.13, blue: 0.24)))
    }

    private func drawClouds(_ canvas: inout GraphicsContext, size: CGSize, t: Double) {
        for i in 0..<6 {
            let x = (rand(i, 1) + t * 0.006).truncatingRemainder(dividingBy: 1) * size.width * 1.4 - size.width * 0.2
            let y = size.height * (0.15 + 0.35 * rand(i, 2))
            let w = 70 + 60 * rand(i, 3)
            canvas.fill(
                Path(ellipseIn: CGRect(x: x - w / 2, y: y - w * 0.22, width: w, height: w * 0.44)),
                with: .color(.white.opacity(0.28)))
        }
    }

    /// The sill along the bottom: a lumpy cap of snow when it's snowing, a quiet ledge otherwise.
    private func drawSill(_ canvas: inout GraphicsContext, size: CGSize, snowy: Bool) {
        let ledge = CGRect(x: 0, y: size.height - 7, width: size.width, height: 7)
        canvas.fill(Path(ledge), with: .color(.black.opacity(0.18)))
        guard snowy else { return }
        var drift = Path()
        drift.move(to: CGPoint(x: 0, y: size.height))
        var x: CGFloat = 0
        while x <= size.width {
            let lumps = 3 * sin(x / 23 + 1) + 1.6 * sin(x / 9 + 2) + 0.8 * sin(x / 3.7)
            drift.addLine(to: CGPoint(x: x, y: size.height - 13 - lumps))
            x += 2
        }
        drift.addLine(to: CGPoint(x: size.width, y: size.height))
        drift.closeSubpath()
        canvas.fill(
            drift,
            with: .linearGradient(
                Gradient(colors: [.white, Color(red: 0.8, green: 0.86, blue: 0.97)]),
                startPoint: CGPoint(x: 0, y: size.height - 20), endPoint: CGPoint(x: 0, y: size.height)))
    }
}

/// Feathery frost creeping in from the corners of a pane. Deterministic, drawn once.
struct FrostEdges: View {
    var strength: Double = 1

    var body: some View {
        Canvas { canvas, size in
            var seed: UInt64 = 0x5EED
            func random() -> Double {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return Double(seed >> 11) / Double(UInt64(1) << 53)
            }
            func branch(_ from: CGPoint, angle: Double, length: Double, depth: Int, into path: inout Path) {
                guard depth > 0, length > 1.5 else { return }
                let to = CGPoint(x: from.x + cos(angle) * length, y: from.y + sin(angle) * length)
                path.move(to: from)
                path.addLine(to: to)
                let fork = 0.5 + 0.35 * random()
                branch(to, angle: angle + (random() - 0.5) * 0.5, length: length * 0.72, depth: depth - 1, into: &path)
                branch(to, angle: angle + fork, length: length * 0.45, depth: depth - 2, into: &path)
                branch(to, angle: angle - fork, length: length * 0.45, depth: depth - 2, into: &path)
            }
            let corners: [(CGPoint, Double)] = [
                (.zero, .pi / 4), (CGPoint(x: size.width, y: 0), .pi * 3 / 4),
                (CGPoint(x: 0, y: size.height), -.pi / 4), (CGPoint(x: size.width, y: size.height), -.pi * 3 / 4),
            ]
            var path = Path()
            for (corner, inward) in corners {
                for _ in 0..<7 {
                    let spread = inward + (random() - 0.5) * 1.5
                    branch(corner, angle: spread, length: 9 + 14 * random() * strength, depth: 6, into: &path)
                }
            }
            canvas.stroke(path, with: .color(.white.opacity(0.3 * strength)), lineWidth: 0.6)
            for (corner, _) in corners {
                canvas.fill(
                    Path(CGRect(origin: .zero, size: size)),
                    with: .radialGradient(
                        Gradient(colors: [.white.opacity(0.22 * strength), .clear]), center: corner, startRadius: 0,
                        endRadius: 46 + 30 * strength))
            }
        }
        .allowsHitTesting(false)
    }
}
