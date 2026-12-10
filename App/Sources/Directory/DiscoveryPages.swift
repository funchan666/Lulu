import SwiftUI

struct ProgramArtwork: View {
    let program: Program
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    var body: some View {
        let owned = library.visibleBooths().first { $0.id == program.id }
        let localURL = owned?.performance.flatMap { MediaCabinet.url($0, poster: true) } ?? owned?.cover.flatMap { MediaCabinet.url($0) }
        let url = localURL ?? lineup.object(program.cover)
        MediaArtwork(url: url, plate: program.sleeve.artwork, missing: owned == nil && url == nil)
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
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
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

struct DialPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var nav: DeskNavigation
    @State private var selection = "For you"
    @State private var genre = "All topics"
    @State private var profileSetup = false
    var body: some View {
        let available = library.programs(in: lineup.list).filter { library.matchesDiscoveryHost($0, in: lineup.list) }
        let items = available.filter {
            (selection != "Following" || library.mine.follows.contains($0.hostID)) && (genre == "All topics" || $0.genre == genre)
        }
        Page("Lulu", back: false) {
            GlyphButton(name: "search", label: "Search lineup and hosts") { nav.push(.search) }
            GlyphButton(name: "plus", label: "Create a stage, room or post") { nav.push(.create) }
        } content: {
            if library.mine.needsProfile == true {
                FlowChoices {
                    ActionLink("Set up your profile") { profileSetup = true }
                    ActionLink("Later") { library.edit { $0.needsProfile = false } }
                }
            }
            ChoiceStrip(options: ["For you", "Following"], choice: $selection)
            DirectoryState()
            if !available.isEmpty {
                ChoiceStrip(options: ["All topics"] + Set(available.map(\.genre)).sorted(), choice: $genre)
            }
            let featured = Array(items.filter { $0.kind == .stage || $0.kind == .booth }.prefix(3))
            let rows = items.filter { item in !featured.contains { $0.id == item.id } }
            if !featured.isEmpty { FeaturedSleeves(programs: featured) }
            let people = library.hosts(in: lineup.list).filter { host in items.contains { $0.hostID == host.id } }
            if !people.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 18) {
                        ForEach(people) { host in
                            VStack(spacing: 0) {
                                Button { nav.push(.host(host.id)) } label: {
                                    VStack { HostPortrait(host: host); Text(host.name).font(.caption) }
                                }.buttonStyle(.plain)
                                ActionLink("Chat") { nav.push(.chat(host.id)) }.accessibilityLabel("Chat with " + host.name)
                            }
                        }
                    }
                }.scrollIndicators(.hidden)
            }
            HStack { SectionName("On the dial"); Spacer(); ActionLink("Rankings") { nav.push(.rankings) } }
            if !items.isEmpty {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(rows) { program in
                        ProgramRow(program: program)
                        Divider().overlay(Ink.rule)
                    }
                }
            } else if !lineup.loading && lineup.issue == nil {
                EmptyMessage(title: "No matching programs", detail: "Choose another topic or follow a host to add their programs here.")
                ActionLink("Find a host") { nav.push(.search) }
            }
            ActionLink("My listening chart") { nav.push(.chart) }
        }.refreshable { await lineup.reload() }
        .sheet(isPresented: $profileSetup) { ProfileEditor(welcome: true) }
    }
}

struct RoomsPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var nav: DeskNavigation
    @State private var genre = "All"
    var body: some View {
        let all = library.programs(in: lineup.list).filter { $0.kind == .booth && library.matchesDiscoveryHost($0, in: lineup.list) }
        let rooms = all.filter { genre == "All" || (genre == "Following" ? library.mine.follows.contains($0.hostID) : $0.genre == genre) }
        Page("Rooms", back: false) {
            GlyphButton(name: "search", label: "Find a room") { nav.push(.search) }
            GlyphButton(name: "plus", label: "Create a room") { nav.push(.createRoom) }
        } content: {
            ChoiceStrip(options: ["All", "Following"] + Set(all.map(\.genre)).sorted(), choice: $genre)
            FlowChoices {
                ActionLink("All rooms") { nav.push(.roomDirectory(nil)) }
                ActionLink("Rankings") { nav.push(.rankings) }
            }
            DirectoryState()
            if rooms.isEmpty {
                EmptyMessage(title: "No rooms here yet", detail: "Start a rehearsal room or choose another category.")
                ActionLink("Create a room") { nav.push(.createRoom) }
            }
            LazyVStack(spacing: 17) {
                ForEach(rooms) { room in
                    Button { nav.push(.room(room.id)) } label: {
                        HStack(alignment: .center, spacing: 15) {
                            ProgramArtwork(program: room).frame(width: 90, height: 100).clipShape(RoundedRectangle(cornerRadius: 9))
                            VStack(alignment: .leading, spacing: 7) {
                                Text(room.genre).font(.caption.weight(.semibold)).foregroundStyle(Ink.apricot)
                                Text(room.title).font(.title3.weight(.semibold))
                                Text("\(room.seats) seats · " + (room.hostID == library.actorID ? "My rehearsal" : "Room preview")).hint()
                            }
                            Spacer(minLength: 0)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    Divider().overlay(Ink.rule)
                }
            }
        }.refreshable { await lineup.reload() }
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
