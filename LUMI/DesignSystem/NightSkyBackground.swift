import SwiftUI

/// Ruhiger Nachthimmel: sanfter Verlauf und wenige, langsam glimmende Sterne.
/// Bewusst reizarm gehalten, damit Lumi im Mittelpunkt bleibt.
struct NightSkyBackground: View, Animatable {
    /// 1 = alle Sterne sichtbar, 0 = Sterne ausgeblendet (z. B. wenn Lumis Laterne den Himmel erhellt).
    var starVisibility: Double = 1

    /// Damit die Sterne beim Aufwachen weich verblassen statt zu springen.
    var animatableData: Double {
        get { starVisibility }
        set { starVisibility = newValue }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let stars: [Star] = Star.makeField(count: 28, seed: 0x4C554D49)

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [LumiColor.nightSkyDeep, LumiColor.nightSkySurface, LumiColor.nightSkyDeep],
                startPoint: .top,
                endPoint: .bottom
            )

            TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduceMotion)) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    for star in Self.stars {
                        let twinkle = reduceMotion ? 0.7 : 0.55 + 0.45 * sin(time * star.speed + star.phase)
                        let rect = CGRect(
                            x: star.x * size.width - star.radius,
                            y: star.y * size.height - star.radius,
                            width: star.radius * 2,
                            height: star.radius * 2
                        )
                        context.opacity = star.baseOpacity * twinkle * starVisibility
                        context.fill(Path(ellipseIn: rect), with: .color(LumiColor.lumiGold))
                    }
                }
            }
            .accessibilityHidden(true)
        }
    }
}

private struct Star {
    let x: Double
    let y: Double
    let radius: Double
    let baseOpacity: Double
    let speed: Double
    let phase: Double

    /// Erzeugt ein festes, bei jedem Start identisches Sternenfeld.
    static func makeField(count: Int, seed: UInt64) -> [Star] {
        var generator = SplitMix64(seed: seed)
        return (0..<count).map { _ in
            Star(
                x: Double.random(in: 0...1, using: &generator),
                y: Double.random(in: 0...1, using: &generator),
                radius: Double.random(in: 0.8...1.8, using: &generator),
                baseOpacity: Double.random(in: 0.35...0.8, using: &generator),
                speed: Double.random(in: 0.25...0.6, using: &generator),
                phase: Double.random(in: 0...(2 * .pi), using: &generator)
            )
        }
    }
}

/// Deterministischer Zufallsgenerator für ein stabiles Sternenfeld.
private struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

#Preview {
    NightSkyBackground().ignoresSafeArea()
}
