import Foundation

enum CommunityText {
    static func objection(in text: String) -> String? {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        let words = folded.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
        let padded = " " + words + " "
        let threats = ["i will kill you", "i ll kill you", "i will dox you", "go kill yourself"]
        if threats.contains(where: { padded.contains(" " + $0 + " ") }) ||
            ["\u{6211}\u{8981}\u{6740}\u{4E86}\u{4F60}", "\u{6211}\u{8981}\u{6BBA}\u{4E86}\u{4F60}", "\u{6211}\u{8981}\u{4EBA}\u{8089}\u{4F60}"].contains(where: { folded.contains($0) }) {
            return "Edit this text before sharing. Threats and harassment violate the community rules."
        }
        let solicitations = ["send me nudes", "send nudes", "sell nudes", "paid sex", "pay for sex", "sex for money", "buy my nudes"]
        if solicitations.contains(where: { padded.contains(" " + $0 + " ") }) ||
            ["\u{88F8}\u{804A}\u{4EA4}\u{6613}", "\u{6709}\u{507F}\u{7EA6}\u{70AE}", "\u{6709}\u{511F}\u{7D04}\u{70AE}", "\u{51FA}\u{552E}\u{88F8}\u{7167}"].contains(where: { folded.contains($0) }) {
            return "Sexual solicitation is not allowed. Edit your message before sharing."
        }
        return nil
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

    func seatRequests(in room: Program) -> [(member: String, request: MicSeatRequest)] {
        guard room.kind == .booth, archive.members[room.hostID]?.booths.contains(where: { $0.id == room.id }) == true else { return [] }
        return archive.members.compactMap { member, book -> (member: String, request: MicSeatRequest)? in
            guard let request = book.micRequests?[room.id], !hasBlock(member),
                  !book.blocks.contains(room.hostID), archive.members[room.hostID]?.blocks.contains(member) == false else { return nil }
            return (member, request)
        }.sorted { ($0.request.seat, $0.member) < ($1.request.seat, $1.member) }
    }

    @discardableResult func requestMic(_ seat: Int, in room: Program) -> Bool {
        guard let me = actorID, me != room.hostID, !hasBlock(room.hostID),
              visibleBooths().contains(where: { $0.id == room.id && $0.program.kind == .booth }),
              room.roomSeats.contains(where: { $0.number == seat && $0.occupant == nil }),
              mine.micRequests?[room.id]?.decision != .approved else { return false }
        guard !archive.members.values.contains(where: {
            $0.micRequests?[room.id] == MicSeatRequest(seat: seat, decision: .approved)
        }) else { return false }
        return edit { book in
            if book.micRequests == nil { book.micRequests = [:] }
            book.micRequests?[room.id] = MicSeatRequest(seat: seat)
        }
    }

    func decideMic(for member: String, in room: Program, approve: Bool) {
        guard actorID == room.hostID, mine.booths.contains(where: { $0.id == room.id }),
              !hasBlock(member), let pending = archive.members[member]?.micRequests?[room.id],
              pending.decision == .pending || (!approve && pending.decision == .approved) else { return }
        change { state in
            if approve {
                guard !state.members.values.contains(where: { $0.micRequests?[room.id] == MicSeatRequest(seat: pending.seat, decision: .approved) }) else { return }
                for id in Array(state.members.keys) where id != member && state.members[id]?.micRequests?[room.id] == pending {
                    state.members[id]?.micRequests?[room.id]?.decision = .declined
                }
            }
            state.members[member]?.micRequests?[room.id]?.decision = approve ? .approved : .declined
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
