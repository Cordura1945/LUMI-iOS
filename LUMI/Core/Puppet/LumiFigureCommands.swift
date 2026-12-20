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

/// Wo das Kind Lumi berührt hat (Ereignis `touch` aus `Lumi.html`).
enum LumiTouchZone: String, Sendable {
    /// Mütze antippen
    case hat
    /// Kopf antippen oder streicheln
    case head
    /// Bauch (Laterne) kitzeln
    case belly
    /// Körper oder Flügel (drehen)
    case body
    /// Boden: Lumi hüpft dorthin
    case floor
    /// Himmel/Fenster: Lumi fliegt hin und schaut hinaus
    case sky
    /// Daneben: Lumi schaut hin
    case air

    /// Kurzer Hinweis für die Gesprächs-KI, was gerade passiert ist.
    var contextNote: String? {
        switch self {
        case .hat: "Das Kind hat deine Mütze angetippt."
        case .head: "Das Kind streichelt dir gerade sanft den Kopf. Du genießt das."
        case .belly: "Das Kind kitzelt deinen Bauch. Das kitzelt dich sehr."
        case .floor: "Das Kind hat auf den Boden getippt, und du bist dorthin gehüpft."
        case .sky: "Das Kind hat aufs Fenster getippt. Du fliegst hin und schaust hinaus."
        case .body, .air: nil
        }
    }

    /// Berührungen, auf die Lumi auch laut reagieren darf (kurz, wenn sie gerade nicht spricht).
    var invitesSpokenReaction: Bool {
        self == .belly || self == .sky
    }
}

/// Ein Schritt in einem Verhaltensablauf. Steuerungen wirken sofort, `moves` laufen als eine Folge.
enum LumiBehaviorStep: Equatable, Sendable {
    /// Das Kind aufmerksam ansehen (nach vorn)
    case lookAtChild
    /// Nach oben schauen (nachdenken, staunen)
    case lookUp
    /// Mehrere Gefühle zugleich, weich überblendet
    case blend([LumiEmotion: Double])
    /// Gefühle lösen
    case relax
    /// Bauchlampe auf diese Helligkeit (0…1)
    case lantern(Double)
    /// Zimmer abdunkeln (0 = normal … 0,45 = gedimmt)
    case room(Double)
    /// Bewegungsfolge
    case moves([LumiStep])
}

/// Ganze Verhaltensabläufe der 3D-Lumi (`lumi_verhalten`), z. B. auf „Ich bin traurig“.
enum LumiBehavior: String, CaseIterable, Sendable {
    /// „Ich hab dich lieb“: Augen schließen, Flügel ans Herz, Bauch leuchtet warm
    case liebgehabt
    /// „Ich bin traurig“: hinschauen, mitfühlend, näher heranhüpfen, sanft leuchten, aufmerksam warten
    case mitgefuehl
    /// „Ich habe Angst“: Licht an, beruhigend die Flügel ausbreiten
    case beruhigen
    /// „Du bist lustig“: kichern, Augen zusammenkneifen, wackeln
    case kichern
    /// „Ich bin müde“: blinzeln, nicken, Zimmerlicht dimmen
    case mitmuede
    /// „Kannst du fliegen?“: stolz flattern und abheben
    case stolz
    /// Etwas Erstaunliches: große Augen, nach oben schauen
    case staunen
    /// Kopf schief legen und nach oben schauen
    case nachdenken
    /// Große Freude: kleine Luftsprünge
    case freudensprung
    /// Aufmerksam zuhören und das Kind ansehen
    case aufmerksam

    var steps: [LumiBehaviorStep] {
        switch self {
        case .liebgehabt:
            [.lookAtChild, .blend([.lieb: 1]), .lantern(1), .moves([.cuddle])]
        case .mitgefuehl:
            [.lookAtChild, .blend([.traurig: 0.45, .lieb: 0.55]), .lantern(0.55), .moves([.hopCenter, .listen])]
        case .beruhigen:
            [.room(0), .lantern(1), .lookAtChild, .blend([.lieb: 0.7]), .moves([.comfort])]
        case .kichern:
            [.blend([.froh: 1]), .moves([.joy, .hop])]
        case .mitmuede:
            [.relax, .room(0.35), .lantern(0.4), .moves([.blink, .nod, .blink])]
        case .stolz:
            [.blend([.froh: 0.8]), .moves([.flap, .fly, .up, .center, .land])]
        case .staunen:
            [.blend([.staunen: 1]), .lookUp, .moves([.wonder])]
        case .nachdenken:
            [.lookUp, .moves([.listen])]
        case .freudensprung:
            [.blend([.froh: 1]), .moves([.hop, .hop, .spin])]
        case .aufmerksam:
            [.relax, .lookAtChild, .moves([.listen])]
        }
    }

    /// Das Zimmer bleibt gedimmt, bis ein anderes Verhalten kommt (Müdigkeit).
    var keepsRoomDimmed: Bool {
        self == .mitmuede
    }

    /// Gesicht der Rive-Figur, wenn keine 3D-Figur da ist.
    var fallbackMood: LumiPuppetMood {
        switch self {
        case .liebgehabt, .beruhigen: .froh
        case .mitgefuehl: .traurig
        case .kichern, .freudensprung, .stolz: .lachen
        case .mitmuede: .muede
        case .staunen: .ueberrascht
        case .nachdenken: .nachdenklich
        case .aufmerksam: .neugierig
        }
    }
}
