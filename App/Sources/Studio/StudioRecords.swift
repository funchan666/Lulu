import Foundation

struct PersonalCard: Codable, Equatable {
    var name: String
    var bio = ""
    var region = ""
    var interests: [String] = []
    var birthday: String?
    var gender: String?
    var language: String?
    var searchableDetails: Bool?
    var discoverable = false
    var avatar: Attachment?
}

enum AttachmentKind: String, Codable { case image, movie, sound }

struct Attachment: Codable, Hashable {
    let owner: String
    let file: String
    let kind: AttachmentKind
    let poster: String?
    var added: Date?
}

struct SleevePost: Codable, Identifiable {
    var id = UUID()
    var caption: String
    var media: Attachment
    var submittedCopy: Bool?
    var created = Date()
}

struct BoothDraft: Codable, Identifiable {
    var program: Program
    var id: String { program.id }
    var cover: Attachment?
    var performance: Attachment?
    var listed = false
    var seat: Int?
}

struct RunningOrder: Codable, Identifiable {
    struct Cue: Codable, Identifiable {
        var id = UUID()
        var label: String
        var seconds: Int
    }
    struct Take: Codable, Identifiable {
        var id = UUID()
        var ended: Date
        var elapsed: Int
        var cueCount: Int
    }
    var id: String
    var title: String
    var cues: [Cue]
    var started: Date?
    var cueStarted: Date?
    var position = 0
    var history: [Take] = []

    static func forRoom(_ program: Program) -> Self {
        Self(id: program.id, title: program.title, cues: [
            Cue(label: "Introduce " + program.title, seconds: 30),
            Cue(label: program.genre == "Open mic" ? "First reading" : "Listen together", seconds: 120),
            Cue(label: "Sign off", seconds: 20)])
    }
}

struct MarginNote: Codable, Identifiable {
    var publicName: String?
    var editorial: Bool?
    var cloudOwned: Bool?
    var id = UUID()
    var author: String
    var program: String
    var text: String
    var created = Date()
}

struct DeskLetter: Codable, Identifiable {
    var id = UUID()
    var from: String
    var to: String
    var body: String
    var attachment: Attachment?
    var sent = Date()
}

struct DeskEvent: Codable, Identifiable {
    var id = UUID()
    var text: String
    var actor: String?
    var date = Date()
    var displayText: String {
        let oldEnding = " followed you on this device."
        guard actor != nil, text.hasSuffix(oldEnding) else { return text }
        return String(text.dropLast(oldEnding.count)) + " followed you."
    }
    var read = false
}

struct CoinEntry: Codable, Identifiable {
    let id: String
    var delta: Int
    var reason: String
    var date = Date()
}

struct LocalReport: Codable, Identifiable {
    var id = UUID()
    var subject: String
    var reason: String
    var time = Date()
}

struct ListenerBook: Codable {
    var card: PersonalCard
    var follows: Set<String> = []
    var blocks: Set<String> = []
    var blockedRooms: [String: String]?
    var likes: Set<String> = []
    var saves: Set<String> = []
    var hidden: Set<String> = []
    var hiddenNotes: Set<UUID> = []
    var reports: [LocalReport] = []
    var booths: [BoothDraft] = []
    var orders: [String: RunningOrder] = [:]
    var posts: [SleevePost] = []
    var album: [Attachment] = []
    var soundtracks: [String: Attachment] = [:]
    var lettersRead: Set<UUID> = []
    var drafts: [String: String] = [:]
    var events: [DeskEvent] = []
    var checkIns: [Date] = []
    var coins: [CoinEntry] = []
    var stamps: [String: Int] = [:]
    var impressions: [String: [String]] = [:]
    var feedback: [String] = []
    // Optional additions preserve archives written by the first version.
    var preferences: [String: Bool]?
    var clearedThrough: [String: Date]?
    var roomVisits: [String: Date]?
    var likedPhotos: Set<String>?
    var setupMedia: [String: Attachment]?
    // Retained for older archives and for cleanup when an account is deleted.
    var callAttempts: [LocalCallAttempt]?
    var reportedHosts: Set<String>?
    var directoryFilter: DiscoveryFilter?
    var needsProfile: Bool?
    func preference(_ key: String, default fallback: Bool = false) -> Bool {
        preferences?[key] ?? fallback
    }
    var balanceLabel: String { preference("hideBalance") ? "Balance hidden" : "\(balance.formatted()) coins" }
    var balance: Int { coins.reduce(0) { $0 + $1.delta } }
    var studioVisits: Int { checkIns.count + orders.values.reduce(0) { $0 + $1.history.count } }
    var listeningLevel: Int { 1 + studioVisits / 5 }
}

struct StudioArchive: Codable {
    var members: [String: ListenerBook] = [:]
    var rehearsalPrepared: Bool?
    var sampleConversationVersion: Int?
    var airMessages: [MarginNote]?
    var deliveries: [StampDelivery]?
    var notes: [MarginNote] = []
    var letters: [DeskLetter] = []
}

struct StampDelivery: Codable, Identifiable {
    var id = UUID()
    let sender: String
    let host: String
    let room: String
    let stampID: String
    let quantity: Int
    var date = Date()
}

struct LocalCallAttempt: Codable, Identifiable {
    var id = UUID()
    let peer: String
    let kind: String
    var date = Date()
}

enum RoomStamp: String, CaseIterable, Identifiable {
    case sideA, encore, nightOwl, paperTicket, requestSlip, blueWax, backbeat, airwave
    var id: String { rawValue }
    var name: String {
        switch self { case .sideA: return "Side A"; case .encore: return "Encore"; case .nightOwl: return "Night owl"
        case .paperTicket: return "Paper ticket"; case .requestSlip: return "Request slip"; case .blueWax: return "Blue wax"
        case .backbeat: return "Backbeat"; case .airwave: return "Airwave" }
    }
    var cost: Int {
        switch self { case .sideA: return 5; case .encore: return 12; case .nightOwl: return 24
        case .paperTicket, .requestSlip: return 0; case .blueWax: return 18; case .backbeat: return 32; case .airwave: return 48 }
    }
    var artwork: String {
        switch self { case .sideA: return "Sleeve-tape"; case .encore: return "Sleeve-microphone"; case .nightOwl, .airwave: return "Sleeve-headphones"
        case .paperTicket, .requestSlip: return "Sleeve-tape"; case .blueWax, .backbeat: return "Sleeve-vinyl" }
    }
}
