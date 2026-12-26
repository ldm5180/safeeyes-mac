// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import SafeEyesCore

@MainActor final class SoundPlayer {
    private var current: NSSound?

    func play(_ sound: AlertSound, volume: Double) {
        let name = sound == .beforeBreak ? "on_pre_break" : "on_stop_break"
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav"), let sound = NSSound(contentsOf: url, byReference: true) else {
            return log.error("Can't load the sound \(name)")
        }
        sound.volume = Float(volume)
        if !sound.play() { log.error("Can't play the sound \(name)") }
        // Keep it until the next one, or it stops.
        current = sound
    }
}
