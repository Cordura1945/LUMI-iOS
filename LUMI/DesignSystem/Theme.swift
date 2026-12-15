import SwiftUI
import UIKit
import OSLog

// MARK: - Farben (verbindliche Tokens aus 04_LUMI_Design_System_und_UI_Specs.md)

enum LumiColor {
    /// Primärer Hintergrund (tiefer Nachthimmel)
    static let nightSkyDeep = Color(hex: 0x0B1026)
    /// Sekundäre Ebenen, Karten
    static let nightSkySurface = Color(hex: 0x131B3A)
    /// Sternenlicht, aktive Ränder, Hauptakzente
    static let lumiGold = Color(hex: 0xF5C451)
    /// Laternenlicht, warme Highlights
    static let lumiAmber = Color(hex: 0xE88D2A)
    /// Dezenter Akzent für Tiefe im Nachthimmel
    static let lumiPurple = Color(hex: 0x5B3E8C)
    /// Hauptschrift auf dunklem Hintergrund
    static let textWarmWhite = Color(hex: 0xFDFBF7)
    /// Sekundärtexte
    static let textMutedStar = Color(hex: 0xA5B0D6)
    /// Auflegen & Eltern-Hinweis
    static let alertCoral = Color(hex: 0xE05A47)
    /// Dunkle, warme Schrift auf Papier-Karten
    static let paperInk = Color(hex: 0x3B2A1A)
    /// Akzent auf Papier-Karten (dunkles Laternen-Braun)
    static let paperAccent = Color(hex: 0x8A4B12)

    /// Verlauf für leuchtende Ränder der Glas-Knöpfe
    static let glowBorder = LinearGradient(
        colors: [lumiGold, lumiAmber],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

extension Color {
    /// Erstellt eine Farbe aus einem 24-Bit-Hexwert, z. B. `Color(hex: 0x0B1026)`.
    init(hex: UInt32, opacity: Double = 1) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }
}

// MARK: - Maße (Kinder-Ergonomie 2–7 Jahre)

enum LumiMetrics {
    /// Mindestgröße jedes Touch-Targets im Kinderbereich
    static let minTouchTarget: CGFloat = 60
    /// Höhe zentraler Aktionen (Spec: 68–76 pt)
    static let primaryTouchTarget: CGFloat = 72
    /// Mindestabstand zwischen Knöpfen
    static let buttonSpacing: CGFloat = 16
    /// Eckenradius der Glas-Knöpfe
    static let buttonCornerRadius: CGFloat = 28
    /// Seitenrand der Screens
    static let screenPadding: CGFloat = 24
}

// MARK: - Typografie (Fraunces & Nunito)

enum LumiFont {
    static let frauncesFamily = "Fraunces"
    static let nunitoFamily = "Nunito"

    private static let logger = Logger(subsystem: "de.lumi.app", category: "Fonts")

    /// Überschriften & Geschichtentitel (warm, märchenhaft)
    static func fraunces(_ size: CGFloat, weight: UIFont.Weight = .semibold, relativeTo style: UIFont.TextStyle = .title1) -> Font {
        font(family: frauncesFamily, size: size, weight: weight, style: style, fallbackDesign: .serif)
    }

    /// UI-Texte, Untertitel, Elternbereich (rund, freundlich)
    static func nunito(_ size: CGFloat, weight: UIFont.Weight = .bold, relativeTo style: UIFont.TextStyle = .body) -> Font {
        font(family: nunitoFamily, size: size, weight: weight, style: style, fallbackDesign: .rounded)
    }

    /// Prüft beim App-Start, ob beide Schriftfamilien registriert sind, und protokolliert fehlende Dateien.
    static func verifyRegisteredFonts() {
        for family in [frauncesFamily, nunitoFamily] where installedFamily(matching: family) == nil {
            logger.error("Schriftfamilie \(family, privacy: .public) fehlt. TTF-Dateien zum Target hinzufügen und in Info.plist unter UIAppFonts eintragen. Es wird die Systemschrift verwendet.")
        }
    }

    /// Findet die installierte Familie. Google-Fonts-Dateien heißen je nach Variante
    /// „Fraunces“ (variabel) oder z. B. „Fraunces 72pt“ (statisch); beides wird akzeptiert.
    private static func installedFamily(matching name: String) -> String? {
        if !UIFont.fontNames(forFamilyName: name).isEmpty {
            return name
        }
        return UIFont.familyNames
            .filter { $0.hasPrefix(name + " ") }
            .sorted()
            .first
    }

    /// Namen der benannten Instanzen (statisch oder variabel), z. B. „Nunito-ExtraBold“.
    private static func postScriptSuffix(for weight: UIFont.Weight) -> String {
        let value = weight.rawValue
        if value < UIFont.Weight.light.rawValue { return "ExtraLight" }
        if value < UIFont.Weight.regular.rawValue { return "Light" }
        if value < UIFont.Weight.medium.rawValue { return "Regular" }
        if value < UIFont.Weight.semibold.rawValue { return "Medium" }
        if value < UIFont.Weight.bold.rawValue { return "SemiBold" }
        if value < UIFont.Weight.heavy.rawValue { return "Bold" }
        if value < UIFont.Weight.black.rawValue { return "ExtraBold" }
        return "Black"
    }

    private static func font(
        family: String,
        size: CGFloat,
        weight: UIFont.Weight,
        style: UIFont.TextStyle,
        fallbackDesign: UIFontDescriptor.SystemDesign
    ) -> Font {
        let metrics = UIFontMetrics(forTextStyle: style)
        let maximumSize = size * 1.35

        if let named = UIFont(name: "\(family)-\(postScriptSuffix(for: weight))", size: size) {
            return Font(metrics.scaledFont(for: named, maximumPointSize: maximumSize))
        }

        if let installed = installedFamily(matching: family) {
            let descriptor = UIFontDescriptor(fontAttributes: [
                .family: installed,
                .traits: [UIFontDescriptor.TraitKey.weight: weight.rawValue]
            ])
            let custom = UIFont(descriptor: descriptor, size: size)
            if custom.familyName == installed {
                return Font(metrics.scaledFont(for: custom, maximumPointSize: maximumSize))
            }
        }

        let system = UIFont.systemFont(ofSize: size, weight: weight)
        let designed = system.fontDescriptor.withDesign(fallbackDesign).map { UIFont(descriptor: $0, size: size) } ?? system
        return Font(metrics.scaledFont(for: designed, maximumPointSize: maximumSize))
    }
}
