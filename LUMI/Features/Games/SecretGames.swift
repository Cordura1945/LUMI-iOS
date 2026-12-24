import SwiftUI

// MARK: - Entdeckungen im geheimen Baumhaus

/// Die alte Truhe bringt jedes Mal etwas anderes, und am Himmel fliegt eine Sternschnuppe, wenn man hineintippt.
struct SecretWorldLife: View {
    let actions: LumiGameActions

    enum Treasure: String, CaseIterable {
        case karte, wolle, blasen, kerze

        var moment: String { "truhe_" + rawValue }
        var imageName: String? {
            switch self {
            case .karte: "Schatzkarte"
            case .wolle: "Wollknaeuel"
            case .blasen: nil
            case .kerze: "Sternenglas"
            }
        }
    }

    struct Bubble: Identifiable {
        let id: Int
        let x: CGFloat
        let size: CGFloat
        let delay: Double
    }

    @State private var treasure: Treasure?
    @State private var next = Int.random(in: 0..<4)
    @State private var bubbles: [Bubble] = []
    @State private var bubbleStart = Date.now
    @State private var star: (from: CGPoint, id: Int)?
    @State private var starProgress: CGFloat = 0
    @State private var starCount = 0

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .topLeading) {
                // Himmel zwischen den Stämmen
                Color.white.opacity(0.001)
                    .frame(width: size.width * 0.62, height: size.height * 0.34)
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        shoot(from: CGPoint(x: location.x + size.width * 0.19, y: location.y + size.height * 0.09))
                    }
                    .position(x: size.width * 0.5, y: size.height * 0.26)
                    .accessibilityLabel("Himmel")
                    .accessibilityAddTraits(.isButton)
                if let star {
                    ShootingStar(progress: starProgress)
                        .stroke(LinearGradient(colors: [.clear, Color(hex: 0xFFF3CF)], startPoint: .topTrailing, endPoint: .bottomLeading), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .frame(width: 170, height: 92)
                        .shadow(color: Color(hex: 0xFFE9A8), radius: 7)
                        .position(x: star.from.x, y: star.from.y)
                        .allowsHitTesting(false)
                        .id(star.id)
                }

                StageSprite(name: treasure == nil ? "TruheZu" : "TruheOffen", x: 18, y: 1386, scale: 0.95, screen: size)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                if let image = treasure?.imageName {
                    let pixel = StageSprite.size(of: image)
                    StageSprite(name: image, x: 142 - pixel.width * 0.6, y: 1404 - pixel.height * 1.2, scale: 1.2, screen: size)
                        .transition(.offset(y: 60).combined(with: .scale(scale: 0.4, anchor: UnitPoint(x: 0.12, y: 0.55))).combined(with: .opacity))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                StageTouch(rect: CGRect(x: 10, y: 1370, width: 270, height: 240), screen: size, label: "Alte Truhe öffnen", action: openChest)

                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: bubbles.isEmpty)) { timeline in
                    let time = timeline.date.timeIntervalSince(bubbleStart)
                    ZStack(alignment: .topLeading) {
                        ForEach(bubbles) { bubble in
                            let age = max(0, time - bubble.delay)
                            if age > 0, age < 11 {
                                Button { pop(bubble) } label: {
                                    Image("Seifenblase")
                                        .resizable()
                                        .frame(width: bubble.size, height: bubble.size)
                                        .frame(minWidth: 62, minHeight: 62)
                                        .contentShape(Circle())
                                }
                                .buttonStyle(.plain)
                                .position(
                                    x: size.width * 0.13 + (bubble.x * size.width - size.width * 0.13) * CGFloat(min(1, age / 4)) + CGFloat(sin(age * 1.3 + bubble.delay * 5)) * 12,
                                    y: size.height * 0.56 - CGFloat(age) * size.height * 0.05
                                )
                                .opacity(min(1, age * 2) * min(1, (11 - age) / 1.5))
                                .accessibilityLabel("Seifenblase")
                            }
                        }
                    }
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
    }

    private func openChest() {
        guard treasure == nil else { return }
        let found = Treasure.allCases[next % Treasure.allCases.count]
        next += 1
        LumiSounds.shared.play(.knarren, volume: 0.7)
        withAnimation(.spring(duration: 0.7, bounce: 0.3).delay(0.2)) { treasure = found }
        actions.react(.staunen)
        actions.say(found.moment)
        switch found {
        case .blasen:
            bubbleStart = .now
            bubbles = (0..<9).map { Bubble(id: $0, x: CGFloat.random(in: 0.14...0.88), size: CGFloat.random(in: 48...84), delay: 0.5 + Double($0) * 0.45) }
        case .kerze:
            LumiSounds.shared.play(.glitzer, volume: 0.5)
            actions.found(.sternenglas)
        case .karte: LumiSounds.shared.play(.papier, volume: 0.4)
        case .wolle: break
        }
        Task {
            try? await Task.sleep(for: .seconds(found == .blasen ? 14 : 8))
            withAnimation(.easeInOut(duration: 0.6)) { treasure = nil }
            bubbles = []
        }
    }

    private func pop(_ bubble: Bubble) {
        LumiSounds.shared.play(.plopp, volume: 0.7)
        withAnimation(.easeOut(duration: 0.12)) { bubbles.removeAll { $0.id == bubble.id } }
    }

    private func shoot(from point: CGPoint) {
        guard star == nil else { return }
        starCount += 1
        star = (point, starCount)
        starProgress = 0
        LumiSounds.shared.play(.glitzer, volume: 0.45)
        withAnimation(.easeOut(duration: 1.2)) { starProgress = 1 }
        if starCount % 3 == 1 { actions.say("sternschnuppe") }
        Task {
            try? await Task.sleep(for: .seconds(1.4))
            star = nil
        }
    }
}

/// Leuchtspur von rechts oben nach links unten
struct ShootingStar: Shape {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let head = min(progress * 1.3, 1), tail = max(0, progress * 1.3 - 0.35)
        var path = Path()
        path.move(to: CGPoint(x: rect.maxX - rect.width * tail, y: rect.minY + rect.height * tail))
        path.addLine(to: CGPoint(x: rect.maxX - rect.width * head, y: rect.minY + rect.height * head))
        return path
    }
}

// MARK: - Sternbilder

/// Sterne antippen, in beliebiger Reihenfolge. Nachbarn verbinden sich von selbst, und am Ende leuchtet ein Bild.
struct ConstellationGame: View {
    let actions: LumiGameActions

    struct Figure {
        let moment: String
        /// Ecken des Bildes, Anteile einer quadratischen Fläche, in Zeichenrichtung
        let stars: [CGPoint]
    }

    static let figures: [Figure] = [
        Figure(moment: "sterne_haus", stars: [CGPoint(x: 0.2, y: 0.9), CGPoint(x: 0.2, y: 0.45), CGPoint(x: 0.5, y: 0.12), CGPoint(x: 0.8, y: 0.45), CGPoint(x: 0.8, y: 0.9)]),
        Figure(moment: "sterne_krone", stars: [CGPoint(x: 0.14, y: 0.85), CGPoint(x: 0.08, y: 0.3), CGPoint(x: 0.33, y: 0.55), CGPoint(x: 0.5, y: 0.12), CGPoint(x: 0.67, y: 0.55), CGPoint(x: 0.92, y: 0.3), CGPoint(x: 0.86, y: 0.85)]),
        Figure(moment: "sterne_boot", stars: [CGPoint(x: 0.08, y: 0.62), CGPoint(x: 0.26, y: 0.9), CGPoint(x: 0.74, y: 0.9), CGPoint(x: 0.92, y: 0.62), CGPoint(x: 0.5, y: 0.62), CGPoint(x: 0.5, y: 0.1)]),
        Figure(moment: "sterne_herz", stars: [CGPoint(x: 0.5, y: 0.92), CGPoint(x: 0.12, y: 0.52), CGPoint(x: 0.24, y: 0.14), CGPoint(x: 0.5, y: 0.32), CGPoint(x: 0.76, y: 0.14), CGPoint(x: 0.88, y: 0.52)]),
        Figure(moment: "sterne_fisch", stars: [CGPoint(x: 0.94, y: 0.5), CGPoint(x: 0.62, y: 0.22), CGPoint(x: 0.3, y: 0.5), CGPoint(x: 0.06, y: 0.22), CGPoint(x: 0.06, y: 0.78), CGPoint(x: 0.62, y: 0.78)])
    ]

    @State private var figure = Int.random(in: 0..<5)
    @State private var lit: Set<Int> = []
    @State private var isComplete = false
    @State private var twinkles = false
    @State private var flow: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let side = min(size.width * 0.86, size.height * 0.44, 420)
            let stars = Self.figures[figure].stars.map { CGPoint(x: $0.x * side, y: $0.y * side) }
            ZStack {
                LinearGradient(colors: [Color(hex: 0x0E1734).opacity(0.94), Color(hex: 0x1B2747).opacity(0.82), Color(hex: 0x1B2747).opacity(0.3)], startPoint: .top, endPoint: .bottom)
                    .allowsHitTesting(false)
                ZStack {
                    Path { path in
                        path.addLines(stars)
                        path.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [Color(hex: 0xFFE9A8).opacity(0.5), Color(hex: 0xF0B860).opacity(0.28)], startPoint: .top, endPoint: .bottom))
                    .opacity(isComplete ? 1 : 0)
                    ForEach(stars.indices, id: \.self) { index in
                        let other = (index + 1) % stars.count
                        Path { path in
                            path.move(to: stars[index])
                            path.addLine(to: stars[other])
                        }
                        .trim(from: 0, to: lit.contains(index) && lit.contains(other) ? 1 : 0)
                        .stroke(Color(hex: 0xFFE9A8).opacity(0.9), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    }
                    ForEach(stars.indices, id: \.self) { index in
                        let isLit = lit.contains(index)
                        Button { light(index, of: stars.count) } label: {
                            Image("Sternchen")
                                .resizable()
                                .frame(width: isLit ? 62 : 46, height: isLit ? 62 : 46)
                                .saturation(isLit ? 1 : 0.15)
                                .opacity(isLit ? 1 : (twinkles ? 0.95 : 0.6))
                                .shadow(color: Color(hex: 0xFFE9A8).opacity(isLit ? 0.9 : 0), radius: 14)
                                .frame(width: 70, height: 70)
                                .contentShape(Circle())
                        }
                        .buttonStyle(PressedPictureStyle())
                        .position(stars[index])
                        .accessibilityLabel(isLit ? "Leuchtender Stern" : "Stern \(index + 1)")
                    }
                }
                .frame(width: side, height: side)
                .position(x: size.width / 2, y: size.height * 0.33)
            }
        }
        .ignoresSafeArea()
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) { twinkles = true }
        }
        .onDisappear { flow?.cancel() }
    }

    private func light(_ index: Int, of count: Int) {
        guard !lit.contains(index), !isComplete else { return }
        LumiSounds.shared.play(LumiSounds.Sound.scale[min(lit.count, 7)])
        withAnimation(.easeInOut(duration: 0.7)) { _ = lit.insert(index) }
        guard lit.count == count else { return }
        flow = Task {
            guard await gamePause(0.8) else { return }
            withAnimation(.easeInOut(duration: 1.2)) { isComplete = true }
            LumiSounds.shared.play(.glitzer)
            actions.react(.staunen)
            actions.say(Self.figures[figure].moment)
            guard await gamePause(8) else { return }
            withAnimation(.easeInOut(duration: 0.9)) {
                isComplete = false
                lit = []
            }
            guard await gamePause(1) else { return }
            withAnimation(.easeInOut(duration: 0.6)) { figure = (figure + 1) % Self.figures.count }
        }
    }
}
