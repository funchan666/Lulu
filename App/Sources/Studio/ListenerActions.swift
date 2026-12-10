import Foundation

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

    func roomMessages(_ room: String) -> [MarginNote] {
        (archive.airMessages ?? []).filter { $0.program == room && !hasBlock($0.author) && !mine.hiddenNotes.contains($0.id) }
    }

    func say(_ message: String, in room: String) -> Bool {
        let text = String(message.trimmed.prefix(400))
        guard let me = actorID, !text.isEmpty else { return false }
        return change { graph in
            if graph.airMessages == nil { graph.airMessages = [] }
            graph.airMessages?.append(MarginNote(author: me, program: room, text: text))
        }
    }
}
