import SwiftUI

/// Was im Baumhaus von selbst passiert: Sterne und Sonne im Fenster, Regen am Glas, Blätter im Herbst,
/// Schnee im Winter, ein Schmetterling am Tag und das warme Licht von Lumis Bauchlampe auf Boden und Wänden.
/// Alles wird gezeichnet (Canvas), nichts davon braucht Netz oder Daten.
enum TreeHouseWeather: Equatable {
    case clear
    case rain
    case leaves
    case snow

    /// Wetter für einen Tag: Winter schneit, Herbst weht Blätter, an manchen Tagen regnet es.
    static func of(_ date: Date, calendar: Calendar = .current) -> TreeHouseWeather {
        let month = calendar.component(.month, from: date)
        let day = calendar.ordinality(of: .day, in: .era, for: date) ?? 0
        if [12, 1, 2].contains(month) { return .snow }
        // Jeder vierte Tag ist ein Regentag (fest je Datum, damit es nicht ständig wechselt)
        if day % 4 == 1 { return .rain }
        if [9, 10, 11].contains(month) { return .leaves }
        return .clear
    }

    /// Ein Schmetterling kommt nur an trockenen, warmen Tagen.
    var allowsButterfly: Bool {
        self == .clear || self == .leaves
    }
}

/// Lage von Fenster und Sonne in den Kulissen (Pixel im Bild 1170 × 2535).
enum TreeHouseWindow {
    static let center = CGPoint(x: 592, y: 722)
    static let radius: CGFloat = 338
    static let sun = CGPoint(x: 696, y: 534)

    /// Bildpunkt → Bildschirmpunkt (Kulisse füllt den Bildschirm, zentriert).
    static func screenPoint(_ point: CGPoint, in size: CGSize) -> CGPoint {
        let scale = max(size.width / TreeHouse.imageSize.width, size.height / TreeHouse.imageSize.height)
        let offsetX = (size.width - TreeHouse.imageSize.width * scale) / 2
        let offsetY = (size.height - TreeHouse.imageSize.height * scale) / 2
        return CGPoint(x: offsetX + point.x * scale, y: offsetY + point.y * scale)
    }

    static func screenScale(in size: CGSize) -> CGFloat {
        max(size.width / TreeHouse.imageSize.width, size.height / TreeHouse.imageSize.height)
    }
}

/// Lebendige Details über der Kulisse, unter Lumi.
struct TreeHouseLife: View {
    /// 1 = Nacht, 0 = Tag
    let night: Double
    /// Helligkeit der Bauchlampe (0…1)
    let lantern: Double
    /// Lumi ist wach (Schmetterling, Lichtflackern)
    let isAwake: Bool
    var weather: TreeHouseWeather = .of(.now)
    /// Silvester: leises Funkeln über dem Wald
    var showsFireworks = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    drawWindow(in: &context, size: size, time: time)
                    drawLanternLight(in: &context, size: size, time: time)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: - Fenster

    private func drawWindow(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let scale = TreeHouseWindow.screenScale(in: size)
        let center = TreeHouseWindow.screenPoint(TreeHouseWindow.center, in: size)
        let radius = TreeHouseWindow.radius * scale
        let glass = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        var window = context
        window.clip(to: glass)

        // Nachts funkeln Sterne über dem Wald
        if night > 0.05 {
            for index in 0..<16 {
                let seed = Double(index)
                let x = center.x + CGFloat(sin(seed * 12.9898) * 0.82) * radius
                let y = center.y - radius * (0.25 + 0.55 * CGFloat(abs(sin(seed * 78.233))))
                let twinkle = 0.45 + 0.55 * sin(time * (1.3 + seed.truncatingRemainder(dividingBy: 3) * 0.7) + seed)
                let dot = CGFloat(1.2 + (index % 3 == 0 ? 0.9 : 0)) * max(scale * 3, 0.8)
                window.fill(
                    Path(ellipseIn: CGRect(x: x - dot, y: y - dot, width: dot * 2, height: dot * 2)),
                    with: .color(.white.opacity(night * max(0, twinkle) * 0.9))
                )
            }
        }

        // Tagsüber schimmert die Sonne
        if night < 0.95 {
            let sun = TreeHouseWindow.screenPoint(TreeHouseWindow.sun, in: size)
            let glow = radius * (0.42 + 0.04 * CGFloat(sin(time * 0.8)))
            window.fill(
                Path(ellipseIn: CGRect(x: sun.x - glow, y: sun.y - glow, width: glow * 2, height: glow * 2)),
                with: .radialGradient(
                    Gradient(colors: [Color(red: 1, green: 0.93, blue: 0.7).opacity(0.45 * (1 - night)), .clear]),
                    center: sun, startRadius: 0, endRadius: glow
                )
            )
        }

        if showsFireworks {
            drawFireworks(in: &window, center: center, radius: radius, time: time)
        }

        switch weather {
        case .snow:
            drawSnow(in: &window, center: center, radius: radius, time: time, scale: scale)
        case .leaves:
            drawLeaves(in: &window, center: center, radius: radius, time: time, scale: scale)
        case .rain:
            drawRain(in: &window, center: center, radius: radius, time: time, scale: scale)
        case .clear:
            break
        }
    }

    /// Weiche Funkenkreise, langsam und ohne Blitze
    private func drawFireworks(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, time: TimeInterval) {
        let colors = [Color(red: 1, green: 0.84, blue: 0.5), Color(red: 0.95, green: 0.6, blue: 0.55), Color(red: 0.62, green: 0.78, blue: 0.95)]
        for burst in 0..<3 {
            let period = 5.5
            let clock = time / period + Double(burst) / 3
            let phase = clock.truncatingRemainder(dividingBy: 1)
            let seed = floor(clock) * 7.3 + Double(burst) * 3.1
            let middle = CGPoint(x: center.x + radius * CGFloat(sin(seed * 2.7) * 0.55), y: center.y - radius * CGFloat(0.45 + 0.25 * sin(seed * 1.9)))
            let reach = radius * 0.34 * CGFloat(1 - pow(1 - phase, 3))
            let fade = sin(min(1, phase * 1.15) * .pi)
            for ray in 0..<16 {
                let angle = Double(ray) / 16 * 2 * .pi + seed
                for (step, size) in [(1.0, 0.016), (0.72, 0.011), (0.46, 0.008)] {
                    let point = CGPoint(x: middle.x + reach * CGFloat(cos(angle) * step), y: middle.y + reach * CGFloat(sin(angle) * step) + radius * 0.1 * CGFloat(phase * phase))
                    let dot = radius * CGFloat(size)
                    context.fill(
                        Path(ellipseIn: CGRect(x: point.x - dot, y: point.y - dot, width: dot * 2, height: dot * 2)),
                        with: .color(colors[(burst + ray) % 3].opacity(0.75 * max(0, fade) * step))
                    )
                }
            }
        }
    }

    private func drawSnow(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, time: TimeInterval, scale: CGFloat) {
        for index in 0..<36 {
            let seed = Double(index)
            let speed = 0.05 + 0.04 * abs(sin(seed * 3.1))
            let fall = (time * speed + abs(sin(seed * 9.7))).truncatingRemainder(dividingBy: 1)
            let x = center.x + radius * CGFloat(sin(seed * 5.3) * 0.95 + 0.06 * sin(time * 0.9 + seed))
            let y = center.y - radius + CGFloat(fall) * radius * 2
            let flake = max(scale * (index % 4 == 0 ? 7 : 4.5), 1.2)
            context.fill(
                Path(ellipseIn: CGRect(x: x - flake / 2, y: y - flake / 2, width: flake, height: flake)),
                with: .color(.white.opacity(0.85))
            )
        }
    }

    private func drawLeaves(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, time: TimeInterval, scale: CGFloat) {
        let colors = [Color(red: 0.85, green: 0.45, blue: 0.18), Color(red: 0.92, green: 0.66, blue: 0.22), Color(red: 0.7, green: 0.3, blue: 0.16)]
        for index in 0..<3 {
            let seed = Double(index)
            // Alle paar Sekunden weht ein Blatt von links nach rechts vorbei
            let period = 9.0 + seed * 3.5
            let phase = (time + seed * 4.1).truncatingRemainder(dividingBy: period) / period
            guard phase < 0.55 else { continue }
            let progress = phase / 0.55
            let x = center.x - radius * 1.2 + CGFloat(progress) * radius * 2.4
            let y = center.y - radius * 0.3 + CGFloat(seed - 1) * radius * 0.3 + CGFloat(sin(progress * 9 + seed)) * radius * 0.12 + CGFloat(progress) * radius * 0.25
            let leaf = max(scale * 26, 7)
            var leafContext = context
            leafContext.translateBy(x: x, y: y)
            leafContext.rotate(by: .radians(time * 2.2 + seed))
            leafContext.fill(Path(ellipseIn: CGRect(x: -leaf / 2, y: -leaf / 4, width: leaf, height: leaf / 2)), with: .color(colors[index].opacity(0.9)))
        }
    }

    private func drawRain(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, time: TimeInterval, scale: CGFloat) {
        // Feine Regenfäden draußen
        for index in 0..<28 {
            let seed = Double(index)
            let fall = (time * (0.9 + 0.3 * abs(sin(seed))) + abs(sin(seed * 7.1))).truncatingRemainder(dividingBy: 1)
            let x = center.x + radius * CGFloat(sin(seed * 4.7))
            let y = center.y - radius + CGFloat(fall) * radius * 2.2
            var line = Path()
            line.move(to: CGPoint(x: x, y: y))
            line.addLine(to: CGPoint(x: x - radius * 0.02, y: y + radius * 0.12))
            context.stroke(line, with: .color(.white.opacity(0.35)), lineWidth: max(scale * 2.5, 0.8))
        }
        // Tropfen, die langsam am Glas herunterlaufen
        for index in 0..<7 {
            let seed = Double(index) + 0.5
            let slide = (time * (0.035 + 0.02 * abs(sin(seed * 2.3))) + abs(sin(seed * 5.9))).truncatingRemainder(dividingBy: 1)
            let x = center.x + radius * CGFloat(sin(seed * 3.3) * 0.75)
            let y = center.y - radius * 0.8 + CGFloat(slide) * radius * 1.7
            let drop = max(scale * 11, 3)
            context.fill(
                Path(ellipseIn: CGRect(x: x - drop / 2, y: y - drop * 0.7, width: drop, height: drop * 1.3)),
                with: .color(.white.opacity(0.4))
            )
            var trail = Path()
            trail.move(to: CGPoint(x: x, y: y - drop * 0.7))
            trail.addLine(to: CGPoint(x: x, y: y - drop * 4))
            context.stroke(trail, with: .color(.white.opacity(0.16)), lineWidth: drop * 0.35)
        }
    }

    // MARK: - Licht der Bauchlampe

    /// Warmer Schein auf Boden und Wänden, leicht flackernd wie eine Laterne.
    private func drawLanternLight(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        guard lantern > 0.01 else { return }
        let frame = Lumi3DStageLayout.frame(in: size, groundY: TreeHouse.groundY(in: size))
        let ground = frame.minY + Lumi3DStageLayout.ground(in: frame.size)
        let lamp = CGPoint(x: frame.midX, y: ground - 0.26 * frame.width)
        let flicker = isAwake ? 0.93 + 0.07 * sin(time * 7.3) * sin(time * 3.1) : 1
        let strength = lantern * flicker * (0.35 + 0.4 * night)
        var light = context
        light.blendMode = .screen

        let wall = size.width * 0.95
        light.fill(
            Path(ellipseIn: CGRect(x: lamp.x - wall, y: lamp.y - wall, width: wall * 2, height: wall * 2)),
            with: .radialGradient(
                Gradient(colors: [Color(red: 1, green: 0.72, blue: 0.35).opacity(0.42 * strength), .clear]),
                center: lamp, startRadius: 0, endRadius: wall
            )
        )
        let floorWidth = frame.width * 1.25
        let floorRect = CGRect(x: lamp.x - floorWidth / 2, y: ground - floorWidth * 0.08, width: floorWidth, height: floorWidth * 0.32)
        light.fill(
            Path(ellipseIn: floorRect),
            with: .radialGradient(
                Gradient(colors: [Color(red: 1, green: 0.78, blue: 0.42).opacity(0.5 * strength), .clear]),
                center: CGPoint(x: floorRect.midX, y: floorRect.midY), startRadius: 0, endRadius: floorWidth / 2
            )
        )
    }
}

/// Ein Schmetterling flattert durchs Zimmer; Lumi folgt ihm mit den Augen.
struct TreeHouseButterfly: View {
    /// Wird mit der Bildschirmposition des Schmetterlings aufgerufen (etwa fünfmal pro Sekunde), `nil` wenn er weg ist.
    let onMove: (CGPoint?) -> Void

    /// Ein Flug dauert so lange, dann ist der Schmetterling für `pause` Sekunden draußen.
    static let flight: TimeInterval = 14
    static let pause: TimeInterval = 75

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let position = Self.position(at: time, in: geometry.size)
                Canvas { context, _ in
                    guard let position else { return }
                    let flap = abs(sin(time * 14))
                    let wing = max(geometry.size.width * 0.032, 9)
                    var butterfly = context
                    butterfly.translateBy(x: position.x, y: position.y)
                    let colors = [Color(red: 0.98, green: 0.62, blue: 0.3), Color(red: 0.98, green: 0.82, blue: 0.4)]
                    for side in [-1.0, 1.0] {
                        let width = wing * CGFloat(0.35 + 0.65 * flap)
                        butterfly.fill(
                            Path(ellipseIn: CGRect(x: side < 0 ? -width : 0, y: -wing * 0.9, width: width, height: wing * 1.1)),
                            with: .color(colors[0])
                        )
                        butterfly.fill(
                            Path(ellipseIn: CGRect(x: side < 0 ? -width * 0.8 : 0, y: -wing * 0.05, width: width * 0.8, height: wing * 0.75)),
                            with: .color(colors[1])
                        )
                    }
                    butterfly.fill(Path(roundedRect: CGRect(x: -wing * 0.08, y: -wing * 0.8, width: wing * 0.16, height: wing * 1.4), cornerRadius: wing * 0.08), with: .color(Color(red: 0.25, green: 0.18, blue: 0.14)))
                }
                .onChange(of: Int(time * 5)) { _, _ in
                    onMove(position)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Bahn durch das Zimmer: vom Fenster her in Schleifen um Lumi und wieder hinaus.
    static func position(at time: TimeInterval, in size: CGSize) -> CGPoint? {
        let cycle = flight + pause
        let phase = time.truncatingRemainder(dividingBy: cycle)
        guard phase < flight, size.width > 0 else { return nil }
        let u = phase / flight
        let window = TreeHouseWindow.screenPoint(TreeHouseWindow.center, in: size)
        let ground = TreeHouse.groundY(in: size)
        let start = CGPoint(x: window.x - size.width * 0.15, y: window.y)
        let loopCenter = CGPoint(x: size.width * 0.5, y: (window.y + ground) / 2)
        let angle = u * .pi * 3.2
        let radiusX = size.width * 0.36 * CGFloat(sin(u * .pi))
        let radiusY = (ground - window.y) * 0.32 * CGFloat(sin(u * .pi))
        let x = loopCenter.x + radiusX * CGFloat(cos(angle)) + (start.x - loopCenter.x) * CGFloat(1 - sin(u * .pi))
        let y = loopCenter.y + radiusY * CGFloat(sin(angle * 1.3)) + (start.y - loopCenter.y) * CGFloat(1 - sin(u * .pi))
        return CGPoint(x: x, y: y + CGFloat(sin(time * 6)) * size.width * 0.01)
    }
}

/// Leiser Schneefall über einer Welt: wenige große Flocken, langsam und weich.
struct QuietSnowfall: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                for index in 0..<46 {
                    let seed = Double(index)
                    let near = Double(index % 3)
                    let speed = 0.022 + 0.011 * near
                    let fall = (time * speed + abs(sin(seed * 9.7))).truncatingRemainder(dividingBy: 1)
                    let sway = sin(time * (0.35 + 0.1 * near) + seed) * 0.018
                    let x = size.width * CGFloat(abs(sin(seed * 5.31)) + sway)
                    let y = size.height * CGFloat(fall * 1.06 - 0.03)
                    let flake = CGFloat(1.6 + near * 1.1)
                    context.fill(
                        Path(ellipseIn: CGRect(x: x - flake, y: y - flake, width: flake * 2, height: flake * 2)),
                        with: .color(.white.opacity(0.4 + 0.17 * near))
                    )
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
