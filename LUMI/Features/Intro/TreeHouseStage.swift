import SwiftUI

/// Lumis Zuhause in der großen Eiche (gezeichnete Kulissen, ohne Eule und Bedienung).
/// Bei Nacht ist es der Schlafmodus, bei Tag der Startbildschirm. Lumi steht als 3D-Figur auf dem Teppich.
enum TreeHouse {
    /// Größe der Kulissen `BaumhausTag` und `BaumhausNacht` (Pixel)
    static let imageSize = CGSize(width: 1170, height: 2535)
    /// Bodenkontakt: Mitte des Teppichs, Anteil der Bildhöhe (Angabe zu den Kulissen)
    static let groundFraction: CGFloat = 0.64
    /// Stunden, in denen das Baumhaus nach dem Aufwachen im Tageslicht liegt
    static let dayHours = 7..<19

    /// Bildschirmhöhe des Teppichs, wenn die Kulisse den Bildschirm ausfüllt (zentriert, angeschnitten).
    static func groundY(in size: CGSize) -> CGFloat {
        guard size.width > 0, size.height > 0 else { return 0 }
        let scale = max(size.width / imageSize.width, size.height / imageSize.height)
        let height = imageSize.height * scale
        return (size.height - height) / 2 + groundFraction * height
    }

    static func isDaytime(at date: Date = .now, calendar: Calendar = .current) -> Bool {
        dayHours.contains(calendar.component(.hour, from: date))
    }

    /// Tag oder Nacht jetzt (in DEBUG per `-LUMIDaytime` festlegbar).
    static var isDaytimeNow: Bool {
        DebugLaunchOptions.forcedDaytime ?? isDaytime()
    }

    /// Licht im Baumhaus: Im Schlaf ist die Bauchlampe aus. Beim Aufwachen leuchtet sie warm auf;
    /// tagsüber geht sie aus, sobald Lumi ganz wach ist.
    static func lighting(for step: WakeStep, daytime: Bool) -> LumiLighting {
        switch step {
        case .sleeping:
            .asleep
        case .glowing, .blooming, .revealing:
            LumiLighting(night: !daytime || step == .glowing, lantern: true)
        case .awake:
            daytime ? .day : .awakeAtNight
        }
    }

    /// Wie viel Nacht-Kulisse zu sehen ist (1 = Nacht, 0 = Tag).
    static func nightAmount(for step: WakeStep, daytime: Bool) -> Double {
        daytime ? 1 - step.dawn : 1
    }
}

/// Die Kulisse über den ganzen Bildschirm, Tag und Nacht überblendet.
struct TreeHouseBackdrop: View {
    /// 1 = Nacht, 0 = Tag
    let night: Double
    /// Zimmerlicht gedimmt (0 … 0,45), z. B. wenn das Kind müde ist
    var dimming: Double = 0

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Image("BaumhausTag")
                    .resizable()
                    .scaledToFill()
                Image("BaumhausNacht")
                    .resizable()
                    .scaledToFill()
                    .opacity(night)
                Color(red: 0.04, green: 0.06, blue: 0.15)
                    .opacity(dimming)
                    .animation(.easeInOut(duration: 2.5), value: dimming)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Die 3D-Lumi, so gestellt, dass ihre Füße auf dem Teppich der Kulisse stehen.
struct Lumi3DStage: View {
    let figure: Lumi3DFigure
    /// Bodenhöhe der Kulisse (Anteil der Bildhöhe)
    var groundFraction: CGFloat = TreeHouse.groundFraction

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let frame = Lumi3DStageLayout.frame(in: geometry.size, groundY: TreeHouse.groundY(in: geometry.size, fraction: groundFraction))
            let picture = Lumi3DStageLayout.sleepingPictureFrame(for: frame)
            ZStack(alignment: .topLeading) {
                // Bis die 3D-Figur geladen ist, schläft Lumi als Standbild auf dem Teppich.
                Image("Lumi3DSchlaf")
                    .resizable()
                    .frame(width: picture.width, height: picture.height)
                    .position(x: picture.midX, y: picture.midY)
                    .opacity(figure.isShown ? 0 : 1)

                Lumi3DView(figure: figure)
                    .frame(width: frame.width, height: frame.height)
                    .position(x: frame.midX, y: frame.midY)
                    .opacity(figure.isShown ? 1 : 0)
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: figure.isShown)
        }
        .ignoresSafeArea()
    }
}

/// Hinweis im Schlafmodus, auf dem Holzboden unter Lumi.
struct TreeHouseSleepCaption: View {
    let onWake: () -> Void

    var body: some View {
        GeometryReader { geometry in
            let floorTop = TreeHouse.groundY(in: geometry.size) + geometry.size.height * 0.06
            VStack(spacing: 16) {
                Text("Pssst … Lumi schläft.")
                    .font(LumiFont.fraunces(30, relativeTo: .largeTitle))
                    .italic()
                    .foregroundStyle(LumiColor.lumiGold)
                    .multilineTextAlignment(.center)
                    .shadow(color: LumiColor.nightSkyDeep.opacity(0.8), radius: 8)
                    .accessibilityHidden(true)

                GlowingGlassButton(
                    title: "Lumi wecken",
                    systemImage: "hand.tap.fill",
                    size: .secondary,
                    accessibilityHint: "Lumi wacht auf und begrüßt dich.",
                    action: onWake
                )
                .frame(maxWidth: 260)
            }
            .padding(.horizontal, LumiMetrics.screenPadding)
            .frame(width: geometry.size.width)
            .position(x: geometry.size.width / 2, y: min(floorTop + 70, geometry.size.height - 110))
        }
        .ignoresSafeArea()
    }
}
