import AVFoundation
import SwiftUI

struct ProgramArtwork: View {
    let program: Program
    var cropAlignment: Alignment = .center
    var fit = false
    var extendBackdrop = false
    var feedCover = false
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    var body: some View {
        let owned = library.visibleBooths().first { $0.id == program.id }
        let localURL = owned?.performance.flatMap { MediaCabinet.url($0, poster: true) } ?? owned?.cover.flatMap { MediaCabinet.url($0) }
        let url = localURL ?? lineup.object(program.cover)
        MediaArtwork(url: url, plate: program.sleeve.artwork, missing: owned == nil && url == nil, fit: fit, cropAlignment: cropAlignment, extendBackdrop: extendBackdrop, feedCover: feedCover)
            .id(lineup.revision).clipped()
    }
}

struct HostPortrait: View {
    let host: HostCard
    var size: CGFloat = 48
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    var body: some View {
        let member = library.archive.members[host.id]
        let url = member?.card.avatar.flatMap { MediaCabinet.url($0) } ?? lineup.object(host.avatar)
        MediaArtwork(url: url, plate: "PortraitPlate", missing: member == nil && url == nil)
            .id(lineup.revision).frame(width: size, height: size).clipShape(Circle())
    }
}

struct ProgramRow: View {
    let program: Program
    @EnvironmentObject private var nav: DeskNavigation
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    var body: some View {
        Button { nav.push(.room(program.id)) } label: {
            HStack(spacing: 13) {
                ProgramArtwork(program: program).frame(width: 65, height: 65).clipShape(RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 4) {
                    Text(program.title).font(.headline)
                    let excerpt = program.kind == .booth ? program.roomTopic : program.caption
                    if !excerpt.isEmpty {
                        Text(excerpt).font(.subheadline).foregroundStyle(Ink.text).lineLimit(2)
                    }
                    Text([program.kind.label, library.host(program.hostID, in: lineup.list)?.name].compactMap { $0 }.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(Ink.subtle)
                }
                Spacer(minLength: 0)
                Glyph(name: "back", size: 12).rotationEffect(.degrees(180)).foregroundStyle(Ink.subtle)
            }.padding(10).paperCard(radius: 15).contentShape(Rectangle())
        }.buttonStyle(PaperPress())
    }
}

struct HostRow: View {
    let host: HostCard
    @EnvironmentObject private var nav: DeskNavigation
    @EnvironmentObject private var library: StudioLibrary
    var body: some View {
        HStack(spacing: 10) {
            Button { nav.push(.host(host.id)) } label: {
                HStack(spacing: 12) {
                    HostPortrait(host: host)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(host.name).font(.headline)
                        if !host.region.isEmpty { Text(host.region).hint() }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain)
            if host.id != library.actorID {
                ActionLink(library.mine.follows.contains(host.id) ? "Following" : "Follow", icon: .member) { library.follow(host.id) }
            }
        }
    }
}

struct DirectoryState: View {
    @EnvironmentObject private var lineup: LineupDesk
    var body: some View {
        if let issue = lineup.issue {
            VStack(alignment: .leading) { Text(issue).hint(); ActionLink("Retry lineup") { lineup.refresh() } }
        } else if lineup.loading { Text("Loading lineup…").hint() }
    }
}

struct VideoFeedPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var nav: DeskNavigation
    @State private var selection = "For you"
    @State private var profileSetup = false
    @State private var spotlightID: String?
    @State private var publicRevision = 0
    @State private var shuffleSeed = UInt64.random(in: .min ... .max)
    @State private var atTop = true
    @State private var headerVisible = false
    @State private var moderation: VideoOptions?
    @EnvironmentObject private var playback: PlaybackDesk
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let localMovies = Dictionary(uniqueKeysWithValues: library.visibleBooths().compactMap { booth -> (String, URL)? in
            guard booth.listed, library.archive.members[booth.program.hostID]?.card.discoverable == true,
                  let clip = booth.performance, clip.kind == .movie, let file = MediaCabinet.url(clip) else { return nil }
            return (booth.id, file)
        })
        let videos = library.programs(in: lineup.list).filter {
            ($0.kind == .clip || $0.kind == .stage) && (localMovies[$0.id] != nil || lineup.object($0.video) != nil) &&
                (selection != "Following" || library.mine.follows.contains($0.hostID))
        }
        let ranked = videos.map { post in
            var hash = Hasher()
            hash.combine(shuffleSeed)
            hash.combine(post.id)
            return (post, hash.finalize())
        }.sorted { $0.1 < $1.1 }.map(\.0)
        let selected = ranked.first(where: { $0.id == spotlightID }) ?? ranked.first
        let wall = Array(ranked.dropFirst()) + Array(ranked.prefix(1))
        let activeFeed = phase == .active && nav.tab == .feed && (nav.paths[.feed]?.isEmpty ?? true)
            && moderation == nil && !profileSetup
        return GeometryReader { viewport in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    feedHeader
                        .onGeometryChange(for: Bool.self) { $0.frame(in: .named("feedViewport")).minY >= -4 } action: { atTop = $0 }
                    DiscoveryShortcuts {
                        DiscoveryShortcut(title: "Share a moment", detail: "Photo or video", glyph: .feed, color: Ink.lilac) { nav.push(.publish) }
                        DiscoveryShortcut(title: "Find the words", detail: "AI captions", glyph: .topics, color: Ink.accent) { nav.push(.topic(.captions)) }
                    }
                    if let selected {
                        VStack(alignment: .leading, spacing: 0) {
                            FeaturedCarousel(posts: ranked, localMovies: localMovies, selection: $spotlightID,
                                             enabled: activeFeed && headerVisible && playback.active == nil)
                                .onGeometryChange(for: Bool.self) {
                                    let frame = $0.frame(in: .named("feedViewport"))
                                    let visible = max(0, min(frame.maxY, viewport.size.height) - max(frame.minY, 0))
                                    return visible > frame.height * 0.55
                                } action: { headerVisible = $0 }
                            FeedActions(post: selected, url: localMovies[selected.id] ?? lineup.object(selected.video))
                                .padding(.horizontal, 10).padding(.vertical, 2)
                        }.paperCard(radius: 22, edge: Ink.rule.opacity(0.65))
                    }
                    CommunityPosts(following: selection == "Following", revision: publicRevision)
                    DirectoryState()
                    if videos.isEmpty && !lineup.loading && lineup.issue == nil {
                        EmptyMessage(title: "No videos yet", detail: selection == "Following" ? "Follow a creator to see their videos here." : "Pull down to refresh.")
                        ActionLink("Find people", icon: .search) { nav.push(.search) }
                    }
                    if !wall.isEmpty {
                        SectionName("More clips")
                        VideoWall(posts: wall, localMovies: localMovies) { moderation = VideoOptions(post: $0) }
                    }
                    if library.mine.needsProfile == true { ActionLink("Set up your profile", icon: .member) { profileSetup = true } }
                }.frame(maxWidth: 760, alignment: .leading).pageMargins()
                    .frame(maxWidth: .infinity).padding(.top, 8).padding(.bottom, 20)
            }
            .coordinateSpace(name: "feedViewport")
            .refreshable {
                publicRevision += 1
                await lineup.reload()
                await library.refreshThreads(lineup.list.programs.map(\.id), details: false)
                remix()
            }
            .task(id: activeFeed && atTop && playback.active == nil && !voiceOver) {
                guard activeFeed, atTop, playback.active == nil, !voiceOver else { return }
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(60)) } catch { return }
                    publicRevision += 1
                    await lineup.reload(background: true)
                    guard !Task.isCancelled else { return }
                    remix()
                }
            }
        }
        .background { Ink.ground.ignoresSafeArea(.container) }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: selection) { _, _ in remix() }
        .onChange(of: activeFeed) { _, active in if active { publicRevision += 1 } }
        .studioSheet(item: $moderation) { VideoOptionsPanel(post: $0.post) }
        .studioSheet(isPresented: $profileSetup) { ProfileEditor(welcome: true) }
    }

    private func remix() {
        shuffleSeed = .random(in: .min ... .max)
        spotlightID = nil
    }

    private var feedHeader: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3)) : AnyLayout(HStackLayout(spacing: 5))
        return layout {
            HStack(spacing: 16) {
                ForEach(["For you", "Following"], id: \.self) { tab in
                    Button { selection = tab } label: {
                        Text(tab).font(.system(.headline, design: .rounded).weight(tab == selection ? .bold : .medium))
                            .foregroundStyle(tab == selection ? Ink.text : Ink.subtle)
                            .frame(minHeight: 44)
                            .overlay(alignment: .bottomLeading) {
                                if tab == selection { Capsule().fill(Ink.accent).frame(width: 22, height: 3) }
                            }
                    }.buttonStyle(PaperPress()).accessibilityAddTraits(tab == selection ? .isSelected : [])
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 3) {
                GlyphButton(name: "search", label: "Search") { nav.push(.search) }
            }
        }
    }
}

private struct DiscoveryShortcuts<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder var content: () -> Content

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        layout { content() }
    }
}

private struct DiscoveryShortcut: View {
    let title: String
    let detail: String
    let glyph: PaperGlyph
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Glyph(name: glyph.rawValue, size: 29)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline.bold())
                    Text(detail).font(.caption)
                }
            }
            .multilineTextAlignment(.leading).foregroundStyle(Ink.onAccent)
            .padding(13).frame(maxWidth: .infinity, alignment: .leading)
            .background(color, in: RoundedRectangle(cornerRadius: 17))
        }.buttonStyle(PaperPress())
    }
}

private struct VideoWall: View {
    let posts: [Program]
    let localMovies: [String: URL]
    let options: (Program) -> Void
    @EnvironmentObject private var lineup: LineupDesk
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var availableWidth: CGFloat = 360

    var body: some View {
        let columns = typeSize.isAccessibilitySize ? 1 : max(1, min(3, Int((availableWidth + 12) / 151)))
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: columns), spacing: 20) {
            ForEach(posts) { post in
                if let url = localMovies[post.id] ?? lineup.object(post.video) {
                    VideoTile(post: post, url: url) { options(post) }
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { availableWidth = $0 }
    }
}

private struct VideoTile: View {
    let post: Program
    let url: URL
    let options: () -> Void
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var nav: DeskNavigation
    @EnvironmentObject private var playback: PlaybackDesk

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.aspectRatio(0.78, contentMode: .fit)
                .overlay {
                    Button { nav.push(.video(post.id)) } label: {
                        ZStack {
                            ProgramArtwork(program: post, feedCover: true)
                            if playback.active == url {
                                FeedFilm(player: playback.player)
                            }
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("Open " + post.title)
                }
                .clipShape(RoundedRectangle(cornerRadius: 15))
                .overlay(alignment: .bottomLeading) { playButton.padding(.leading, 6) }
                .overlay(alignment: .topTrailing) {
                    if post.hostID != library.actorID {
                        Button(action: options) {
                            Text("More").font(.caption.bold()).foregroundStyle(.white)
                                .padding(.horizontal, 7).padding(.vertical, 4)
                                .background(Ink.mediaShade.opacity(0.85), in: Capsule())
                                .frame(width: 44, height: 44).contentShape(Rectangle())
                        }.buttonStyle(PaperPress()).accessibilityLabel("Report or block")
                    }
                }
            HStack(spacing: 7) {
                if let host = library.host(post.hostID, in: lineup.list) {
                    Button { nav.push(.host(host.id)) } label: {
                        HostPortrait(host: host, size: 32).frame(minWidth: 44, minHeight: 44)
                    }.buttonStyle(PaperPress()).accessibilityLabel("View " + host.name)
                }
                Button { nav.push(.video(post.id)) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(post.title).font(.system(.headline, design: .rounded).bold())
                        if let host = library.host(post.hostID, in: lineup.list) {
                            Text(host.name).font(.caption).foregroundStyle(Ink.subtle)
                        }
                    }.multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }.buttonStyle(PaperPress())
            }.padding(.top, 7)
            if !post.caption.isEmpty {
                Text(post.caption).font(.subheadline).foregroundStyle(Ink.subtle)
                    .lineLimit(3).fixedSize(horizontal: false, vertical: true)
            }
            VideoReactions(post: post) { nav.push(.comments(post.id)) }
        }.foregroundStyle(Ink.text)
            .onDisappear { if playback.active == url { playback.stop() } }
    }

    private var playButton: some View {
        let playing = playback.active == url && playback.playing
        return Button { playback.toggle(url) } label: {
            HStack(spacing: 4) {
                if playing { Text("Pause") } else { Glyph(name: "play", size: 13) }
                if let part = post.durationLabel {
                    Text(part).monospacedDigit()
                }
            }.font(.caption.bold()).foregroundStyle(.white).padding(6)
                .background(Ink.mediaShade.opacity(0.86), in: Capsule())
                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(PaperPress()).accessibilityLabel((playing ? "Pause " : "Play ") + post.title)
    }
}

private struct FeaturedCarousel: View {
    let posts: [Program]
    let localMovies: [String: URL]
    @Binding var selection: String?
    let enabled: Bool
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var typeSize
    @GestureState private var dragging = false
    @State private var automatic = true
    @State private var preview: AVPlayer?

    private var current: String { posts.first(where: { $0.id == selection })?.id ?? posts.first?.id ?? "" }
    private var moving: Bool { enabled && automatic && !reduceMotion && !voiceOver && !dragging }
    private var movie: URL? {
        guard let post = posts.first(where: { $0.id == current }) else { return nil }
        return localMovies[current] ?? lineup.object(post.video)
    }

    var body: some View {
        if let post = posts.first(where: { $0.id == current }) {
            VStack(alignment: .leading, spacing: 0) {
                TabView(selection: Binding(get: { current }, set: { selection = $0 })) {
                    ForEach(posts) { page in
                        Button { nav.push(.video(page.id)) } label: {
                            ZStack {
                                ProgramArtwork(program: page, feedCover: true)
                                if moving && page.id == current, let preview {
                                    FeedFilm(player: preview)
                                }
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain).tag(page.id).accessibilityLabel("Open " + page.title)
                    }
                }.tabViewStyle(.page(indexDisplayMode: .never))
                    .aspectRatio(1.5, contentMode: .fit).clipped()
                    .simultaneousGesture(DragGesture(minimumDistance: 12).updating($dragging) { _, state, _ in state = true })
                    .overlay(alignment: .bottomTrailing) {
                        if !reduceMotion && !voiceOver {
                            Button { automatic.toggle() } label: {
                                Text(automatic ? "Pause preview" : "Play preview").font(.caption.bold())
                                    .padding(.horizontal, 9).padding(.vertical, 5)
                                    .background(Ink.mediaShade.opacity(0.88), in: Capsule()).frame(minHeight: 44)
                            }.accessibilityLabel(automatic ? "Pause preview and rotation" : "Resume preview and rotation")
                                .foregroundStyle(.white).buttonStyle(.plain).padding(.trailing, 8)
                        }
                    }
                let infoLayout = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
                infoLayout {
                    Button { nav.push(.video(post.id)) } label: {
                        Text(post.title).font(.system(.title2, design: .rounded).bold()).multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    if let host = library.host(post.hostID, in: lineup.list) {
                        Button { nav.push(.host(host.id)) } label: {
                            HStack(spacing: 6) { HostPortrait(host: host, size: 24); Text(host.name).font(.caption.bold()) }
                                .frame(minHeight: 44)
                        }
                    }
                }.padding(.horizontal, 13).padding(.top, 4).buttonStyle(PaperPress())
                if !post.caption.isEmpty {
                    Text(post.caption).font(.subheadline).lineSpacing(2).foregroundStyle(Ink.text)
                        .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.bottom, 12)
                }
            }
            .background(Ink.selected)
            .task(id: moving ? movie : nil) {
                preview?.pause()
                preview?.replaceCurrentItem(with: nil)
                preview = nil
                guard moving, let movie else { return }
                let player = AVPlayer(url: movie)
                player.isMuted = true
                preview = player
                player.play()
                for _ in 0..<15 {
                    do { try await Task.sleep(for: .seconds(1)) } catch { return }
                    let time = player.currentTime().seconds
                    let end = player.currentItem?.duration.seconds ?? .nan
                    if time >= 6 || (end.isFinite && end > 0 && time >= end - 0.1) { break }
                }
                guard !Task.isCancelled, posts.count > 1,
                      let index = posts.firstIndex(where: { $0.id == current }) else { return }
                withAnimation(.easeInOut(duration: 0.32)) { selection = posts[(index + 1) % posts.count].id }
            }.onDisappear {
                preview?.pause()
                preview?.replaceCurrentItem(with: nil)
                preview = nil
            }
        }
    }
}

private struct FeedActions: View {
    let post: Program
    let url: URL?
    @EnvironmentObject private var nav: DeskNavigation
    @EnvironmentObject private var library: StudioLibrary
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                reactions
                Spacer(minLength: 12)
                sharing
            }
            VStack(alignment: .leading, spacing: 2) {
                reactions
                sharing
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.buttonStyle(.plain).foregroundStyle(Ink.text)
    }

    private var reactions: some View {
        VideoReactions(post: post) { nav.push(.comments(post.id)) }
    }

    private var sharing: some View {
        HStack(spacing: 12) {
            if let url {
                ShareLink(item: url) {
                    Glyph(name: "share", size: 22)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }.accessibilityLabel("Share clip")
            }
            ActionLink(library.mine.follows.contains(post.hostID) ? "Following" : "Follow", icon: .member) { library.follow(post.hostID) }
                .fixedSize(horizontal: true, vertical: false)
                .disabled(post.hostID == library.actorID)
        }
    }
}

struct VideoReactions: View {
    let post: Program
    let comments: () -> Void
    var body: some View { ThreadReactions(key: post.id, comments: comments) }
}

struct ThreadReactions: View {
    let key: String
    let comments: () -> Void
    @EnvironmentObject private var library: StudioLibrary

    var body: some View {
        let liked = library.isLiked(key)
        let likes = library.likeCount(for: key)
        let count = library.commentCount(key)
        let loaded = library.threads[key] != nil || library.isPrivateRoom(key)
        FlowChoices(spacing: 6, lineSpacing: 0) {
            Button { library.toggleLike(key) } label: {
                HStack(spacing: 4) {
                    Glyph(name: "heart", size: 17).saturation(liked ? 1 : 0)
                    Text(loaded ? likes.formatted() : "–").monospacedDigit()
                }.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }.disabled(library.pendingHearts.contains(key)).accessibilityLabel(liked ? "Unlike" : "Like").accessibilityValue(loaded ? "\(likes) likes" : "Count unavailable")
                .accessibilityAddTraits(liked ? .isSelected : [])
            Button(action: comments) {
                HStack(spacing: 4) {
                    Glyph(name: "messages", size: 17)
                    Text(loaded ? count.formatted() : "–").monospacedDigit()
                }.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }.accessibilityLabel("Comments").accessibilityValue(loaded ? count.formatted() : "Count unavailable")
        }.font(.subheadline.weight(.semibold)).buttonStyle(PaperPress())
    }
}

struct VideoOptions: Identifiable {
    let post: Program
    var id: String { post.id }
}

struct VideoOptionsPanel: View {
    let post: Program
    private enum Step { case options, report, block }
    @State private var step = Step.options

    var body: some View {
        switch step {
        case .options:
            Page("Post options") {
                Text(post.title).font(.title2.bold())
                RowAction(title: "Report this post") { step = .report }
                RowAction(title: "Block this creator") { step = .block }
            }.presentationDetents([.medium, .large])
        case .report: ReportPanel(target: .program(post.id), backAction: { step = .options })
        case .block: BlockPerson(id: post.hostID, backAction: { step = .options })
        }
    }
}

struct RoomsPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var nav: DeskNavigation
    @State private var scope = "All"
    @State private var query = ""
    @State private var searching = false
    @FocusState private var searchFocus: Bool

    var body: some View {
        let available = library.programs(in: lineup.list).filter { $0.kind == .booth && library.matchesDiscoveryHost($0, in: lineup.list) }
        let rooms = available.filter { room in
            if !["All", "Following", "Saved"].contains(scope), scope != room.genre { return false }
            if scope == "Saved", !library.mine.saves.contains(room.id) { return false }
            if scope == "Following", !library.mine.follows.contains(room.hostID) { return false }
            let fields = [room.title, room.roomTopic, room.genre, library.host(room.hostID, in: lineup.list)?.name ?? ""] + (room.tags ?? [])
            return query.trimmed.isEmpty || fields.contains { $0.localizedCaseInsensitiveContains(query.trimmed) }
        }
        let genres = Set(available.map(\.genre))
        let categories = ["All", "Following", "Saved"] + genres.subtracting(["All", "Following", "Saved", ""]).sorted()
        Page("Voice rooms", back: false) {
            let visits = library.mine.roomVisits ?? [:]
            let recent = available.filter { visits[$0.id] != nil }.max { (visits[$0.id] ?? .distantPast) < (visits[$1.id] ?? .distantPast) }
            DiscoveryShortcuts {
                DiscoveryShortcut(title: "Start a room", detail: "Pick a topic", glyph: .mic, color: Ink.coral) { nav.push(.createRoom) }
                if let recent {
                    DiscoveryShortcut(title: "Return to room", detail: recent.title, glyph: .messages, color: Ink.lilac) { nav.push(.room(recent.id)) }
                } else {
                    DiscoveryShortcut(title: "Find a room", detail: "Browse topics", glyph: .messages, color: Ink.lilac) { nav.push(.roomDirectory(nil)) }
                }
            }
            HStack(spacing: 6) {
                Text("Explore rooms").font(.system(.title2, design: .rounded).bold()).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 2)
                ActionLink("Rankings") { nav.push(.rankings) }
                GlyphButton(name: "search", label: searching ? "Close room search" : "Search rooms", selected: searching) {
                    searching.toggle()
                    if !searching { query = "" }
                }
            }
            if searching {
                TextField("Room, topic or host", text: $query).entryStyle().focused($searchFocus)
                    .onAppear { searchFocus = true }.submitLabel(.search)
            }
            ChoiceStrip(options: categories, choice: $scope)
            DirectoryState()
            if lineup.extraRoomsUnavailable { ActionLink("Reload additional rooms") { lineup.refresh() } }
            if !rooms.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(minimum: 0), spacing: 12), GridItem(.flexible(minimum: 0))],
                          alignment: .leading, spacing: 16) {
                    ForEach(rooms) { room in
                        Button { nav.push(.room(room.id)) } label: { RoomCoverCard(room: room) }
                            .buttonStyle(PaperPress()).accessibilityIdentifier("room.card." + room.id)
                    }
                }
            } else if !lineup.loading && lineup.issue == nil {
                Text(query.trimmed.isEmpty ? (scope == "Saved" ? "Rooms you save will appear here." : scope == "Following" ? "Follow a host to find their rooms here." : "There are no rooms to explore yet.") : "No rooms match your search.")
                    .hint().padding(.vertical, 16)
            }
            RowAction(title: "Browse all rooms") { nav.push(.roomDirectory(nil)) }
        }.refreshable { await lineup.reload() }
            .onChange(of: categories) { _, next in if !next.contains(scope) { scope = "All" } }
    }
}

struct RoomCoverCard: View {
    let room: Program
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let people = library.roomLineup(room, in: lineup.list)
        let motionEnabled = !reduceMotion
        return VStack(alignment: .leading, spacing: 0) {
            Color.clear.aspectRatio(1.32, contentMode: .fit)
                .overlay { ProgramArtwork(program: room, cropAlignment: .top) }
                .overlay(alignment: .bottomLeading) {
                    Text(room.genre).font(.caption2.bold()).foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 4)
                        .background(Ink.mediaShade.opacity(0.88), in: Capsule()).padding(8)
                }.clipped()
            VStack(alignment: .leading, spacing: 8) {
                Text(room.title).font(.system(.headline, design: .rounded).bold())
                    .foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
                Text(room.roomTopic).font(.caption).foregroundStyle(Ink.subtle)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { portraits(people); total(people.count) }
                    VStack(alignment: .leading, spacing: 4) { portraits(people); total(people.count) }
                }.accessibilityElement(children: .ignore)
                    .accessibilityLabel("Hosts and guests: " + people.map(\.name).joined(separator: ", "))
                Text(room.openSeatLabel).font(.caption).foregroundStyle(Ink.subtle)
            }.padding(11).frame(maxWidth: .infinity, alignment: .leading)
        }.multilineTextAlignment(.leading).paperCard(radius: 18, edge: Ink.rule.opacity(0.55))
            .scrollTransition(.interactive, axis: .vertical) { card, phase in
                card.scaleEffect(motionEnabled && !phase.isIdentity ? 0.98 : 1)
            }
    }

    private func total(_ count: Int) -> some View {
        Text(count == 1 ? "1 host" : "\(count) on lineup")
            .font(.caption.weight(.semibold)).foregroundStyle(Ink.link)
    }

    private func portraits(_ people: [HostCard]) -> some View {
        HStack(spacing: -7) {
            ForEach(people.prefix(3)) { person in
                HostPortrait(host: person, size: 25)
                    .overlay { Circle().strokeBorder(Ink.panel, lineWidth: 2) }
            }
        }
    }
}

/// Motion belongs to the printed stage, independently of the room roster.
struct RoomPrintBackdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = true

    var body: some View {
        GeometryReader { bounds in
            ZStack {
                if !reduceMotion && visible && scenePhase == .active {
                    PhaseAnimator([false, true]) { lifted in
                        printArt.scaleEffect(lifted ? 1.10 : 1.04, anchor: .topTrailing)
                            .offset(y: lifted ? -3 : 0)
                    } animation: { _ in .easeInOut(duration: 3.6) }
                } else { printArt.scaleEffect(1.04, anchor: .topTrailing) }
                LinearGradient(stops: [.init(color: Ink.mediaShade.opacity(0.32), location: 0),
                                       .init(color: .clear, location: 0.36),
                                       .init(color: Ink.mediaShade.opacity(0.69), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }.frame(width: bounds.size.width, height: bounds.size.height).clipped()
        }
        .onGeometryChange(for: Bool.self) { geometry in
            guard let viewport = geometry.bounds(of: .scrollView) else { return true }
            return viewport.intersects(CGRect(origin: .zero, size: geometry.size))
        } action: { visible = $0 }
        .accessibilityHidden(true).allowsHitTesting(false)
    }

    private var printArt: some View {
        Rectangle().fill(.clear).overlay { StudioArt(name: "RooftopRoom") }.clipped()
    }
}

struct ListeningChart: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    var body: some View {
        let programs = library.programs(in: lineup.list).filter { (library.mine.orders[$0.id]?.history.count ?? 0) > 0 }
            .sorted { (library.mine.orders[$0.id]?.history.count ?? 0) > (library.mine.orders[$1.id]?.history.count ?? 0) }
        Page("Listening chart") {
            if programs.isEmpty { EmptyMessage(title: "Your first rotation", detail: "Finish a running order to see your rooms ranked by completed takes.") }
            ForEach(programs) { program in
                ProgramRow(program: program)
                Text("\(library.mine.orders[program.id]?.history.count ?? 0) completed takes").hint()
            }
        }
    }
}
