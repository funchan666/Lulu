import SwiftUI

struct ProgramArtwork: View {
    let program: Program
    var cropAlignment: Alignment = .center
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    var body: some View {
        let owned = library.visibleBooths().first { $0.id == program.id }
        let localURL = owned?.performance.flatMap { MediaCabinet.url($0, poster: true) } ?? owned?.cover.flatMap { MediaCabinet.url($0) }
        let url = localURL ?? lineup.object(program.cover)
        MediaArtwork(url: url, plate: program.sleeve.artwork, missing: owned == nil && url == nil, cropAlignment: cropAlignment)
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
        let featured = Array(videos.prefix(videos.count > 5 ? 4 : min(2, max(1, videos.count - 1))))
        let selected = featured.first(where: { $0.id == spotlightID }) ?? featured.first
        GeometryReader { viewport in
            let height = max(156, min(min(viewport.size.width, 760) * 0.57, viewport.size.height * 0.36))
            let separateCaption = typeSize.isAccessibilitySize || viewport.size.height < 420
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    feedHeader
                    if let selected {
                        VStack(alignment: .leading, spacing: 0) {
                            FeaturedCarousel(posts: featured, localMovies: localMovies, selection: $spotlightID, separateCaption: separateCaption)
                                .frame(height: height)
                            if separateCaption { FeaturedCaption(post: selected).padding(12) }
                            FeedActions(post: selected, url: localMovies[selected.id] ?? lineup.object(selected.video))
                                .padding(.horizontal, 10).padding(.vertical, 2)
                        }.paperCard(radius: 22, edge: Ink.rule.opacity(0.65))
                    }
                    DirectoryState()
                    if videos.isEmpty && !lineup.loading && lineup.issue == nil {
                        EmptyMessage(title: "No videos yet", detail: selection == "Following" ? "Follow a creator to see their videos here." : "Pull down to refresh.")
                        ActionLink("Find people") { nav.push(.search) }
                    }
                    if videos.count > featured.count {
                        SectionName("More clips")
                        VideoWall(posts: Array(videos.dropFirst(featured.count)), localMovies: localMovies)
                    }
                    if library.mine.needsProfile == true { ActionLink("Set up your profile") { profileSetup = true } }
                }.frame(maxWidth: 760, alignment: .leading).pageMargins()
                    .frame(maxWidth: .infinity).padding(.top, 8).padding(.bottom, 20)
            }
            .refreshable { await lineup.reload() }
        }
        .background { Ink.ground.ignoresSafeArea(.container) }
        .toolbar(.hidden, for: .navigationBar)
        .studioSheet(isPresented: $profileSetup) { ProfileEditor(welcome: true) }
    }

    private var feedHeader: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3)) : AnyLayout(HStackLayout(spacing: 5))
        return layout {
            ChoiceStrip(options: ["For you", "Following"], choice: $selection)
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
            VideoTile(post: post, url: url, ratio: wide ? 2.4 : 0.96, wide: wide, accent: accent)
        }
    }

}

private struct VideoTile: View {
    let post: Program
    let url: URL
    let ratio: CGFloat
    let wide: Bool
    let accent: Bool
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var nav: DeskNavigation

    @EnvironmentObject private var playback: PlaybackDesk

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FeedCover(post: post, url: url, featured: false, tileRatio: ratio)
                .overlay(alignment: .bottomTrailing) {
                    if playback.active != url, let duration {
                        Text(duration).font(.caption2.monospacedDigit().bold())
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(.black.opacity(0.75), in: Capsule()).foregroundStyle(.white)
                            .padding(8).allowsHitTesting(false)
                    }
                }
            VStack(alignment: .leading, spacing: 0) {
                titleLink
                if let host = library.host(post.hostID, in: lineup.list) {
                    Button { nav.push(.host(host.id)) } label: {
                        HStack(spacing: 6) {
                            HostPortrait(host: host, size: 21)
                            Text(host.name).font(.caption.weight(.medium))
                            Spacer(minLength: 0)
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(PaperPress())
                }
            }.foregroundStyle(wide ? Ink.onAccent : Ink.text)
                .padding(.horizontal, 12).padding(.top, 4)
        }.paperCard(fill: wide ? Ink.lilac : (accent ? Ink.selected : Ink.panel), radius: wide ? 20 : 14, edge: .clear)
    }

    private var duration: String? {
        guard let part = post.summary.components(separatedBy: " · ").last,
              part.range(of: #"^\d+:\d{2}$"#, options: .regularExpression) != nil else { return nil }
        return part
    }

    private var titleLink: some View {
        Button { nav.push(.room(post.id)) } label: {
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
    let separateCaption: Bool
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var playback: PlaybackDesk
    @EnvironmentObject private var nav: DeskNavigation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scenePhase
    @GestureState private var dragging = false
    @State private var visible = false
    @State private var automatic = true

    private var current: String { posts.first(where: { $0.id == selection })?.id ?? posts.first?.id ?? "" }
    private var rotates: Bool {
        visible && automatic && !reduceMotion && !voiceOver && !dragging && scenePhase == .active &&
            nav.tab == .feed && (nav.paths[.feed]?.isEmpty ?? true) && !playback.playing && posts.count > 1
    }

    var body: some View {
        Color.clear.overlay {
            TabView(selection: Binding<String>(get: { current }, set: { selection = $0 })) {
                ForEach(posts) { post in
                    if let url = localMovies[post.id] ?? lineup.object(post.video) {
                        FeedCover(post: post, url: url, featured: true, separateCaption: separateCaption).tag(post.id)
                    }
                }
            }.tabViewStyle(.page(indexDisplayMode: .never))
        }
        .simultaneousGesture(DragGesture(minimumDistance: 8).updating($dragging) { _, state, _ in state = true })
        .overlay(alignment: .topTrailing) {
            if posts.count > 1, let index = posts.firstIndex(where: { $0.id == current }) {
                Button { automatic.toggle() } label: {
                    Text("\(index + 1) / \(posts.count)").monospacedDigit().font(.caption.bold())
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(.black.opacity(0.55), in: Capsule()).frame(minWidth: 44, minHeight: 44)
                }.buttonStyle(.plain).foregroundStyle(.white).padding(.trailing, 6)
                    .accessibilityLabel(automatic ? "Pause banner rotation" : "Resume banner rotation")
                    .accessibilityValue("Slide \(index + 1) of \(posts.count)")
            }
        }
        .onAppear { visible = true }.onDisappear { visible = false }
        .onChange(of: current) { old, _ in
            if let previous = posts.first(where: { $0.id == old }),
               let url = localMovies[old] ?? lineup.object(previous.video), playback.active == url { playback.stop() }
        }
        .task(id: rotates ? current : nil) {
            guard rotates else { return }
            do { try await Task.sleep(for: .seconds(6)) } catch { return }
            guard !Task.isCancelled, rotates, let i = posts.firstIndex(where: { $0.id == current }) else { return }
            withAnimation(.easeInOut(duration: 0.38)) { selection = posts[(i + 1) % posts.count].id }
        }
    }
}

private struct FeedCover: View {
    let post: Program
    let url: URL
    let featured: Bool
    var tileRatio: CGFloat = 0.84
    var separateCaption = false
    @EnvironmentObject private var playback: PlaybackDesk
    @State private var attempted = false

    @ViewBuilder private var coverSurface: some View {
        if featured { Color.black }
        else { Color.black.aspectRatio(tileRatio, contentMode: .fit) }
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Button {
                attempted = true
                playback.toggle(url)
            } label: {
                coverSurface
                    .overlay {
                        if playback.active == url { FilmScreen(player: playback.player) }
                        else { ProgramArtwork(program: post, cropAlignment: featured ? .top : .center) }
                    }
                    .overlay {
                        if featured {
                            let playingLead = playback.active == url && playback.playing
                            LinearGradient(colors: [.black.opacity(0.56), .clear, .black.opacity(playingLead ? 0 : 0.78)], startPoint: .top, endPoint: .bottom)
                        }
                    }
                    .overlay(alignment: featured ? .center : .topTrailing) {
                        if playback.active != url || !playback.playing {
                            Glyph(name: "play", size: featured ? 27 : 16)
                                .padding(featured ? 13 : 8).background(Ink.ground.opacity(0.9), in: Circle()).padding(8)
                        }
                    }.clipped().contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel((playback.active == url && playback.playing ? "Pause " : "Play ") + post.title)
            if featured && !separateCaption && !(playback.active == url && playback.playing) {
                FeaturedCaption(post: post).foregroundStyle(.white)
                    .padding(.trailing, 65).padding(18)
            }
            if attempted, let fault = playback.fault { Text(fault).font(.caption).foregroundStyle(.white).padding(6).background(.black) }
        }.onDisappear { if playback.active == url { playback.stop() } }
        .onChange(of: playback.active) { _, next in if let next, next != url { attempted = false } }
    }
}

private struct FeaturedCaption: View {
    let post: Program
    @EnvironmentObject private var nav: DeskNavigation
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Button { nav.push(.room(post.id)) } label: {
                Text(post.title).font(.system(.title, design: .rounded).bold())
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let host = library.host(post.hostID, in: lineup.list) {
                Button { nav.push(.host(host.id)) } label: {
                    HStack(spacing: 8) {
                        HostPortrait(host: host, size: 26)
                        Text(host.name).font(.subheadline.weight(.semibold))
                    }
                }
            }
        }.buttonStyle(.plain).multilineTextAlignment(.leading)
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
        HStack(spacing: 10) {
            GlyphButton(name: "heart", label: "Like", selected: library.mine.likes.contains(post.id)) {
                library.edit { if !$0.likes.insert(post.id).inserted { $0.likes.remove(post.id) } }
            }
            Button { nav.push(.comments(post.id)) } label: {
                HStack(spacing: 5) { Glyph(name: "messages", size: 19); Text(String(library.notes(for: post.id).count)).font(.subheadline) }.frame(minHeight: 44)
            }.accessibilityLabel("Comments")
        }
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
            Button { nav.push(.createRoom) } label: {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Host a\nvoice room").font(.system(.largeTitle, design: .rounded).weight(.heavy))
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Glyph(name: "plus", size: 16)
                        Text("Create room").font(.subheadline.bold())
                    }.padding(.horizontal, 12).frame(minHeight: 36).background(Ink.ground, in: Capsule())
                }.multilineTextAlignment(.leading).padding(18)
                    .frame(maxWidth: .infinity, minHeight: 152, alignment: .leading)
                    .foregroundStyle(.white)
                    .background {
                        StudioArt(name: "RoomPoster")
                            .overlay(LinearGradient(colors: [Ink.ground.opacity(0.62), .clear], startPoint: .leading, endPoint: .trailing))
                    }.paperCard(radius: 20, edge: .clear)
            }.buttonStyle(PaperPress())
            HStack {
                SectionName("Find a room")
                Spacer(minLength: 2)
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
            LazyVGrid(columns: typeSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 295), spacing: 14, alignment: .top)], alignment: .leading, spacing: 16) {
                ForEach(rooms) { room in
                    Button { nav.push(.room(room.id)) } label: {
                        RoomCoverCard(room: room)
                    }.buttonStyle(PaperPress())
                }
            }
            RowAction(title: "Browse all rooms") { nav.push(.roomDirectory(nil)) }
        }.refreshable { await lineup.reload() }
        .onChange(of: categories) { _, next in if !next.contains(genre) { genre = "All" } }
    }
}

private struct RoomCoverCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let room: Program
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk

    var body: some View {
        let host = library.host(room.hostID, in: lineup.list)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
        layout {
            ProgramArtwork(program: room, cropAlignment: .center)
                .frame(width: 76, height: 89).clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(alignment: .bottomTrailing) {
                    if let host {
                        HostPortrait(host: host, size: 28)
                            .overlay { Circle().strokeBorder(Ink.panel, lineWidth: 2) }
                            .offset(x: 4, y: 4)
                    }
                }
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(room.genre).font(.caption.weight(.bold)).foregroundStyle(Ink.lilac)
                    Spacer(minLength: 4)
                    HStack(spacing: 3) {
                        Glyph(name: "mic", size: 13)
                        Text(room.seats.formatted()).font(.caption.monospacedDigit())
                    }.accessibilityLabel("\(room.seats) seats")
                }
                Text(room.title).font(.system(.title3, design: .rounded).bold())
                Text(room.summary).font(.subheadline).foregroundStyle(Ink.subtle)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                if let host { Text(host.name).font(.caption.weight(.semibold)).foregroundStyle(Ink.lilac) }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.multilineTextAlignment(.leading).padding(13).paperCard(radius: 16, edge: Ink.rule.opacity(0.45))
            .contentShape(Rectangle())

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
