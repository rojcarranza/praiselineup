import AVFoundation
import Foundation
import UniformTypeIdentifiers

/// The person's own audio files (PRD 6.1 E, tech spec 8): imported from Files, copied into the app's private storage,
/// kept out of every backup and never uploaded. Nothing in the app sends a file anywhere.
enum AudioLibrary {
    /// MP3, M4A, WAV and AIFF, as the tech spec lists.
    static let allowedTypes: [UTType] = [.mp3, .mpeg4Audio, .wav, .aiff]

    /// The Audio folder beside the church store.
    static func directory(in base: URL? = ChurchStore.defaultDirectory) -> URL? {
        base?.appendingPathComponent("Audio", isDirectory: true)
    }

    /// Copies `source` into `directory` and marks the copy as never backed up. A file of the same name is replaced.
    @discardableResult
    static func `import`(_ source: URL, into directory: URL) throws -> URL {
        let accessing = source.startAccessingSecurityScopedResource()
        defer { if accessing { source.stopAccessingSecurityScopedResource() } }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var destination = directory.appendingPathComponent(source.lastPathComponent)
        if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
        try FileManager.default.copyItem(at: source, to: destination)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try destination.setResourceValues(values)
        return destination
    }

    /// True when the copy is marked to stay on this device, out of iCloud and computer backups.
    static func staysOnDevice(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup) == true
    }

    static func remove(_ url: URL) { try? FileManager.default.removeItem(at: url) }

    /// The file the player last opened, by name inside the library.
    static func currentFile(in directory: URL?, defaults: UserDefaults = .standard) -> URL? {
        guard let directory, let name = defaults.string(forKey: "playerFile") else { return nil }
        let url = directory.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    static func setCurrentFile(_ url: URL?, defaults: UserDefaults = .standard) {
        defaults.set(url?.lastPathComponent, forKey: "playerFile")
    }
}

extension AudioLibrary {
    static let demoName = "be-thou-my-vision-demo.m4a"

    /// The file name as VoiceOver should say it: no extension, hyphens and underscores as spaces ("be thou my vision demo").
    static func spokenName(_ url: URL) -> String {
        url.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ")
    }

    /// A 24-second stand-in recording for pictures and tests (`-plState audio=demo`): the opening of Be Thou My Vision
    /// as plain tones in E♭, each note fading so the waveform has a shape. Made on this device, like any import.
    @discardableResult
    static func makeDemoFile(in directory: URL) -> URL? {
        let url = directory.appendingPathComponent(demoName)
        if FileManager.default.fileExists(atPath: url.path) { setCurrentFile(url); return url }
        let rate = 44_100.0
        // E♭4 F4 G4 B♭4 C5 B♭4 G4 F4 E♭4: MIDI 63 65 67 70 72 70 67 65 63, then held.
        let notes: [(midi: Int, beats: Double)] = [(63, 2), (65, 1), (67, 1), (70, 2), (72, 1), (70, 1), (67, 2), (65, 1), (63, 5)]
        let beat = 24.0 / notes.reduce(0) { $0 + $1.beats }
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1) else { return nil }
        let total = AVAudioFrameCount(rate * 24)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: total), let data = buffer.floatChannelData?[0] else { return nil }
        var frame = 0
        for note in notes {
            let hz = 440 * pow(2, Double(note.midi - 69) / 12)
            let frames = Int(note.beats * beat * rate)
            for i in 0..<frames where frame + i < Int(total) {
                let t = Double(i) / rate
                let envelope = min(1, t * 40) * exp(-t * 0.9)
                data[frame + i] = Float(envelope * 0.5 * (sin(2 * .pi * hz * t) + 0.3 * sin(4 * .pi * hz * t)))
            }
            frame += frames
        }
        buffer.frameLength = total
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 96_000]
            let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
            try file.write(from: buffer)
        } catch {
            return nil
        }
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        var marked = url; try? marked.setResourceValues(values)
        setCurrentFile(url)
        return url
    }
}
