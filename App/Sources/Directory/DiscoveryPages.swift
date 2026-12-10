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
        ScrollView {
            VStack(spacing: 0) {
                if let selected {
                    FeaturedCarousel(posts: featured, localMovies: localMovies, selection: $spotlightID)
                        .overlay(alignment: .topTrailing) { feedHeader.foregroundStyle(.white) }
                    FeedActions(post: selected, url: localMovies[selected.id] ?? lineup.object(selected.video))
                        .padding(.horizontal, 18)
                } else { feedHeader }
                VStack(alignment: .leading, spacing: 12) {
                    modes
                    DirectoryState()
                    if videos.isEmpty && !lineup.loading && lineup.issue == nil {
                        EmptyMessage(title: "No videos yet", detail: selection == "Following" ? "Follow a creator to see their videos here." : "Pull down to refresh.")
                        ActionLink("Find people") { nav.push(.search) }
                    }
                    VideoWall(posts: Array(videos.dropFirst(featured.count)), localMovies: localMovies)
                    if library.mine.needsProfile == true { ActionLink("Set up your profile") { profileSetup = true } }
                }.padding(.horizontal, 16).padding(.bottom, 18)
            }
        }.background(Ink.ground).ignoresSafeArea(.container)
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await lineup.reload() }
        .studioSheet(isPresented: $profileSetup) { ProfileEditor(welcome: true) }
    }

    private var modes: some View { ChoiceStrip(options: ["For you", "Following"], choice: $selection).fixedSize(horizontal: true, vertical: false) }

    private var feedHeader: some View {
        HStack(spacing: 6) {
            Spacer()
            GlyphButton(name: "search", label: "Search") { nav.push(.search) }
            GlyphButton(name: "plus", label: "Create a post", selected: true) { nav.push(.publish) }
        }.padding(.horizontal, 16).padding(.top, 12)
    }
}

private struct VideoWall: View {
    let posts: [Program]
    let localMovies: [String: URL]
    @EnvironmentObject private var lineup: LineupDesk
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var availableWidth: CGFloat = 360

    var body: some View {
        let columns = max(1, min(4, posts.count, Int((availableWidth + 12) / 155)))
        let count = typeSize.isAccessibilitySize ? 1 : columns
        HStack(alignment: .top, spacing: 12) {
            ForEach(0..<count, id: \.self) { column in
                let offsets = Array(stride(from: column, to: posts.count, by: count))
                LazyVStack(spacing: 14) {
                    ForEach(offsets.map { posts[$0] }) { post in
                        if let url = localMovies[post.id] ?? lineup.object(post.video) {
                            VideoTile(post: post, url: url, ratio: column.isMultiple(of: 2) ? 0.82 : 1.08)
                        }
                    }
                }.frame(maxWidth: .infinity)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { availableWidth = $0 }
    }
}

private struct VideoTile: View {
    let post: Program
    let url: URL
    let ratio: CGFloat
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var nav: DeskNavigation

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FeedCover(post: post, url: url, featured: false, tileRatio: ratio)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .padding([.top, .horizontal], 5)
            VStack(alignment: .leading, spacing: 5) {
                Button { nav.push(.room(post.id)) } label: {
                    Text(post.title).font(.system(.headline, design: .rounded).weight(.bold)).lineLimit(2)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(PaperPress())
                if let host = library.host(post.hostID, in: lineup.list) {
                    Button { nav.push(.host(host.id)) } label: {
                        HStack(spacing: 6) {
                            HostPortrait(host: host, size: 20)
                            Text(host.name).font(.caption.weight(.semibold)).lineLimit(1)
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(PaperPress()).foregroundStyle(Ink.lilac)
                }
            }.padding(12)
        }.paperCard()
    }
}

private struct FeaturedCarousel: View {
    let posts: [Program]
    let localMovies: [String: URL]
    @Binding var selection: String?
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
        Color.clear.aspectRatio(1.23, contentMode: .fit).overlay {
            TabView(selection: Binding<String>(get: { current }, set: { selection = $0 })) {
                ForEach(posts) { post in
                    if let url = localMovies[post.id] ?? lineup.object(post.video) {
                        FeedCover(post: post, url: url, featured: true).tag(post.id)
                    }
                }
            }.tabViewStyle(.page(indexDisplayMode: .never))
        }
        .simultaneousGesture(DragGesture(minimumDistance: 8).updating($dragging) { _, state, _ in state = true })
        .overlay(alignment: .bottomTrailing) {
            if posts.count > 1, let index = posts.firstIndex(where: { $0.id == current }) {
                Button { automatic.toggle() } label: {
                    Text("\(index + 1) / \(posts.count)").monospacedDigit().font(.caption.bold())
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(.black.opacity(0.55), in: Capsule()).frame(minWidth: 44, minHeight: 44)
                }.buttonStyle(.plain).foregroundStyle(.white).padding(.trailing, 10)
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
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var nav: DeskNavigation
    @EnvironmentObject private var playback: PlaybackDesk
    @State private var attempted = false

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Button {
                attempted = true
                playback.toggle(url)
            } label: {
                Color.black.aspectRatio(featured ? 1.23 : tileRatio, contentMode: .fit)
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
                            Glyph(name: "play", size: featured ? 25 : 13).foregroundStyle(.white)
                                .padding(featured ? 13 : 8).background(Ink.cobalt, in: Circle()).padding(8)
                        }
                    }.clipped().contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel((playback.active == url && playback.playing ? "Pause " : "Play ") + post.title)
            if featured && !(playback.active == url && playback.playing) {
                VStack(alignment: .leading, spacing: 5) {
                    Button { nav.push(.room(post.id)) } label: { Text(post.title).font(.system(.largeTitle, design: .rounded).bold()).lineLimit(2) }
                    if let host = library.host(post.hostID, in: lineup.list) {
                        Button { nav.push(.host(host.id)) } label: {
                            HStack(spacing: 8) { HostPortrait(host: host, size: 26); Text(host.name).font(.subheadline.weight(.semibold)) }
                        }
                    }
                }.buttonStyle(.plain).foregroundStyle(.white).padding(.trailing, 65).padding(18)
            }
            if attempted, let fault = playback.fault { Text(fault).font(.caption).foregroundStyle(.white).padding(6).background(.black) }
        }.onDisappear { if playback.active == url { playback.stop() } }
        .onChange(of: playback.active) { _, next in if let next, next != url { attempted = false } }
    }
}

private struct FeedActions: View {
    let post: Program
    let url: URL?
    @EnvironmentObject private var nav: DeskNavigation
    @EnvironmentObject private var library: StudioLibrary
    var body: some View {
        HStack(spacing: 10) {
            GlyphButton(name: "heart", label: "Like", selected: library.mine.likes.contains(post.id)) {
                library.edit { if !$0.likes.insert(post.id).inserted { $0.likes.remove(post.id) } }
            }
            Button { nav.push(.comments(post.id)) } label: {
                HStack(spacing: 5) { Glyph(name: "messages", size: 19); Text(String(library.notes(for: post.id).count)).font(.subheadline) }.frame(minHeight: 44)
            }.accessibilityLabel("Comments")
            Spacer()
            if let url { ShareLink(item: url) { Text("Share").font(.subheadline.weight(.semibold)).frame(minHeight: 44) } }
            ActionLink(library.mine.follows.contains(post.hostID) ? "Following" : "Follow") { library.follow(post.hostID) }
                .disabled(post.hostID == library.actorID)
        }.buttonStyle(.plain).foregroundStyle(Ink.text)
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
                HStack(spacing: 12) {
                    Color.clear.frame(width: 92, height: 92).overlay {
                        StudioArt(name: "string-phone", collection: .welcome)
                    }.clipped().accessibilityHidden(true)
                    Text("Create a voice room").font(.system(.title3, design: .rounded).bold())
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Glyph(name: "plus", size: 18).foregroundStyle(Ink.onAccent)
                        .frame(width: 36, height: 36).background(Ink.accent, in: Circle())
                }.padding(.trailing, 14).paperCard(fill: Ink.selected)
            }.buttonStyle(PaperPress())
            Button { nav.push(.search) } label: {
                HStack { Glyph(name: "search", size: 17); Text("Room or host"); Spacer() }
                    .foregroundStyle(Ink.subtle).entryStyle()
            }.buttonStyle(.plain)
            ChoiceStrip(options: categories, choice: $genre)
            HStack {
                Text(rooms.count.formatted() + (rooms.count == 1 ? " room" : " rooms")).font(.subheadline.weight(.semibold))
                Spacer()
                ActionLink("Rankings") { nav.push(.rankings) }
            }
            DirectoryState()
            if rooms.isEmpty && !lineup.loading && lineup.issue == nil {
                EmptyMessage(title: "No rooms here yet", detail: "Create a voice room or choose another category.")
            }
            LazyVGrid(columns: typeSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 150, maximum: 300), spacing: 12)], alignment: .leading, spacing: 16) {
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
    let room: Program
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk

    var body: some View {
        let host = library.host(room.hostID, in: lineup.list)
        let gallery = (host?.gallery ?? []).filter { $0 != room.cover && $0 != host?.portrait }
        let portrait = [host?.portrait].compactMap { $0 }.filter { $0 != room.cover }
        let photos = (portrait + gallery).prefix(2)
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.aspectRatio(1.12, contentMode: .fit)
                .overlay {
                    GeometryReader { proxy in
                        HStack(spacing: 2) {
                            ProgramArtwork(program: room, cropAlignment: .top)
                            if !photos.isEmpty {
                                VStack(spacing: 2) {
                                    ForEach(Array(photos.enumerated()), id: \.offset) { _, key in
                                        MediaArtwork(url: lineup.object(key), plate: "PortraitPlate", missing: true)
                                    }
                                }.frame(width: proxy.size.width * 0.32)
                            }
                        }
                    }
                }
                .overlay(alignment: .topLeading) {
                    HStack(spacing: 4) {
                        Glyph(name: "mic", size: 12)
                        Text("\(room.seats)").font(.caption.bold())
                    }.padding(.horizontal, 7).padding(.vertical, 4).foregroundStyle(Ink.onAccent).background(Ink.lilac, in: Capsule()).padding(8)
                        .accessibilityLabel("\(room.seats) seats")
                }.clipped()
            VStack(alignment: .leading, spacing: 6) {
                Text(room.genre).font(.caption.weight(.semibold))
                Text(room.title).font(.system(.headline, design: .rounded).bold()).lineLimit(2)
                if let host {
                    HStack(spacing: 6) {
                        HostPortrait(host: host, size: 22)
                        Text(host.name).font(.caption).lineLimit(1)
                        Spacer(minLength: 4)
                        Glyph(name: "back", size: 12).rotationEffect(.degrees(180))
                    }
                }
            }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(Ink.onAccent).background(Ink.lilac)
        }.paperCard(radius: 16, edge: Ink.lilac).contentShape(Rectangle())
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
