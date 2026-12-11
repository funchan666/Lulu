import Foundation

struct CueTrack: Decodable, Hashable, Identifiable {
    let id: String
    let title: String

    var url: URL {
        StudioConfiguration.editorialRoot.appendingPathComponent("backing-tracks")
            .appendingPathComponent(id).appendingPathExtension("wav")
    }

    static func catalog() async throws -> [CueTrack] {
        let url = StudioConfiguration.editorialRoot.appendingPathComponent("backing-tracks.json")
        let bytes = try await StudioHTTP.bytes(at: url)
        let tracks = try JSONDecoder().decode([CueTrack].self, from: bytes)
        guard Set(tracks.map(\.id)).count == tracks.count, tracks.allSatisfy({
            !$0.title.trimmed.isEmpty && !$0.id.isEmpty && $0.id.utf8.allSatisfy { (97...122).contains($0) }
        }) else { throw StudioIssue("The track list is unavailable.") }
        return tracks
    }

    static func discardLegacyTracks() {
        let oldDirectory = URL.cachesDirectory.appendingPathComponent("LuluRehearsalTones", isDirectory: true)
        try? FileManager.default.removeItem(at: oldDirectory)
    }
}
