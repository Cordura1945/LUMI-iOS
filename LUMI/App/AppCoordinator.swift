import Foundation
import Observation
import SwiftUI

/// Zentrale Navigation: Intro/Hauptmenü → Nest → Gespräch, Nest-Geschichten, Eltern-Sperre → Elternbereich.
@MainActor
@Observable
final class AppCoordinator {
    enum Route: Hashable {
        /// Profilwahl „Wer hört heute zu?“
        case nest
        /// Live-Gespräch mit Lumi (Modul 3)
        case conversation
        /// 3 Offline-Gute-Nacht-Geschichten
        case offlineStories
        /// Rechenaufgabe vor dem Elternbereich
        case parentalGate
        /// Elternbereich (nur nach gelöster Rechenaufgabe)
        case parentDashboard
        /// Kind anlegen (`nil`) oder bearbeiten
        case profileEditor(profileID: UUID?)

        var title: String {
            switch self {
            case .nest: "Das Nest"
            case .conversation: "Gespräch mit Lumi"
            case .offlineStories: "Nest-Geschichten"
            case .parentalGate, .parentDashboard: "Elternbereich"
            case .profileEditor(let profileID): profileID == nil ? "Kind hinzufügen" : "Profil bearbeiten"
            }
        }

        var systemImage: String {
            switch self {
            case .nest, .conversation: "bubble.left.and.bubble.right.fill"
            case .offlineStories: "book.fill"
            case .parentalGate, .parentDashboard: "lock.fill"
            case .profileEditor: "person.fill"
            }
        }

        /// Ziele hinter der Eltern-Sperre (und die Sperre selbst)
        var isParentArea: Bool {
            switch self {
            case .parentalGate, .parentDashboard, .profileEditor: true
            case .nest, .conversation, .offlineStories: false
            }
        }
    }

    var path: [Route]
    /// Lumi schläft bei jedem App-Start, bis das Kind sie antippt.
    var isLumiAwake = false
    /// Kind, das gerade zuhört. Wird nur im Arbeitsspeicher gehalten.
    var activeChildID: UUID?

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

    /// Kind im Nest ausgewählt: merkt sich das Profil und öffnet das Gespräch.
    func startConversation(with childID: UUID) {
        activeChildID = childID
        path.append(.conversation)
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
    func leaveParentArea() {
        while let last = path.last, last.isParentArea {
            path.removeLast()
        }
    }
}
