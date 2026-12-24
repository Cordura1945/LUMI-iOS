import SwiftUI

// MARK: - Entdeckungen im Dorf

/// In jedem Haus wohnt jemand, und die Straßenlaterne lässt sich an- und ausknipsen.
struct VillageWorldLife: View {
    let actions: LumiGameActions

    struct House {
        /// Tippfläche und Fenster in Bildpunkten der Kulisse
        let area: CGRect
        let window: CGPoint
        let label: String
    }

    static let houses = [
        House(area: CGRect(x: 0, y: 1040, width: 300, height: 270), window: CGPoint(x: 160, y: 1080), label: "Rotes Haus"),
        House(area: CGRect(x: 352, y: 860, width: 440, height: 240), window: CGPoint(x: 560, y: 930), label: "Kleine Häuser"),
        House(area: CGRect(x: 850, y: 1000, width: 320, height: 280), window: CGPoint(x: 1000, y: 1040), label: "Bücherhaus")
    ]
    static let residents: [(image: String, moment: String)] = [
        ("FensterKatze", "dorf_katze"), ("FensterBaecker", "dorf_baecker"), ("FensterOma", "dorf_oma"), ("FensterKind", "dorf_kind"), ("FensterSchlaf", "dorf_schlaf")
    ]

    @State private var open: (house: Int, resident: Int)?
    @State private var next = Int.random(in: 0..<5)
    @State private var isEvening = false
    @State private var closing: Task<Void, Never>?

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let unit = TreeHouseWindow.screenScale(in: size)
            let lamp = TreeHouseWindow.screenPoint(CGPoint(x: 432, y: 1212), in: size)
            ZStack(alignment: .topLeading) {
                // Laterne an: Es wird Abend, und um sie herum ist es warm.
                if isEvening {
                    Color(hex: 0x1D2646).opacity(0.42)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                    RadialGradient(colors: [Color(hex: 0xFFD98A).opacity(0.75), .clear], center: .center, startRadius: 2, endRadius: 330 * unit)
                        .frame(width: 660 * unit, height: 660 * unit)
                        .blendMode(.screen)
                        .position(lamp)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
                ForEach(Self.houses.indices, id: \.self) { index in
                    StageTouch(rect: Self.houses[index].area, screen: size, label: "\(Self.houses[index].label): Wer wohnt hier?") { knock(index) }
                }
                StageTouch(rect: CGRect(x: 342, y: 1120, width: 180, height: 330), screen: size, label: isEvening ? "Laterne ausknipsen" : "Laterne anknipsen") {
                    LumiSounds.shared.play(.klopf, volume: 0.4)
                    withAnimation(.easeInOut(duration: 1.1)) { isEvening.toggle() }
                    if isEvening { actions.say("dorf_laterne") }
                }
                if let open {
                    let house = Self.houses[open.house]
                    let point = TreeHouseWindow.screenPoint(house.window, in: size)
                    Image(Self.residents[open.resident].image)
                        .resizable()
                        .frame(width: 170 * unit * 1.75, height: 170 * unit * 1.75)
                        .shadow(color: Color(hex: 0xFFD98A).opacity(0.8), radius: 16)
                        .position(point)
                        .transition(.scale(scale: 0.2, anchor: UnitPoint(x: point.x / max(size.width, 1), y: point.y / max(size.height, 1))).combined(with: .opacity))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
    }

    private func knock(_ house: Int) {
        guard open?.house != house else { return }
        closing?.cancel()
        let resident = next % Self.residents.count
        next += 1
        LumiSounds.shared.play(.klopf, volume: 0.8)
        withAnimation(.spring(duration: 0.55, bounce: 0.35).delay(0.25)) { open = (house, resident) }
        actions.react(.staunen)
        actions.say(Self.residents[resident].moment)
        closing = Task {
            guard await gamePause(6) else { return }
            withAnimation(.easeInOut(duration: 0.4)) { open = nil }
        }
    }
}

// MARK: - Paare

/// Sechs oder acht Karten, immer zwei gehören zusammen. Es wird nichts gezählt.
struct PairsGame: View {
    let actions: LumiGameActions

    struct Card: Identifiable, Equatable {
        let id: Int
        let picture: Int
        var isOpen = false
        var isFound = false
    }

    @State private var cards: [Card] = []
    @State private var pairs = 3
    @State private var isBusy = false
    @State private var flow: Task<Void, Never>?

    var body: some View {
        GeometryReader { geometry in
            let columns = pairs == 3 ? 3 : 4
            let side = min((min(geometry.size.width, 480) - 32 - CGFloat(columns - 1) * 10) / CGFloat(columns), 112)
            VStack {
                Spacer()
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(side), spacing: 10), count: columns), spacing: 10) {
                    ForEach(cards) { card in
                        Button { turn(card) } label: { face(card, side: side) }
                            .buttonStyle(PressedPictureStyle())
                            .accessibilityLabel(card.isOpen || card.isFound ? FairyTalePicker.things[card.picture].name : "Verdeckte Karte")
                    }
                }
                .padding(.bottom, 34)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .onAppear { if cards.isEmpty { deal() } }
        .onDisappear { flow?.cancel() }
    }

    private func face(_ card: Card, side: CGFloat) -> some View {
        let isUp = card.isOpen || card.isFound
        return ZStack {
            Image("Kartenruecken")
                .resizable()
                .opacity(isUp ? 0 : 1)
            ZStack {
                Image("Kartenseite").resizable()
                Image(FairyTalePicker.things[card.picture].image)
                    .resizable()
                    .scaledToFit()
                    .padding(side * 0.16)
            }
            .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
            .opacity(isUp ? 1 : 0)
        }
        .frame(width: side, height: side)
        .rotation3DEffect(.degrees(isUp ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        .shadow(color: card.isFound ? LumiColor.lumiGold.opacity(0.9) : .black.opacity(0.3), radius: card.isFound ? 12 : 6, y: 3)
        .contentShape(Rectangle())
    }

    private func deal() {
        let pictures = Array(FairyTalePicker.things.indices.shuffled().prefix(pairs))
        let mixed = (pictures + pictures).shuffled()
        withAnimation(.spring(duration: 0.5)) {
            cards = mixed.enumerated().map { Card(id: $0.offset, picture: $0.element) }
        }
        isBusy = false
    }

    private func turn(_ card: Card) {
        guard !isBusy, let index = cards.firstIndex(where: { $0.id == card.id }), !cards[index].isOpen, !cards[index].isFound else { return }
        LumiSounds.shared.play(.papier, volume: 0.25)
        withAnimation(.easeInOut(duration: 0.4)) { cards[index].isOpen = true }
        let open = cards.indices.filter { cards[$0].isOpen && !cards[$0].isFound }
        guard open.count == 2 else { return }
        isBusy = true
        flow = Task {
            if cards[open[0]].picture == cards[open[1]].picture {
                guard await gamePause(0.5) else { return }
                LumiSounds.shared.play(LumiSounds.Sound.scale[min(cards.filter(\.isFound).count + 1, 7)])
                withAnimation(.spring(duration: 0.4)) { open.forEach { cards[$0].isFound = true } }
                if cards.allSatisfy(\.isFound) {
                    await finish()
                } else {
                    actions.say("paare_paar")
                    isBusy = false
                }
            } else {
                // Lange genug offen lassen, damit sich kleine Kinder die Bilder merken können
                guard await gamePause(1.9) else { return }
                withAnimation(.easeInOut(duration: 0.4)) { open.forEach { cards[$0].isOpen = false } }
                isBusy = false
            }
        }
    }

    private func finish() async {
        LumiSounds.shared.play(.glitzer)
        actions.react(.freudensprung)
        actions.say("paare_fertig")
        actions.found(.schluessel)
        guard await gamePause(9) else { return }
        pairs = pairs == 3 ? 4 : 3
        withAnimation(.easeInOut(duration: 0.4)) { cards = [] }
        guard await gamePause(0.6) else { return }
        deal()
    }
}
