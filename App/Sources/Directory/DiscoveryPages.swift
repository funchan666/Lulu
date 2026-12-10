import AVFoundation
import SwiftUI

struct ProgramArtwork: View {
    let program: Program
    var cropAlignment: Alignment = .center
    var fit = false
    var extendBackdrop = false
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    var body: some View {
        let owned = library.visibleBooths().first { $0.id == program.id }
        let localURL = owned?.performance.flatMap { MediaCabinet.url($0, poster: true) } ?? owned?.cover.flatMap { MediaCabinet.url($0) }
        let url = localURL ?? lineup.object(program.cover)
        MediaArtwork(url: url, plate: program.sleeve.artwork, missing: owned == nil && url == nil, fit: fit, cropAlignment: cropAlignment, extendBackdrop: extendBackdrop)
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
                ActionLink(library.mine.follows.contains(host.id) ? "Following" : "Follow") { library.follow(host.id) }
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
                    DirectoryState()
                    if videos.isEmpty && !lineup.loading && lineup.issue == nil {
                        EmptyMessage(title: "No videos yet", detail: selection == "Following" ? "Follow a creator to see their videos here." : "Pull down to refresh.")
                        ActionLink("Find people") { nav.push(.search) }
                    }
                    if !wall.isEmpty {
                        SectionName("More clips")
                        VideoWall(posts: wall, localMovies: localMovies) { moderation = VideoOptions(post: $0) }
                    }
                    if library.mine.needsProfile == true { ActionLink("Set up your profile") { profileSetup = true } }
                }.frame(maxWidth: 760, alignment: .leading).pageMargins()
                    .frame(maxWidth: .infinity).padding(.top, 8).padding(.bottom, 20)
            }
            .coordinateSpace(name: "feedViewport")
            .refreshable { await lineup.reload(); remix() }
            .task(id: activeFeed && atTop && playback.active == nil && !voiceOver) {
                guard activeFeed, atTop, playback.active == nil, !voiceOver else { return }
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(60)) } catch { return }
                    await lineup.reload(background: true)
                    guard !Task.isCancelled else { return }
                    remix()
                }
            }
        }
        .background { Ink.ground.ignoresSafeArea(.container) }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: selection) { _, _ in remix() }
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
                GlyphButton(name: "plus", label: "Create a post", selected: true) { nav.push(.publish) }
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
    @State private var availableWidth: CGFloat = 360

    var body: some View {
        let columns = typeSize.isAccessibilitySize ? 1 : max(1, min(3, Int((availableWidth + 12) / 151)))
        let groupSize = columns + 1
        LazyVStack(alignment: .leading, spacing: 14) {
            ForEach(Array(stride(from: 0, to: posts.count, by: groupSize)), id: \.self) { start in
                let group = posts[start..<min(start + groupSize, posts.count)]
                let hasWide = group.count > columns
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: columns), spacing: 14) {
                    ForEach(hasWide ? group.dropLast() : group) { post in
                        tile(post, wide: false, accent: group.first?.id == post.id)
                    }
                }
                if hasWide, let last = group.last { tile(last, wide: true) }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { availableWidth = $0 }
    }
    @ViewBuilder private func tile(_ post: Program, wide: Bool, accent: Bool = false) -> some View {
        if let url = localMovies[post.id] ?? lineup.object(post.video) {
            VideoTile(post: post, url: url, wide: wide, accent: accent, options: { options(post) })
        }
    }

}

private struct VideoTile: View {
    let post: Program
    let url: URL
    let wide: Bool
    let accent: Bool
    let options: () -> Void
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var nav: DeskNavigation
    @EnvironmentObject private var playback: PlaybackDesk
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let spread = wide && !typeSize.isAccessibilitySize
        let layout = spread ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        layout {
            Color.clear.aspectRatio(spread ? 0.87 : 0.78, contentMode: .fit)
                .overlay {
                    ZStack(alignment: .bottomLeading) {
                        Button { nav.push(.video(post.id)) } label: {
                            ZStack {
                                ProgramArtwork(program: post, fit: true)
                                if playback.active == url { FilmScreen(player: playback.player, revealFirstFrame: true) }
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel("Open " + post.title)
                        Button { playback.toggle(url) } label: {
                            HStack(spacing: 4) {
                                if playback.active == url && playback.playing { Text("Pause") }
                                else { Glyph(name: "play", size: 13) }
                                if let duration { Text(duration).monospacedDigit() }
                            }.font(.caption.bold()).foregroundStyle(.white)
                                .padding(6).background(Ink.ground.opacity(0.90), in: Capsule())
                                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                        }.padding(.leading, 4).buttonStyle(.plain)
                            .accessibilityLabel((playback.active == url && playback.playing ? "Pause " : "Play ") + post.title)
                    }
                }
                .frame(maxWidth: spread ? 148 : .infinity)
                .clipped()
            VStack(alignment: .leading, spacing: 0) {
                titleLink
                if let host = library.host(post.hostID, in: lineup.list) {
                    Button { nav.push(.host(host.id)) } label: {
                        HStack(spacing: 6) {
                            HostPortrait(host: host, size: 20)
                            Text(host.name).font(.caption.weight(.semibold))
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(PaperPress())
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 3) { reactions; optionsButton }.fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 0) { reactions; optionsButton }
                }
            }.foregroundStyle(wide ? Ink.onAccent : Ink.text)
                .padding(.horizontal, 10).frame(maxWidth: .infinity, alignment: .leading)
        }.paperCard(fill: wide ? Ink.lilac : (accent ? Ink.selected : Ink.panel), radius: wide ? 20 : 14, edge: .clear)
            .onDisappear { if playback.active == url { playback.stop() } }
    }

    private var reactions: some View {
        VideoReactions(post: post) { nav.push(.comments(post.id)) }
    }

    @ViewBuilder private var optionsButton: some View {
        if post.hostID != library.actorID {
            Button(action: options) {
                Text("More").font(.caption.weight(.semibold))
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(PaperPress()).accessibilityLabel("Report or block")
        }
    }

    private var duration: String? {
        guard let part = post.summary.components(separatedBy: " · ").last,
              part.range(of: #"^\d+:\d{2}$"#, options: .regularExpression) != nil else { return nil }
        return part
    }

    private var titleLink: some View {
        Button { nav.push(.video(post.id)) } label: {
            Text(post.title).font(.system(wide ? .title2 : .headline, design: .rounded).weight(.bold))
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 3)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(PaperPress())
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
                                ProgramArtwork(program: page, fit: true, extendBackdrop: true)
                                if moving && page.id == current, let preview {
                                    FilmScreen(player: preview, revealFirstFrame: true).allowsHitTesting(false)
                                }
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain).tag(page.id).accessibilityLabel("Open " + page.title)
                    }
                }.tabViewStyle(.page(indexDisplayMode: .never))
                    .frame(height: typeSize.isAccessibilitySize ? 198 : 208).clipped()
                    .simultaneousGesture(DragGesture(minimumDistance: 12).updating($dragging) { _, state, _ in state = true })
                    .overlay(alignment: .bottomTrailing) {
                        if !reduceMotion && !voiceOver {
                            Button { automatic.toggle() } label: {
                                Text(automatic ? "Pause preview" : "Play preview").font(.caption.bold())
                                    .padding(.horizontal, 9).padding(.vertical, 5)
                                    .background(Ink.ground.opacity(0.88), in: Capsule()).frame(minHeight: 44)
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
                }.padding(.horizontal, 13).padding(.vertical, 3).buttonStyle(PaperPress())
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
                    HStack(spacing: 5) {
                        Glyph(name: "share", size: 19)
                        Text("Share").font(.subheadline.weight(.semibold))
                    }.frame(minHeight: 44)
                }
            }
            ActionLink(library.mine.follows.contains(post.hostID) ? "Following" : "Follow") { library.follow(post.hostID) }
                .disabled(post.hostID == library.actorID)
        }
    }
}

struct VideoReactions: View {
    let post: Program
    let comments: () -> Void
    @EnvironmentObject private var library: StudioLibrary

    var body: some View {
        let liked = library.mine.likes.contains(post.id)
        let likes = library.likeCount(for: post.id)
        let count = library.notes(for: post.id).count
        FlowChoices(spacing: 6, lineSpacing: 0) {
            Button { library.toggleLike(post.id) } label: {
                HStack(spacing: 4) {
                    Glyph(name: "heart", size: 17).saturation(liked ? 1 : 0)
                    Text(likes.formatted()).monospacedDigit()
                }.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }.accessibilityLabel(liked ? "Unlike" : "Like").accessibilityValue("\(likes) likes")
                .accessibilityAddTraits(liked ? .isSelected : [])
            Button(action: comments) {
                HStack(spacing: 4) {
                    Glyph(name: "messages", size: 17)
                    Text(count.formatted()).monospacedDigit()
                }.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }.accessibilityLabel("Comments").accessibilityValue(count.formatted())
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
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var genre = "All"
    var body: some View {
        let all = library.programs(in: lineup.list).filter { $0.kind == .booth && library.matchesDiscoveryHost($0, in: lineup.list) }
        let rooms = all.filter { genre == "All" || (genre == "Following" ? library.mine.follows.contains($0.hostID) : $0.genre == genre) }
        let categories = ["All", "Following"] + Set(all.map(\.genre)).sorted()
        Page("Voice rooms", back: false) {
            HStack(spacing: 10) {
                Button { nav.push(.createRoom) } label: {
                    HStack { Glyph(name: "mic", size: 20); Text("Host a room").font(.headline) }
                        .padding(.horizontal, 14).frame(minHeight: 44)
                        .foregroundStyle(Ink.onAccent).background(Ink.accent, in: Capsule())
                }.buttonStyle(PaperPress())
                Spacer(minLength: 0)
                ActionLink("Rankings") { nav.push(.rankings) }
                GlyphButton(name: "search", label: "Search rooms and hosts") { nav.push(.search) }
            }
            ChoiceStrip(options: categories, choice: $genre)
            DirectoryState()
            if lineup.extraRoomsUnavailable {
                ActionLink("Reload additional rooms") { lineup.refresh() }
            }
            if rooms.isEmpty && !lineup.loading && lineup.issue == nil {
                EmptyMessage(title: "No rooms here yet", detail: "Create a voice room or choose another category.")
            }
            if let first = rooms.first {
                Button { nav.push(.room(first.id)) } label: {
                    RoomCoverCard(room: first, featured: true)
                }.buttonStyle(PaperPress()).accessibilityIdentifier("room.featured")
            }
            if rooms.count > 1 {
                SectionName("More rooms")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 300 : 280), spacing: 12)], spacing: 12) {
                    ForEach(rooms.dropFirst()) { room in
                        Button { nav.push(.room(room.id)) } label: { RoomCoverCard(room: room, featured: false) }
                            .buttonStyle(PaperPress())
                    }
                }
            }
            RowAction(title: "Browse all rooms") { nav.push(.roomDirectory(nil)) }
        }.refreshable { await lineup.reload() }
        .onChange(of: categories) { _, next in if !next.contains(genre) { genre = "All" } }
    }
}

private struct RoomCoverCard: View {
    let room: Program
    let featured: Bool
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let host = library.host(room.hostID, in: lineup.list)
        let guests = (room.creditedSeats ?? []).compactMap { library.host($0.hostID, in: lineup.list) }
        VStack(alignment: .leading, spacing: featured ? 16 : 10) {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(room.genre).font(.caption.bold()).foregroundStyle(featured ? Ink.accent : Ink.lilac)
                    Text(room.title).font(.system(featured ? .largeTitle : .title2, design: .rounded).bold())
                        .fixedSize(horizontal: false, vertical: true)
                    if let host { Text("Hosted by " + host.name).font(.subheadline).foregroundStyle(Ink.subtle) }
                }.frame(maxWidth: .infinity, alignment: .leading)
                if !featured && !typeSize.isAccessibilitySize {
                    ProgramArtwork(program: room).frame(width: 66, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(alignment: .bottomTrailing) {
                            if let host { HostPortrait(host: host, size: 25).overlay { Circle().strokeBorder(Ink.panel, lineWidth: 2) } }
                        }
                }
            }
            if featured { Text(room.summary).font(.body).fixedSize(horizontal: false, vertical: true) }
            HStack(spacing: 8) {
                HStack(spacing: -6) {
                    if featured, let host { HostPortrait(host: host, size: 32) }
                    ForEach(Array(guests.prefix(3).enumerated()), id: \.offset) { _, guest in
                        HostPortrait(host: guest, size: 28).overlay { Circle().strokeBorder(Ink.panel, lineWidth: 2) }
                    }
                }.accessibilityHidden(true)
                Text("\(room.seats) seats").font(.caption.weight(.semibold))
                Spacer()
                if featured {
                    Text("Enter room").font(.subheadline.bold()).foregroundStyle(Ink.onAccent)
                        .padding(.horizontal, 13).padding(.vertical, 8).background(Ink.lilac, in: Capsule())
                } else { Glyph(name: "back", size: 14).rotationEffect(.degrees(180)) }
            }
        }.multilineTextAlignment(.leading).padding(featured ? 19 : 15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if featured {
                    StudioArt(name: "RoomPoster").overlay(LinearGradient(colors: [Ink.ground.opacity(0.96), Ink.ground.opacity(0.67)], startPoint: .leading, endPoint: .trailing))
                }
            }.paperCard(fill: Ink.panel, radius: featured ? 22 : 16, edge: Ink.rule.opacity(0.5))
    }
}

struct ListeningChart: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    var body: some View {
        let programs = library.programs(in: lineup.list).filter { (library.mine.orders[$0.id]?.history.count ?? 0) > 0 }
            .sorted { (library.mine.orders[$0.id]?.history.count ?? 0) > (library.mine.orders[$1.id]?.history.count ?? 0) }
        Page("Listening chart") {
            if programs.isEmpty { EmptyMessage(title: "Your first rotation", detail: "Finish a running order in a room to see your most rehearsed programs here.") }
            ForEach(programs) { program in
                ProgramRow(program: program)
                Text("\(library.mine.orders[program.id]?.history.count ?? 0) completed takes").hint()
            }
        }
    }
}
