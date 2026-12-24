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

extension LumiScript {
    /// Was Lumi zu einem Ereignis in einer Welt sagt
    func sentences(for event: LumiWorldEvent) -> [String] {
        func one(_ line: Line) -> [String] { [variants(line).randomElement()].compactMap { $0 } }
        return switch event {
        case .cloudCollected(let count): one(count >= 3 ? .allClouds : .cloud)
        case .leafLifted(let frog): one(frog ? .leafFrog : .leafDrop)
        case .telescope(let animal): [telescope(animal)]
        case .fairyTale(let things): fairyTale(with: things)
        }
    }
}

// MARK: - Märchendorf

/// Drei Dinge fürs Märchen als große Bildkacheln.
struct FairyTalePicker: View {
    let onEvent: (LumiWorldEvent) -> Void

    static let things: [(image: String, name: String)] = [
        ("MaerchenSchluessel", "einen Schlüssel"), ("MaerchenSchirm", "einen Regenschirm"), ("MaerchenFrosch", "einen Frosch"),
        ("MaerchenKrone", "eine Krone"), ("MaerchenMond", "den Mond"), ("MaerchenDrache", "einen kleinen Drachen"),
        ("MaerchenApfel", "einen Apfel"), ("MaerchenBoot", "ein Boot"), ("MaerchenStern", "einen Stern")
    ]

    @State private var chosen: [Int] = []
    @State private var isTelling = false

    var body: some View {
        VStack {
            Spacer()
            if isTelling {
                HStack(spacing: 10) {
                    ForEach(chosen, id: \.self) { index in
                        Image(Self.things[index].image)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 52, height: 52)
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
                                Image(Self.things[index].image)
                                    .resizable()
                                    .scaledToFit()
                                    .padding(6)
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
            }
        }
        .task {
            // Gleich einmal hindurchschauen
            try? await Task.sleep(for: .milliseconds(600))
            if animal == nil, !Task.isCancelled { look() }
        }
    }

    private func look() {
        let next = Self.animals.indices.filter { $0 != animal }.randomElement() ?? 0
        LumiSounds.shared.play(.wusch, volume: 0.4)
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
