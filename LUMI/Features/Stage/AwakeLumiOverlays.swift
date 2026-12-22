import SwiftUI
import UIKit

/// Das Einzige, was über der wachen Lumi erscheinen kann. Beides richtet sich an Erwachsene:
/// der Eltern-Hinweis nach `alert_parents` (Kinderschutz) und Hinweise, wenn Eltern etwas einrichten müssen.
struct AwakeLumiOverlays: View {
    let model: AwakeLumiModel
    let onOpenParentArea: () -> Void

    var body: some View {
        ZStack {
            if model.conversation?.alertNotice != nil {
                ParentAlertOverlay {
                    model.acknowledgeAlert()
                }
                .transition(.opacity)
            } else if case .parentNeeded(let notice) = model.mode {
                ParentNoticeOverlay(notice: notice, onOpenParentArea: onOpenParentArea) {
                    Task { await model.continueByTapping() }
                }
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: model.conversation?.alertNotice)
    }
}

/// Ruhiger, deutlicher Hinweis nach `alert_parents`.
private struct ParentAlertOverlay: View {
    let onAcknowledge: () -> Void

    var body: some View {
        LumiNoticeCard(
            systemImage: "heart.fill",
            title: "Bitte hol kurz Mama oder Papa ans Handy.",
            message: "Lumi wartet hier auf dich."
        ) {
            GlowingGlassButton(
                title: "Mama oder Papa ist da",
                systemImage: "person.2.fill",
                accessibilityHint: "Schließt den Hinweis"
            ) {
                onAcknowledge()
            }
        }
    }
}

/// Eltern müssen etwas einrichten, bevor Lumi sprechen kann.
private struct ParentNoticeOverlay: View {
    let notice: AwakeLumiModel.ParentNotice
    let onOpenParentArea: () -> Void
    let onContinueByTapping: () -> Void

    @Environment(\.openURL) private var openURL

    var body: some View {
        switch notice {
        case .microphoneDenied:
            LumiNoticeCard(
                systemImage: "mic.slash.fill",
                title: "Lumi kann dich noch nicht hören",
                message: "Bitte frag Mama oder Papa, ob sie das Mikrofon für Lumi erlauben."
            ) {
                GlowingGlassButton(
                    title: "Mikrofon erlauben",
                    systemImage: "gearshape.fill",
                    accessibilityHint: "Öffnet die iPhone-Einstellungen für Eltern"
                ) {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
                tapButton
            }
        case .localSpeechUnavailable:
            LumiNoticeCard(
                systemImage: "ear.trianglebadge.exclamationmark",
                title: "Lumi kann offline noch nicht zuhören",
                message: "Für Erwachsene: In den iPhone-Einstellungen Spracherkennung für Lumi erlauben und unter Allgemein, Tastatur die Diktierfunktion mit Deutsch einschalten."
            ) {
                tapButton
            }
        case .localModelMissing:
            LumiNoticeCard(
                systemImage: "shippingbox.fill",
                title: "Das lokale Modell fehlt noch",
                message: "Für Erwachsene: Im Elternbereich unter „Gesprächsart“ ein Modell laden oder aus Dateien übernehmen."
            ) {
                tapButton
                parentButton
            }
        case .localModelFailed:
            LumiNoticeCard(
                systemImage: "memorychip",
                title: "Das lokale Modell startet nicht",
                message: "Für Erwachsene: Vermutlich ist zu wenig Arbeitsspeicher frei. Andere Apps schließen oder ein kleineres Modell wählen."
            ) {
                tapButton
                parentButton
            }
        case .noChildProfile:
            LumiNoticeCard(
                systemImage: "person.fill.badge.plus",
                title: "Wer spricht mit Lumi?",
                message: "Bitte frag Mama oder Papa. Sie legen im Elternbereich kurz dein Profil an."
            ) {
                GlowingGlassButton(
                    title: "Zum Elternbereich",
                    systemImage: "lock.fill",
                    accessibilityHint: "Öffnet die Rechenaufgabe vor dem Elternbereich"
                ) {
                    onOpenParentArea()
                }
            }
        }
    }
}

private extension ParentNoticeOverlay {
    var tapButton: some View {
        GlowingGlassButton(
            title: "Mit Tippen weitermachen",
            systemImage: "hand.tap.fill",
            size: .secondary,
            accessibilityHint: "Ohne Mikrofon, alles bleibt auf dem Gerät"
        ) {
            onContinueByTapping()
        }
    }

    var parentButton: some View {
        GlowingGlassButton(title: "Zum Elternbereich", systemImage: "lock.fill", size: .secondary) {
            onOpenParentArea()
        }
    }
}

/// Dunkle, ruhige Karte über der hellen Bühne.
private struct LumiNoticeCard<Buttons: View>: View {
    let systemImage: String
    let title: String
    let message: String
    let buttons: Buttons

    init(systemImage: String, title: String, message: String, @ViewBuilder buttons: () -> Buttons) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.buttons = buttons()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 32, style: .continuous)

        ZStack {
            LumiColor.nightSkyDeep.opacity(0.78)
                .ignoresSafeArea()

            VStack(spacing: 20) {
                Image(systemName: systemImage)
                    .font(.system(size: 52, weight: .bold))
                    .foregroundStyle(LumiColor.lumiAmber)
                    .shadow(color: LumiColor.lumiAmber.opacity(0.5), radius: 18)
                    .accessibilityHidden(true)

                Text(title)
                    .font(LumiFont.fraunces(28, relativeTo: .title1))
                    .foregroundStyle(LumiColor.textWarmWhite)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)

                Text(message)
                    .font(LumiFont.nunito(19, weight: .semibold))
                    .foregroundStyle(LumiColor.textMutedStar)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                buttons
            }
            .padding(28)
            .background(shape.fill(LumiColor.nightSkySurface))
            .overlay(shape.strokeBorder(LumiColor.glowBorder, lineWidth: 2))
            .padding(.horizontal, LumiMetrics.screenPadding)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}
