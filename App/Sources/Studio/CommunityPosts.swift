import SwiftUI

struct CommunityPosts: View {
    var own = false
    var following = false
    var revision = 0
    var emptyFeed = false
    @EnvironmentObject private var nav: DeskNavigation
    @State private var receivedPage = false
    @State private var appending = false
    @EnvironmentObject private var library: StudioLibrary
    @State private var rows: [CommunityPost] = []
    @State private var links: [String: URL] = [:]
    @State private var linkDates: [String: Date] = [:]
    @State private var authorID: UUID?
    @State private var pageCursor: CommunityPost?
    @State private var more = false
    @State private var busy = false
    @State private var failure: String?
    @State private var discussion: CommunityPost?
    @State private var authorAfterDiscussion: String?
    @State private var acting: CommunityPost?
    @State private var option = "Options"
    @State private var sending = false
    @State private var actionIssue: String?
    @State private var loadID = UUID()

    var body: some View {
        let visible = rows.filter { own || ((!following || library.mine.follows.contains($0.authorKey)) &&
            !library.hasBlock($0.authorKey) && !library.mine.hidden.contains($0.folder)) }
        VStack(alignment: .leading, spacing: 12) {
            if own {
                FlowChoices {
                    SectionName("Your submissions")
                    ActionLink(busy ? "Refreshing…" : "Refresh status") { Task { await load(reset: true) } }
                        .disabled(busy)
                }
            } else if !visible.isEmpty { SectionName("Community posts") }
            ForEach(visible) { row in card(row) }
            if let failure {
                Text(failure).hint()
                ActionLink("Retry public posts") { Task { await load(reset: true) } }
            } else if !receivedPage && (own || emptyFeed) {
                ResourceActivity(own ? "Loading your posts…" : "Loading community posts…")
            } else if appending {
                ResourceActivity("Loading more posts…")
            } else if more {
                ActionLink("Load more posts") { Task { await load(reset: false) } }.disabled(busy)
            } else if receivedPage && visible.isEmpty {
                if own {
                    Text("Photos and videos you submit for review will appear here.").hint()
                } else if emptyFeed {
                    EmptyMessage(title: "No posts yet", detail: following ? "Follow a creator to see their posts here." : "Pull down to refresh.")
                    ActionLink("Find people", icon: .search) { nav.push(.search) }
                }
            }
        }
        .task(id: revision) { await load(reset: true) }
        .task(id: library.actorID) {
            guard let account = library.actorID else { return }
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(215))
                    let ticket = loadID
                    let current = rows
                    let urls = try await CommunityPublishing.links(for: current, account: account)
                    guard !Task.isCancelled, account == library.actorID else { return }
                    guard ticket == loadID else { continue }
                    updateLinks(urls, for: current)
                } catch { if Task.isCancelled { return } }
            }
        }
        .studioSheet(item: $discussion, onDismiss: {
            if let author = authorAfterDiscussion { nav.push(.host(author)); authorAfterDiscussion = nil }
        }) { post in
            ProgramDiscussion(id: post.folder, publicPost: post, coverURL: links[post.cover],
                              videoURL: post.movie ? links[post.media] : nil, openHost: { authorAfterDiscussion = $0; discussion = nil })
        }
        .studioSheet(item: $acting) { post in
            if option == "Report" {
                ReportPanel(target: .post(post), backAction: { option = "Options" })
            } else if option == "Block" {
                BlockPerson(id: post.authorKey, backAction: { option = "Options" })
            } else {
                Page(isMine(post) ? "Manage post" : "Post options") {
                    if isMine(post) {
                        Text("Delete this post and its uploaded media?").font(.headline)
                        Button("Delete public post") {
                            perform {
                                guard let me = library.actorID else { return }
                                try await CommunityPublishing.remove(post, account: me)
                            }
                        }.buttonStyle(ConsoleButton()).disabled(sending)
                    } else {
                        SectionName(post.display_name)
                        ActionLink(library.mine.follows.contains(post.authorKey) ? "Unfollow" : "Follow") {
                            library.follow(post.authorKey); acting = nil
                        }
                        RowAction(title: "Report post") { option = "Report" }
                        RowAction(title: "Block this creator") { option = "Block" }
                    }
                    if sending { Text("Saving…").hint() }
                    if let actionIssue { Text(actionIssue).hint() }
                }.interactiveDismissDisabled(sending)
            }
        }
    }

    private func card(_ post: CommunityPost) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(post.display_name).font(.headline)
                    Text(post.movie ? "Video" : "Photo").font(.caption).foregroundStyle(Ink.subtle)
                }
                Spacer(minLength: 4)
                ActionLink(isMine(post) ? "Manage" : "More") { actionIssue = nil; option = "Options"; acting = post }
            }.padding(.horizontal, 14).padding(.vertical, 4)
            if post.state == "published" {
                if links[post.cover] != nil, links[post.media] != nil {
                    PublishedPostMedia(cover: links[post.cover], movie: post.movie ? links[post.media] : nil)
                } else {
                    Text("Media unavailable").hint().padding(.horizontal, 14)
                }
            } else {
                Text(post.state == "in_review" ? "Awaiting review" : post.state == "rejected" ? "Not approved" : post.state == "pending" ? "Unpublished upload" : "Deletion pending").hint()
                    .padding(.horizontal, 14).padding(.vertical, 8)
                if own, post.state == "rejected" {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Include this post ID if you appeal the decision.").hint()
                        Text(post.folder).font(.caption).textSelection(.enabled)
                        ActionLink("Contact support") { nav.push(.feedback) }
                    }.padding(.horizontal, 14)
                }
            }
            if !post.caption.isEmpty {
                Text(post.caption).font(.body).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14).padding(.vertical, 12)
            }
            if post.state == "published" {
                ThreadReactions(key: post.folder) { discussion = post }
                    .padding(.horizontal, 12)
            }
        }.paperCard(radius: 17, edge: Ink.rule.opacity(0.45))
    }

    private func isMine(_ post: CommunityPost) -> Bool {
        own || authorID == post.author
    }

    private func perform(_ action: @escaping @MainActor () async throws -> Void) {
        guard !sending else { return }
        sending = true; actionIssue = nil
        Task { @MainActor in
            defer { sending = false }
            do { try await action(); acting = nil; await load(reset: true) }
            catch { actionIssue = error.localizedDescription }
        }
    }

    private func updateLinks(_ urls: [String: URL], for posts: [CommunityPost]) {
        for post in posts where post.state == "published" {
            links[post.cover] = urls[post.cover]
            links[post.media] = urls[post.media]
            linkDates[post.folder] = urls[post.cover] == nil || urls[post.media] == nil ? nil : Date()
        }
        if !own {
            rows.removeAll { $0.state == "published" && (links[$0.cover] == nil || links[$0.media] == nil) }
        }
    }

    private func load(reset: Bool) async {
        guard let account = library.actorID, reset || !busy else { return }
        let ticket = UUID(); loadID = ticket
        busy = true
        appending = !reset
        failure = nil
        defer { if ticket == loadID { busy = false; appending = false } }
        do {
            let page = try await CommunityPublishing.posts(account: account, own: own, after: reset ? nil : pageCursor)
            let cutoff = Date().addingTimeInterval(-210)
            let needed = page.filter { (linkDates[$0.folder] ?? .distantPast) < cutoff || links[$0.media] == nil || links[$0.cover] == nil }
            let urls = try await CommunityPublishing.links(for: needed, account: account)
            try Task.checkCancellation()
            guard ticket == loadID, library.actorID == account else { return }
            authorID = (try? CommunityPublishing.saved(account))?.user.id
            if reset {
                rows = page
                let keys = Set(page.flatMap { [$0.media, $0.cover] })
                links = links.filter { keys.contains($0.key) }
                let folders = Set(page.map(\.folder))
                linkDates = linkDates.filter { folders.contains($0.key) }
            }
            else {
                let known = Set(rows.map(\.id))
                rows += page.filter { !known.contains($0.id) }
            }
            updateLinks(urls, for: needed)
            pageCursor = page.last
            receivedPage = true
            more = page.count == 24
            await library.refreshThreads(page.filter { $0.state == "published" }.map(\.folder), details: false)
        } catch {
            if !Task.isCancelled && ticket == loadID { failure = error.localizedDescription }
        }
    }
}

struct PublishedPostMedia: View {
    let cover: URL?
    let movie: URL?
    @EnvironmentObject private var playback: PlaybackDesk
    @State private var aspect: CGFloat = 1
    @State private var playingURL: URL?

    var body: some View {
        let ownsPlayer = playingURL != nil && playback.active == playingURL
        Color.clear.aspectRatio(aspect, contentMode: .fit).frame(maxHeight: 460)
            .frame(maxWidth: .infinity)
            .overlay {
                ZStack {
                    MediaArtwork(url: cover, plate: "Sleeve-tape", missing: cover == nil,
                                 fit: movie == nil, extendBackdrop: movie == nil, feedCover: movie != nil) { size in
                        guard size.width > 0, size.height > 0 else { return }
                        aspect = min(2.1, max(0.78, size.width / size.height))
                    }
                    if movie != nil, ownsPlayer {
                        FeedFilm(player: playback.player)
                    }
                }
            }.clipped()
            .overlay(alignment: .bottomLeading) {
                if let movie {
                    Button {
                        let source = ownsPlayer ? (playingURL ?? movie) : movie
                        playingURL = source
                        playback.toggle(source)
                    } label: {
                        VideoCoverControlLabel(playing: ownsPlayer && playback.canPause, buffering: ownsPlayer && playback.buffering)
                    }.buttonStyle(PaperPress())
                        .accessibilityLabel(ownsPlayer && playback.canPause ? "Pause video" : "Play video")
                        .padding(.leading, 8)
                }
            }
            .onChange(of: movie) { _, new in
                if new == nil, let playingURL, playback.active == playingURL { playback.stop() }
            }
            .onDisappear { if let playingURL, playback.active == playingURL { playback.stop() } }
    }
}
