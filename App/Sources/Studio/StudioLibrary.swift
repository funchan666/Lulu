import CryptoKit
import Foundation
import SwiftUI

@MainActor final class StudioLibrary: ObservableObject {
    @Published private(set) var archive = StudioArchive()
    @Published private(set) var actorID: String?
    @Published var notice: String?
    @Published private(set) var storageIssue: String?
    static let base = URL.applicationSupportDirectory.appending(path: "NightDial", directoryHint: .isDirectory)
    @Published private(set) var threads: [String: CommunityPublishing.ThreadSnapshot] = [:]
    @Published private(set) var pendingHearts: Set<String> = []
    private var loadingDetails: [String: UUID] = [:]
    private var readVersions: [String: UUID] = [:]
    private let file = StudioLibrary.base.appending(path: "desk-v1.json")

    @Published private var safetyMasks = Set(UserDefaults.standard.stringArray(forKey: "Safety.contentMasks") ?? [])

    func refreshMasks() async {
        guard let values = try? await CommunityPublishing.localMasks(), !Task.isCancelled, values != safetyMasks else { return }
        safetyMasks = values
        UserDefaults.standard.set(Array(values), forKey: "Safety.contentMasks")
    }

    func removed(_ kind: String, _ id: String) -> Bool {
        guard !safetyMasks.isEmpty, let uuid = UUID(uuidString: id) else { return false }
        let data = Data((kind + ":" + uuid.uuidString.lowercased()).utf8)
        let key = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return safetyMasks.contains(key)
    }

    func mayShare(_ text: String = "") -> Bool {
        guard let actorID, !removed("person", actorID) else { notice = "Sharing is suspended. Contact safety support to appeal."; return false }
        if let warning = CommunityText.objection(in: text) { notice = warning; return false }
        return true
    }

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
        } catch { storageIssue = "Your studio library could not be opened. Unlock your phone and try again." }
    }

    func open(_ identity: MemberIdentity?, rehearsal: RehearsalAccounts?) {
        actorID = nil
        threads.removeAll(); pendingHearts.removeAll(); readVersions.removeAll(); loadingDetails.removeAll()
        guard let identity, storageIssue == nil else { return }
        if let rehearsal = rehearsal ?? (archive.rehearsalPrepared == true ? RehearsalAccounts.bundled : nil),
           (archive.sampleConversationVersion ?? 0) < 4 {
            guard change({ archive in
                let host = rehearsal.host
                let producer = rehearsal.producer
                let note = "I’d start with the wide shot so you can see the whole street. Want me to send you that cut?"
                let hostBio = "My favourite photos are usually the ones I took on the way home."
                let producerBio = "I edit clips on the train. Headphones help."
                if archive.rehearsalPrepared != true, archive.members[host.key] == nil, archive.members[producer.key] == nil {
                    let hostCard = PersonalCard(name: host.suggestedName, bio: hostBio, discoverable: true)
                    let producerCard = PersonalCard(name: producer.suggestedName, bio: producerBio, discoverable: true)
                    archive.members[host.key] = ListenerBook(card: hostCard, follows: [producer.key])
                    archive.members[producer.key] = ListenerBook(card: producerCard, follows: [host.key])
                    archive.letters.append(DeskLetter(from: producer.key, to: host.key,
                        body: note))
                }
                if archive.rehearsalPrepared == true {
                    let previousOpeners = [
                        "For the street video, should we open with the wide shot or the close-up? I can bring both cuts to the voice room.",
                        "I pencilled in eight bars of vinyl crackle before the Night Shift opener. Should I fade it under your first line or cut it on the downbeat?"
                    ]
                    if let index = archive.letters.firstIndex(where: {
                        $0.from == producer.key && $0.to == host.key && previousOpeners.contains($0.body)
                    }) {
                        archive.letters[index].body = note
                    }
                    if let name = archive.members[host.key]?.card.name, ["Night Shift Host", "Demo Creator", "Jules"].contains(name) { archive.members[host.key]?.card.name = host.suggestedName }
                    if let name = archive.members[producer.key]?.card.name, ["Mara · Demo Producer", "Mara"].contains(name) { archive.members[producer.key]?.card.name = producer.suggestedName }
                    if let bio = archive.members[host.key]?.card.bio, ["Sample host of the Night Shift rehearsal.", "Sample creator for short video posts.", "Street scenes and the details between takes."].contains(bio) { archive.members[host.key]?.card.bio = hostBio }
                    if let bio = archive.members[producer.key]?.card.bio, ["Sample producer for the Night Shift soundcheck.", "Sample collaborator for video edits and voice room topics.", "I cut short films and collect ideas for the next shoot."].contains(bio) { archive.members[producer.key]?.card.bio = producerBio }
                }
                archive.sampleConversationVersion = 4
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
        return removed("person", other) || mine.blocks.contains(other) || mine.reportedHosts?.contains(other) == true || archive.members[other]?.blocks.contains(me) == true
    }

    func profileCounts(for id: String, in lineup: Lineup) -> (following: Int, followers: Int) {
        // The first catalog shipped before it could include editorial follow relationships.
        // A new catalog can supply its own list, including an explicitly empty list.
        let originalConnections: [String: Set<String>] = [
            "ren": ["indi", "kit"], "indi": ["sol", "ren"], "sol": ["ren"], "kit": ["indi", "sol", "ren"]
        ]
        let catalogIDs = Set(lineup.hosts.map(\.id))
        func follows(of profile: HostCard) -> Set<String> {
            (profile.followingHostIDs.map { Set($0) } ?? originalConnections[profile.id] ?? [])
                .intersection(catalogIDs).subtracting([profile.id])
        }
        let out = archive.members[id]?.follows ?? lineup.hosts.first(where: { $0.id == id }).map(follows) ?? []
        var inbound = Set(archive.members.compactMap { $0.value.follows.contains(id) ? $0.key : nil })
        for host in lineup.hosts where archive.members[host.id] == nil && follows(of: host).contains(id) {
            inbound.insert(host.id)
        }
        return (out.filter { !hasBlock($0) }.count, inbound.filter { !hasBlock($0) }.count)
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
        (visibleBooths().map(\.program) + lineup.programs).filter { !mine.hidden.contains($0.id) && mine.blockedRooms?[$0.id] == nil && !removed("program", $0.id) && !hasBlock($0.hostID) }
    }

    func follow(_ id: String) {
        guard let me = actorID, me != id, !hasBlock(id) else { return }
        change { graph in
            guard var book = graph.members[me] else { return }
            if book.follows.remove(id) == nil {
                book.follows.insert(id)
                graph.members[id]?.events.append(DeskEvent(text: book.card.name + " followed you.", actor: me))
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

    func setSafetyBlock(_ id: String, blocked: Bool) async throws {
        guard let account = actorID, id != account else { throw StudioIssue("Open your account and try again.") }
        if id.hasPrefix("publisher.") {
            try await CommunityPublishing.setBlock(peer: String(id.dropFirst("publisher.".count)), blocked: blocked, account: account)
        }
        guard actorID == account else { throw StudioIssue("Your account changed.") }
        let ok = blocked ? block(id) : edit { $0.blocks.remove(id) }
        if !ok { throw StudioIssue("Could not update your blocked list. Please try again.") }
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

    // A room created in the personal studio keeps its original private audience.
    func isPrivateRoom(_ key: String) -> Bool {
        UUID(uuidString: key) != nil && archive.members.values.contains { $0.booths.contains { $0.id == key } }
    }

    @discardableResult func refreshThreads(_ keys: [String], details: Bool) async -> Bool {
        guard let account = actorID else { return false }
        let keys = Array(Set(keys.filter { !isPrivateRoom($0) }))
        if keys.isEmpty { return true }
        for start in stride(from: 0, to: keys.count, by: 64) {
            let batch = keys[start..<min(start + 64, keys.count)].filter { details || loadingDetails[$0] == nil }
            if batch.isEmpty { continue }
            let token = UUID()
            for key in batch {
                readVersions[key] = token
                if details { loadingDetails[key] = token }
            }
            defer { for key in batch where loadingDetails[key] == token { loadingDetails[key] = nil } }
            do {
                let values = try await CommunityPublishing.threads(batch, details: details, account: account)
                guard actorID == account, !Task.isCancelled else { return false }
                let results = Dictionary(uniqueKeysWithValues: values.map { ($0.thread, $0) })
                var changes = threads
                for key in batch where readVersions[key] == token {
                    var value = results[key]
                    if !details, let existing = threads[key]?.notes, value?.total != 0 { value?.notes = existing }
                    changes[key] = value
                }
                threads = changes
            } catch { return false }
        }
        return true
    }

    func isLiked(_ key: String) -> Bool { threads[key]?.mine == true || mine.likes.contains(key) }

    func likeCount(for key: String) -> Int {
        guard let snapshot = threads[key] else { return archive.members.values.filter { $0.likes.contains(key) }.count }
        return snapshot.hearts + snapshot.picked.filter { !hasBlock($0) }.count + (mine.likes.contains(key) && !snapshot.mine ? 1 : 0)
    }

    func toggleLike(_ key: String) {
        if isPrivateRoom(key) {
            edit { if !$0.likes.insert(key).inserted { $0.likes.remove(key) } }
            return
        }
        guard let account = actorID, pendingHearts.insert(key).inserted else { return }
        Task {
            defer { if actorID == account { pendingHearts.remove(key) } }
            if threads[key] == nil {
                guard await refreshThreads([key], details: true), actorID == account, threads[key] != nil else {
                    if actorID == account { notice = "Couldn’t load this post. Refresh and try again." }
                    return
                }
            }
            let next = !isLiked(key)
            if await writeInteraction(key, operation: next ? "like" : "unlike"), actorID == account {
                edit { if next { $0.likes.insert(key) } else { $0.likes.remove(key) } }
            }
        }
    }

    func writeInteraction(_ key: String, operation: String, item: UUID? = nil, text: String = "") async -> Bool {
        guard let account = actorID else { return false }
        if ["write", "edit"].contains(operation), !mayShare(text) { return false }
        do {
            try await CommunityPublishing.interact(thread: key, operation: operation, item: item,
                text: text, name: mine.card.name, account: account)
            guard actorID == account else { return false }
            if !(await refreshThreads([key], details: true)), actorID == account {
                notice = "Saved. Reopen the conversation to refresh."
            }
            return actorID == account
        } catch {
            if actorID == account { notice = error.localizedDescription }
            return false
        }
    }

    func cloudNotes(_ key: String) -> [MarginNote] {
        (threads[key]?.notes ?? []).compactMap { note in
            guard !mine.hiddenNotes.contains(note.id), !hasBlock(note.author), !removed("note", note.id.uuidString) else { return nil }
            return MarginNote(publicName: note.name, editorial: note.editorial, cloudOwned: note.own, id: note.id,
                              author: note.author, program: key, text: note.text, created: Date(timeIntervalSince1970: note.time))
        }
    }

    func notes(for program: String) -> [MarginNote] {
        let local = archive.notes.filter { $0.program == program && !mine.hiddenNotes.contains($0.id) && !removed("note", $0.id.uuidString) && !hasBlock($0.author) }
        return (local + cloudNotes(program)).sorted { $0.created < $1.created }
    }

    func commentCount(_ key: String) -> Int {
        let snapshot = threads[key]
        return notes(for: key).count + max(0, (snapshot?.total ?? 0) - (snapshot?.notes.count ?? 0))
    }

    func visibleLetters(with id: String) -> [DeskLetter] {
        guard let me = actorID, !hasBlock(id) else { return [] }
        return archive.letters.filter { !removed("message", $0.id.uuidString) && !mine.hiddenNotes.contains($0.id) && (($0.from == me && $0.to == id) || ($0.from == id && $0.to == me)) }
    }

    @discardableResult func send(to id: String, text: String, attachment: Attachment?) -> Bool {
        guard let me = actorID, mutual(id) else { notice = "Both people must follow each other to send a message."; return false }
        let body = String(text.trimmed.prefix(2000))
        guard !body.isEmpty || attachment != nil else { return false }
        guard mayShare(body) else { return false }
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
        guard let me = actorID, program.kind == .stage, (1...99).contains(quantity), program.hostID != me,
              programs(in: lineup).contains(where: { $0.id == program.id && $0.kind == .stage && $0.hostID == program.hostID }) else { return false }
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
