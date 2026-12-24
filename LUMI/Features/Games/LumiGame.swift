import SwiftUI

/// Kleine Spiele in den Welten. Alle ohne Zeitdruck, ohne Punkte und ohne „falsch“: Man kann jederzeit aufhören,
/// und wer nur zuschaut, spielt auch mit.
enum LumiGame: String, CaseIterable, Identifiable {
    case regenbogen, klangwolken, malweg, mitmachen
    case lauschen, gluehwuermchen, spuren
    case maerchen, paare
    case sternbilder, fernrohr

    var id: String { rawValue }

    static func games(in place: LumiPlace) -> [LumiGame] {
        switch place {
        case .baumhaus: []
        case .wolkenland: [.regenbogen, .klangwolken, .malweg, .mitmachen]
        case .fluesterwald: [.lauschen, .gluehwuermchen, .spuren]
        case .maerchendorf: [.maerchen, .paare]
        case .geheimesBaumhaus: [.sternbilder, .fernrohr]
        }
    }

    var place: LumiPlace {
        LumiPlace.allCases.first { Self.games(in: $0).contains(self) } ?? .wolkenland
    }

    var benchItem: BenchItem {
        BenchItem(id: rawValue, label: label, picture: .sprite(picture.name, picture.color), accessibilityLabel: title)
    }

    var label: String {
        switch self {
        case .regenbogen: "Farben"
        case .klangwolken: "Musik"
        case .malweg: "Fliegen"
        case .mitmachen: "Mach mit"
        case .lauschen: "Lauschen"
        case .gluehwuermchen: "Leuchten"
        case .spuren: "Spuren"
        case .maerchen: "Märchen"
        case .paare: "Paare"
        case .sternbilder: "Sterne"
        case .fernrohr: "Fernrohr"
        }
    }

    var title: String {
        switch self {
        case .regenbogen: "Einen Regenbogen malen"
        case .klangwolken: "Musik mit Wolken machen"
        case .malweg: "Lumi einen Flugweg malen"
        case .mitmachen: "Bewegungen nachmachen"
        case .lauschen: "Waldgeräusche erraten"
        case .gluehwuermchen: "Glühwürmchen locken"
        case .spuren: "Tierspuren folgen"
        case .maerchen: "Ein Märchen aussuchen"
        case .paare: "Bilderpaare finden"
        case .sternbilder: "Sternbilder verbinden"
        case .fernrohr: "Durchs Fernrohr schauen"
        }
    }

    private var picture: (name: String, color: Color) {
        switch self {
        case .regenbogen: ("Regenbogenbild", Color(hex: 0xBFD6DE))
        case .klangwolken: ("Klangwolke2", Color(hex: 0x7FA8C4))
        case .malweg: ("Malspur", Color(hex: 0x5F86A8))
        case .mitmachen: ("Mitmachen", Color(hex: 0xA5BFC8))
        case .lauschen: ("KarteKuckuck", Color(hex: 0x6F9A6B))
        case .gluehwuermchen: ("Gluehwurm", Color(hex: 0x2F4A4A))
        case .spuren: ("Pfote", Color(hex: 0xB9C896))
        case .maerchen: ("MaerchenKrone", Color(hex: 0x8C6B8E))
        case .paare: ("Kartenruecken", Color(hex: 0xC79A6E))
        case .sternbilder: ("MaerchenStern", Color(hex: 0x33436B))
        case .fernrohr: ("Fernrohr", Color(hex: 0xA9C6CE))
        }
    }

    /// Womit Lumi das Spiel erklärt (`nil`: Das Spiel sagt selbst etwas)
    var startMoment: String? {
        switch self {
        case .regenbogen: "regenbogen_start"
        case .klangwolken: "klang_start"
        case .malweg: "malweg_start"
        case .mitmachen: "nach_start"
        case .lauschen, .fernrohr, .maerchen: nil
        case .gluehwuermchen: "gluehwurm_start"
        case .spuren: "spur_start"
        case .paare: "paare_start"
        case .sternbilder: "sterne_start"
        }
    }
}

/// Was ein Spiel in der Welt auslösen darf.
struct LumiGameActions {
    /// Lumi sagt eine Fassung der Situation aus dem Drehbuch.
    let say: (String) -> Void
    /// Lumi bewegt sich.
    let move: (LumiMove) -> Void
    let react: (LumiBehavior) -> Void
    /// Ein Fundstück fürs Regal
    let found: (LumiSouvenir) -> Void
    /// Lumi fliegt eine gemalte Linie nach (Anteile der Bildschirmgröße).
    let fly: ([CGPoint]) -> Void
    let event: (LumiWorldEvent) -> Void
}

/// Zeigt das laufende Spiel über der Welt.
struct LumiGameView: View {
    let game: LumiGame
    let actions: LumiGameActions
    let isFlying: Bool

    var body: some View {
        Group {
            switch game {
            case .regenbogen: RainbowGame(actions: actions)
            case .klangwolken: SingingCloudsGame(actions: actions)
            case .malweg: DrawPathGame(actions: actions, isFlying: isFlying)
            case .mitmachen: CopyLumiGame(actions: actions)
            case .lauschen: ListeningGame(actions: actions)
            case .gluehwuermchen: FireflyGame(actions: actions)
            case .spuren: TracksGame(actions: actions)
            case .maerchen: FairyTalePicker(onEvent: actions.event)
            case .paare: PairsGame(actions: actions)
            case .sternbilder: ConstellationGame(actions: actions)
            case .fernrohr: TelescopeView(onEvent: actions.event)
            }
        }
        .task {
            if let moment = game.startMoment { actions.say(moment) }
        }
    }
}

/// Runder Knopf oben links: Spiel beenden, zurück in die Welt.
struct GameBackButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.uturn.backward")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(LumiColor.lumiGold)
                .frame(width: 64, height: 64)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().stroke(LumiColor.lumiGold.opacity(0.6), lineWidth: 1.5))
        }
        .buttonStyle(PressedPictureStyle())
        .accessibilityLabel("Spiel beenden")
    }
}

/// Wartet und meldet, ob das Spiel noch läuft.
func gamePause(_ seconds: Double) async -> Bool {
    try? await Task.sleep(for: .seconds(seconds))
    return !Task.isCancelled
}
