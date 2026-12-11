import AVFoundation
import SwiftUI

struct ProgramArtwork: View {
    let program: Program
    var cropAlignment: Alignment = .center
    var fit = false
    var extendBackdrop = false
    var feedCover = false
    var thumbnailWidth: Int? = nil
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    var body: some View {
        let owned = library.visibleBooths().first { $0.id == program.id }
        let localURL = owned?.performance.flatMap { MediaCabinet.url($0, poster: true) } ?? owned?.cover.flatMap { MediaCabinet.url($0) }
        let url = localURL ?? lineup.artworkURL(program.cover)
        MediaArtwork(url: url, plate: program.sleeve.artwork, missing: owned == nil && url == nil, fit: fit, cropAlignment: cropAlignment, extendBackdrop: extendBackdrop, feedCover: feedCover, thumbnailWidth: thumbnailWidth)
            .clipped()
    }
}

struct HostPortrait: View {
    let host: HostCard
    var size: CGFloat = 48
    @Environment(\.displayScale) private var scale
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    var body: some View {
        let member = library.archive.members[host.id]
        let url = member?.card.avatar.flatMap { MediaCabinet.url($0) } ?? lineup.artworkURL(host.avatar)
        let pixels = size * scale
        let thumbnail = [96, 192, 384].first { CGFloat($0) >= pixels }
        MediaArtwork(url: url, plate: "PortraitPlate", missing: member == nil && url == nil, thumbnailWidth: thumbnail)
            .frame(width: size, height: size).clipShape(Circle())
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
                FollowButton(isFollowing: library.mine.follows.contains(host.id)) { library.follow(host.id) }
            }
        }
    }
}

struct DirectoryState: View {
    @EnvironmentObject private var lineup: LineupDesk
    var activity = "Loading the lineup…"
    var showActivity = true
    var includeExtraRooms = false

    var body: some View {
        if let issue = lineup.issue {
            VStack(alignment: .leading) { Text(issue).hint(); ActionLink("Retry lineup") { lineup.refresh() } }
        } else if includeExtraRooms && lineup.extraRoomsUnavailable {
            ActionLink("Retry additional rooms") { lineup.refresh() }
        } else if showActivity && lineup.loading {
            ResourceActivity(activity)
        }
    }
}

struct VideoFeedPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var nav: DeskNavigation
    @State private var selection = "For you"
    @State private var genre: String?
    @State private var profileSetup = false
    @State private var spotlightID: String?
    @State private var showingCreators = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var publicRevision = 0
    @State private var shuffleSeed = UInt64.random(in: .min ... .max)
    @State private var atTop = true
    @State private var headerVisible = false
    @State private var moderation: VideoOptions?
    @EnvironmentObject private var playback: PlaybackDesk
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    var body: some View {
        let localMovies = Dictionary(uniqueKeysWithValues: library.visibleBooths().compactMap { booth -> (String, URL)? in
            guard booth.listed, library.archive.members[booth.program.hostID]?.card.discoverable == true,
                  let clip = booth.performance, clip.kind == .movie, let file = MediaCabinet.url(clip) else { return nil }
            return (booth.id, file)
        })
        let videos = library.programs(in: lineup.list).filter {
            ($0.kind == .clip || $0.kind == .stage) && (localMovies[$0.id] != nil || lineup.recordingURL($0.video) != nil) &&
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
        let genres = Set(videos.map(\.genre).filter { !$0.isEmpty }).sorted()
        let activeGenre = genre.flatMap { genres.contains($0) ? $0 : nil }
        let filteredWall = wall.filter { activeGenre == nil || $0.genre == activeGenre }
        let activeFeed = phase == .active && nav.tab == .feed && (nav.paths[.feed]?.isEmpty ?? true)
            && moderation == nil && !profileSetup
        return GeometryReader { viewport in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    feedHeader
                        .onGeometryChange(for: Bool.self) { $0.frame(in: .named("feedViewport")).minY >= -4 } action: { atTop = $0 }
                    Button { nav.push(.search) } label: {
                        HStack {
                            Text("Search clips or creators").font(.subheadline).foregroundStyle(Ink.subtle)
                            Spacer()
                            Glyph(name: "search", size: 16)
                        }.padding(.horizontal, 14).frame(minHeight: 44)
                            .background(Ink.mediaShade.opacity(0.76), in: Capsule())
                            .overlay { Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 1) }
                    }.buttonStyle(PaperPress())
                    if videos.isEmpty && !lineup.catalogReady && lineup.loading && lineup.issue == nil {
                        Ink.panel.aspectRatio(typeSize.isAccessibilitySize ? 1.25 : 1.92, contentMode: .fit)
                            .overlay(alignment: .bottomLeading) {
                                ResourceActivity("Loading featured clips…").padding(14)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    } else if lineup.issue != nil {
                        DirectoryState(showActivity: false)
                    }
                    if let selected {
                        VStack(alignment: .leading, spacing: 0) {
                            FeaturedCarousel(posts: ranked, localMovies: localMovies, selection: $spotlightID,
                                             enabled: activeFeed && headerVisible && playback.active == nil) { post in
                                moderation = VideoOptions(post: post)
                            }
                                .onGeometryChange(for: Bool.self) {
                                    let frame = $0.frame(in: .named("feedViewport"))
                                    let visible = max(0, min(frame.maxY, viewport.size.height) - max(frame.minY, 0))
                                    return visible > frame.height * 0.55
                                } action: { headerVisible = $0 }
                            FeedActions(post: selected, url: localMovies[selected.id] ?? lineup.recordingURL(selected.video))
                                .padding(.horizontal, 10).padding(.vertical, 2)
                        }.paperCard(radius: 16, edge: .clear)
                    }
                    creatorRail(filteredWall, startingAt: selected?.id)
                    VStack(alignment: .leading, spacing: 0) {
                        ChoiceStrip(options: ["For you", "Following"], choice: $selection)
                        if genres.count > 1 {
                            ChoiceStrip(options: ["All"] + genres.filter { $0 != "All" },
                                        choice: Binding(get: { activeGenre ?? "All" }, set: { genre = $0 == "All" ? nil : $0 }),
                                        pills: true)
                        }
                    }
                    if activeGenre == nil {
                        CommunityPosts(following: selection == "Following", revision: publicRevision,
                                       emptyFeed: videos.isEmpty && lineup.catalogReady && lineup.issue == nil)
                    }
                    if !filteredWall.isEmpty {
                        VideoWall(posts: filteredWall, localMovies: localMovies) { moderation = VideoOptions(post: $0) }
                    }
                    if library.mine.needsProfile == true { ActionLink("Set up your profile", icon: .member) { profileSetup = true } }
                }.frame(maxWidth: 760, alignment: .leading).pageMargins(compact: true)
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
        .background { TabBackdrop() }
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
        TabHeading(title: "Video feed") {
            CreateAction(title: "Post") { nav.push(.publish) }
        }
    }

    private func creatorRail(_ posts: [Program], startingAt featuredID: String?) -> some View {
        let start = posts.firstIndex { $0.id == featuredID } ?? posts.startIndex
        var seen = Set<String>()
        var creators: [HostCard] = []
        for index in posts.indices {
            let author = posts[(start + index) % posts.count].hostID
            guard author != library.actorID, seen.insert(author).inserted,
                  let host = library.host(author, in: lineup.list) else { continue }
            creators.append(host)
            if creators.count == 4 { break }
        }
        return VStack(alignment: .leading, spacing: 4) {
            FlowChoices {
                ActionLink("Frame press", icon: .feed) { nav.push(.framePress(nil)) }
                if !creators.isEmpty {
                    ActionLink(showingCreators ? "Hide creators" : "Creators", icon: .member) {
                        showingCreators.toggle()
                    }
                    .accessibilityValue(showingCreators ? "Expanded" : "Collapsed")
                }
            }
            if showingCreators {
                FlowChoices {
                    ForEach(creators) { person in
                        Button { nav.push(.host(person.id)) } label: {
                            HostPortrait(host: person, size: 36).frame(width: 44, height: 44)
                        }.buttonStyle(PaperPress()).accessibilityLabel("View " + person.name)
                    }
                }
            }
        }
    }
}

private struct VideoWall: View {
    let posts: [Program]
    let localMovies: [String: URL]
    let options: (Program) -> Void
    @EnvironmentObject private var lineup: LineupDesk
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.displayScale) private var scale
    @State private var availableWidth: CGFloat = 360

    var body: some View {
        let columns = typeSize.isAccessibilitySize ? 1 : max(1, min(3, Int((availableWidth + 12) / 151)))
        let tilePixels = (availableWidth - CGFloat(columns - 1) * 12) / CGFloat(columns) * scale
        let width = [384, 480, 640].first { CGFloat($0) >= tilePixels }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: columns), spacing: 20) {
            ForEach(posts) { post in
                if let url = localMovies[post.id] ?? lineup.recordingURL(post.video) {
                    VideoTile(post: post, url: url, thumbnailWidth: width) { options(post) }
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { availableWidth = $0 }
    }
}

private struct VideoTile: View {
    let post: Program
    let url: URL
    let thumbnailWidth: Int?
    let options: () -> Void
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    @EnvironmentObject private var playback: PlaybackDesk

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.aspectRatio(0.78, contentMode: .fit)
                .overlay {
                    Button { nav.push(.video(post.id)) } label: {
                        ZStack {
                            ProgramArtwork(program: post, feedCover: true, thumbnailWidth: thumbnailWidth)
                            if playback.active == url {
                                FeedFilm(player: playback.player)
                            }
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("Open " + post.title)
                }
                .clipped()
                .overlay(alignment: .bottomLeading) { playButton.padding(.leading, 6) }
                .overlay(alignment: .topTrailing) {
                    if post.hostID != library.actorID {
                        PostOptionsButton(action: options)
                    }
                }
            VStack(alignment: .leading, spacing: 0) {
                Button { nav.push(.video(post.id)) } label: {
                    Text(post.title).font(.subheadline.weight(.bold))
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }.buttonStyle(PaperPress())
                if !post.caption.isEmpty {
                    Text(post.caption).font(.caption).foregroundStyle(Ink.subtle)
                        .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                }
                Divider().overlay(Ink.rule.opacity(0.5))
                VideoReactions(post: post) { nav.push(.comments(post.id)) }
            }.padding(.horizontal, 10)
        }.foregroundStyle(Ink.text).paperCard(radius: 14, edge: Ink.rule.opacity(0.45))
            .onDisappear { if playback.active == url { playback.stop() } }
    }

    private var playButton: some View {
        let playing = playback.active == url && playback.canPause
        return Button { playback.toggle(url) } label: {
            VideoCoverControlLabel(playing: playing, buffering: playback.active == url && playback.buffering)
        }.buttonStyle(PaperPress()).accessibilityLabel((playing ? "Pause " : "Play ") + post.title)
    }
}

private struct PostOptionsButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("More").font(.caption.bold()).foregroundStyle(.white)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(Ink.mediaShade.opacity(0.85), in: Capsule())
                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(PaperPress()).accessibilityLabel("Report or block")
    }
}

private struct FeaturedCarousel: View {
    let posts: [Program]
    let localMovies: [String: URL]
    @Binding var selection: String?
    let enabled: Bool
    let options: (Program) -> Void
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var typeSize
    @GestureState private var dragging = false
    @State private var preview: AVPlayer?

    private var current: String { posts.first(where: { $0.id == selection })?.id ?? posts.first?.id ?? "" }
    private var moving: Bool { enabled && !reduceMotion && !voiceOver && !dragging }
    private var movie: URL? {
        guard let post = posts.first(where: { $0.id == current }) else { return nil }
        return localMovies[current] ?? lineup.recordingURL(post.video)
    }

    var body: some View {
        if let index = posts.firstIndex(where: { $0.id == current }) {
            let post = posts[index]
            let nearby = Set(posts[max(0, index - 1)...min(posts.count - 1, index + 1)].map(\.id))
            VStack(alignment: .leading, spacing: 0) {
                TabView(selection: Binding(get: { current }, set: { selection = $0 })) {
                    ForEach(posts) { page in
                        Button { nav.push(.video(page.id)) } label: {
                            ZStack {
                                if nearby.contains(page.id) {
                                    ProgramArtwork(program: page, feedCover: true)
                                } else { Ink.panel }
                                if moving && page.id == current, let preview {
                                    FeedFilm(player: preview)
                                }
                                LinearGradient(colors: [.clear, .black.opacity(0.64)], startPoint: .center, endPoint: .bottom)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel("Open " + page.title)
                            .overlay(alignment: .topTrailing) {
                                if page.hostID != library.actorID {
                                    PostOptionsButton { options(page) }.padding(.trailing, 6)
                                }
                            }
                            .tag(page.id)
                    }
                }.tabViewStyle(.page(indexDisplayMode: .never))
                    .aspectRatio(typeSize.isAccessibilitySize ? 1.25 : 1.92, contentMode: .fit).clipped()
                    .simultaneousGesture(DragGesture(minimumDistance: 12).updating($dragging) { _, state, _ in state = true })
                    .overlay(alignment: .bottomLeading) {
                        VStack(alignment: .leading, spacing: 0) {
                            if let host = library.host(post.hostID, in: lineup.list) {
                                Button { nav.push(.host(host.id)) } label: {
                                    HStack(spacing: 6) {
                                        HostPortrait(host: host, size: 25)
                                        Text(host.name).font(.caption.weight(.semibold))
                                    }.frame(minHeight: 44)
                                }
                            }
                            Text(post.title).font(.headline.bold()).lineLimit(2)
                                .allowsHitTesting(false)
                        }.buttonStyle(.plain).foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.bottom, 9)
                    }
                if !post.caption.isEmpty {
                    Text(post.caption).font(.subheadline).lineSpacing(2).foregroundStyle(Ink.text)
                        .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 2)
                }
            }
            .background(Ink.panel)
            .task(id: moving ? movie : nil) {
                preview?.pause()
                preview?.replaceCurrentItem(with: nil)
                preview = nil
                guard moving, let movie else { return }
                let item = AVPlayerItem(url: movie)
                item.preferredForwardBufferDuration = 2
                let player = AVPlayer(playerItem: item)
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
            FollowButton(isFollowing: library.mine.follows.contains(post.hostID)) { library.follow(post.hostID) }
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
            TabHeading(title: "Voice rooms") {
                CreateAction(title: "Create") { nav.push(.createRoom) }
            }
            TabSearchField(prompt: "Room, topic or host", query: $query)
            ChoiceStrip(options: categories, choice: $scope, pills: true)
            HStack {
                if let recent {
                    Button { nav.push(.room(recent.id)) } label: {
                        Text("Return to " + recent.title).font(.caption.weight(.semibold)).frame(minHeight: 44)
                    }.buttonStyle(.plain).foregroundStyle(Ink.link)
                } else {
                    Text("Find a room to join").font(.caption).foregroundStyle(Ink.subtle)
                }
                Spacer()
                if !rooms.isEmpty || (!lineup.loading && lineup.issue == nil && !lineup.extraRoomsUnavailable) {
                    Text(rooms.count == 1 ? "1 room" : "\(rooms.count) rooms").font(.caption).foregroundStyle(Ink.link)
                }
            }
            DirectoryState(activity: "Loading rooms…", showActivity: rooms.isEmpty, includeExtraRooms: true)
            if !rooms.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(minimum: 0), spacing: 10, alignment: .top), GridItem(.flexible(minimum: 0), alignment: .top)],
                          alignment: .leading, spacing: 16) {
                    ForEach(rooms) { room in
                        Button { nav.push(.room(room.id)) } label: { RoomCoverCard(room: room) }
                            .buttonStyle(PaperPress()).accessibilityIdentifier("room.card." + room.id)
                    }
                }
            } else if !lineup.loading && lineup.issue == nil && !lineup.extraRoomsUnavailable {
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
            Color.clear.aspectRatio(1.13, contentMode: .fit)
                .overlay {
                    GeometryReader { box in
                        let host = library.host(room.hostID, in: lineup.list)
                        let gallery = Array((host?.gallery ?? []).filter { $0 != room.cover }.prefix(2))
                        HStack(spacing: 2) {
                            ProgramArtwork(program: room, cropAlignment: .top)
                                .frame(width: gallery.isEmpty ? box.size.width : box.size.width * 0.61,
                                       height: box.size.height).clipped()
                            if !gallery.isEmpty {
                                VStack(spacing: 2) {
                                    ForEach(Array(gallery.enumerated()), id: \.offset) { _, photo in
                                        MediaArtwork(url: lineup.artworkURL(photo), plate: room.sleeve.artwork)
                                            .frame(width: max(0, box.size.width * 0.39 - 2),
                                                   height: (box.size.height - CGFloat(gallery.count - 1) * 2) / CGFloat(gallery.count)).clipped()
                                    }
                                }
                            }
                        }
                    }
                }.clipped()
                .overlay(alignment: .bottomLeading) {
                    if !room.genre.isEmpty {
                        Text(room.genre).font(.caption2.weight(.semibold))
                            .foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 3)
                            .background(Ink.mediaShade.opacity(0.86), in: Capsule()).padding(7)
                    }
                }
            VStack(alignment: .leading, spacing: 6) {
                Text(room.title).font(.headline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(room.roomTopic).font(.caption).foregroundStyle(Ink.subtle)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { portraits(people); total(people.count) }
                        .fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 4) { portraits(people); total(people.count) }
                }
                Text(room.openSeatLabel).font(.caption2.weight(.medium)).foregroundStyle(Ink.link)
            }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
        }.multilineTextAlignment(.leading).paperCard(radius: 14, edge: Ink.rule.opacity(0.65))
            .accessibilityElement(children: .combine).contentShape(Rectangle())
            .scrollTransition(.interactive, axis: .vertical) { card, phase in
                card.scaleEffect(motionEnabled && !phase.isIdentity ? 0.98 : 1)
            }
    }

    private func total(_ count: Int) -> some View {
        Text(count == 1 ? "1 host" : "\(count) on lineup")
            .font(.caption2.weight(.semibold)).foregroundStyle(Ink.text)
    }

    private func portraits(_ people: [HostCard]) -> some View {
        HStack(spacing: -7) {
            ForEach(people.prefix(3)) { person in
                HostPortrait(host: person, size: 21)
                    .overlay { Circle().strokeBorder(Ink.panel, lineWidth: 2) }
            }
        }
    }
}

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
