import Observation
import SwiftUI

/// Zentrale Navigation: Intro/Hauptmenü → Nest, Nest-Geschichten, Elternbereich.
@MainActor
@Observable
final class AppCoordinator {
    enum Route: Hashable {
        /// Profilwahl „Wer hört heute zu?“ (führt später ins Live-Gespräch)
        case nest
        /// 3 Offline-Gute-Nacht-Geschichten
        case offlineStories
        /// Rechenaufgabe vor dem Elternbereich
        case parentalGate

        var title: String {
            switch self {
            case .nest: "Das Nest"
            case .offlineStories: "Nest-Geschichten"
            case .parentalGate: "Elternbereich"
            }
        }

        var systemImage: String {
            switch self {
            case .nest: "bubble.left.and.bubble.right.fill"
            case .offlineStories: "book.fill"
            case .parentalGate: "lock.fill"
            }
        }
    }

    var path: [Route] = []

    func open(_ route: Route) {
        path.append(route)
    }

    func goHome() {
        path.removeAll()
    }
}
