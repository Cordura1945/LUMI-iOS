import Accelerate
@preconcurrency import AVFoundation
import ElevenLabs
import Foundation

/// Misst, wie laut Lumis Stimme gerade ist (die vom ElevenLabs-Agenten empfangene Audioausgabe).
///
/// `didReceive` läuft auf dem Audio-Thread und merkt sich nur den lautesten Wert. `sample()` holt ihn
/// (z. B. 30-mal pro Sekunde auf dem Main-Thread) und lässt ihn dabei abklingen, damit der Schnabel
/// in Sprechpausen von selbst zugeht. Es wird nichts gespeichert oder gesendet.
final class LumiVoiceLevelMonitor: ConversationAudioObserver, @unchecked Sendable {
    /// Unterhalb davon gilt Lumi als still (dB unter Vollaussteuerung)
    static let floorDecibels: Float = -50
    /// Ab dieser Lautstärke ist der Schnabel ganz offen
    static let openDecibels: Float = -14
    /// Anteil, der pro Abfrage erhalten bleibt: schnell auf, etwas langsamer zu
    static let release: Float = 0.6

    private let lock = NSLock()
    private var storedLevel: Float = 0
    private var scratch: [Float] = []

    /// Lautester Wert seit der letzten Abfrage (0…1).
    func sample() -> Double {
        lock.lock()
        defer {
            storedLevel *= Self.release
            lock.unlock()
        }
        return Double(storedLevel)
    }

    func reset() {
        lock.lock()
        storedLevel = 0
        lock.unlock()
    }

    func didReceive(_ buffer: AVAudioPCMBuffer) {
        guard let level = Self.level(of: buffer, scratch: &scratch, lock: lock) else { return }
        lock.lock()
        storedLevel = max(storedLevel, level)
        lock.unlock()
    }

    /// RMS des ersten Kanals, von `floorDecibels`…`openDecibels` auf 0…1 abgebildet.
    static func level(decibels: Float) -> Float {
        min(max((decibels - floorDecibels) / (openDecibels - floorDecibels), 0), 1)
    }

    private static func level(of buffer: AVAudioPCMBuffer, scratch: inout [Float], lock: NSLock) -> Float? {
        let frames = Int(buffer.frameLength)
        guard frames > 0 else { return nil }
        let stride = buffer.format.isInterleaved ? vDSP_Stride(buffer.format.channelCount) : 1
        var rms: Float = 0
        if let channel = buffer.floatChannelData?[0] {
            vDSP_rmsqv(channel, stride, &rms, vDSP_Length(frames))
        } else if let channel = buffer.int16ChannelData?[0] {
            lock.lock()
            if scratch.count < frames {
                scratch = [Float](repeating: 0, count: frames)
            }
            scratch.withUnsafeMutableBufferPointer { floats in
                guard let samples = floats.baseAddress else { return }
                vDSP_vflt16(channel, stride, samples, 1, vDSP_Length(frames))
                var scale = 1 / Float(Int16.max)
                vDSP_vsmul(samples, 1, &scale, samples, 1, vDSP_Length(frames))
                vDSP_rmsqv(samples, 1, &rms, vDSP_Length(frames))
            }
            lock.unlock()
        } else {
            return nil
        }
        return level(decibels: 20 * log10(max(rms, 0.000_001)))
    }
}
