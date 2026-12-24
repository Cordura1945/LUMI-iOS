import SwiftUI

// MARK: - Entdeckungen am Himmel

/// Schlafende Wölkchen antippen, die Sonne kitzeln, dem Ballon winken.
struct CloudWorldLife: View {
    let actions: LumiGameActions

    @State private var awake: Set<Int> = []
    @State private var sunBlinks = false
    @State private var sunTaps = 0
    @State private var balloonWaves = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let spots: [CGPoint] = [CGPoint(x: 0.2, y: 0.27), CGPoint(x: 0.8, y: 0.385), CGPoint(x: 0.56, y: 0.15)]
    /// Lage der Sonne in der Kulisse
    private static let sun = CGPoint(x: 924, y: 573)

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let unit = TreeHouseWindow.screenScale(in: size)
            ZStack(alignment: .topLeading) {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
                    let time = timeline.date.timeIntervalSinceReferenceDate
                    ZStack(alignment: .topLeading) {
                        balloon(time: time, size: size, unit: unit)
                        ForEach(0..<3, id: \.self) { index in
                            cloud(index, time: time, size: size, unit: unit)
                        }
                    }
                }
                sunFace(size: size, unit: unit)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
    }

    private func cloud(_ index: Int, time: TimeInterval, size: CGSize, unit: CGFloat) -> some View {
        let spot = Self.spots[index]
        let isAwake = awake.contains(index)
        // Aufgeweckte Wolken schweben zu Lumi hinunter und bleiben bei ihr.
        let home = CGPoint(x: size.width * [0.16, 0.86, 0.14][index], y: size.height * [0.6, 0.56, 0.47][index])
        let sky = CGPoint(x: size.width * spot.x + CGFloat(sin(time * 0.4 + Double(index) * 2)) * 16, y: size.height * spot.y + CGFloat(cos(time * 0.6 + Double(index))) * 7)
        return Button {
            wake(index)
        } label: {
            Image(isAwake ? "Wolke" : "WolkeSchlaf")
                .resizable()
                .frame(width: 236 * unit * 1.1, height: 150 * unit * 1.1)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressedPictureStyle())
        .position(isAwake ? CGPoint(x: home.x, y: home.y + CGFloat(sin(time * 1.1 + Double(index))) * 5) : sky)
        .accessibilityLabel(isAwake ? "Wolke, wach" : "Schlafende Wolke wecken")
    }

    private func wake(_ index: Int) {
        guard !awake.contains(index) else {
            LumiSounds.shared.play(.plopp, volume: 0.5)
            return
        }
        LumiSounds.shared.play(LumiSounds.Sound.scale[awake.count * 2])
        withAnimation(.spring(duration: 1.1, bounce: 0.25)) { _ = awake.insert(index) }
        actions.event(.cloudCollected(awake.count))
        guard awake.count == 3 else { return }
        Task {
            try? await Task.sleep(for: .seconds(16))
            withAnimation(.easeInOut(duration: 1.4)) { awake = [] }
        }
    }

    private func sunFace(size: CGSize, unit: CGFloat) -> some View {
        let point = TreeHouseWindow.screenPoint(Self.sun, in: size)
        return Button {
            guard !sunBlinks else { return }
            sunTaps += 1
            sunBlinks = true
            LumiSounds.shared.play(.glitzer, volume: 0.5)
            if sunTaps % 3 == 1 { actions.say("sonne") }
            Task {
                try? await Task.sleep(for: .seconds(1.6))
                sunBlinks = false
            }
        } label: {
            Image(sunBlinks ? "SonnengesichtZu" : "Sonnengesicht")
                .resizable()
                .frame(width: 176 * unit, height: 176 * unit)
                .opacity(sunTaps == 0 ? 0 : 1)
                .frame(width: 88, height: 88)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .position(point)
        .animation(.easeInOut(duration: 0.3), value: sunTaps)
        .accessibilityLabel("Die Sonne")
    }

    /// Alle anderthalb Minuten zieht ein Ballon vorbei.
    @ViewBuilder
    private func balloon(time: TimeInterval, size: CGSize, unit: CGFloat) -> some View {
        let period = 80.0, flight = 34.0
        let phase = (time + 62).truncatingRemainder(dividingBy: period)
        if phase < flight, !reduceMotion {
            let progress = phase / flight
            Button {
                balloonWaves += 1
                LumiSounds.shared.play(.schellen, volume: 0.4)
                actions.move(.winken)
                if balloonWaves % 2 == 1 { actions.say("ballon") }
            } label: {
                Image("Ballon")
                    .resizable()
                    .frame(width: 220 * unit * 0.8, height: 330 * unit * 0.8)
                    .rotationEffect(.degrees(sin(time * 0.8) * 3))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .position(x: -70 + CGFloat(progress) * (size.width + 140), y: size.height * (0.31 - 0.1 * CGFloat(sin(progress * .pi))) + CGFloat(sin(time * 0.6)) * 6)
            .accessibilityLabel("Heißluftballon")
        }
    }
}

// MARK: - Regenbogen

/// Farbtropfen antippen, in beliebiger Reihenfolge: Jeder malt seinen Bogen in den Himmel.
struct RainbowGame: View {
    let actions: LumiGameActions

    @State private var painted: Set<Int> = []
    @State private var round = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Rot, Orange, Gelb, Grün, Blau, Lila (von außen nach innen)
    static let colors: [Color] = [Color(hex: 0xD9604F), Color(hex: 0xE8914B), Color(hex: 0xF0C95E), Color(hex: 0x86B374), Color(hex: 0x6A9CC4), Color(hex: 0xA184BE)]
    private static let names = ["Rot", "Orange", "Gelb", "Grün", "Blau", "Lila"]
    /// Tropfen liegen bunt gemischt.
    private static let order = [3, 0, 5, 2, 4, 1]

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let band = min(size.width, 520) * 0.052
            ZStack {
                ForEach(0..<6, id: \.self) { index in
                    let arc = RainbowArc(inset: CGFloat(index) * band + band / 2)
                    arc.stroke(.white.opacity(0.28), style: StrokeStyle(lineWidth: band * 0.86, lineCap: .round))
                    arc.trim(from: 0, to: painted.contains(index) ? 1 : 0)
                        .stroke(Self.colors[index], style: StrokeStyle(lineWidth: band, lineCap: .round))
                        .opacity(painted.contains(index) ? 0.95 : 0)
                }
                .frame(width: min(size.width * 0.9, 470), height: min(size.width * 0.45, 235))
                .position(x: size.width / 2, y: size.height * 0.205)
                .allowsHitTesting(false)

                VStack {
                    Spacer()
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 10) {
                        ForEach(Self.order, id: \.self) { index in
                            drop(index)
                        }
                    }
                    .frame(maxWidth: 330)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 40)
                }
            }
        }
    }

    private func drop(_ index: Int) -> some View {
        let isUsed = painted.contains(index)
        return Button {
            paint(index)
        } label: {
            ZStack {
                Image("Farbtropfen").resizable().colorMultiply(Self.colors[index])
                Image("TropfenGlanz").resizable()
            }
            .aspectRatio(110 / 140, contentMode: .fit)
            .frame(width: 66, height: 84)
            .shadow(color: .black.opacity(0.22), radius: 5, y: 4)
            .offset(y: isUsed ? -260 : 0)
            .scaleEffect(isUsed ? 0.3 : 1)
            .opacity(isUsed ? 0 : 1)
            .frame(minWidth: 72, minHeight: 88)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressedPictureStyle())
        .disabled(isUsed)
        .accessibilityLabel("Farbtropfen \(Self.names[index])")
    }

    private func paint(_ index: Int) {
        guard !painted.contains(index) else { return }
        LumiSounds.shared.play(LumiSounds.Sound.scale[5 - index])
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 1.3)) { _ = painted.insert(index) }
        guard painted.count == 6 else { return }
        let current = round
        Task {
            guard await gamePause(1.5) else { return }
            LumiSounds.shared.play(.glitzer)
            actions.react(.freudensprung)
            actions.say("regenbogen_fertig")
            actions.found(.feder)
            // Der Regenbogen bleibt eine Weile stehen, dann verblasst er wie draußen auch.
            guard await gamePause(16), current == round else { return }
            withAnimation(.easeInOut(duration: 2)) { painted = [] }
            round += 1
        }
    }
}

struct RainbowArc: Shape {
    var inset: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addArc(center: CGPoint(x: rect.midX, y: rect.maxY), radius: max(rect.width / 2 - inset, 1), startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        return path
    }
}

// MARK: - Klangwolken

/// Fünf Wolken singen. Die Töne passen immer zusammen; Lumi spielt auf Wunsch etwas vor.
struct SingingCloudsGame: View {
    let actions: LumiGameActions

    @State private var singing: Int?
    @State private var bounce = [0, 0, 0, 0, 0]
    @State private var taps = 0
    @State private var demo: Task<Void, Never>?

    private static let spots: [CGPoint] = [CGPoint(x: 0.17, y: 0.34), CGPoint(x: 0.31, y: 0.2), CGPoint(x: 0.53, y: 0.13), CGPoint(x: 0.74, y: 0.22), CGPoint(x: 0.85, y: 0.36)]
    private static let melodies = [[0, 1, 2, 4, 2, 1, 0], [2, 2, 3, 4, 4, 3, 2], [4, 2, 0, 2, 4, 4, 4], [0, 2, 1, 3, 2, 4, 0]]

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let width = min(size.width, 520) * 0.27
            ZStack {
                ForEach(0..<5, id: \.self) { index in
                    Button {
                        demo?.cancel()
                        sing(index)
                        taps += 1
                        if taps % 7 == 0 { actions.move(.huepfen) }
                    } label: {
                        Image("Klangwolke\(index + 1)")
                            .resizable()
                            .aspectRatio(236 / 150, contentMode: .fit)
                            .frame(width: width)
                            .phaseAnimator([1.0, 1.18, 0.96, 1], trigger: bounce[index]) { view, scale in
                                view.scaleEffect(scale)
                            } animation: { _ in .spring(duration: 0.2, bounce: 0.4) }
                            .shadow(color: .white.opacity(singing == index ? 0.95 : 0), radius: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .position(x: size.width * Self.spots[index].x, y: size.height * Self.spots[index].y)
                    .accessibilityLabel("Singende Wolke \(index + 1)")
                }
                VStack {
                    Spacer()
                    GlowingGlassButton(title: "Lumi spielt vor", systemImage: "music.note", size: .secondary, action: playDemo)
                        .frame(maxWidth: 280)
                        .padding(.bottom, 44)
                }
            }
        }
        .onDisappear { demo?.cancel() }
    }

    private func sing(_ index: Int) {
        LumiSounds.shared.play(LumiSounds.Sound.scale[index], volume: 0.9)
        bounce[index] += 1
        withAnimation(.easeOut(duration: 0.15)) { singing = index }
        Task {
            try? await Task.sleep(for: .milliseconds(420))
            withAnimation(.easeOut(duration: 0.3)) { if singing == index { singing = nil } }
        }
    }

    private func playDemo() {
        demo?.cancel()
        actions.say("klang_vor")
        demo = Task {
            guard await gamePause(2.4) else { return }
            actions.react(.stolz)
            for index in Self.melodies.randomElement() ?? [] {
                sing(index)
                guard await gamePause(0.55) else { return }
            }
            guard await gamePause(0.9) else { return }
            actions.say("klang_du")
        }
    }
}

// MARK: - Mal Lumi einen Weg

/// Der Finger malt eine Linie in den Himmel, Lumi fliegt sie nach.
struct DrawPathGame: View {
    let actions: LumiGameActions
    let isFlying: Bool

    @State private var points: [CGPoint] = []
    @State private var strokeStart: CGPoint?

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                Color.white.opacity(0.001)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 6)
                            .onChanged { value in
                                guard !isFlying else { return }
                                if strokeStart != value.startLocation {
                                    strokeStart = value.startLocation
                                    points = [value.startLocation]
                                }
                                if let last = points.last, hypot(value.location.x - last.x, value.location.y - last.y) > 7, points.count < 600 {
                                    points.append(value.location)
                                }
                            }
                            .onEnded { _ in
                                guard !isFlying else { return }
                                finish(in: size)
                            }
                    )
                    .accessibilityLabel("Himmel. Mit dem Finger einen Weg malen.")
                Path { path in
                    guard let first = points.first else { return }
                    path.move(to: first)
                    points.dropFirst().forEach { path.addLine(to: $0) }
                }
                .stroke(Color(hex: 0xFFE9A8), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round, dash: [1, 15]))
                .shadow(color: Color(hex: 0xFFE9A8).opacity(0.8), radius: 6)
                .allowsHitTesting(false)
            }
        }
        .ignoresSafeArea()
        .onChange(of: isFlying) { _, flying in
            guard !flying else { return }
            withAnimation(.easeOut(duration: 0.8)) { points = [] }
        }
    }

    private func finish(in size: CGSize) {
        let length = zip(points, points.dropFirst()).reduce(CGFloat(0)) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
        guard length > 90, size.width > 0, size.height > 0 else {
            withAnimation(.easeOut(duration: 0.4)) { points = [] }
            return
        }
        LumiSounds.shared.play(.glitzer, volume: 0.6)
        actions.fly(FlightPath.resample(points, count: min(60, max(10, Int(length / 26)))).map { CGPoint(x: $0.x / size.width, y: $0.y / size.height) })
    }
}

enum FlightPath {
    /// Gleichmäßig verteilte Punkte entlang einer gemalten Linie, damit Lumi ruhig und gleich schnell fliegt.
    static func resample(_ points: [CGPoint], count: Int) -> [CGPoint] {
        guard points.count > 1, count > 1 else { return points }
        let steps = zip(points, points.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) }
        let total = steps.reduce(0, +)
        guard total > 0 else { return [points[0]] }
        var result = [points[0]]
        var index = 0, walked: CGFloat = 0
        for number in 1..<count {
            let goal = total * CGFloat(number) / CGFloat(count - 1)
            while index < steps.count - 1, walked + steps[index] < goal {
                walked += steps[index]
                index += 1
            }
            let share = steps[index] > 0 ? min(max((goal - walked) / steps[index], 0), 1) : 0
            result.append(CGPoint(x: points[index].x + (points[index + 1].x - points[index].x) * share, y: points[index].y + (points[index + 1].y - points[index].y) * share))
        }
        return result
    }
}

// MARK: - Mach's mir nach

/// Lumi macht Bewegungen vor. Niemand schaut nach, ob es „stimmt“.
struct CopyLumiGame: View {
    let actions: LumiGameActions

    @State private var run: Task<Void, Never>?
    @State private var isDone = false

    static let steps: [(moment: String, move: LumiMove)] = [
        ("nach_flattern", .fluegel_schlagen), ("nach_huepfen", .huepfen), ("nach_drehen", .drehen),
        ("nach_winken", .winken), ("nach_lauschen", .zuhoeren), ("nach_schuetteln", .kopf_schuetteln)
    ]

    var body: some View {
        VStack {
            Spacer()
            if isDone {
                GlowingGlassButton(title: "Noch mal", systemImage: "arrow.clockwise", size: .secondary) { start(after: 0.3) }
                    .frame(maxWidth: 240)
                    .padding(.bottom, 44)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(isDone)
        .onAppear { start(after: 4.6) }
        .onDisappear { run?.cancel() }
    }

    private func start(after delay: Double) {
        withAnimation { isDone = false }
        run?.cancel()
        run = Task {
            guard await gamePause(delay) else { return }
            for step in Self.steps.shuffled().prefix(5) {
                actions.say(step.moment)
                guard await gamePause(1.1) else { return }
                actions.move(step.move)
                guard await gamePause(5.2) else { return }
            }
            actions.say("nach_ende")
            guard await gamePause(3) else { return }
            withAnimation { isDone = true }
        }
    }
}
