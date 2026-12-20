import SwiftUI

/// Was das Kind in den Spielwelten selbst antippen kann. Jede Aktion geht als Hinweis an Lumi (KI und Figur).
enum LumiWorldEvent: Equatable {
    /// Wolkenland: eine Wolke gesammelt (1…3)
    case cloudCollected(Int)
    /// Flüsterwald: unter dem Blatt war ein Frosch oder nur ein Tropfen
    case leafLifted(frog: Bool)
    /// Märchendorf: drei Dinge für ein Märchen
    case fairyTale([String])
    /// Geheimes Baumhaus: im Fernrohr ist eine Wolke wie ein Tier
    case telescope(animal: String)

    /// Hinweis an die Gesprächs-KI
    var note: String {
        switch self {
        case .cloudCollected(let count) where count >= 3:
            "Das Kind hat alle drei Wolken gesammelt! Freu dich riesig darüber (lumi_verhalten freudensprung) und lobe es kurz."
        case .cloudCollected(let count):
            "Das Kind hat eine Wolke gesammelt, jetzt sind es \(count) von 3. Feuere es in einem kurzen Satz an."
        case .leafLifted(let frog):
            frog
                ? "Das Kind hat das Blatt angehoben: Darunter saß ein kleiner Frosch! Staune kurz und mach leise \"Quak\"."
                : "Das Kind hat das Blatt angehoben: Darunter war nur ein Wassertropfen. Sag fröhlich, dass es diesmal nur ein Tropfen war."
        case .fairyTale(let things):
            "Das Kind hat für das Märchen ausgesucht: \(things.joined(separator: ", ")). Erfinde jetzt daraus eine kurze, fröhliche Geschichte (etwa eine Minute) und erzähle sie ruhig."
        case .telescope(let animal):
            "Ihr schaut gerade durchs Fernrohr. Eine Wolke sieht aus wie \(animal). Frag das Kind, was es in der Wolke erkennt, und freu dich über jede Idee."
        }
    }
}

// MARK: - Wolkenland

/// „Sammle drei Wolken“: kleine Wolken schweben am Himmel, antippen sammelt sie.
struct CloudCollector: View {
    let onEvent: (LumiWorldEvent) -> Void

    @State private var collected: Set<Int> = []
    @State private var round = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let spots: [CGPoint] = [CGPoint(x: 0.2, y: 0.2), CGPoint(x: 0.78, y: 0.27), CGPoint(x: 0.42, y: 0.12)]

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topTrailing) {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
                    let time = timeline.date.timeIntervalSinceReferenceDate
                    ForEach(0..<3, id: \.self) { index in
                        if !collected.contains(index) {
                            let spot = Self.spots[index]
                            Button {
                                collect(index)
                            } label: {
                                Image(systemName: "cloud.fill")
                                    .font(.system(size: 54))
                                    .foregroundStyle(.white)
                                    .shadow(color: .white.opacity(0.7), radius: 10)
                                    .frame(width: 84, height: 72)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .position(
                                x: geometry.size.width * spot.x + CGFloat(sin(time * 0.5 + Double(index) * 2)) * 18,
                                y: geometry.size.height * spot.y + CGFloat(cos(time * 0.7 + Double(index))) * 8
                            )
                            .accessibilityLabel("Wolke \(index + 1) sammeln")
                            .transition(.scale.combined(with: .opacity))
                        }
                    }
                }
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { index in
                        Image(systemName: index < collected.count ? "cloud.fill" : "cloud")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(index < collected.count ? LumiColor.lumiGold : .white.opacity(0.7))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.top, geometry.safeAreaInsets.top + 18)
                .padding(.trailing, 92)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(collected.count) von 3 Wolken gesammelt")
            }
        }
        .id(round)
    }

    private func collect(_ index: Int) {
        withAnimation(.spring(duration: 0.4)) {
            _ = collected.insert(index)
        }
        onEvent(.cloudCollected(collected.count))
        guard collected.count == 3 else { return }
        Task {
            try? await Task.sleep(for: .seconds(9))
            withAnimation {
                collected = []
                round += 1
            }
        }
    }
}

// MARK: - Flüsterwald

/// Ein Blatt am Boden: darunter sitzt manchmal ein Frosch, manchmal liegt nur ein Tropfen.
struct LeafSurprise: View {
    let groundFraction: CGFloat
    let onEvent: (LumiWorldEvent) -> Void

    @State private var lifted = false
    @State private var frog = false

    var body: some View {
        GeometryReader { geometry in
            let ground = TreeHouse.groundY(in: geometry.size, fraction: groundFraction)
            let spot = CGPoint(x: geometry.size.width * 0.2, y: ground + 42)
            ZStack {
                Text(frog ? "🐸" : "💧")
                    .font(.system(size: 40))
                    .opacity(lifted ? 1 : 0)
                    .scaleEffect(lifted ? 1 : 0.4)
                    .position(spot)
                    .accessibilityHidden(true)
                Button(action: lift) {
                    Image(systemName: "leaf.fill")
                        .font(.system(size: 58))
                        .foregroundStyle(Color(red: 0.42, green: 0.62, blue: 0.34))
                        .rotationEffect(.degrees(lifted ? -50 : -12))
                        .offset(x: lifted ? -30 : 0, y: lifted ? -46 : 0)
                        .shadow(color: .black.opacity(0.3), radius: 6, y: 4)
                        .frame(width: 96, height: 96)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .position(spot)
                .accessibilityLabel(lifted ? (frog ? "Ein Frosch!" : "Nur ein Tropfen") : "Blatt anheben")
            }
        }
        .ignoresSafeArea()
    }

    private func lift() {
        guard !lifted else { return }
        frog = Bool.random()
        withAnimation(.spring(duration: 0.5)) { lifted = true }
        onEvent(.leafLifted(frog: frog))
        Task {
            try? await Task.sleep(for: .seconds(5))
            withAnimation(.easeInOut(duration: 0.6)) { lifted = false }
        }
    }
}

// MARK: - Märchendorf

/// Drei Dinge fürs Märchen als große Bildkacheln.
struct FairyTalePicker: View {
    let onEvent: (LumiWorldEvent) -> Void

    static let things: [(emoji: String, name: String)] = [
        ("🔑", "einen Schlüssel"), ("☂️", "einen Regenschirm"), ("🐸", "einen Frosch"),
        ("👑", "eine Krone"), ("🌙", "den Mond"), ("🐉", "einen kleinen Drachen"),
        ("🍎", "einen Apfel"), ("⛵️", "ein Boot"), ("⭐️", "einen Stern"),
    ]

    @State private var chosen: [Int] = []
    @State private var isTelling = false

    var body: some View {
        VStack {
            Spacer()
            if isTelling {
                HStack(spacing: 10) {
                    ForEach(chosen, id: \.self) { index in
                        Text(Self.things[index].emoji).font(.system(size: 34))
                    }
                    GlowingGlassButton(title: "Neues Märchen", systemImage: "sparkles", size: .secondary) {
                        withAnimation { chosen = []; isTelling = false }
                    }
                    .frame(maxWidth: 220)
                }
                .padding(.bottom, 30)
            } else {
                // Flach unten am Rand (5 + 4 Kacheln), damit Lumi darüber sichtbar bleibt
                VStack(spacing: 8) {
                    Text("Such dir drei Dinge aus")
                        .font(LumiFont.fraunces(19, relativeTo: .title3))
                        .foregroundStyle(LumiColor.lumiGold)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 56, maximum: 64), spacing: 6), count: 5), spacing: 6) {
                        ForEach(Self.things.indices, id: \.self) { index in
                            Button {
                                choose(index)
                            } label: {
                                Text(Self.things[index].emoji)
                                    .font(.system(size: 34))
                                    .frame(maxWidth: .infinity, minHeight: 60)
                                    .aspectRatio(1, contentMode: .fit)
                                    .contentShape(Rectangle())
                                    .background(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .fill(chosen.contains(index) ? LumiColor.lumiGold.opacity(0.45) : Color.white.opacity(0.18))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .stroke(chosen.contains(index) ? LumiColor.lumiGold : .white.opacity(0.4), lineWidth: 2)
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Self.things[index].name)
                            .accessibilityAddTraits(chosen.contains(index) ? .isSelected : [])
                        }
                    }
                }
                .padding(12)
                .frame(maxWidth: 380)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.bottom, 8)
            }
        }
        .padding(.horizontal, 12)
    }

    private func choose(_ index: Int) {
        if let position = chosen.firstIndex(of: index) {
            chosen.remove(at: position)
            return
        }
        guard chosen.count < 3 else { return }
        chosen.append(index)
        guard chosen.count == 3 else { return }
        withAnimation(.easeInOut(duration: 0.4)) { isTelling = true }
        onEvent(.fairyTale(chosen.map { Self.things[$0].name }))
    }
}

// MARK: - Geheimes Baumhaus

/// Das Fernrohr auf der Plattform: antippen zeigt eine Wolke, die wie ein Tier aussieht.
struct TelescopeView: View {
    let onEvent: (LumiWorldEvent) -> Void
    let onFlyToClouds: () -> Void

    static let animals: [(symbol: String, name: String)] = [
        ("hare.fill", "ein Hase"), ("tortoise.fill", "eine Schildkröte"), ("bird.fill", "ein Vogel"),
        ("fish.fill", "ein Fisch"), ("cat.fill", "eine Katze"), ("dog.fill", "ein Hund"),
    ]

    @State private var animal: Int?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Das Fernrohr steht rechts auf der Plattform
                Button(action: look) {
                    Circle()
                        .fill(Color.white.opacity(0.001))
                        .frame(width: 110, height: 110)
                        .overlay(
                            Image(systemName: "binoculars.fill")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundStyle(LumiColor.lumiGold)
                                .padding(10)
                                .background(.ultraThinMaterial, in: Circle())
                                .offset(x: 30, y: -40)
                        )
                }
                .buttonStyle(.plain)
                .position(TreeHouseWindow.screenPoint(CGPoint(x: 819, y: 1480), in: geometry.size))
                .accessibilityLabel("Durchs Fernrohr schauen")

                if let animal {
                    ZStack {
                        Circle().fill(LinearGradient(colors: [Color(red: 0.55, green: 0.74, blue: 0.9), Color(red: 0.78, green: 0.88, blue: 0.95)], startPoint: .top, endPoint: .bottom))
                        Image(systemName: Self.animals[animal].symbol)
                            .font(.system(size: 110))
                            .foregroundStyle(.white)
                            .blur(radius: 5)
                            .shadow(color: .white, radius: 14)
                        Circle().stroke(Color(red: 0.25, green: 0.18, blue: 0.12), lineWidth: 14)
                    }
                    .frame(width: 240, height: 240)
                    .position(x: geometry.size.width / 2, y: geometry.size.height * 0.24)
                    .transition(.scale.combined(with: .opacity))
                    .onTapGesture { withAnimation { self.animal = nil } }
                    .accessibilityLabel("Im Fernrohr: eine Wolke wie \(Self.animals[animal].name)")
                }

                VStack {
                    Spacer()
                    GlowingGlassButton(
                        title: "Ins Wolkenland fliegen",
                        systemImage: "cloud.sun.fill",
                        size: .secondary,
                        accessibilityHint: "Lumi fliegt mit dir ins Wolkenland.",
                        action: onFlyToClouds
                    )
                    .frame(maxWidth: 320)
                    .padding(.bottom, 36)
                }
            }
        }
    }

    private func look() {
        let next = Int.random(in: 0..<Self.animals.count)
        withAnimation(.spring(duration: 0.5)) { animal = next }
        onEvent(.telescope(animal: Self.animals[next].name))
        Task {
            try? await Task.sleep(for: .seconds(9))
            withAnimation(.easeInOut(duration: 0.5)) {
                if animal == next { animal = nil }
            }
        }
    }
}
