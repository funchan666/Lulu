import Foundation
import SwiftUI

@MainActor final class StudioLibrary: ObservableObject {
    @Published private(set) var archive = StudioArchive()
    @Published private(set) var actorID: String?
    @Published var notice: String?
    @Published private(set) var storageIssue: String?
    static let base = URL.applicationSupportDirectory.appending(path: "NightDial", directoryHint: .isDirectory)
    private let file = StudioLibrary.base.appending(path: "desk-v1.json")

    init() { reopen() }

    func reopen() {
        do {
            try FileManager.default.createDirectory(at: Self.base, withIntermediateDirectories: true)
            var directory = Self.base
            var options = URLResourceValues()
            options.isExcludedFromBackup = true
            try directory.setResourceValues(options)
            archive = FileManager.default.fileExists(atPath: file.path) ? try JSONDecoder().decode(StudioArchive.self, from: Data(contentsOf: file)) : StudioArchive()
            storageIssue = nil
        } catch { storageIssue = "Your studio library could not be opened. Unlock your device and try again." }
    }

    func open(_ identity: MemberIdentity?, rehearsal: RehearsalAccounts?) {
        actorID = nil
        guard let identity, storageIssue == nil else { return }
        if let rehearsal, archive.sampleConversationVersion != 2 {
            guard change({ archive in
                let host = rehearsal.host
                let producer = rehearsal.producer
                let note = "For the street video, should we open with the wide shot or the close-up? I can bring both cuts to the voice room."
                let hostBio = "Sample creator for short video posts."
                let producerBio = "Sample collaborator for video edits and voice room topics."
                if archive.rehearsalPrepared != true, archive.members[host.key] == nil, archive.members[producer.key] == nil {
                    let hostCard = PersonalCard(name: host.suggestedName, bio: hostBio, discoverable: true)
                    let producerCard = PersonalCard(name: producer.suggestedName, bio: producerBio, discoverable: true)
                    archive.members[host.key] = ListenerBook(card: hostCard, follows: [producer.key])
                    archive.members[producer.key] = ListenerBook(card: producerCard, follows: [host.key])
                    archive.letters.append(DeskLetter(from: producer.key, to: host.key,
                        body: note))
                }
                if archive.rehearsalPrepared == true {
                    if let index = archive.letters.firstIndex(where: { $0.from == producer.key && $0.to == host.key && $0.body == "I pencilled in eight bars of vinyl crackle before the Night Shift opener. Should I fade it under your first line or cut it on the downbeat?" }) {
                        archive.letters[index].body = note
                    }
                    if archive.members[host.key]?.card.name == "Night Shift Host" { archive.members[host.key]?.card.name = host.suggestedName }
                    if archive.members[host.key]?.card.bio == "Sample host of the Night Shift rehearsal." { archive.members[host.key]?.card.bio = hostBio }
                    if archive.members[producer.key]?.card.bio == "Sample producer for the Night Shift soundcheck." { archive.members[producer.key]?.card.bio = producerBio }
                }
                archive.sampleConversationVersion = 2
                archive.rehearsalPrepared = true
            }) else { return }
        }
        if archive.members[identity.key] == nil {
            guard change({ $0.members[identity.key] = ListenerBook(card: PersonalCard(name: identity.suggestedName), needsProfile: true) }) else { return }
        }
        actorID = identity.key
    }

    var mine: ListenerBook {
        actorID.flatMap { archive.members[$0] } ?? ListenerBook(card: PersonalCard(name: "Listener"))
    }

    @discardableResult func edit(_ perform: (inout ListenerBook) throws -> Void) -> Bool {
        guard let id = actorID else { return false }
        return change { state in
            guard var book = state.members[id] else { throw StudioIssue("Open your studio again.") }
            try perform(&book)
            state.members[id] = book
        }
    }

    @discardableResult func change(_ perform: (inout StudioArchive) throws -> Void) -> Bool {
        do {
            guard storageIssue == nil else { throw StudioIssue(storageIssue ?? "Storage is unavailable.") }
            var next = archive
            try perform(&next)
            try commit(next)
            return true
        } catch { notice = error.localizedDescription; return false }
    }

    private func commit(_ next: StudioArchive) throws {
        try JSONEncoder().encode(next).write(to: file, options: [.atomic, .completeFileProtection])
        archive = next
    }

    func erase(_ id: String) throws {
        guard storageIssue == nil else { throw StudioIssue("Open the studio library before deleting your account.") }
        var next = archive
        let rooms = Set(next.members[id]?.booths.map(\.id) ?? [])
        let removedLetters = next.letters.filter { $0.from == id || $0.to == id }
        let removedNotes = next.notes.filter { $0.author == id || rooms.contains($0.program) }
        var unusedMedia = removedLetters.compactMap(\.attachment).filter { $0.owner != id }
        let letterIDs = Set(removedLetters.map(\.id))
        let noteIDs = Set(removedNotes.map(\.id))
        next.airMessages?.removeAll { $0.author == id || rooms.contains($0.program) }
        next.deliveries?.removeAll { $0.sender == id || $0.host == id || rooms.contains($0.room) }
        next.members[id] = nil
        next.notes.removeAll { $0.author == id || rooms.contains($0.program) }
        next.letters.removeAll { $0.from == id || $0.to == id }
        for key in Array(next.members.keys) {
            next.members[key]?.follows.remove(id)
            next.members[key]?.blocks.remove(id)
            next.members[key]?.reportedHosts?.remove(id)
            next.members[key]?.events.removeAll { $0.actor == id }
            next.members[key]?.drafts[id] = nil
            next.members[key]?.clearedThrough?[id] = nil
            next.members[key]?.callAttempts?.removeAll { $0.peer == id }
            if let photos = next.members[key]?.likedPhotos { next.members[key]?.likedPhotos = photos.filter { !$0.hasPrefix(id + "/") } }
            next.members[key]?.lettersRead.subtract(letterIDs)
            next.members[key]?.hiddenNotes.subtract(noteIDs)
            for note in noteIDs { next.members[key]?.preferences?["likedNote." + note.uuidString] = nil }
            for room in rooms {
                if let recording = next.members[key]?.soundtracks.removeValue(forKey: room) { unusedMedia.append(recording) }
                next.members[key]?.roomVisits?[room] = nil
                next.members[key]?.drafts["note." + room] = nil
                next.members[key]?.saves.remove(room)
                next.members[key]?.likes.remove(room)
                next.members[key]?.orders[room] = nil
                next.members[key]?.impressions[room] = nil
                next.members[key]?.hidden.remove(room)
            }
        }
        try commit(next)
        if actorID == id { actorID = nil }
        unusedMedia.forEach(MediaCabinet.discard)
        try MediaCabinet.erase(owner: id)
    }

    func hasBlock(_ other: String) -> Bool {
        guard let me = actorID else { return true }
        return mine.blocks.contains(other) || mine.reportedHosts?.contains(other) == true || archive.members[other]?.blocks.contains(me) == true
    }

    func mutual(_ other: String) -> Bool {
        guard let me = actorID, me != other, !hasBlock(other) else { return false }
        return mine.follows.contains(other) && archive.members[other]?.follows.contains(me) == true
    }

    func host(_ id: String, in lineup: Lineup) -> HostCard? {
        guard !hasBlock(id) else { return nil }
        if let card = archive.members[id]?.card, id == actorID || card.discoverable {
            return HostCard(id: id, name: card.name, bio: card.bio, region: card.region,
                            language: card.language ?? "", avatar: nil, portrait: nil,
                            age: card.searchableDetails == true ? card.age : nil, gender: card.searchableDetails == true ? card.gender : nil)
        }
        return lineup.hosts.first { $0.id == id }
    }

    func hosts(in lineup: Lineup) -> [HostCard] {
        (lineup.hosts.map(\.id) + archive.members.keys.sorted()).compactMap { id in
            id == actorID ? nil : host(id, in: lineup)
        }
    }

    func visibleBooths() -> [BoothDraft] {
        let other = archive.members.keys.sorted().compactMap { id -> [BoothDraft]? in
            guard id != actorID, !hasBlock(id), let book = archive.members[id], book.card.discoverable else { return nil }
            return book.booths.filter(\.listed)
        }.flatMap { $0 }
        return mine.booths + other
    }

    func programs(in lineup: Lineup) -> [Program] {
        (visibleBooths().map(\.program) + lineup.programs).filter { !mine.hidden.contains($0.id) && !hasBlock($0.hostID) }
    }

    func follow(_ id: String) {
        guard let me = actorID, me != id, !hasBlock(id) else { return }
        change { graph in
            guard var book = graph.members[me] else { return }
            if book.follows.remove(id) == nil {
                book.follows.insert(id)
                graph.members[id]?.events.append(DeskEvent(text: book.card.name + " followed you on this device.", actor: me))
            }
            graph.members[me] = book
        }
    }

    @discardableResult func block(_ id: String) -> Bool {
        guard let me = actorID, id != me else { return false }
        return change { graph in
            graph.members[me]?.blocks.insert(id)
            graph.members[me]?.follows.remove(id)
            graph.members[id]?.follows.remove(me)
            graph.members[me]?.drafts[id] = nil
        }
    }

    @discardableResult func report(program: String? = nil, note: UUID? = nil, host: String? = nil, conversation: String? = nil, reason: String) -> Bool {
        edit { book in
            if let program { book.hidden.insert(program) }
            if let note { book.hiddenNotes.insert(note) }
            if let host {
                if book.reportedHosts == nil { book.reportedHosts = [] }
                book.reportedHosts?.insert(host)
            }
            if let conversation {
                if book.clearedThrough == nil { book.clearedThrough = [:] }
                book.clearedThrough?[conversation] = Date()
            }
            let subject = conversation.map { "chat." + $0 } ?? program ?? note?.uuidString ?? host ?? ""
            book.reports.removeAll { $0.subject == subject }
            book.reports.append(LocalReport(subject: subject, reason: reason))
        }
    }

    func likeCount(for program: String) -> Int {
        archive.members.values.filter { $0.likes.contains(program) }.count
    }

    func toggleLike(_ program: String) {
        edit { book in
            if !book.likes.insert(program).inserted { book.likes.remove(program) }
        }
    }

    func notes(for program: String) -> [MarginNote] {
        archive.notes.filter { $0.program == program && !mine.hiddenNotes.contains($0.id) && !hasBlock($0.author) }
    }

    func visibleLetters(with id: String) -> [DeskLetter] {
        guard let me = actorID, !hasBlock(id) else { return [] }
        return archive.letters.filter { ($0.from == me && $0.to == id) || ($0.from == id && $0.to == me) }
    }

    @discardableResult func send(to id: String, text: String, attachment: Attachment?) -> Bool {
        guard let me = actorID, mutual(id) else { notice = "Both people must follow each other to send a message."; return false }
        let body = String(text.trimmed.prefix(2000))
        guard !body.isEmpty || attachment != nil else { return false }
        return change { state in
            state.letters.append(DeskLetter(from: me, to: id, body: body, attachment: attachment))
            state.members[me]?.drafts[id] = nil
        }
    }

    func checkIn() {
        let now = Date()
        edit { book in
            guard !book.checkIns.contains(where: { Calendar.current.isDate($0, inSameDayAs: now) }) else {
                throw StudioIssue("You already checked in today.")
            }
            book.checkIns.append(now)
            book.coins.append(CoinEntry(id: UUID().uuidString, delta: 5, reason: "Studio check-in"))
            book.events.append(DeskEvent(text: "You received 5 coins for checking in.", actor: nil))
        }
    }

    @discardableResult func buyStamp(_ stamp: RoomStamp, quantity: Int, receipt: UUID) -> Bool {
        guard (1...99).contains(quantity) else { return false }
        let total = stamp.cost * quantity
        return edit { book in
            let id = "shop-" + receipt.uuidString
            guard !book.coins.contains(where: { $0.id == id }) else { return }
            guard total == 0 || book.balance >= total else { throw StudioIssue("You need \(total) coins for this selection.") }
            book.coins.append(CoinEntry(id: id, delta: -total, reason: "\(quantity) × \(stamp.name)"))
            book.stamps[stamp.id, default: 0] += quantity
        }
    }

    func stamp(_ stamp: RoomStamp, program: String) {
        edit { book in
            guard book.stamps[stamp.id, default: 0] > 0 else { throw StudioIssue("Pick up this collectible stamp in the shop first.") }
            book.stamps[stamp.id, default: 0] -= 1
            book.impressions[program, default: []].append(stamp.id)
        }
    }

    /// One commit updates the sender, the local recipient (if present) and the room receipt.
    func deliver(_ stamp: RoomStamp, quantity: Int, to program: Program, usingCoins: Bool, lineup: Lineup, receipt: UUID) -> Bool {
        guard let me = actorID, (1...99).contains(quantity), program.hostID != me,
              programs(in: lineup).contains(where: { $0.id == program.id && $0.hostID == program.hostID }) else { return false }
        return change { graph in
            if graph.deliveries?.contains(where: { $0.id == receipt && $0.sender == me }) == true { return }
            guard var sender = graph.members[me] else { throw StudioIssue("Open your account again.") }
            let total = quantity * stamp.cost
            if usingCoins {
                guard total == 0 || sender.balance >= total else { throw StudioIssue("Your wallet needs \(total) coins for this gift.") }
                sender.coins.append(CoinEntry(id: UUID().uuidString, delta: -total, reason: "\(quantity) × \(stamp.name) for \(program.title)"))
            } else {
                guard sender.stamps[stamp.id, default: 0] >= quantity else { throw StudioIssue("There are too few stamps in your bag.") }
                sender.stamps[stamp.id, default: 0] -= quantity
            }
            let label = "\(quantity) × \(stamp.name)"
            if var recipient = graph.members[program.hostID] {
                recipient.stamps[stamp.id, default: 0] += quantity
                recipient.events.append(DeskEvent(text: sender.card.name + " gave you " + label + ".", actor: me))
                graph.members[program.hostID] = recipient
            }
            sender.events.append(DeskEvent(text: label + " recorded in " + program.title + ".", actor: nil))
            graph.members[me] = sender
            graph.deliveries = (graph.deliveries ?? []) + [StampDelivery(id: receipt, sender: me, host: program.hostID, room: program.id, stampID: stamp.id, quantity: quantity)]
        }
    }
}
