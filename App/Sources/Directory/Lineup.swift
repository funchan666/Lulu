import Foundation
import Network
import SwiftUI

enum ProgramKind: String, Codable, CaseIterable {
    case stage, booth, clip, photo
    var label: String {
        switch self { case .stage: return "Video stage"; case .booth: return "Voice room"; case .clip: return "Short film"; case .photo: return "Photo" }
    }
}

enum Sleeve: String, Codable, CaseIterable {
    case headphones, tape, microphone, vinyl
    var artwork: String { "Sleeve-" + rawValue }
}

struct HostCard: Codable, Identifiable, Hashable {
    let id: String
    var name: String
    var bio: String
    var region: String
    var language: String
    var avatar: String?
    var portrait: String?
    var gallery: [String]?
    var age: Int?
    var gender: String?
}

struct ReplayCue: Codable, Identifiable, Hashable {
    let id: String
    let second: Int
    let hostID: String
    let text: String
}

struct SeatCredit: Codable, Hashable {
    let number: Int
    let hostID: String
}

struct PublishedStanding: Codable, Hashable {
    let group: String
    let hostID: String
    let stamps: Int
}

struct RoomSeat: Identifiable {
    let number: Int
    var occupant: String?
    var id: Int { number }
}

struct Program: Codable, Identifiable, Hashable {
    let id: String
    var hostID: String
    var title: String
    var kind: ProgramKind
    var genre: String
    var summary: String
    var sleeve: Sleeve
    var cover: String?
    var video: String?
    var seats: Int
    var tags: [String]?
    var goal: Int?
    var replay: [ReplayCue]?
    var creditedSeats: [SeatCredit]?
    var editorialCopy: String?

    var caption: String {
        if let editorialCopy, !editorialCopy.isEmpty { return editorialCopy }
        return durationLabel == nil ? summary : ""
    }

    var durationLabel: String? {
        guard let part = summary.components(separatedBy: " · ").last,
              part.range(of: #"^\d+:\d{2}$"#, options: .regularExpression) != nil else { return nil }
        return part
    }

    var roomTopic: String { editorialCopy ?? summary }

    var roomSeats: [RoomSeat] {
        var positions = (0..<max(0, min(12, seats))).map { RoomSeat(number: $0 + 1) }
        for credit in creditedSeats ?? [] where credit.number > 0 && credit.number <= positions.count {
            positions[credit.number - 1].occupant = credit.hostID
        }
        if !positions.contains(where: { $0.occupant == hostID }),
           let firstOpen = positions.firstIndex(where: { $0.occupant == nil }) {
            positions[firstOpen].occupant = hostID
        }
        return positions
    }

    var openSeatCount: Int { roomSeats.filter { $0.occupant == nil }.count }

    var openSeatLabel: String {
        switch openSeatCount {
        case 0: return "No open seats"
        case 1: return "1 open seat"
        default: return "\(openSeatCount) open seats"
        }
    }

}

struct Lineup: Codable {
    let version: Int
    var hosts: [HostCard]
    var programs: [Program]
    var standings: [PublishedStanding]?
    static let empty = Lineup(version: 1, hosts: [], programs: [])

    func checked() throws -> Self {
        let hostIDs = Set(hosts.map(\.id))
        guard version == 1, hostIDs.count == hosts.count,
              Set(programs.map(\.id)).count == programs.count,
              hosts.allSatisfy({ Self.validID($0.id) && !$0.name.trimmed.isEmpty }),
              programs.allSatisfy({ Self.validID($0.id) && hostIDs.contains($0.hostID) && !$0.title.trimmed.isEmpty && (1...12).contains($0.seats) })
        else { throw StudioIssue("The lineup could not be read. Check the catalog and try again.") }
        for program in programs {
            let cues = program.replay ?? []
            let seats = program.creditedSeats ?? []
            guard Set(cues.map(\.id)).count == cues.count,
                  cues.allSatisfy({ $0.second >= 0 && hostIDs.contains($0.hostID) && !$0.text.trimmed.isEmpty }),
                  Set(seats.map(\.number)).count == seats.count,
                  seats.allSatisfy({ (1...program.seats).contains($0.number) && hostIDs.contains($0.hostID) }) else {
                throw StudioIssue("The room credits could not be read.")
            }
        }
        let board = standings ?? []
        guard Set(board.map { $0.group + "/" + $0.hostID }).count == board.count,
              board.allSatisfy({ ["all", "stage", "booth"].contains($0.group) && hostIDs.contains($0.hostID) && $0.stamps >= 0 })
        else { throw StudioIssue("The published rankings could not be read.") }
        return self
    }

    private static func validID(_ id: String) -> Bool {
        !id.isEmpty && id.count <= 100 && UUID(uuidString: id) == nil && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }
}

struct CoinOffer: Codable, Identifiable {
    let id: String
    let productID: String
    let coins: Int
    let plannedUSD: String
    var bonusCoins: Int?
}

struct StudioConfiguration: Decodable {
    static let projectURL = URL(string: "https://gzgkpzsyyydwcyndxlyf.supabase.co")!
    static let publishableKey = "sb_publishable_nwsrvAHyJCcwsLXCxKrsjA_VhYACMyD"
    let mediaRoot: String
    let websiteURL: String
    let termsURL: String
    let privacyURL: String
    static let offersURL = projectURL.appendingPathComponent("storage/v1/object/public/lulu-media/studio-ui-v1/offers-v1.json")

    private static let bundled: StudioConfiguration? = {
        guard let url = Bundle.main.url(forResource: "StudioConfiguration", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }()
    static var readable: Bool { bundled != nil }
    static let current = bundled ?? Self(mediaRoot: "", websiteURL: "", termsURL: "", privacyURL: "")

    static func https(_ value: String) -> URL? {
        guard let parts = URLComponents(string: value), parts.scheme == "https", parts.host?.isEmpty == false,
              parts.user == nil, parts.password == nil else { return nil }
        return parts.url
    }
}

struct StudioIssue: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

enum StudioHTTP {
    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 16
        config.timeoutIntervalForResource = 50
        config.httpShouldSetCookies = false
        return URLSession(configuration: config)
    }()

    static func bytes(at url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw StudioIssue("This item is unavailable. Try again.")
        }
        return data
    }
}

@MainActor final class LineupDesk: ObservableObject {
    @Published private(set) var list = Lineup.empty
    @Published private(set) var loading = true
    @Published private(set) var issue: String?
    @Published private(set) var extraRoomsUnavailable = false
    @Published private(set) var connected = true
    @Published private(set) var revision = 0
    private var request: Task<Void, Never>?
    private var copyByProgram: [String: String] = [:]
    private let network = NWPathMonitor()

    init() {
        network.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in self?.setNetwork(online) }
        }
        network.start(queue: DispatchQueue(label: "studio.lulu.connectivity"))
        refresh()
    }

    func object(_ key: String?) -> URL? {
        guard let key, let root = StudioConfiguration.https(StudioConfiguration.current.mediaRoot), root.query == nil, root.fragment == nil,
              !key.hasPrefix("/"), !key.contains("%"), !key.contains("\\"), !key.contains(":"),
              !key.contains("?"), !key.contains("#") else { return nil }
        let parts = key.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else { return nil }
        return parts.reduce(root) { $0.appendingPathComponent(String($1)) }
    }

    func refresh(background: Bool = false) {
        request?.cancel()
        loading = !background || list.programs.isEmpty
        issue = nil
        extraRoomsUnavailable = false
        if !background { revision += 1 }
        request = Task {
            do {
                guard StudioConfiguration.readable else { throw StudioIssue("The studio configuration could not be read.") }
                guard connected else { throw StudioIssue("The lineup is offline. Reconnect and retry.") }
                guard let url = object("lineup.json") else { throw StudioIssue("The media address could not be read.") }
                async let copyRequest = try? CommunityPublishing.catalogCopy()
                let data = try await StudioHTTP.bytes(at: url)
                var current = try JSONDecoder().decode(Lineup.self, from: data).checked()
                let removals = try await CommunityPublishing.catalogRemovals()
                let removedHosts = Set(removals.filter { $0.kind == "host" }.map(\.subject))
                let removedPrograms = Set(removals.filter { $0.kind == "program" }.map(\.subject))
                func allowed(_ program: Program) -> Bool { !removedPrograms.contains(program.id) && !removedHosts.contains(program.hostID) }
                current.hosts.removeAll { removedHosts.contains($0.id) }
                current.programs = current.programs.filter(allowed)
                current.standings?.removeAll { removedHosts.contains($0.hostID) }
                let copy = await copyRequest ?? copyByProgram
                try Task.checkCancellation()
                copyByProgram = copy
                for i in current.programs.indices {
                    current.programs[i].editorialCopy = copy[current.programs[i].id]
                    current.programs[i].creditedSeats?.removeAll { removedHosts.contains($0.hostID) }
                    current.programs[i].replay?.removeAll { removedHosts.contains($0.hostID) }
                }
                try Task.checkCancellation()
                list = current
                loading = false
                if let roomsURL = object("voice-rooms-v1.json") {
                    do {
                        let bytes = try await StudioHTTP.bytes(at: roomsURL)
                        let rooms = try JSONDecoder().decode([Program].self, from: bytes)
                        var expanded = current
                        let published = Set(current.programs.map(\.id))
                        expanded.programs += rooms.filter { $0.kind == .booth && allowed($0) && !published.contains($0.id) }.map { room in
                            var room = room
                            room.editorialCopy = copy[room.id]
                            room.creditedSeats?.removeAll { removedHosts.contains($0.hostID) }
                            room.replay?.removeAll { removedHosts.contains($0.hostID) }
                            return room
                        }
                        let checked = try expanded.checked()
                        try Task.checkCancellation()
                        list = checked
                    } catch {
                        guard !Task.isCancelled else { return }
                        extraRoomsUnavailable = true
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                if !background { list = .empty }
                issue = error.localizedDescription
                loading = false
            }
        }
    }

    func reload(background: Bool = false) async {
        if !background || !loading { refresh(background: background) }
        await request?.value
    }

    private func setNetwork(_ online: Bool) {
        guard online != connected else { return }
        connected = online
        list = .empty
        refresh()
    }

    deinit { request?.cancel(); network.cancel() }
}
