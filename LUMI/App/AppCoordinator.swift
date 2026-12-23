import Foundation
import Observation
import SwiftUI

/// Zentrale Navigation. Kinder sehen nur Lumi im Vollbild (`IntroView`); alles Weitere liegt hinter der Eltern-Sperre.
@MainActor
@Observable
final class AppCoordinator {
    enum Route: Hashable {
        /// Rechenaufgabe vor dem Elternbereich
        case parentalGate
        /// Elternbereich (nur nach gelöster Rechenaufgabe)
        case parentDashboard
        /// Kind anlegen (`nil`) oder bearbeiten
        case profileEditor(profileID: UUID?)
    }

    var path: [Route]
    /// Nach dem Startfilm ist Lumi wach. Ohne Film und nach „Gute Nacht“ schläft sie, bis das Kind sie antippt.
    var isLumiAwake = false
    /// Startfilm dieses App-Starts (danach `nil`)
    var opening: LumiOpening?

    init(path: [Route] = []) {
        self.path = path
    }

    func open(_ route: Route) {
        path.append(route)
    }

    func goBack() {
        guard !path.isEmpty else { return }
        path.removeLast()
    }

    func goHome() {
        path.removeAll()
    }

    /// Rechenaufgabe gelöst: Die Sperre wird durch den Elternbereich ersetzt,
    /// damit „Zurück“ nicht wieder bei der gelösten Aufgabe landet.
    func unlockParentArea() {
        if path.last == .parentalGate {
            path.removeLast()
        }
        path.append(.parentDashboard)
    }

    /// Verlässt Eltern-Sperre, Elternbereich und Profil-Editor; z. B. beim Wechsel in den Hintergrund.
    /// Danach ist wieder Lumi zu sehen (schlafend).
    func leaveParentArea() {
        path.removeAll()
    }
}
