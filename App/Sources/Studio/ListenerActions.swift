import Foundation

/// A first pass for direct threats in device-based social surfaces. Public media also receives human review.
enum CommunityText {
    static func objection(in text: String) -> String? {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        let words = folded.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
        let padded = " " + words + " "
        let threats = ["i will kill you", "i ll kill you", "i will dox you", "go kill yourself"]
        if threats.contains(where: { padded.contains(" " + $0 + " ") }) ||
            ["我要杀了你", "我要殺了你", "我要人肉你"].contains(where: { folded.contains($0) }) {
            return "Edit this text before sharing. Threats and harassment violate the community rules."
        }
        return nil
    }
}

extension PersonalCard {
    var age: Int? {
        guard let birthday else { return nil }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.calendar = Calendar(identifier: .gregorian)
        format.dateFormat = "yyyy-MM-dd"
        guard let date = format.date(from: birthday) else { return nil }
        return Calendar(identifier: .gregorian).dateComponents([.year], from: date, to: Date()).year
    }
}

extension StudioLibrary {
    @discardableResult func setPreference(_ key: String, _ enabled: Bool) -> Bool {
        edit { book in
            if book.preferences == nil { book.preferences = [:] }
            book.preferences?[key] = enabled
        }
    }

    func matchesDiscoveryHost(_ program: Program, in lineup: Lineup) -> Bool {
        guard program.kind == .booth || program.kind == .stage, let filter = mine.directoryFilter else { return true }
        return host(program.hostID, in: lineup).map(filter.includes) ?? false
    }

    func roomLineup(_ room: Program, in lineup: Lineup) -> [HostCard] {
        let guests = (room.creditedSeats ?? []).sorted { $0.number < $1.number }.map(\.hostID)
        var seen = Set<String>()
        return ([room.hostID] + guests).compactMap { id in
            guard seen.insert(id).inserted else { return nil }
            return host(id, in: lineup)
        }
    }

    func visit(_ program: Program) {
        guard program.kind == .stage || program.kind == .booth else { return }
        if let previous = mine.roomVisits?[program.id], Date().timeIntervalSince(previous) < 60 { return }
        edit { book in
            if book.roomVisits == nil { book.roomVisits = [:] }
            book.roomVisits?[program.id] = Date()
        }
    }

    func clearConversations(_ peers: Set<String>) -> Bool {
        edit { book in
            if book.clearedThrough == nil { book.clearedThrough = [:] }
            let now = Date()
            for peer in peers {
                book.clearedThrough?[peer] = now
            }
        }
    }

    func roomMessages(_ room: String, shared: Bool = true) -> [MarginNote] {
        let local = (archive.airMessages ?? []).filter { $0.program == room && !hasBlock($0.author) && !mine.hiddenNotes.contains($0.id) && !removed("note", $0.id.uuidString) }
        return (local + (shared ? cloudNotes(room) : [])).sorted { $0.created < $1.created }
    }

    func deleteRoomReply(_ entry: MarginNote) -> Bool {
        guard let me = actorID, entry.author == me else { return false }
        return change { graph in
            graph.airMessages?.removeAll { $0.id == entry.id && $0.program == entry.program && $0.author == me }
        }
    }

    func say(_ message: String, in room: String) -> Bool {
        let text = String(message.trimmed.prefix(400))
        guard let me = actorID, !text.isEmpty else { return false }
        guard mayShare(text) else { return false }
        return change { graph in
            if graph.airMessages == nil { graph.airMessages = [] }
            graph.airMessages?.append(MarginNote(author: me, program: room, text: text))
        }
    }
}
