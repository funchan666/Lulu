import AVFoundation
import Foundation

/// Small original rehearsal patterns. Only a selected pattern is rendered to a disposable audio file.
enum CueTrack: Int, CaseIterable, Sendable {
    case dusk, keys, walk, tide, paper, dawn
    var title: String { ["Dusk count", "Warm keys", "Night walk", "Slow tide", "Paper beat", "First light"][rawValue] }
    static var directory: URL { URL.cachesDirectory.appending(path: "LuluRehearsalTones", directoryHint: .isDirectory) }
    var url: URL { Self.directory.appendingPathComponent("pattern-\(rawValue).caf") }
    static func clearCache() async throws { try await RehearsalAudio.shared.clear() }
    func prepare() async throws -> URL { try await RehearsalAudio.shared.render(self) }
}

private actor RehearsalAudio {
    static let shared = RehearsalAudio()
    func clear() throws {
        for track in CueTrack.allCases where FileManager.default.fileExists(atPath: track.url.path) {
            try FileManager.default.removeItem(at: track.url)
        }
    }
    func render(_ track: CueTrack) throws -> URL {
        let fm = FileManager.default
        let target = track.url
        if fm.fileExists(atPath: target.path) { return target }
        try fm.createDirectory(at: CueTrack.directory, withIntermediateDirectories: true)
        let temporary = CueTrack.directory.appendingPathComponent(UUID().uuidString + ".caf")
        defer { try? fm.removeItem(at: temporary) }
        let patterns = [[0, 7, 12, 7], [0, 4, 7, 11], [0, 3, 5, 7], [0, 5, 2, 7], [0, 0, 7, 3], [0, 4, 9, 7]]
        let pitch = [146.83, 174.61, 130.81, 164.81, 110.0, 196.0][track.rawValue]
        let rate = 22_050.0
        let beatFrames = Int(rate * (0.42 + Double(track.rawValue) * 0.045))
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: UInt32(beatFrames * 8)),
              let samples = buffer.floatChannelData?[0] else { throw StudioIssue("Audio format unavailable.") }
        buffer.frameLength = buffer.frameCapacity
        for index in 0..<Int(buffer.frameLength) {
            let beat = index / beatFrames
            let t = Double(index % beatFrames) / rate
            let fraction = Double(index % beatFrames) / Double(beatFrames)
            let note = patterns[track.rawValue][beat % 4]
            let hz = pitch * pow(2, Double(note) / 12)
            let level = min(1, t * 75) * exp(-5 * fraction) * min(1, (1 - fraction) * 16)
            let wave = sin(2 * .pi * hz * t) + 0.20 * sin(4 * .pi * hz * t)
            samples[index] = Float(wave * level * (beat.isMultiple(of: 4) ? 0.24 : 0.18))
        }
        do {
            let file = try AVAudioFile(forWriting: temporary, settings: format.settings)
            try file.write(from: buffer)
        }
        try fm.moveItem(at: temporary, to: target)
        return target
    }
}
