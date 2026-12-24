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
/// Wo Lumi auf einer Reise zwischen den Welten gerade ist. SwiftUI bewegt und verkleinert die 3D-Figur
/// dorthin; im Baumhaus fliegt sie durch das runde Fenster hinaus in die Ferne und kommt dort auch zurück.
enum LumiFlightPose: Equatable {
    /// An ihrem Platz (steht oder schwebt über dem Boden)
    case home
    /// Im Baumhaus dicht vor dem Fenster, kleiner, weil weiter weg
    case atWindow
    /// Draußen hinter dem Fenster, winzig in der Ferne über dem Wald
    case outside
    /// In einer Spielwelt fern am Himmel: rechts beim Wegfliegen, links beim Ankommen
    case farSky(arriving: Bool)
    /// Auf einer gemalten Linie (Anteile der Bildschirmgröße)
    case along(CGPoint)

    /// Ziel im Bildschirm und Größe im Verhältnis zur schwebenden Lumi.
    func placement(hoverCenter: CGPoint, hoverWidth: CGFloat, screen: CGSize) -> (center: CGPoint, scale: CGFloat) {
        let window = TreeHouseWindow.screenPoint(TreeHouseWindow.center, in: screen)
        let radius = TreeHouseWindow.radius * TreeHouseWindow.screenScale(in: screen)
        // Vor dem Fenster ist Lumi gut halb so breit wie die Scheibe und passt ganz hinein.
        let windowScale = min(1, 1.1 * radius / max(hoverWidth, 1))
        switch self {
        case .home:
            return (hoverCenter, 1)
        case .atWindow:
            return (window, windowScale)
        case .outside:
            return (CGPoint(x: window.x + 0.3 * radius, y: window.y - 0.4 * radius), windowScale * 0.16)
        case .farSky(let arriving):
            let point = arriving
                ? CGPoint(x: screen.width * 0.26, y: screen.height * 0.2)
                : CGPoint(x: screen.width * 0.76, y: screen.height * 0.15)
            return (point, 0.14)
        case .along(let share):
            return (CGPoint(x: screen.width * share.x, y: screen.height * share.y), 0.5)
        }
    }

    /// Kreis des Baumhausfensters im Bildschirm (dahinter ist draußen).
    static func windowCircle(in screen: CGSize) -> CGRect {
        let center = TreeHouseWindow.screenPoint(TreeHouseWindow.center, in: screen)
        let radius = TreeHouseWindow.radius * TreeHouseWindow.screenScale(in: screen)
        return CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)
    }
}

struct Lumi3DStage: View {
    let figure: Lumi3DFigure
    /// Bodenhöhe der Kulisse (Anteil der Bildhöhe)
    var groundFraction: CGFloat = TreeHouse.groundFraction
    /// Reiseposition (animiert)
    var pose: LumiFlightPose = .home
    /// Lumi ist draußen hinter dem Baumhausfenster: nur durch die Scheibe zu sehen
    var isBehindWall = false
    /// Auf der Reise kurz unsichtbar (beim Wechsel der Kulisse)
    var isVisible = true
    /// Standbild der schlafenden Lumi (mit der Mütze der Jahreszeit)
    var sleepingPicture = "Lumi3DSchlaf"
    /// Nach jeder Berührung (z. B. um eine angehaltene Geschichte fortzusetzen)
    var onTouchEnded: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isTouching = false

    var body: some View {
        GeometryReader { geometry in
            let frame = Lumi3DStageLayout.frame(in: geometry.size, groundY: TreeHouse.groundY(in: geometry.size, fraction: groundFraction))
            let picture = Lumi3DStageLayout.sleepingPictureFrame(for: frame)
            let hover = Lumi3DStageLayout.hoverCenter(for: frame)
            let target = pose.placement(hoverCenter: hover, hoverWidth: Lumi3DStageLayout.hover.width * frame.width, screen: geometry.size)
            let anchor = UnitPoint(x: (hover.x - frame.minX) / frame.width, y: (hover.y - frame.minY) / frame.height)
            ZStack(alignment: .topLeading) {
                Lumi3DView(figure: figure)
                    .frame(width: frame.width, height: frame.height)
                    .scaleEffect(target.scale, anchor: anchor)
                    .offset(x: target.center.x - hover.x, y: target.center.y - hover.y)
                    .position(x: frame.midX, y: frame.midY)
                    // Nie ganz unsichtbar, solange sie lädt: Sonst zeichnet iOS sie gar nicht erst.
                    .opacity(isVisible ? (figure.isShown ? 1 : 0.02) : 0)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: figure.isShown)

                // Bis die 3D-Figur wirklich gezeichnet ist, schläft Lumi als Standbild auf dem Teppich. Es liegt darüber
                // und verschwindet erst, wenn die Figur darunter schon ganz zu sehen ist.
                Image(sleepingPicture)
                    .resizable()
                    .frame(width: picture.width, height: picture.height)
                    .position(x: picture.midX, y: picture.midY)
                    .opacity(figure.isShown || !isVisible ? 0 : 1)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.4).delay(figure.isShown ? 0.25 : 0), value: figure.isShown)
                    .allowsHitTesting(false)

                // Berührungen fängt SwiftUI auf und gibt sie an Lumi.html weiter (die WebView selbst nimmt keine an).
                if figure.allowsTouches, figure.isShown, isVisible, pose == .home {
                    Color.clear
                        .contentShape(Rectangle())
                        .frame(width: frame.width, height: frame.height)
                        .gesture(
                            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                                .onChanged { value in
                                    figure.touch(isTouching ? .move : .down, at: value.location)
                                    isTouching = true
                                }
                                .onEnded { value in
                                    figure.touch(.up, at: value.location)
                                    isTouching = false
                                    onTouchEnded?()
                                }
                        )
                        .position(x: frame.midX, y: frame.midY)
                        .onDisappear {
                            if isTouching {
                                figure.touch(.cancel, at: .zero)
                                isTouching = false
                            }
                        }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .mask {
                if isBehindWall {
                    let circle = LumiFlightPose.windowCircle(in: geometry.size)
                    Circle()
                        .frame(width: circle.width, height: circle.height)
                        .position(x: circle.midX, y: circle.midY)
                } else {
                    Rectangle()
                }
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
