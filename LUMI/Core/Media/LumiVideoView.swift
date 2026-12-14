import AVFoundation
import SwiftUI
import UIKit

/// Zeigt den Player ohne Steuerelemente an (im Gegensatz zu SwiftUIs `VideoPlayer`).
struct LumiVideoView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerContainerView {
        let view = PlayerContainerView()
        view.backgroundColor = .clear
        view.playerLayer.videoGravity = .resizeAspectFill
        view.playerLayer.player = player
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: PlayerContainerView, context: Context) {
        if view.playerLayer.player !== player {
            view.playerLayer.player = player
        }
    }

    final class PlayerContainerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }

        var playerLayer: AVPlayerLayer {
            // `layerClass` garantiert, dass die Ebene ein AVPlayerLayer ist.
            layer as! AVPlayerLayer
        }
    }
}

/// Lumis Bühne: das Video unverändert in einem ruhigen, abgerundeten Fenster mit goldenem Rand
/// und sanftem Laternenschein dahinter.
struct LumiStageView: View {
    let player: AVPlayer
    var cornerRadius: CGFloat = 40

    /// Hintergrundton des Videos (aus dem Clip gemessen), damit vor dem ersten Bild kein Dunkel aufblitzt.
    private static let videoBackdrop = Color(hex: 0xDEC8B4)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        LumiVideoView(player: player)
            .aspectRatio(1, contentMode: .fit)
            .background(Self.videoBackdrop)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(LumiColor.glowBorder, lineWidth: 1.5)
            }
            .shadow(color: LumiColor.lumiAmber.opacity(0.25), radius: 28)
            .shadow(color: LumiColor.lumiGold.opacity(0.15), radius: 10)
            .accessibilityElement()
            .accessibilityLabel("Lumi, die kleine Eule mit ihrer Laterne")
            .accessibilityAddTraits(.isImage)
    }
}
