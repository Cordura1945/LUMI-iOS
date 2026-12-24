import Observation
import SwiftUI
import UIKit

/// Ein gemaltes Requisit an einer festen Stelle der Kulisse (Koordinaten in Bildpunkten der Kulisse, 1170 × 2535).
struct StageSprite: View {
    let name: String
    /// Linke obere Ecke
    let x: CGFloat
    let y: CGFloat
    var scale: CGFloat = 1
    /// 1 = Mondlicht: Das Requisit wird so blau wie das Zimmer.
    var night: Double = 0
    let screen: CGSize

    static func size(of name: String) -> CGSize {
        guard let image = UIImage(named: name) else { return .zero }
        return CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
    }

    var body: some View {
        let pixel = Self.size(of: name)
        let unit = TreeHouseWindow.screenScale(in: screen)
        let origin = TreeHouseWindow.screenPoint(CGPoint(x: x, y: y), in: screen)
        let width = pixel.width * scale * unit, height = pixel.height * scale * unit
        Image(name)
            .resizable()
            .frame(width: width, height: height)
            .colorMultiply(Color(red: 1 - 0.5 * night, green: 1 - 0.42 * night, blue: 1 - 0.2 * night))
            .position(x: origin.x + width / 2, y: origin.y + height / 2)
    }
}

/// Unsichtbare Tippfläche über einem Gegenstand der Kulisse (mindestens 60 pt groß).
struct StageTouch: View {
    let rect: CGRect
    let screen: CGSize
    let label: String
    let action: () -> Void

    var body: some View {
        let unit = TreeHouseWindow.screenScale(in: screen)
        let center = TreeHouseWindow.screenPoint(CGPoint(x: rect.midX, y: rect.midY), in: screen)
        Button(action: action) {
            Color.white.opacity(0.001)
                .frame(width: max(rect.width * unit, LumiMetrics.minTouchTarget), height: max(rect.height * unit, LumiMetrics.minTouchTarget))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .position(center)
        .accessibilityLabel(label)
    }
}

/// Was im Baumhaus gerade offen, versteckt oder in Bewegung ist.
@MainActor
@Observable
final class LumiRoomModel {
    enum Present: String, CaseIterable, Identifiable {
        case rot = "Rot", blau = "Blau", gruen = "Gruen"

        var id: String { rawValue }
        var imageName: String { "Geschenk" + rawValue }
        var origin: CGPoint {
            switch self {
            case .rot: CGPoint(x: 62, y: 1556)
            case .blau: CGPoint(x: 238, y: 1636)
            case .gruen: CGPoint(x: 792, y: 1586)
            }
        }
        var scale: CGFloat { self == .rot ? 1 : 0.84 }
        var rect: CGRect { CGRect(origin: origin, size: CGSize(width: 240 * scale, height: 236 * scale)) }
    }

    /// Was in den Päckchen steckt; jedes Öffnen bringt etwas anderes.
    enum Surprise: String, CaseIterable {
        case glocke, lebkuchen, stern, schal

        var imageName: String {
            switch self {
            case .glocke: "Gloeckchen"
            case .lebkuchen: "Lebkuchen"
            case .stern: "Sternchen"
            case .schal: "Schal"
            }
        }
        var sound: LumiSounds.Sound {
            switch self {
            case .glocke: .schellen
            case .lebkuchen: .plopp
            case .stern: .glitzer
            case .schal: .rascheln
            }
        }
        var momentID: String { "geschenk_" + rawValue }
    }

    enum MouseSpot: Equatable { case stocking, books, cushion }

    private(set) var open: (present: Present, surprise: Surprise)?
    private(set) var mouse: MouseSpot?
    private(set) var foundEggs: Set<Int> = []
    private(set) var treeTaps = 0
    private(set) var stockingTaps = 0
    private(set) var snowmanTaps = 0
    private(set) var propTaps = 0
    var showsShelf = false

    @ObservationIgnored private var nextSurprise = Int.random(in: 0..<4)
    @ObservationIgnored private var closeTask: Task<Void, Never>?
    @ObservationIgnored private var mouseTask: Task<Void, Never>?

    /// Ein Päckchen öffnet sich, der Inhalt steigt heraus; nach einer Weile ist es wieder zu.
    func unwrap(_ present: Present) -> Surprise? {
        guard open?.present != present else { return nil }
        let surprise = Surprise.allCases[nextSurprise % Surprise.allCases.count]
        nextSurprise += 1
        withAnimation(.spring(duration: 0.6, bounce: 0.35)) { open = (present, surprise) }
        closeTask?.cancel()
        closeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(9))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.6)) { self?.open = nil }
        }
        return surprise
    }

    func callMouse(at spot: MouseSpot) -> Bool {
        guard mouse == nil else { return false }
        withAnimation(.spring(duration: 0.5, bounce: 0.4)) { mouse = spot }
        mouseTask?.cancel()
        mouseTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.35)) { self?.mouse = nil }
        }
        return true
    }

    func shakeTree() { treeTaps += 1 }
    func swingStocking() { stockingTaps += 1 }
    func nudgeSnowman() { snowmanTaps += 1 }
    func nudgeProp() { propTaps += 1 }

    /// `true`, wenn das Ei noch versteckt war. Sind alle gefunden, verstecken sie sich nach einer Weile neu.
    func findEgg(_ index: Int) -> Bool {
        guard !foundEggs.contains(index) else { return false }
        withAnimation(.spring(duration: 0.5, bounce: 0.5)) { _ = foundEggs.insert(index) }
        if foundEggs.count == LumiRoomDecor.eggs.count {
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(20))
                withAnimation(.easeInOut(duration: 0.8)) { self?.foundEggs = [] }
            }
        }
        return true
    }
}

/// Alles, was hinter Lumi im Zimmer steht und hängt.
struct LumiRoomDecor: View {
    let season: LumiSeason
    let room: LumiRoomModel
    let shelf: LumiShelf
    /// 1 = Nacht, 0 = Tag
    let night: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glows = false

    /// Verstecke der Ostereier (linke obere Ecke, Größe)
    static let eggs: [(x: CGFloat, y: CGFloat, scale: CGFloat)] = [(226, 1062, 0.7), (1040, 1330, 0.72), (196, 1618, 0.85), (868, 1610, 0.8)]

    /// Kerzenlicht: am Tag dezent, in der Nacht warm, mit ruhigem Atmen
    private func light(_ day: Double) -> Double { (day + (1 - day) * night) * (glows ? 1 : 0.72) }

    var body: some View {
        GeometryReader { geometry in
            let screen = geometry.size
            ZStack(alignment: .topLeading) {
                if season.hasSnowman {
                    StageSprite(name: "Schneemann", x: 784, y: 762, scale: 0.5, night: night * 0.6, screen: screen)
                        .phaseAnimator([0.0, -5, 5, 0], trigger: room.snowmanTaps) { view, angle in
                            view.rotationEffect(.degrees(angle), anchor: anchor(x: 832, y: 884, in: screen))
                        }
                }
                garland(in: screen)

                StageSprite(name: "Regalbrett", x: 0, y: 1150, night: night, screen: screen)
                ForEach(Array(shelf.found.enumerated()), id: \.element) { index, souvenir in
                    let height = StageSprite.size(of: souvenir.imageName).height
                    let scale = 74 / max(height, 1)
                    StageSprite(name: souvenir.imageName, x: 8 + CGFloat(index) * 54, y: 1160 - 74, scale: scale, night: night * 0.8, screen: screen)
                        .transition(.scale.combined(with: .opacity))
                }
                if room.mouse == .books {
                    StageSprite(name: "Maus", x: 62, y: 1100 + 14, scale: 0.8, night: night, screen: screen)
                        .transition(.scale(scale: 0.2, anchor: anchor(x: 110, y: 1210, in: screen)).combined(with: .opacity))
                }
                if room.mouse == .cushion {
                    StageSprite(name: "Maus", x: 992, y: 1316, scale: 0.85, night: night, screen: screen)
                        .transition(.scale(scale: 0.2, anchor: anchor(x: 1046, y: 1420, in: screen)).combined(with: .opacity))
                }
                if season == .weihnachten {
                    stocking(in: screen)
                }
                if season.hasChristmasTree {
                    tree(in: screen)
                }
                props(in: screen)
                if season.hasPresents {
                    ForEach(LumiRoomModel.Present.allCases) { present($0, in: screen) }
                }
            }
            .frame(width: screen.width, height: screen.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else {
                glows = true
                return
            }
            withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { glows = true }
        }
    }

    private func anchor(x: CGFloat, y: CGFloat, in screen: CGSize) -> UnitPoint {
        let point = TreeHouseWindow.screenPoint(CGPoint(x: x, y: y), in: screen)
        return UnitPoint(x: point.x / max(screen.width, 1), y: point.y / max(screen.height, 1))
    }

    @ViewBuilder
    private func garland(in screen: CGSize) -> some View {
        switch season {
        case .advent, .weihnachten, .zwischenDenJahren:
            StageSprite(name: "Lichterkette", x: 122, y: 242, night: night, screen: screen)
            StageSprite(name: "LichterketteLicht", x: 122, y: 242, screen: screen)
                .opacity(light(0.45))
            StageSprite(name: "Adventsstern", x: 930, y: 0, night: night * 0.5, screen: screen)
            StageSprite(name: "AdventssternLicht", x: 835, y: 6, screen: screen)
                .opacity(light(0.3))
        case .silvester:
            StageSprite(name: "Sternengirlande", x: 115, y: 150, night: night * 0.5, screen: screen)
        case .fasching:
            StageSprite(name: "Wimpelkette", x: 115, y: 170, night: night, screen: screen)
        case .laternentag:
            StageSprite(name: "Laternenkette", x: 115, y: 160, night: night * 0.35, screen: screen)
        default:
            EmptyView()
        }
    }

    private func stocking(in screen: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            if room.mouse == .stocking {
                StageSprite(name: "Maus", x: 58, y: 1324, scale: 0.72, night: night, screen: screen)
                    .transition(.offset(y: 34).combined(with: .opacity))
            }
            StageSprite(name: "Strumpf", x: 36, y: 1376, scale: 0.74, night: night, screen: screen)
        }
        .frame(width: screen.width, height: screen.height, alignment: .topLeading)
        .phaseAnimator([0.0, 7, -5, 3, 0], trigger: room.stockingTaps) { view, angle in
            view.rotationEffect(.degrees(angle), anchor: anchor(x: 110, y: 1376, in: screen))
        } animation: { _ in .easeInOut(duration: 0.28) }
    }

    private func tree(in screen: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            StageSprite(name: "Weihnachtsbaum", x: 800, y: 850, scale: 0.87, night: night * 0.8, screen: screen)
            StageSprite(name: "WeihnachtsbaumLichter", x: 800, y: 850, scale: 0.87, screen: screen)
                .opacity(light(0.7))
        }
        .frame(width: screen.width, height: screen.height, alignment: .topLeading)
        .phaseAnimator([0.0, 1.6, -1.4, 0.8, 0], trigger: room.treeTaps) { view, angle in
            view.rotationEffect(.degrees(angle), anchor: anchor(x: 990, y: 1600, in: screen))
        } animation: { _ in .easeInOut(duration: 0.24) }
    }

    @ViewBuilder
    private func props(in screen: CGSize) -> some View {
        Group {
            switch season {
            case .fruehling, .ostern:
                StageSprite(name: "Blumenvase", x: 60, y: 1392, scale: 0.95, night: night, screen: screen)
            case .sommer:
                StageSprite(name: "Sternenglas", x: 78, y: 1470, scale: 1.5, night: night * 0.3, screen: screen)
            case .herbst, .laternentag:
                StageSprite(name: "Herbstkorb", x: 40, y: 1470, scale: 0.95, night: night, screen: screen)
            case .halloween:
                StageSprite(name: "Kuerbis", x: 56, y: 1494, night: night * 0.5, screen: screen)
            default:
                EmptyView()
            }
        }
        .phaseAnimator([1.0, 1.05, 0.98, 1], trigger: room.propTaps) { view, scale in
            view.scaleEffect(scale, anchor: anchor(x: 170, y: 1710, in: screen))
        } animation: { _ in .easeInOut(duration: 0.18) }

        if season == .ostern {
            ForEach(Self.eggs.indices, id: \.self) { index in
                let egg = Self.eggs[index]
                let isFound = room.foundEggs.contains(index)
                StageSprite(name: "Osterei\(index + 1)", x: egg.x, y: egg.y - (isFound ? 46 : 0), scale: egg.scale * (isFound ? 1.25 : 1), night: night, screen: screen)
            }
        }
    }

    @ViewBuilder
    private func present(_ present: LumiRoomModel.Present, in screen: CGSize) -> some View {
        let isOpen = room.open?.present == present
        StageSprite(name: present.imageName + (isOpen ? "Offen" : ""), x: present.origin.x, y: present.origin.y, scale: present.scale, night: night * 0.7, screen: screen)
        if let open = room.open, open.present == present {
            let size = StageSprite.size(of: open.surprise.imageName)
            StageSprite(
                name: open.surprise.imageName,
                x: present.rect.midX - size.width * 0.65, y: present.rect.minY - size.height * 0.95,
                scale: 1.3, night: night * 0.3, screen: screen
            )
            .transition(.offset(y: 60).combined(with: .scale(scale: 0.4, anchor: anchor(x: present.rect.midX, y: present.rect.midY, in: screen))).combined(with: .opacity))
        }
    }
}

/// Was sich im Zimmer antippen lässt (liegt über Lumi, ist aber nicht zu sehen).
struct LumiRoomTouches: View {
    let season: LumiSeason
    let room: LumiRoomModel
    /// Lumi sagt etwas dazu (Situation im Drehbuch).
    let onSay: (String) -> Void
    /// Lumi reagiert mit einer Bewegung.
    let onReact: (LumiBehavior) -> Void
    let onFound: (LumiSouvenir) -> Void

    var body: some View {
        GeometryReader { geometry in
            let screen = geometry.size
            ZStack(alignment: .topLeading) {
                StageTouch(rect: CGRect(x: 0, y: 1000, width: 290, height: 182), screen: screen, label: "Lumis Regal ansehen") {
                    LumiSounds.shared.play(.klopf, volume: 0.4)
                    room.showsShelf = true
                }
                StageTouch(rect: CGRect(x: 0, y: 1190, width: 280, height: 182), screen: screen, label: "Bücher") {
                    guard room.callMouse(at: .books) else { return }
                    LumiSounds.shared.play(.maus)
                    onReact(.staunen)
                    onSay("maus")
                }
                if season.hasSnowman {
                    StageTouch(rect: CGRect(x: 730, y: 680, width: 176, height: 186), screen: screen, label: "Schneemann") {
                        room.nudgeSnowman()
                        LumiSounds.shared.play(.plopp, volume: 0.5)
                        onSay("schneemann")
                    }
                }
                if season.hasChristmasTree {
                    StageTouch(rect: CGRect(x: 905, y: 850, width: 265, height: 720), screen: screen, label: "Weihnachtsbaum") {
                        room.shakeTree()
                        LumiSounds.shared.playRandomNote()
                        if room.treeTaps % 4 == 1 { onSay("baum_schmuck") }
                    }
                } else {
                    StageTouch(rect: CGRect(x: 920, y: 1370, width: 250, height: 210), screen: screen, label: "Kissen") {
                        if room.callMouse(at: .cushion) {
                            LumiSounds.shared.play(.plopp)
                            onSay("kissen")
                        }
                    }
                }
                if season == .weihnachten {
                    StageTouch(rect: CGRect(x: 14, y: 1374, width: 190, height: 190), screen: screen, label: "Weihnachtsstrumpf") {
                        room.swingStocking()
                        guard room.callMouse(at: .stocking) else { return }
                        LumiSounds.shared.play(.maus)
                        onReact(.kichern)
                        onSay("strumpf_maus")
                    }
                }
                if season.hasPresents {
                    ForEach(LumiRoomModel.Present.allCases) { present in
                        StageTouch(rect: present.rect, screen: screen, label: "Geschenk öffnen") {
                            guard let surprise = room.unwrap(present) else { return }
                            LumiSounds.shared.play(.papier, volume: 0.5)
                            Task {
                                try? await Task.sleep(for: .milliseconds(450))
                                LumiSounds.shared.play(surprise.sound, volume: 0.7)
                            }
                            onReact(.staunen)
                            onSay(surprise.momentID)
                            if surprise == .glocke { onFound(.gloeckchen) }
                        }
                    }
                }
                if let prop = propMoment {
                    StageTouch(rect: CGRect(x: 40, y: 1450, width: 260, height: 260), screen: screen, label: prop.label) {
                        room.nudgeProp()
                        LumiSounds.shared.play(prop.sound, volume: 0.6)
                        if room.propTaps % 3 == 1 { onSay(prop.moment) }
                    }
                }
                if season == .ostern {
                    ForEach(LumiRoomDecor.eggs.indices, id: \.self) { index in
                        let egg = LumiRoomDecor.eggs[index]
                        StageTouch(rect: CGRect(x: egg.x - 45, y: egg.y - 30, width: 180, height: 180), screen: screen, label: "Osterei") {
                            guard room.findEgg(index) else { return }
                            LumiSounds.shared.play(LumiSounds.Sound.scale[index * 2])
                            onReact(.freudensprung)
                            onSay("osterei")
                        }
                    }
                }
            }
            .frame(width: screen.width, height: screen.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
    }

    private var propMoment: (label: String, sound: LumiSounds.Sound, moment: String)? {
        switch season {
        case .fruehling: ("Blumen", .rascheln, "fest_fruehling")
        case .sommer: ("Glas mit Glühwürmchenlicht", .glitzer, "fest_sommer")
        case .herbst: ("Korb mit Äpfeln", .rascheln, "fest_herbst")
        case .laternentag: ("Korb mit Äpfeln", .rascheln, "fest_laternentag")
        case .halloween: ("Kürbis", .klopf, "fest_halloween")
        default: nil
        }
    }
}

/// Lumis Regal von nahem: Jedes Fundstück erzählt, woher es kommt.
struct LumiShelfPanel: View {
    let shelf: LumiShelf
    let onSelect: (LumiSouvenir) -> Void
    let onClose: () -> Void

    @State private var lifted: LumiSouvenir?

    var body: some View {
        ZStack {
            LumiColor.nightSkyDeep.opacity(0.62)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
                .accessibilityHidden(true)
            VStack(spacing: 22) {
                Text("Lumis Regal")
                    .font(LumiFont.fraunces(30, relativeTo: .title1))
                    .foregroundStyle(LumiColor.lumiGold)
                ForEach(rows.indices, id: \.self) { row in
                    VStack(spacing: -6) {
                        HStack(alignment: .bottom, spacing: 10) {
                            ForEach(rows[row]) { souvenir in
                                item(souvenir)
                            }
                        }
                        .frame(minHeight: 112, alignment: .bottom)
                        board
                    }
                }
                GlowingGlassButton(title: "Zurück", systemImage: "xmark", size: .secondary, action: onClose)
                    .frame(maxWidth: 220)
                    .padding(.top, 8)
            }
            .padding(.horizontal, 28)
        }
        .accessibilityAddTraits(.isModal)
    }

    private var rows: [[LumiSouvenir]] {
        let all = LumiSouvenir.allCases
        return [Array(all.prefix(3)), Array(all.dropFirst(3))]
    }

    private var board: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(LinearGradient(colors: [Color(hex: 0xB98053), Color(hex: 0x7A4C31)], startPoint: .top, endPoint: .bottom))
            .frame(maxWidth: 320)
            .frame(height: 18)
            .shadow(color: .black.opacity(0.35), radius: 8, y: 6)
    }

    @ViewBuilder
    private func item(_ souvenir: LumiSouvenir) -> some View {
        if shelf.found.contains(souvenir) {
            Button {
                withAnimation(.spring(duration: 0.4, bounce: 0.5)) { lifted = souvenir }
                LumiSounds.shared.play(souvenir.sound, volume: 0.7)
                onSelect(souvenir)
                Task {
                    try? await Task.sleep(for: .seconds(2.5))
                    withAnimation(.easeInOut(duration: 0.4)) { if lifted == souvenir { lifted = nil } }
                }
            } label: {
                Image(souvenir.imageName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 92, height: 98, alignment: .bottom)
                    .scaleEffect(lifted == souvenir ? 1.22 : 1, anchor: .bottom)
                    .offset(y: lifted == souvenir ? -14 : 0)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(souvenir.title)
        } else {
            // Noch nicht gefunden: nur ein zarter Umriss, ohne Zahl und ohne Aufforderung
            Image(souvenir.imageName)
                .resizable()
                .renderingMode(.template)
                .scaledToFit()
                .frame(width: 92, height: 98, alignment: .bottom)
                .foregroundStyle(.white.opacity(0.1))
                .accessibilityHidden(true)
        }
    }
}
