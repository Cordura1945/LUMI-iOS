import Foundation

/// Einzelne Bewegungen der 3D-Lumi (Lumi V8). Der `rawValue` ist der Aktionsname in `Lumi.html`
/// (`window.Lumi.run([...])`). Die Liste entspricht den Aktionen, die `Lumi.run` annimmt.
enum LumiStep: String, CaseIterable, Sendable {
    case blink, nod, no, wave, listen, speak, cuddle, comfort
    case joy, sad, wonder, mad, fear, love, neutral
    case hop, hopLeft, hopRight, hopCenter, spin, flap
    case fly, up, down, left, right, center, land
    case sleep, wake, on, off
}

/// Gefühle der 3D-Lumi (`Lumi.feel` / `Lumi.setEmotion`). Der `rawValue` ist der deutsche Wert im Werkzeug
/// `lumi_gefuehl`, `scriptName` der Name in `Lumi.html`.
enum LumiEmotion: String, CaseIterable, Sendable {
    case froh
    case traurig
    case staunen
    case wuetend
    case aengstlich
    case lieb
    case ruhig

    var scriptName: String {
        switch self {
        case .froh: "joy"
        case .traurig: "sad"
        case .staunen: "wonder"
        case .wuetend: "mad"
        case .aengstlich: "fear"
        case .lieb: "love"
        case .ruhig: "neutral"
        }
    }

    /// Nächstes Gesicht der Rive-Figur (Rückfall ohne 3D).
    var puppetMood: LumiPuppetMood {
        switch self {
        case .froh: .froh
        case .traurig: .traurig
        case .staunen: .ueberrascht
        case .wuetend: .nachdenklich
        case .aengstlich: .schuechtern
        case .lieb: .froh
        case .ruhig: .ruhig
        }
    }
}

/// Licht im Baumhaus: Nachtbeleuchtung und Lumis Bauchlampe.
struct LumiLighting: Equatable, Sendable {
    /// Blaues Mondlicht statt warmem Tageslicht
    var night: Bool
    /// Bauchlampe (Laterne) an
    var lantern: Bool

    /// Schlafmodus: Nacht, Lampe ganz aus
    static let asleep = LumiLighting(night: true, lantern: false)
    /// Wach in der Nacht: Lampe leuchtet warm
    static let awakeAtNight = LumiLighting(night: true, lantern: true)
    /// Tagsüber ist die Bauchlampe aus
    static let day = LumiLighting(night: false, lantern: false)
}

extension LumiMove {
    /// Schritte der 3D-Figur für diese Bewegung.
    var steps: [LumiStep] {
        switch self {
        case .drehen: [.spin]
        case .fliegen: [.fly, .up, .center, .land]
        case .rundflug: [.spin, .up, .left, .right, .center, .land]
        case .huepfen: [.hop]
        case .links_huepfen: [.hopLeft]
        case .rechts_huepfen: [.hopRight]
        case .zur_mitte_huepfen: [.hopCenter]
        case .fluegel_schlagen: [.flap]
        case .winken: [.wave]
        case .nicken: [.nod]
        case .kopf_schuetteln: [.no]
        case .blinzeln: [.blink]
        case .zuhoeren: [.listen]
        case .kuscheln: [.cuddle]
        case .troesten: [.comfort]
        case .abheben: [.fly]
        case .landen: [.land]
        case .nach_oben: [.up]
        case .nach_unten: [.down]
        case .nach_links: [.left]
        case .nach_rechts: [.right]
        case .zur_mitte: [.center]
        case .nickerchen: [.sleep, .wake]
        case .licht_an: [.on]
        case .licht_aus: [.off]
        }
    }

    /// Nächstes Signal der Rive-Figur (Rückfall ohne 3D). `nil`: Die Rive-Figur kann das nicht.
    var riveTrigger: LumiPuppetTrigger? {
        switch self {
        case .drehen, .rundflug: .spin
        case .fliegen, .fluegel_schlagen, .abheben, .nach_oben, .nach_links, .nach_rechts: .fly
        case .huepfen, .links_huepfen, .rechts_huepfen, .zur_mitte_huepfen, .winken: .cheer
        case .nicken, .kopf_schuetteln, .blinzeln, .zuhoeren, .kuscheln, .troesten,
             .landen, .nach_unten, .zur_mitte, .nickerchen, .licht_an, .licht_aus: nil
        }
    }
}
