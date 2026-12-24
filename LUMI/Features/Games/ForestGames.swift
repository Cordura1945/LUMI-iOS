import SwiftUI

// MARK: - Entdeckungen im Wald

/// Unter dem großen Blatt wohnt jedes Mal jemand anderes, und im Bach springt ein Fisch.
struct ForestWorldLife: View {
    let groundFraction: CGFloat
    let actions: LumiGameActions

    enum Resident: String, CaseIterable {
        case frosch, tropfen, schnecke, kaefer, pilz

        var imageName: String {
            switch self {
            case .frosch: "Frosch"
            case .tropfen: "Tropfen"
            case .schnecke: "Schnecke"
            case .kaefer: "Marienkaefer"
            case .pilz: "Pilz"
            }
        }
        var moment: String {
            switch self {
            case .frosch: "blatt_frosch"
            case .tropfen: "blatt_tropfen"
            case .schnecke: "blatt_schnecke"
            case .kaefer: "blatt_kaefer"
            case .pilz: "blatt_pilz"
            }
        }
    }

    @State private var isLifted = false
    @State private var resident = Resident.allCases.randomElement() ?? .frosch
    @State private var jump: CGFloat = 0
    @State private var isJumping = false

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let unit = TreeHouseWindow.screenScale(in: size)
            let ground = TreeHouse.groundY(in: size, fraction: groundFraction)
            let spot = CGPoint(x: size.width * 0.17, y: ground + 26)
            ZStack(alignment: .topLeading) {
                if isJumping {
                    Image("Fisch")
                        .resizable()
                        .frame(width: 170 * unit * 0.8, height: 110 * unit * 0.8)
                        .modifier(JumpEffect(progress: jump, width: 56, height: 92))
                        .position(x: size.width * 0.8, y: ground - 82)
                        .allowsHitTesting(false)
                }
                Button(action: splash) {
                    Color.white.opacity(0.001).frame(width: 84, height: 104).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .position(x: size.width * 0.83, y: ground - 84)
                .accessibilityLabel("Der Bach")

                Image(resident.imageName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 180 * unit, height: 150 * unit)
                    .scaleEffect(isLifted ? 1 : 0.5, anchor: .bottom)
                    .opacity(isLifted ? 1 : 0)
                    .position(x: spot.x, y: spot.y - 2)
                    .accessibilityHidden(true)
                Button(action: lift) {
                    Image("Waldblatt")
                        .resizable()
                        .frame(width: 260 * unit * 1.25, height: 170 * unit * 1.25)
                        .shadow(color: .black.opacity(0.28), radius: 6, y: 5)
                        .rotationEffect(.degrees(isLifted ? -58 : -6), anchor: .bottomLeading)
                        .frame(minWidth: 96, minHeight: 80)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .position(x: spot.x + 6, y: spot.y + (isLifted ? -26 : 4))
                .accessibilityLabel(isLifted ? "Darunter: \(resident.imageName)" : "Blatt anheben")
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
    }

    private func lift() {
        guard !isLifted else { return }
        resident = Resident.allCases.filter { $0 != resident }.randomElement() ?? .frosch
        LumiSounds.shared.play(.rascheln, volume: 0.6)
        withAnimation(.spring(duration: 0.6, bounce: 0.3)) { isLifted = true }
        switch resident {
        case .frosch: actions.event(.leafLifted(frog: true))
        case .tropfen: actions.event(.leafLifted(frog: false))
        default:
            actions.react(.staunen)
            actions.say(resident.moment)
        }
        Task {
            try? await Task.sleep(for: .seconds(6))
            withAnimation(.easeInOut(duration: 0.7)) { isLifted = false }
        }
    }

    private func splash() {
        guard !isJumping else { return }
        isJumping = true
        jump = 0
        LumiSounds.shared.play(.platsch, volume: 0.6)
        withAnimation(.linear(duration: 1.1)) { jump = 1 }
        actions.say("fisch")
        Task {
            try? await Task.sleep(for: .seconds(1.15))
            isJumping = false
            LumiSounds.shared.play(.plopp, volume: 0.4)
        }
    }
}

/// Sprung im Bogen, der Fisch dreht sich mit.
struct JumpEffect: GeometryEffect {
    var progress: CGFloat
    let width: CGFloat
    let height: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let x = (progress - 0.5) * width
        let y = -4 * height * progress * (1 - progress)
        let transform = CGAffineTransform(translationX: size.width / 2 + x, y: size.height / 2 + y)
            .rotated(by: (progress - 0.5) * 1.7)
            .translatedBy(x: -size.width / 2, y: -size.height / 2)
        return ProjectionTransform(transform)
    }
}

// MARK: - Lauschen

/// Ein Geräusch erklingt, drei Bilder liegen bereit. Ein anderes Bild ist nicht falsch: Es zeigt, wie es selbst klingt.
struct ListeningGame: View {
    let actions: LumiGameActions

    enum Noise: String, CaseIterable, Identifiable {
        case bach, wind, frosch, specht, regen, kuckuck, grille

        var id: String { rawValue }
        var imageName: String { "Karte" + rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
        var moment: String { "geraeusch_" + rawValue }
        var sound: LumiSounds.Sound {
            switch self {
            case .bach: .waldBach
            case .wind: .waldWind
            case .frosch: .waldFrosch
            case .specht: .waldSpecht
            case .regen: .waldRegen
            case .kuckuck: .waldKuckuck
            case .grille: .waldGrille
            }
        }
        var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    }

    @State private var target = Noise.kuckuck
    @State private var cards: [Noise] = []
    @State private var solved = false
    @State private var isPlaying = false
    @State private var highlighted: Noise?
    @State private var rounds = 0
    @State private var flow: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            Button { replay() } label: {
                Image(systemName: "ear.fill")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(Color(hex: 0x6B3A17))
                    .frame(width: 84, height: 84)
                    .background(Circle().fill(RadialGradient(colors: [Color(hex: 0xFFF3CF), Color(hex: 0xEFB65A)], center: .topLeading, startRadius: 4, endRadius: 90)))
                    .shadow(color: LumiColor.lumiGold.opacity(isPlaying ? 0.95 : 0.3), radius: isPlaying ? 24 : 8)
                    .scaleEffect(isPlaying ? 1.08 : 1)
                    .animation(isPlaying ? .easeInOut(duration: 0.6).repeatForever(autoreverses: true) : .easeOut(duration: 0.3), value: isPlaying)
            }
            .buttonStyle(PressedPictureStyle())
            .accessibilityLabel("Noch mal hören")

            HStack(spacing: 10) {
                ForEach(cards) { noise in
                    Button { choose(noise) } label: {
                        Image(noise.imageName)
                            .resizable()
                            .aspectRatio(1, contentMode: .fit)
                            .frame(maxWidth: 128)
                            .scaleEffect(highlighted == noise ? 1.1 : 1)
                            .shadow(color: highlighted == noise ? LumiColor.lumiGold : .black.opacity(0.3), radius: highlighted == noise ? 18 : 7, y: 3)
                            .opacity(solved && noise != target ? 0.45 : 1)
                    }
                    .buttonStyle(PressedPictureStyle())
                    .accessibilityLabel(noise.title)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 40)
        }
        .frame(maxWidth: .infinity)
        .onAppear { nextRound(after: 0.2) }
        .onDisappear {
            flow?.cancel()
            LumiSounds.shared.stopAll()
        }
    }

    private func nextRound(after delay: Double) {
        flow?.cancel()
        flow = Task {
            guard await gamePause(delay) else { return }
            let others = Noise.allCases.filter { $0 != target }.shuffled()
            let next = others[0]
            withAnimation(.spring(duration: 0.5)) {
                solved = false
                highlighted = nil
                target = next
                cards = ([next] + others.dropFirst().prefix(2)).shuffled()
            }
            actions.say("geraeusch_start")
            actions.move(.zuhoeren)
            guard await gamePause(4.2) else { return }
            await listen(to: next)
        }
    }

    private func listen(to noise: Noise) async {
        LumiSounds.shared.stopAll()
        isPlaying = true
        LumiSounds.shared.play(noise.sound, volume: 1)
        _ = await gamePause(4.3)
        isPlaying = false
    }

    private func replay() {
        guard !solved else { return }
        flow?.cancel()
        flow = Task { await listen(to: target) }
    }

    private func choose(_ noise: Noise) {
        guard !solved else { return }
        flow?.cancel()
        LumiSounds.shared.stopAll()
        isPlaying = false
        withAnimation(.spring(duration: 0.4, bounce: 0.4)) { highlighted = noise }
        if noise == target {
            solved = true
            rounds += 1
            LumiSounds.shared.play(.glitzer, volume: 0.6)
            actions.react(.freudensprung)
            actions.say(noise.moment)
            if rounds == 3 { actions.found(.kiesel) }
            nextRound(after: rounds == 3 ? 9 : 6)
        } else {
            flow = Task {
                actions.say("geraeusch_anders")
                guard await gamePause(3.6) else { return }
                await listen(to: noise)
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.3)) { highlighted = nil }
                guard await gamePause(0.6) else { return }
                await listen(to: target)
            }
        }
    }
}

// MARK: - Glühwürmchen

/// Die Lichter folgen dem Finger. Nach einer Weile bilden sie von selbst ein Herz.
struct FireflyGame: View {
    let actions: LumiGameActions

    @State private var swarm = FireflySwarm(count: 26)
    @State private var finger: CGPoint?
    @State private var followed = 0.0
    @State private var lastTouch = Date.now
    @State private var isHeart = false

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                Color(hex: 0x0D1E22).opacity(0.52)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                finger = value.location
                                followed += min(Date.now.timeIntervalSince(lastTouch), 0.2)
                                lastTouch = .now
                                if followed > 7, !isHeart { formHeart() }
                            }
                            .onEnded { _ in
                                finger = nil
                            }
                    )
                    .accessibilityLabel("Dunkler Wald mit Glühwürmchen. Langsam mit dem Finger darüberfahren.")
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                    Canvas { context, canvasSize in
                        let time = timeline.date.timeIntervalSinceReferenceDate
                        swarm.advance(to: time, size: canvasSize, finger: finger, heart: isHeart)
                        var light = context
                        light.blendMode = .plusLighter
                        for fly in swarm.flies {
                            let glow = 0.55 + 0.45 * sin(time * fly.pace + fly.phase)
                            let radius = fly.size * CGFloat(7 + 3 * glow)
                            light.fill(
                                Path(ellipseIn: CGRect(x: fly.position.x - radius, y: fly.position.y - radius, width: radius * 2, height: radius * 2)),
                                with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.9, blue: 0.5).opacity(0.35 + 0.35 * glow), .clear]), center: fly.position, startRadius: 0, endRadius: radius)
                            )
                            let core = fly.size * 1.25
                            light.fill(Path(ellipseIn: CGRect(x: fly.position.x - core, y: fly.position.y - core, width: core * 2, height: core * 2)), with: .color(Color(red: 1, green: 0.97, blue: 0.78).opacity(0.7 + 0.3 * glow)))
                        }
                    }
                }
                .allowsHitTesting(false)
            }
            .frame(width: size.width, height: size.height)
        }
        .ignoresSafeArea()
        .transition(.opacity)
    }

    private func formHeart() {
        isHeart = true
        LumiSounds.shared.play(.glitzer, volume: 0.6)
        actions.say("gluehwurm_fertig")
        Task {
            try? await Task.sleep(for: .seconds(9))
            isHeart = false
            followed = 0
        }
    }
}

/// Sanfter Schwarm: Jedes Licht hat seinen eigenen Weg und lässt sich vom Finger anziehen.
final class FireflySwarm {
    struct Fly {
        var position: CGPoint
        var velocity: CGVector = .zero
        let phase: Double
        let pace: Double
        let size: CGFloat
    }

    private(set) var flies: [Fly]
    private var lastTime: TimeInterval?
    private var isPlaced = false

    init(count: Int) {
        flies = (0..<count).map { index in
            Fly(position: .zero, phase: Double(index) * 2.4, pace: 0.9 + Double(index % 5) * 0.22, size: 2.4 + CGFloat(index % 4) * 0.5)
        }
    }

    /// Punkt auf einem Herz, Anteile um die Mitte
    static func heart(_ share: Double) -> CGPoint {
        let t = share * 2 * .pi
        return CGPoint(x: 16 * pow(sin(t), 3) / 17, y: -(13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t)) / 17)
    }

    func advance(to time: TimeInterval, size: CGSize, finger: CGPoint?, heart: Bool) {
        guard size.width > 0 else { return }
        if !isPlaced {
            isPlaced = true
            for index in flies.indices {
                let share = Double(index) / Double(flies.count)
                flies[index].position = CGPoint(x: size.width * CGFloat(0.5 + 0.45 * sin(share * 37)), y: size.height * CGFloat(0.42 + 0.3 * cos(share * 53)))
            }
        }
        let step = CGFloat(min(max(time - (lastTime ?? time), 0), 0.05))
        lastTime = time
        for index in flies.indices {
            var fly = flies[index]
            let wander = CGPoint(
                x: size.width * CGFloat(0.5 + 0.42 * sin(time * 0.11 * fly.pace + fly.phase)),
                y: size.height * CGFloat(0.4 + 0.28 * cos(time * 0.13 * fly.pace + fly.phase * 1.7))
            )
            var goal = wander
            var pull: CGFloat = 0.8
            if heart {
                let point = Self.heart(Double(index) / Double(flies.count))
                goal = CGPoint(x: size.width / 2 + point.x * size.width * 0.3, y: size.height * 0.24 + point.y * size.width * 0.27)
                pull = 5
            } else if let finger {
                let angle = fly.phase + time * 0.9 * fly.pace
                goal = CGPoint(x: finger.x + CGFloat(cos(angle)) * (22 + 13 * fly.size), y: finger.y - 26 + CGFloat(sin(angle)) * (18 + 12 * fly.size))
                pull = 3.4
            }
            fly.velocity.dx += (goal.x - fly.position.x) * pull * step
            fly.velocity.dy += (goal.y - fly.position.y) * pull * step
            let drag = max(0, 1 - 2.6 * step)
            fly.velocity.dx *= drag
            fly.velocity.dy *= drag
            fly.position.x += fly.velocity.dx * step
            fly.position.y += fly.velocity.dy * step
            flies[index] = fly
        }
    }
}

// MARK: - Spuren

/// Pfotenabdrücke führen Schritt für Schritt zu einem Tier.
struct TracksGame: View {
    let actions: LumiGameActions

    struct Trail {
        let animal: String
        let moment: String
        /// Anteile der Bildschirmgröße; am letzten Punkt schaut das Tier hervor.
        let steps: [CGPoint]
        let hiding: CGPoint
    }

    static let trails: [Trail] = [
        Trail(animal: "Igel", moment: "spur_igel", steps: [CGPoint(x: 0.86, y: 0.88), CGPoint(x: 0.66, y: 0.9), CGPoint(x: 0.45, y: 0.87), CGPoint(x: 0.27, y: 0.81)], hiding: CGPoint(x: 0.19, y: 0.7)),
        Trail(animal: "Reh", moment: "spur_reh", steps: [CGPoint(x: 0.14, y: 0.88), CGPoint(x: 0.36, y: 0.89), CGPoint(x: 0.58, y: 0.86), CGPoint(x: 0.77, y: 0.79)], hiding: CGPoint(x: 0.85, y: 0.52)),
        Trail(animal: "Hase", moment: "spur_hase", steps: [CGPoint(x: 0.5, y: 0.9), CGPoint(x: 0.7, y: 0.87), CGPoint(x: 0.85, y: 0.79), CGPoint(x: 0.88, y: 0.68)], hiding: CGPoint(x: 0.86, y: 0.57)),
        Trail(animal: "Fuchs", moment: "spur_fuchs", steps: [CGPoint(x: 0.82, y: 0.9), CGPoint(x: 0.6, y: 0.88), CGPoint(x: 0.36, y: 0.88), CGPoint(x: 0.15, y: 0.8)], hiding: CGPoint(x: 0.15, y: 0.53))
    ]

    @State private var trailIndex = Int.random(in: 0..<4)
    @State private var visible = 1
    @State private var hasArrived = false
    @State private var glows = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let trail = Self.trails[trailIndex]
            ZStack {
                ForEach(trail.steps.indices, id: \.self) { index in
                    if index < visible {
                        let isNext = index == visible - 1 && !hasArrived
                        Button {
                            if isNext { follow(trail) }
                        } label: {
                            Image("PfoteHell")
                                .resizable()
                                .frame(width: 42, height: 46)
                                .rotationEffect(.degrees(angle(trail, index)))
                                .colorMultiply(isNext ? .white : Color(white: 0.75))
                                .background(Circle().fill(LumiColor.lumiGold.opacity(isNext ? (glows ? 0.6 : 0.25) : 0)).frame(width: 66, height: 66).blur(radius: 6))
                                .frame(width: 76, height: 76)
                                .contentShape(Circle())
                        }
                        .buttonStyle(PressedPictureStyle())
                        .position(x: size.width * trail.steps[index].x, y: size.height * trail.steps[index].y)
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                        .accessibilityLabel("Pfotenabdruck")
                    }
                }
                if hasArrived {
                    Image(trail.animal)
                        .resizable()
                        .scaledToFit()
                        .frame(width: min(size.width, 520) * 0.27)
                        .position(x: size.width * trail.hiding.x, y: size.height * trail.hiding.y)
                        .transition(.offset(y: 50).combined(with: .scale(scale: 0.5)).combined(with: .opacity))
                        .accessibilityLabel(trail.animal)
                }
            }
        }
        .ignoresSafeArea()
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { glows = true }
        }
    }

    private func angle(_ trail: Trail, _ index: Int) -> Double {
        let from = trail.steps[index], to = index + 1 < trail.steps.count ? trail.steps[index + 1] : trail.hiding
        return atan2(to.x - from.x, (from.y - to.y) * 2.1) * 180 / .pi
    }

    private func follow(_ trail: Trail) {
        LumiSounds.shared.play(.rascheln, volume: 0.55)
        if visible < trail.steps.count {
            withAnimation(.spring(duration: 0.5, bounce: 0.35)) { visible += 1 }
            return
        }
        withAnimation(.spring(duration: 0.8, bounce: 0.35)) { hasArrived = true }
        actions.react(.staunen)
        actions.say(trail.moment)
        Task {
            try? await Task.sleep(for: .seconds(9))
            withAnimation(.easeInOut(duration: 0.8)) {
                hasArrived = false
                visible = 1
                trailIndex = (trailIndex + 1) % Self.trails.count
            }
        }
    }
}
