import SwiftUI

/// Orte, an denen Lumi mit dem Kind ist: ihr Baumhaus und die vier Spielwelten.
/// Jede Welt hat ihre Kulisse, Lumis Standhöhe und einen Hinweis für die Gesprächs-KI.
enum LumiPlace: String, CaseIterable, Identifiable, Sendable {
    case baumhaus
    case wolkenland
    case fluesterwald
    case maerchendorf
    case geheimesBaumhaus = "geheimes_baumhaus"

    var id: String { rawValue }

    /// Unter welchem Knopf die Welt auf dem Startbildschirm liegt.
    enum Group: Sendable {
        case home, play, learn
    }

    var group: Group {
        switch self {
        case .baumhaus: .home
        case .wolkenland, .geheimesBaumhaus: .play
        case .fluesterwald, .maerchendorf: .learn
        }
    }

    static func places(in group: Group) -> [LumiPlace] {
        allCases.filter { $0.group == group }
    }

    var title: String {
        switch self {
        case .baumhaus: "Baumhaus"
        case .wolkenland: "Wolkenland"
        case .fluesterwald: "Flüsterwald"
        case .maerchendorf: "Märchendorf"
        case .geheimesBaumhaus: "Geheimes Baumhaus"
        }
    }

    /// Kurz, was man dort tut (für die Auswahlkarte)
    var subtitle: String {
        switch self {
        case .baumhaus: "Lumis Zuhause"
        case .wolkenland: "Bewegen und spielen"
        case .fluesterwald: "Hören und raten"
        case .maerchendorf: "Geschichten erfinden"
        case .geheimesBaumhaus: "Entdecken und weiterreisen"
        }
    }

    /// Kulisse am Tag (das Baumhaus hat zusätzlich eine Nachtkulisse)
    var imageName: String {
        switch self {
        case .baumhaus: "BaumhausTag"
        case .wolkenland: "Wolkenland"
        case .fluesterwald: "Fluesterwald"
        case .maerchendorf: "Maerchendorf"
        case .geheimesBaumhaus: "GeheimesBaumhaus"
        }
    }

    /// Bodenkontakt als Anteil der Bildhöhe (Wolkenland: auf der hellen Vordergrundwolke)
    var groundFraction: CGFloat {
        switch self {
        case .baumhaus: 0.64
        case .wolkenland: 0.67
        case .fluesterwald: 0.73
        case .maerchendorf: 0.72
        case .geheimesBaumhaus: 0.70
        }
    }

    /// Bildschirmhöhe des Bodens, wenn die Kulisse den Bildschirm ausfüllt.
    func groundY(in size: CGSize) -> CGFloat {
        TreeHouse.groundY(in: size, fraction: groundFraction)
    }

    /// Hinweis an die Gesprächs-KI, sobald Lumi und das Kind dort ankommen.
    /// Welt aus einem Wert der KI: `maerchendorf`, auch „Märchendorf“ oder „geheimes Baumhaus“.
    init?(spoken: String) {
        var key = spoken.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        for (umlaut, plain) in [("ä", "ae"), ("ö", "oe"), ("ü", "ue"), ("ß", "ss"), (" ", "_"), ("-", "_")] {
            key = key.replacingOccurrences(of: umlaut, with: plain)
        }
        if key == "zuhause" || key == "zu_hause" || key == "nach_hause" {
            key = "baumhaus"
        }
        self.init(rawValue: key)
    }

    /// „ins Wolkenland“, für Rückmeldungen an die KI
    var destinationPhrase: String {
        switch self {
        case .baumhaus: "nach Hause ins Baumhaus"
        case .wolkenland: "ins Wolkenland"
        case .fluesterwald: "in den Flüsterwald"
        case .maerchendorf: "ins Märchendorf"
        case .geheimesBaumhaus: "ins geheime Baumhaus"
        }
    }

    /// „im Wolkenland“
    var herePhrase: String {
        switch self {
        case .baumhaus: "zu Hause im Baumhaus"
        case .wolkenland: "im Wolkenland"
        case .fluesterwald: "im Flüsterwald"
        case .maerchendorf: "im Märchendorf"
        case .geheimesBaumhaus: "im geheimen Baumhaus"
        }
    }

    /// Lumis erster Satz, wenn das Gespräch beim Ankommen beginnt: wo ihr seid und was man hier machen kann.
    var welcome: String {
        switch self {
        case .baumhaus:
            "Wieder zu Hause im Baumhaus! Hier ist es schön kuschelig."
        case .wolkenland:
            "Juhu, wir sind im Wolkenland! Hier ist alles weich wie Watte. Schau mal, was auf der Bank steht. Womit wollen wir spielen?"
        case .fluesterwald:
            "Pssst, wir sind im Flüsterwald. Hör mal, wie leise es hier ist! Unter dem großen Blatt versteckt sich vielleicht etwas."
        case .maerchendorf:
            "Hallo, Märchendorf! Hier wohnen die Geschichten. Tipp mal an ein Haus, oder such dir auf der Bank ein Spiel aus."
        case .geheimesBaumhaus:
            "Wir sind im geheimen Baumhaus, ganz hoch oben in den Bäumen! Was wohl in der alten Truhe ist?"
        }
    }

    /// Hinweis, wenn das Gespräch schon läuft: Lumi sagt zuerst, wo ihr gelandet seid und was man hier machen kann.
    var announceNote: String {
        "Ihr seid gerade angekommen, du bist mit dem Kind hierher geflogen. Sag zuerst in ein, zwei kurzen fröhlichen Sätzen, wo ihr jetzt seid und was man hier machen kann. "
            + arrivalNote
    }

    /// Dieselben Hinweise mit dem Ort als Angabe für die Offline-Lumi
    var arrival: LumiNote { LumiNote(text: arrivalNote, kind: .arrival(self)) }
    var announcement: LumiNote { LumiNote(text: announceNote, kind: .arrival(self)) }

    var arrivalNote: String {
        switch self {
        case .baumhaus:
            "Ihr seid wieder zu Hause in deinem Baumhaus. Begrüße das Zuhause kurz und frag, was das Kind jetzt machen möchte."
        case .wolkenland:
            "Ihr seid jetzt im Wolkenland. Du sitzt auf der vordersten Wolke. Spielt Bewegungsspiele: \"Mach's mir nach\" (du machst mit lumi_bewegung etwas vor, das Kind macht es nach, dann darf das Kind dir etwas sagen) oder \"Auf Wolken hüpfen\". Das Kind kann auch drei kleine Wolken antippen und sammeln. Erkläre das Spiel in einem Satz und fang an."
        case .fluesterwald:
            "Ihr seid jetzt im Flüsterwald: Moos, Farne und ein Bach im Abendlicht. Spielt ein ruhiges Hör-Rätsel: Du beschreibst oder machst leise ein Geräusch aus dem Wald nach (Bach, Wind, Frosch, Specht, Regentropfen) und fragst, was es war. Kein Zeitdruck, man darf nochmal hinhören. Unter dem Blatt am Boden versteckt sich manchmal ein Frosch, manchmal nur ein Tropfen; das Kind kann es antippen. Leg den Kopf schief und fang leise an."
        case .maerchendorf:
            "Ihr seid jetzt im Märchendorf mit warmen Fenstern, krummen Dächern und einer kleinen Bücherei. Das Kind wählt auf dem Bildschirm drei Dinge aus; du bekommst sie als Hinweis und erfindest daraus eine kurze, fröhliche Geschichte (etwa eine Minute). Lade das Kind ein, drei Bilder auszusuchen."
        case .geheimesBaumhaus:
            "Ihr seid jetzt im geheimen Baumhaus, einer versteckten Werkstatt hoch zwischen den Baumkronen (nicht dein Zuhause). Mit dem Fernrohr sucht ihr Tierformen in den Wolken: Beschreibe eine Wolke, die wie ein Tier aussieht, und frag, was das Kind sieht. Von hier kannst du ins Wolkenland fliegen, wenn das Kind möchte."
        }
    }
}

extension TreeHouse {
    /// Bildschirmhöhe eines Bodenanteils in einer Kulisse (alle Kulissen haben dasselbe Seitenverhältnis).
    static func groundY(in size: CGSize, fraction: CGFloat) -> CGFloat {
        guard size.width > 0, size.height > 0 else { return 0 }
        let scale = max(size.width / imageSize.width, size.height / imageSize.height)
        let height = imageSize.height * scale
        return (size.height - height) / 2 + fraction * height
    }
}

/// Kulisse einer Spielwelt über den ganzen Bildschirm.
struct LumiWorldBackdrop: View {
    let place: LumiPlace

    var body: some View {
        GeometryReader { geometry in
            Image(place.imageName)
                .resizable()
                .scaledToFill()
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Startbildschirm im Baumhaus: Eine Laterne zum Reden, und auf der Bank stehen Reisebilder der vier Welten.
/// Ein Tipp genügt, und Lumi fliegt los. Die Bilder erklären sich auch Kindern, die noch nicht lesen.
struct LumiHomeMenu: View {
    /// Ein Gespräch läuft: Dann macht die Laterne Pause.
    let isTalking: Bool
    /// Die Tippleiste braucht den Platz der Laterne.
    var showsLantern = true
    let night: Double
    let onTalk: () -> Void
    let onPause: () -> Void
    let onTravel: (LumiPlace) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathes = false
    @State private var taps = 0

    static let destinations: [(place: LumiPlace, label: String)] = [
        (.wolkenland, "Wolken"), (.fluesterwald, "Wald"), (.maerchendorf, "Dorf"), (.geheimesBaumhaus, "Versteck")
    ]

    private static let items = destinations.map { destination in
        BenchItem(
            id: destination.place.rawValue, label: destination.label, picture: .place(destination.place),
            accessibilityLabel: "\(destination.place.title): \(destination.place.subtitle)", accessibilityHint: "Lumi fliegt mit dir dorthin."
        )
    }

    var body: some View {
        GeometryReader { geometry in
            // Maße der gemalten Teile in Bildpunkten einer 1170 Punkte breiten Kulisse
            let unit = min(geometry.size.width, 520) / 1170
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                if showsLantern {
                    lantern(unit: unit * (geometry.size.height < 660 ? 0.8 : 1))
                        .padding(.bottom, 4)
                }
                LumiBench(items: Self.items, unit: unit, night: night) { index in
                    taps += 1
                    LumiSounds.shared.play(.wusch, volume: 0.35)
                    onTravel(Self.destinations[index].place)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { breathes = true }
        }
    }

    private func lantern(unit: CGFloat) -> some View {
        Button {
            taps += 1
            if isTalking { onPause() } else { onTalk() }
        } label: {
            Image("Redelaterne")
                .resizable()
                .frame(width: 340 * unit, height: 358 * unit)
                .overlay {
                    VStack(spacing: 2) {
                        Image(systemName: isTalking ? "pause.fill" : "mic.fill")
                            .font(.system(size: 92 * unit, weight: .bold))
                        Text(isTalking ? "Pause" : "Reden")
                            .font(LumiFont.nunito(52 * unit, weight: .heavy, relativeTo: .title3))
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .foregroundStyle(Color(hex: 0x6B3A17))
                    .offset(y: 8 * unit)
                }
                .background {
                    Image("RedelaterneLicht")
                        .resizable()
                        .frame(width: 660 * unit, height: 660 * unit)
                        .opacity((0.35 + 0.65 * night) * (isTalking || breathes ? 1 : 0.6))
                        .allowsHitTesting(false)
                }
                .scaleEffect(breathes ? 1.015 : 0.99, anchor: .bottom)
        }
        .buttonStyle(PressedPictureStyle())
        .accessibilityLabel(isTalking ? "Gespräch pausieren" : "Mit Lumi reden")
        .accessibilityHint(isTalking ? "" : "Lumi hört dir zu und spricht mit dir.")
    }
}

/// Was auf einer Bank steht: ein rundes Bild mit einem Wort darunter.
struct BenchItem: Identifiable {
    enum Picture {
        case place(LumiPlace)
        /// Gemaltes Ding auf farbigem Grund
        case sprite(String, Color)
    }

    let id: String
    let label: String
    let picture: Picture
    let accessibilityLabel: String
    var accessibilityHint = ""
}

/// Holzbank mit gerahmten Bildern: im Baumhaus die Reiseziele, in den Welten die Spiele.
struct LumiBench: View {
    let items: [BenchItem]
    /// Punkte je Bildpunkt einer 1170 Punkte breiten Kulisse
    let unit: CGFloat
    var night: Double = 0
    let onPick: (Int) -> Void

    private var moonlight: Color { Color(red: 1 - 0.38 * night, green: 1 - 0.34 * night, blue: 1 - 0.2 * night) }

    var body: some View {
        ZStack(alignment: .bottom) {
            Image("Bank")
                .resizable()
                .frame(width: 1110 * unit, height: 150 * unit)
                .colorMultiply(moonlight)
                .accessibilityHidden(true)
            HStack(spacing: 8 * unit) {
                ForEach(items.indices, id: \.self) { index in
                    let item = items[index]
                    Button {
                        onPick(index)
                    } label: {
                        VStack(spacing: 0) {
                            picture(item.picture)
                            Text(item.label)
                                .font(LumiFont.nunito(max(46 * unit, 14), weight: .heavy, relativeTo: .subheadline))
                                .foregroundStyle(Color(hex: 0xFFF0D6))
                                .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .frame(height: 96 * unit)
                                .padding(.bottom, 46 * unit)
                        }
                        .frame(width: 270 * unit)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressedPictureStyle())
                    .accessibilityLabel(item.accessibilityLabel)
                    .accessibilityHint(item.accessibilityHint)
                }
            }
        }
    }

    private func picture(_ picture: BenchItem.Picture) -> some View {
        let inner = 214 * unit
        return Group {
            switch picture {
            case .place(let place):
                Image(place.imageName)
                    .resizable()
                    .frame(width: inner, height: inner * 2535 / 1170)
                    .offset(y: inner * 0.233)
                    .frame(width: inner, height: inner)
            case .sprite(let name, let color):
                ZStack {
                    LinearGradient(colors: [color.opacity(0.75), color], startPoint: .top, endPoint: .bottom)
                    Image(name)
                        .resizable()
                        .scaledToFit()
                        .frame(width: inner * 0.74, height: inner * 0.74)
                }
                .frame(width: inner, height: inner)
            }
        }
        .clipShape(Circle())
        .overlay {
            Image("Bilderrahmen")
                .resizable()
                .frame(width: 270 * unit, height: 270 * unit)
                .colorMultiply(moonlight)
        }
        .frame(width: 270 * unit, height: 262 * unit)
    }
}

/// Gemalte Knöpfe geben beim Drücken weich nach.
struct PressedPictureStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(duration: 0.3, bounce: 0.4), value: configuration.isPressed)
    }
}

/// „Reden“ in einer Welt, nachdem das Gespräch pausiert wurde.
struct LumiTalkButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "mic.fill")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(LumiColor.lumiGold)
                .frame(width: 64, height: 64)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().stroke(LumiColor.lumiGold.opacity(0.6), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Mit Lumi reden")
    }
}

/// „Nach Hause“ oben links in jeder Welt.
struct LumiHomeButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "house.fill")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(LumiColor.lumiGold)
                .frame(width: 64, height: 64)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().stroke(LumiColor.lumiGold.opacity(0.6), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Nach Hause ins Baumhaus")
    }
}
