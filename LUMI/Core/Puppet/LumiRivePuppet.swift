import Foundation
import OSLog
import RiveRuntime
import SwiftUI

/// Lumi als Rive-Figur (`lumi_eule.riv`): Bones, Meshes und eine State Machine mit dem View Model „LumiVM“.
///
/// Die Datei liegt im App-Bundle; es werden keine Daten geladen oder gesendet.
/// Fehlt die Datei, ist `isAvailable` falsch und die App zeigt wie bisher Video und Schlafbild.
@MainActor
final class LumiRivePuppet: LumiPuppetControlling {
    static let fileName = "lumi_eule"
    static let artboardName = "Lumi"
    static let stateMachineName = "Lumi"

    /// Bildwechsel pro Sekunde für die Schnabel-Hüllkurve, solange Lumi spricht
    private static let speechTickHz: Double = 30
    private static let logger = Logger(subsystem: "de.lumi.app", category: "LumiRivePuppet")

    let viewModel: RiveViewModel?
    var isAvailable: Bool { viewModel != nil }

    private var instance: RiveDataBindingViewModel.Instance?
    private var pendingTriggers: [LumiPuppetTrigger] = []
    private var pendingMood: LumiPuppetMood?
    private var isListening = false
    private var isSpeaking = false
    private var speechTask: Task<Void, Never>?
    private var envelope = SpeechEnvelope()

    init(bundle: Bundle = .main) {
        guard bundle.url(forResource: Self.fileName, withExtension: "riv") != nil else {
            Self.logger.info("lumi_eule.riv fehlt im Bundle – Lumi bleibt beim Video.")
            viewModel = nil
            return
        }
        do {
            let model = try RiveModel(fileName: Self.fileName, extension: ".riv", in: bundle, loadCdn: false)
            let riveViewModel = RiveViewModel(
                model,
                stateMachineName: Self.stateMachineName,
                fit: .contain,
                alignment: .center,
                autoPlay: true,
                artboardName: Self.artboardName
            )
            viewModel = riveViewModel
        } catch {
            Self.logger.error("lumi_eule.riv nicht ladbar: \(error.localizedDescription, privacy: .public)")
            viewModel = nil
            return
        }
        viewModel?.riveModel?.enableAutoBind { [weak self] boundInstance in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.bind(boundInstance)
                }
            }
        }
    }

    // MARK: - LumiPuppetControlling

    func fire(_ trigger: LumiPuppetTrigger) {
        guard let instance else {
            pendingTriggers.append(trigger)
            return
        }
        instance.triggerProperty(fromPath: trigger.rawValue)?.trigger()
    }

    func setListening(_ isListening: Bool) {
        self.isListening = isListening
        instance?.booleanProperty(fromPath: "isListening")?.value = isListening
    }

    func setSpeaking(_ isSpeaking: Bool) {
        guard self.isSpeaking != isSpeaking else { return }
        self.isSpeaking = isSpeaking
        instance?.booleanProperty(fromPath: "isSpeaking")?.value = isSpeaking
        if isSpeaking {
            startSpeechEnvelope()
        } else {
            speechTask?.cancel()
            speechTask = nil
            setSpeechLevel(0)
        }
    }

    func setMood(_ mood: LumiPuppetMood) {
        guard let instance else {
            pendingMood = mood
            return
        }
        instance.enumProperty(fromPath: "mood")?.value = mood.rawValue
    }

    // MARK: - Intern

    private func bind(_ boundInstance: RiveDataBindingViewModel.Instance) {
        instance = boundInstance
        boundInstance.booleanProperty(fromPath: "isListening")?.value = isListening
        boundInstance.booleanProperty(fromPath: "isSpeaking")?.value = isSpeaking
        if let pendingMood {
            boundInstance.enumProperty(fromPath: "mood")?.value = pendingMood.rawValue
            self.pendingMood = nil
        }
        let triggers = pendingTriggers
        pendingTriggers.removeAll()
        for trigger in triggers {
            boundInstance.triggerProperty(fromPath: trigger.rawValue)?.trigger()
        }
    }

    private func setSpeechLevel(_ level: Double) {
        instance?.numberProperty(fromPath: "speechLevel")?.value = Float(level)
    }

    /// Der Schnabel bewegt sich in Silben, während Lumis Stimme läuft. Die Lautstärke des Gesprächs wird
    /// dafür nicht abgegriffen: Es wird kein Ton analysiert oder gespeichert.
    private func startSpeechEnvelope() {
        speechTask?.cancel()
        envelope = SpeechEnvelope()
        speechTask = Task { [weak self] in
            let tick = 1.0 / Self.speechTickHz
            while !Task.isCancelled {
                guard let self else { return }
                self.setSpeechLevel(self.envelope.next(step: tick))
                try? await Task.sleep(for: .seconds(tick))
            }
        }
    }
}

/// Silben-Hüllkurve für den Schnabel: 0 bis 100, etwa drei Silben pro Sekunde mit kleinen Pausen.
struct SpeechEnvelope {
    private(set) var time: Double = 0
    private var generator = SystemRandomNumberGenerator()
    private var syllableGain: Double = 0.8
    private var lastSyllable = -1

    /// Silben pro Sekunde
    static let syllableRate: Double = 3.2

    mutating func next(step: Double) -> Double {
        time += step
        let position = time * Self.syllableRate
        let syllable = Int(position)
        if syllable != lastSyllable {
            lastSyllable = syllable
            // Jede siebte Silbe ist eine kurze Atempause, sonst wechselt die Lautstärke leicht.
            syllableGain = syllable % 7 == 6 ? 0 : Double.random(in: 0.55...1.0, using: &generator)
        }
        let phase = position - Double(syllable)
        return max(0, sin(phase * .pi)) * syllableGain * 100
    }
}

/// Zeigt die Rive-Figur. Der Hintergrund bleibt durchsichtig, damit Himmel und Licht der App sichtbar sind.
struct LumiPuppetView: View {
    let puppet: LumiRivePuppet

    var body: some View {
        if let viewModel = puppet.viewModel {
            viewModel.view()
                .accessibilityHidden(true)
        }
    }
}
