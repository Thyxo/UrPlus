// Lyd og vibration, når det ringer, og en lydløs lyd, der holder forbindelsen til relæet åben i baggrunden.
import AudioToolbox
import AVFoundation
import MediaPlayer
import UIKit

@MainActor
final class Sound {
    private var ring: AVAudioPlayer?
    private var quiet: AVAudioPlayer?
    private var shake: Timer?
    private var volume: Float = 1

    /// Telefonens egne toner kan ofte læses, men aldrig kopieres med i appen
    private static let folders = ["/Library/Ringtones", "/System/Library/PrivateFrameworks/ToneLibrary.framework"]

    static func url(_ name: String) -> URL? {
        for f in folders {
            if let files = try? FileManager.default.contentsOfDirectory(atPath: f), let hit = Ringtones.file(name, in: files) {
                return URL(fileURLWithPath: f).appendingPathComponent(hit)
            }
        }
        // Mappen kan være lukket for os, selvom filen kan åbnes
        let guess = URL(fileURLWithPath: "/Library/Ringtones/\(name)-EncoreInfinitum.m4r")
        return FileManager.default.isReadableFile(atPath: guess.path) ? guess : nil
    }

    private func player(_ name: String) -> AVAudioPlayer? {
        if let u = Self.url(name), let p = try? AVAudioPlayer(contentsOf: u) { return p }
        return try? AVAudioPlayer(data: Tone.wav())
    }

    func start(_ name: String, vibrate: Bool = true) {
        stop()
        if name != Ringtones.none {
            let s = AVAudioSession.sharedInstance()
            try? s.setCategory(.playback)
            try? s.setActive(true)
            ring = player(name)
            ring?.numberOfLoops = -1
            ring?.play()
        }
        guard vibrate else { return }
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        shake = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { _ in AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }
    }

    func stop() {
        shake?.invalidate()
        shake = nil
        ring?.stop()
        ring = nil
        if quiet != nil { keepAlive(true) }
    }

    func keepAlive(_ on: Bool) {
        guard on else { quiet?.stop(); quiet = nil; return }
        guard ring == nil else { return }
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, options: [.mixWithOthers])
        try? s.setActive(true)
        if quiet == nil { quiet = try? AVAudioPlayer(data: Tone.silence()) }
        quiet?.numberOfLoops = -1
        quiet?.play()
    }
}

/// Lydstyrkeknappen som signal. Lydstyrken sættes tilbage, og en skjult skyder holder iOS' boble væk.
@MainActor
final class VolumeKey {
    private var watch: NSKeyValueObservation?
    private lazy var view = MPVolumeView(frame: CGRect(x: -2000, y: -2000, width: 10, height: 10))
    private var level: Float = 0.5

    func start(_ fire: @escaping () -> Void) {
        guard watch == nil else { return }
        let s = AVAudioSession.sharedInstance()
        if s.category != .playback { try? s.setCategory(.ambient, options: [.mixWithOthers]) }
        try? s.setActive(true)
        level = min(0.9, max(0.1, s.outputVolume))
        if view.superview == nil, let w = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first {
            view.alpha = 0.01
            w.addSubview(view)
        }
        put()
        watch = s.observe(\.outputVolume, options: [.new]) { [weak self] _, c in
            guard let v = c.newValue else { return }
            Task { @MainActor in
                guard let self, self.watch != nil, abs(v - self.level) > 0.01 else { return }
                self.put()
                if UIApplication.shared.applicationState == .active { fire() }
            }
        }
    }

    func stop() {
        watch = nil
        view.removeFromSuperview()
    }

    private func put() {
        let v = level
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [view] in view.subviews.compactMap { $0 as? UISlider }.first?.value = v }
    }
}
