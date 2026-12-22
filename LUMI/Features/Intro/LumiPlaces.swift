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
            "Wieder zu Hause im Baumhaus! Hier ist es schön kuschelig. Möchtest du mit mir reden, spielen oder etwas lernen?"
        case .wolkenland:
            "Juhu, wir sind im Wolkenland gelandet! Hier ist alles weich wie Watte. Wir können Mach's mir nach spielen, und du kannst die kleinen Wolken antippen und einsammeln. Los geht's?"
        case .fluesterwald:
            "Pssst, wir sind im Flüsterwald. Hör mal, wie leise es hier ist! Wir können Waldgeräusche raten, und unter dem großen Blatt versteckt sich vielleicht etwas. Tipp es mal an!"
        case .maerchendorf:
            "Hallo, Märchendorf! Hier wohnen die Geschichten. Such dir unten drei Bilder aus, und ich erfinde daraus ein Märchen nur für dich."
        case .geheimesBaumhaus:
            "Wir sind im geheimen Baumhaus, ganz hoch oben in den Bäumen! Schau mal durch das Fernrohr: Welche Wolke sieht aus wie ein Tier?"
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

/// Startbildschirm im Baumhaus: „Reden“ groß, „Spielen“ und „Lernen“ kleiner.
struct LumiHomeMenu: View {
    /// Ein Gespräch läuft schon: dann kein „Reden“-Knopf
    let isTalking: Bool
    let onTalk: () -> Void
    let onPick: (LumiPlace.Group) -> Void

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            if !isTalking {
                GlowingGlassButton(
                    title: "Reden",
                    systemImage: "mic.fill",
                    accessibilityHint: "Lumi hört dir zu und spricht mit dir.",
                    action: onTalk
                )
                .frame(maxWidth: 300)
            }
            HStack(spacing: 14) {
                GlowingGlassButton(
                    title: "Spielen",
                    systemImage: "cloud.sun.fill",
                    size: .secondary,
                    accessibilityHint: "Zeigt Wolkenland und das geheime Baumhaus.",
                    action: { onPick(.play) }
                )
                GlowingGlassButton(
                    title: "Lernen",
                    systemImage: "book.fill",
                    size: .secondary,
                    accessibilityHint: "Zeigt Flüsterwald und Märchendorf.",
                    action: { onPick(.learn) }
                )
            }
            .frame(maxWidth: 360)
        }
        .padding(.horizontal, LumiMetrics.screenPadding)
        .padding(.bottom, 36)
    }
}

/// Große Bildkarten der Welten zur Auswahl.
struct LumiWorldPicker: View {
    let group: LumiPlace.Group
    let onChoose: (LumiPlace) -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack {
            LumiColor.nightSkyDeep.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
                .accessibilityHidden(true)
            VStack(spacing: 16) {
                Text(group == .play ? "Wohin fliegen wir?" : "Was möchtest du lernen?")
                    .font(LumiFont.fraunces(28, relativeTo: .title1))
                    .foregroundStyle(LumiColor.lumiGold)
                    .multilineTextAlignment(.center)
                ForEach(LumiPlace.places(in: group)) { place in
                    Button {
                        onChoose(place)
                    } label: {
                        ZStack(alignment: .bottomLeading) {
                            Image(place.imageName)
                                .resizable()
                                .scaledToFill()
                                .frame(height: 170)
                                .frame(maxWidth: .infinity)
                                .clipped()
                            LinearGradient(colors: [.clear, LumiColor.nightSkyDeep.opacity(0.8)], startPoint: .center, endPoint: .bottom)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(place.title)
                                    .font(LumiFont.fraunces(24, relativeTo: .title2))
                                    .foregroundStyle(.white)
                                Text(place.subtitle)
                                    .font(LumiFont.nunito(15, weight: .semibold, relativeTo: .subheadline))
                                    .foregroundStyle(LumiColor.lumiGold)
                            }
                            .padding(14)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(LumiColor.lumiGold.opacity(0.5), lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(place.title): \(place.subtitle)")
                }
                GlowingGlassButton(title: "Zurück", systemImage: "xmark", size: .secondary, action: onClose)
                    .frame(maxWidth: 220)
            }
            .padding(.horizontal, 28)
        }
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
