import AVFoundation
import BarbellCore
import CoreHaptics
import UIKit

/// Taps you feel and the two sounds the app makes. Both follow the settings, and sound follows the
/// silent switch and never stops the music.
final class Feedback {
    enum Moment { case select, set, commit, success, warning, restOver }
    private var haptics = true, sound = true
    private var engine: CHHapticEngine?
    private var player: AVAudioPlayer?

    func apply(_ s: AppState) { haptics = s.haptics; sound = s.sound }

    func play(_ m: Moment) {
        if haptics {
            switch m {
            case .select: UISelectionFeedbackGenerator().selectionChanged()
            case .set: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            case .commit: UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
            case .warning: UINotificationFeedbackGenerator().notificationOccurred(.warning)
            case .restOver: pulse()
            }
        }
        if sound, m == .restOver || m == .success { tone(m == .restOver ? [880, 1175] : [660, 880, 1320]) }
    }

    /// Three firm knocks: noticeable in a pocket, over before it annoys.
    private func pulse() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { UINotificationFeedbackGenerator().notificationOccurred(.success); return }
        do {
            let engine = try self.engine ?? CHHapticEngine()
            self.engine = engine
            engine.isAutoShutdownEnabled = true
            try engine.start()
            let events = (0..<3).map { CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: 1), .init(parameterID: .hapticSharpness, value: 0.5)], relativeTime: Double($0) * 0.16) }
            try engine.makePlayer(with: CHHapticPattern(events: events, parameters: [])).start(atTime: CHHapticTimeImmediate)
        } catch { self.engine = nil; UINotificationFeedbackGenerator().notificationOccurred(.success) }
    }

    /// A short sine chime made on the spot, so there is no audio file to license.
    private func tone(_ notes: [Double]) {
        let rate = 22_050.0, each = 0.13, total = Int(rate * (each * Double(notes.count) + 0.25))
        var samples = [Int16](repeating: 0, count: total)
        for i in 0..<total {
            let t = Double(i) / rate
            var v = 0.0
            for (n, f) in notes.enumerated() { let local = t - Double(n) * each; if local >= 0 { v += sin(2 * .pi * f * local) * exp(-local * 14) * min(1, local * 200) } }
            samples[i] = Int16(max(-1, min(1, v * 0.35)) * 32_000)
        }
        var wav = Data()
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { wav.append(contentsOf: $0) } }
        wav.append(contentsOf: "RIFF".utf8); put(UInt32(36 + total * 2)); wav.append(contentsOf: "WAVEfmt ".utf8); put(UInt32(16)); put(UInt16(1)); put(UInt16(1))
        put(UInt32(rate)); put(UInt32(rate * 2)); put(UInt16(2)); put(UInt16(16)); wav.append(contentsOf: "data".utf8); put(UInt32(total * 2)); samples.forEach { put($0) }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        player = try? AVAudioPlayer(data: wav); player?.play()
    }
}
