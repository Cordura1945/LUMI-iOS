import Foundation

/// Was gerade im Jahr los ist. Danach richten sich Schmuck im Baumhaus, Lumis Mütze und ihr Gruß.
/// Alles rechnet das Gerät selbst aus, nichts davon braucht Netz.
enum LumiSeason: String, CaseIterable, Sendable {
    case weihnachten, advent, zwischenDenJahren, silvester, winter, fasching, fruehling, ostern, sommer, herbst, laternentag, halloween

    /// Heute (in DEBUG per `-LUMIDate 2026-12-24` festlegbar)
    static var today: LumiSeason { of(DebugLaunchOptions.forcedDate ?? .now) }

    static func of(_ date: Date, calendar: Calendar = .current) -> LumiSeason {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return .winter }
        switch (month, day) {
        case (12, 24...26): return .weihnachten
        case (12, 1...23): return .advent
        case (12, 27...30): return .zwischenDenJahren
        case (12, 31), (1, 1): return .silvester
        case (10, 31): return .halloween
        case (11, 10...11): return .laternentag
        default: break
        }
        let easter = easterSunday(in: year)
        if let easterDate = calendar.date(from: DateComponents(year: year, month: easter.month, day: easter.day)),
           let days = calendar.dateComponents([.day], from: easterDate, to: calendar.startOfDay(for: date)).day {
            // Karfreitag bis Ostermontag; Weiberfastnacht bis Faschingsdienstag
            if (-2...1).contains(days) { return .ostern }
            if (-52 ... -47).contains(days) { return .fasching }
        }
        switch month {
        case 3...5: return .fruehling
        case 6...8: return .sommer
        case 9...11: return .herbst
        default: return .winter
        }
    }

    /// Ostersonntag nach der gregorianischen Osterformel
    static func easterSunday(in year: Int) -> (month: Int, day: Int) {
        let a = year % 19, b = year / 100, c = year % 100
        let d = b / 4, e = b % 4, f = (b + 8) / 25, g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4, k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let sum = h + l - 7 * m + 114
        return (sum / 31, sum % 31 + 1)
    }

    /// Festmütze der 3D-Lumi (`Lumi.hat`), `nil`: die blaue
    var hat: String? {
        switch self {
        case .weihnachten: "weihnacht"
        case .silvester: "silvester"
        case .fasching: "fasching"
        case .ostern: "fruehling"
        default: nil
        }
    }

    /// Standbild der schlafenden Lumi mit passender Mütze
    var sleepingPicture: String {
        switch self {
        case .weihnachten: "Lumi3DSchlafWeihnacht"
        case .silvester: "Lumi3DSchlafSilvester"
        case .fasching: "Lumi3DSchlafFasching"
        case .ostern: "Lumi3DSchlafFruehling"
        default: "Lumi3DSchlaf"
        }
    }

    var hasChristmasTree: Bool { [.weihnachten, .zwischenDenJahren, .silvester].contains(self) }
    var hasPresents: Bool { self == .weihnachten }
    var hasSnowman: Bool { [.advent, .weihnachten, .zwischenDenJahren, .silvester, .winter].contains(self) }

    /// Lumis Gruß zur Jahreszeit (Situation in `lumi_stimme.json`)
    var greetingID: String {
        switch self {
        case .weihnachten: "fest_weihnachten"
        case .advent: "fest_advent"
        case .silvester: "fest_silvester"
        case .winter, .zwischenDenJahren: "fest_winter"
        case .fasching: "fest_fasching"
        case .fruehling: "fest_fruehling"
        case .ostern: "fest_ostern"
        case .sommer: "fest_sommer"
        case .herbst: "fest_herbst"
        case .laternentag: "fest_laternentag"
        case .halloween: "fest_halloween"
        }
    }

    /// An einem Festtag grüßt Lumi bei jedem Start, sonst ab und zu.
    var isFeast: Bool {
        [.weihnachten, .silvester, .fasching, .ostern, .laternentag, .halloween].contains(self)
    }
}
