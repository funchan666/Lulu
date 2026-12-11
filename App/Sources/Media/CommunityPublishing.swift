import Foundation

struct CommunityPost: Decodable, Identifiable {
    let id: UUID
    let author: UUID
    let display_name: String
    let caption: String
    let ext: String
    let created: String
    let state: String
    var movie: Bool { ext != "jpg" }
    var folder: String { id.uuidString.lowercased() }
    var media: String { folder + "/media." + ext }
    var cover: String { movie ? folder + "/cover.jpg" : media }
    var authorKey: String { "publisher." + author.uuidString.lowercased() }
}

@MainActor enum CommunityPublishing {
    struct Session: Codable {
        struct User: Codable { let id: UUID }
        let user: User
        let access_token: String
        let refresh_token: String
        let expires_at: TimeInterval
    }
    static let bucket = "lulu-posts"
    private static let uploadSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 600
        config.urlCache = nil
        config.httpShouldSetCookies = false
        return URLSession(configuration: config)
    }()
    private static var closing: Set<String> = []
    private static var renewing: [String: Task<Session, Error>] = [:]

    static func saved(_ account: String) throws -> Session? {
        guard let bytes = try ProtectedRecord.load("publisher." + account), !bytes.isEmpty else { return nil }
        return try JSONDecoder().decode(Session.self, from: bytes)
    }

    private static func session(_ account: String) async throws -> Session {
        guard !closing.contains(account) else { throw StudioIssue("Account deletion is in progress.") }
        return try await obtainSession(account)
    }

    private static func obtainSession(_ account: String) async throws -> Session {
        let bytes = try ProtectedRecord.load("publisher." + account)
        guard bytes?.isEmpty != true else { throw StudioIssue("This publishing account was closed.") }
        let old = try bytes.map { try JSONDecoder().decode(Session.self, from: $0) }
        if let old, old.expires_at > Date().timeIntervalSince1970 + 180 { return old }
        if let pending = renewing[account] { return try await pending.value }
        let renewal = Task { @MainActor in
            let route = old == nil ? "auth/v1/signup" : "auth/v1/token?grant_type=refresh_token"
            let body: [String: Any] = old.map { ["refresh_token": $0.refresh_token] } ?? [:]
            let data = try await send(route, body: body)
            let value = try JSONDecoder().decode(Session.self, from: data)
            if let old, old.user.id != value.user.id { throw StudioIssue("Publisher identity changed. Try again.") }
            try ProtectedRecord.save(JSONEncoder().encode(value), as: "publisher." + account)
            return value
        }
        renewing[account] = renewal
        defer { renewing[account] = nil }
        return try await renewal.value
    }

    private static func send(_ route: String, method: String = "POST", token: String? = nil,
                             body: [String: Any]? = nil, file: URL? = nil, mime: String? = nil) async throws -> Data {
        guard let url = URL(string: route, relativeTo: StudioConfiguration.projectURL.appendingPathComponent("", isDirectory: true))?.absoluteURL,
              url.host == StudioConfiguration.projectURL.host else { throw StudioIssue("Invalid publishing address.") }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = file == nil ? 30 : 180
        request.setValue(StudioConfiguration.publishableKey, forHTTPHeaderField: "apikey")
        if let token { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        request.setValue(mime ?? "application/json", forHTTPHeaderField: "Content-Type")
        let result: (Data, URLResponse)
        if let file {
            request.setValue("true", forHTTPHeaderField: "x-upsert")
            result = try await uploadSession.upload(for: request, fromFile: file)
        } else {
            if let body { request.httpBody = try JSONSerialization.data(withJSONObject: body) }
            result = try await StudioHTTP.session.data(for: request)
        }
        guard let response = result.1 as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            let message = (try? JSONSerialization.jsonObject(with: result.0) as? [String: Any])?["message"] as? String
            if message?.contains("Daily posting limit") == true { throw StudioIssue("You’ve reached today’s post limit. Try again tomorrow.") }
            if message?.contains("Slow down") == true { throw StudioIssue("Give others a moment before posting again.") }
            if message?.contains("Invalid message") == true { throw StudioIssue("Please revise this message before sharing.") }
            if message?.contains("Report limit") == true { throw StudioIssue("You’ve reached the daily report limit. For urgent concerns, contact support.") }
            if message?.contains("Posting suspended") == true { throw StudioIssue("Posting is suspended for this account. Contact support to appeal.") }
            throw StudioIssue("The service could not complete this request. Please try again.")
        }
        return result.0
    }

    struct ThreadNote: Decodable {
        let id: UUID
        let author, name, text: String
        let time: TimeInterval
        let editorial, own: Bool
    }

    struct ThreadSnapshot: Decodable {
        let thread: String
        let hearts: Int
        let picked: [String]
        let mine: Bool
        let total: Int
        var notes: [ThreadNote]
    }

    static func threads(_ keys: [String], details: Bool, account: String) async throws -> [ThreadSnapshot] {
        let token = try await session(account).access_token
        let bytes = try await send("rest/v1/rpc/lulu_threads", token: token,
                                   body: ["keys": keys, "details": details])
        return try JSONDecoder().decode([ThreadSnapshot].self, from: bytes)
    }

    static func interact(thread: String, operation: String, item: UUID?, text: String, name: String, account: String) async throws {
        if ["write", "edit"].contains(operation),
           let reason = CommunityText.objection(in: name) ?? CommunityText.objection(in: text) {
            throw StudioIssue(reason)
        }
        let token = try await session(account).access_token
        var body = ["k": thread, "op": operation, "content": text, "nickname": String(name.prefix(80))]
        body["item"] = item?.uuidString
        _ = try await send("rest/v1/rpc/lulu_thread_act", token: token, body: body)
    }

    static func posts(account: String, own: Bool = false, after: CommunityPost? = nil) async throws -> [CommunityPost] {
        if own, try saved(account) == nil { return [] }
        let token = try await session(account).access_token
        return try await posts(own: own, after: after, token: token)
    }

    private static func posts(own: Bool, after: CommunityPost?, token: String) async throws -> [CommunityPost] {
        var body: [String: Any] = ["own": own]
        if let after { body["before_time"] = after.created; body["before_id"] = after.folder }
        let data = try await send("rest/v1/rpc/lulu_post_list", token: token, body: body)
        return try JSONDecoder().decode([CommunityPost].self, from: data)
    }

    static func links(for posts: [CommunityPost], account: String) async throws -> [String: URL] {
        struct Signed: Decodable { let path: String?; let signedURL: String? }
        let paths = Set(posts.filter { $0.state == "published" }.flatMap { [$0.media, $0.cover] })
        guard !paths.isEmpty else { return [:] }
        let token = try await session(account).access_token
        let data = try await send("storage/v1/object/sign/" + bucket, token: token,
                                  body: ["paths": Array(paths), "expiresIn": 300])
        var links: [String: URL] = [:]
        for item in try JSONDecoder().decode([Signed].self, from: data) {
            if let path = item.path, paths.contains(path), let value = item.signedURL,
               value.hasPrefix("/object/sign/" + bucket + "/"),
               let url = URL(string: StudioConfiguration.projectURL.absoluteString + "/storage/v1" + value) {
                links[path] = url
            }
        }
        return links
    }

    static func publish(_ pick: PickedMedia, name: String, caption: String, account: String) async throws {
        try await publish(file: pick.file, poster: pick.poster, kind: pick.kind, postID: pick.id,
                          name: name, caption: caption, account: account)
    }

    static func submitCopy(of post: SleevePost, name: String, account: String) async throws {
        guard post.media.owner == account, let file = MediaCabinet.url(post.media) else {
            throw StudioIssue("This private post is unavailable.")
        }
        try await publish(file: file, poster: MediaCabinet.url(post.media, poster: true), kind: post.media.kind,
                          postID: post.id, name: name, caption: post.caption, account: account)
    }

    private static func publish(file: URL, poster: URL?, kind: AttachmentKind, postID: UUID,
                                name: String, caption: String, account: String) async throws {
        guard !caption.trimmed.isEmpty else { throw StudioIssue("Add a caption before publishing.") }
        if let reason = CommunityText.objection(in: name) ?? CommunityText.objection(in: caption) {
            throw StudioIssue(reason)
        }
        let ext = kind == .image ? "jpg" : file.pathExtension.lowercased()
        let types = ["jpg": "image/jpeg", "mov": "video/quicktime", "mp4": "video/mp4", "m4v": "video/x-m4v"]
        guard let mime = types[ext] else { throw StudioIssue("Choose a JPEG, MP4, MOV or M4V file.") }
        guard (try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? Int.max) <= 52_428_800 else {
            throw StudioIssue("Choose a photo or video smaller than 50 MB.")
        }
        let token = try await session(account).access_token
        let id = postID.uuidString.lowercased()
        let finish = ["post_id": id, "body_text": caption]
        _ = try await send("rest/v1/rpc/lulu_post_reserve", token: token,
                           body: ["post_id": id, "ext": ext, "display_name": String(name.prefix(80)), "caption": caption])
        // A retry may arrive after the server committed but before the phone received its response.
        if (try? await send("rest/v1/rpc/lulu_post_publish", token: token, body: finish)) != nil { return }
        let prefix = "storage/v1/object/" + bucket + "/" + id + "/"
        _ = try await send(prefix + "media." + ext, token: token, file: file, mime: mime)
        if let poster { _ = try await send(prefix + "cover.jpg", token: token, file: poster, mime: "image/jpeg") }
        try Task.checkCancellation()
        _ = try await send("rest/v1/rpc/lulu_post_publish", token: token, body: finish)
    }

    static func remove(_ post: CommunityPost, account: String) async throws {
        let token = try await session(account).access_token
        try await remove(post, token: token)
    }

    private static func remove(_ post: CommunityPost, token: String) async throws {
        _ = try await send("rest/v1/rpc/lulu_post_remove", token: token, body: ["post_id": post.folder, "finish": false])
        _ = try await send("storage/v1/object/" + bucket, method: "DELETE", token: token, body: ["prefixes": Array(Set([post.media, post.cover]))])
        _ = try await send("rest/v1/rpc/lulu_post_remove", token: token, body: ["post_id": post.folder, "finish": true])
    }

    struct Receipt: Decodable, Identifiable {
        let ticket: UUID
        let category: String
        let status: String
        var id: UUID { ticket }
        var label: String {
            switch status {
            case "in_review": return "Under review"
            case "action_taken": return "Action taken"
            case "closed": return "Review complete"
            default: return "Received"
            }
        }
    }

    static func submitReport(account: String, kind: String, subject: String, category: String,
                             detail: String, excerpt: String) async throws -> UUID {
        let token = try await session(account).access_token
        let data = try await send("rest/v1/rpc/lulu_safety_report", token: token, body: [
            "kind": kind, "subject": subject, "category": category, "detail": detail, "excerpt": excerpt
        ])
        return try JSONDecoder().decode(UUID.self, from: data)
    }

    static func receipts(account: String) async throws -> [Receipt] {
        guard try saved(account) != nil else { return [] }
        let token = try await session(account).access_token
        let data = try await send("rest/v1/rpc/lulu_my_reports", token: token, body: [:])
        return try JSONDecoder().decode([Receipt].self, from: data)
    }

    static func setBlock(peer: String, blocked: Bool, account: String) async throws {
        let token = try await session(account).access_token
        _ = try await send("rest/v1/rpc/lulu_set_block", token: token, body: ["peer": peer, "blocked": blocked])
    }

    struct RemoteBlock: Decodable { let peer: UUID; let name: String }
    static func blockedCreators(account: String) async throws -> [RemoteBlock] {
        guard try saved(account) != nil else { return [] }
        let token = try await session(account).access_token
        let data = try await send("rest/v1/rpc/lulu_my_blocks", token: token, body: [:])
        return try JSONDecoder().decode([RemoteBlock].self, from: data)
    }

    static func localMasks() async throws -> Set<String> {
        let data = try await send("rest/v1/rpc/lulu_local_masks", body: [:])
        return try JSONDecoder().decode(Set<String>.self, from: data)
    }

    struct Removal: Decodable { let kind: String; let subject: String }
    static func catalogCopy() async throws -> [String: String] {
        struct Entry: Decodable { let id, body: String }
        let bytes = try await send("rest/v1/rpc/lulu_catalog_copy", body: [:])
        let entries = try JSONDecoder().decode([Entry].self, from: bytes)
        return Dictionary(entries.map { ($0.id, $0.body) }, uniquingKeysWith: { _, latest in latest })
    }

    static func catalogRemovals() async throws -> [Removal] {
        let data = try await send("rest/v1/rpc/lulu_catalog_removals", body: [:])
        return try JSONDecoder().decode([Removal].self, from: data)
    }

    static func close(_ account: String) async throws {
        guard closing.insert(account).inserted else { throw StudioIssue("Account deletion is already in progress.") }
        defer { closing.remove(account) }
        if let pending = renewing[account] { _ = try await pending.value }
        if try saved(account) != nil {
            while true {
                let token = try await obtainSession(account).access_token
                let page = try await posts(own: true, after: nil, token: token)
                guard !page.isEmpty else { break }
                for post in page { try await remove(post, token: token) }
            }
            let token = try await obtainSession(account).access_token
            _ = try await send("rest/v1/rpc/lulu_publisher_close", token: token, body: [:])
        }
        // A late refresh from the old screen must never create a replacement publisher.
        try ProtectedRecord.save(Data(), as: "publisher." + account)
    }
}
