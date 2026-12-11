import SwiftUI

struct RoomDirectory: View {
    let excluding: String?
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var nav: DeskNavigation
    @State private var query = ""
    @State private var kind = "All"
    var body: some View {
        let rooms = library.programs(in: lineup.list).filter {
            ($0.kind == .booth || $0.kind == .stage) && $0.id != excluding && library.matchesDiscoveryHost($0, in: lineup.list) &&
            (kind == "All" || (kind == "Voice" ? $0.kind == .booth : $0.kind == .stage)) &&
            (query.trimmed.isEmpty || [$0.title, $0.genre, $0.summary, $0.editorialCopy ?? ""].contains { $0.localizedCaseInsensitiveContains(query.trimmed) })
        }
        Page(excluding == nil ? "All rooms" : "Switch room") {
            TextField("Find a room or topic", text: $query).entryStyle()
            ChoiceStrip(options: ["All", "Voice", "Video"], choice: $kind)
            DirectoryState(activity: "Loading rooms…", showActivity: rooms.isEmpty, includeExtraRooms: kind != "Video")
            if rooms.isEmpty && !lineup.loading && lineup.issue == nil && (kind == "Video" || !lineup.extraRoomsUnavailable) { Text("No other matching rooms.").hint() }
            let voice = rooms.filter { $0.kind == .booth }
            LazyVGrid(columns: [GridItem(.flexible(minimum: 0), spacing: 12), GridItem(.flexible(minimum: 0))], spacing: 16) {
                ForEach(voice) { program in
                    Button {
                        if excluding == nil { nav.push(.room(program.id)) }
                        else { nav.switchRoom(to: program.id) }
                    } label: { RoomCoverCard(room: program) }.buttonStyle(PaperPress())
                }
            }
            ForEach(rooms.filter { $0.kind == .stage }) { program in
                if excluding != nil {
                    RowAction(title: program.title, detail: program.kind.label) { nav.switchRoom(to: program.id) }
                } else { ProgramRow(program: program) }
            }
        }
    }
}

struct DiscoveryFilter: Codable, Equatable {
    var region = "Any region"
    var language = "Any language"
    var gender = "Any gender"
    var minimum: Int?
    var maximum: Int?
    func includes(_ host: HostCard) -> Bool {
        if region != "Any region" && host.region != region { return false }
        if language != "Any language" && host.language != language { return false }
        if gender != "Any gender" && host.gender?.caseInsensitiveCompare(gender) != .orderedSame { return false }
        if let minimum, (host.age ?? Int.min) < minimum { return false }
        if let maximum, (host.age ?? Int.max) > maximum { return false }
        return true
    }
}

struct SearchPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var query = ""
    @State private var facet = "All"
    private var filter: DiscoveryFilter { library.mine.directoryFilter ?? DiscoveryFilter() }
    @State private var draft = DiscoveryFilter()
    @State private var editing = false
    private var resultColumns: [GridItem] {
        [GridItem(typeSize.isAccessibilitySize ? .flexible(minimum: 0) : .adaptive(minimum: 150),
                  spacing: 12, alignment: .top)]
    }

    var body: some View {
        let hosts = library.hosts(in: lineup.list)
        let eligible = hosts.filter(filter.includes)
        let people = eligible.filter { matches([$0.name, $0.bio, $0.region, $0.language]) }
        let programs = library.programs(in: lineup.list).filter { program in
            let post = program.kind == .photo || program.kind == .clip
            return (facet == "All" || (facet == "Rooms" && !post) || (facet == "Posts" && post) || (facet == "Clips" && program.kind == .clip)) &&
                library.matchesDiscoveryHost(program, in: lineup.list) &&
                matches([program.title, program.genre, program.summary, program.editorialCopy ?? "", library.host(program.hostID, in: lineup.list)?.name ?? ""] + (program.tags ?? []))
        }
        Page("Search") {
            TextField("Search titles, hosts or topics", text: $query).entryStyle().submitLabel(.search)
            ChoiceStrip(options: ["All", "People", "Rooms", "Posts", "Clips"], choice: $facet)
            ActionLink(filter == DiscoveryFilter() ? "Filters" : "Edit active filters") { draft = filter; editing = true }
            let includesRooms = ["All", "Rooms"].contains(facet)
            let ready = lineup.issue == nil && (includesRooms ? !lineup.loading && !lineup.extraRoomsUnavailable : lineup.catalogReady)
            let showsPeople = facet == "All" || facet == "People"
            let hasResults = !programs.isEmpty || (showsPeople && !people.isEmpty)
            DirectoryState(activity: "Loading search results…", showActivity: !ready && !hasResults, includeExtraRooms: includesRooms)
            if showsPeople {
                SectionName("People")
                if people.isEmpty && lineup.catalogReady && lineup.issue == nil { Text("No matching people.").hint() }
                ForEach(people) { HostRow(host: $0) }
            }
            if facet != "People" {
                SectionName(facet == "All" ? "Programs and posts" : facet)
                if programs.isEmpty && ready { Text("No matching items.").hint() }
                LazyVGrid(columns: resultColumns, spacing: 16) {
                    ForEach(programs) { program in
                        SearchProgramCard(program: program, author: library.host(program.hostID, in: lineup.list)?.name)
                    }
                }
            }
        }.studioSheet(isPresented: $editing) {
            Page("Search filters") {
                ChoiceStrip(options: ["Any region"] + Set(hosts.map(\.region).filter { !$0.isEmpty }).sorted(), choice: $draft.region)
                ChoiceStrip(options: ["Any language"] + Set(hosts.map(\.language).filter { !$0.isEmpty }).sorted(), choice: $draft.language)
                ChoiceStrip(options: ["Any gender"] + Set(["Woman", "Man", "Nonbinary"] + hosts.compactMap(\.gender)).sorted(), choice: $draft.gender)
                PreferenceLine(title: "Limit by age", enabled: draft.minimum != nil) {
                    if draft.minimum == nil { draft.minimum = 18; draft.maximum = 70 }
                    else { draft.minimum = nil; draft.maximum = nil }
                }
                if let lo = draft.minimum, let hi = draft.maximum {
                    FlowChoices {
                        ForEach([18...30, 31...45, 46...70], id: \.lowerBound) { range in
                            ActionLink("\(range.lowerBound)–\(range.upperBound)") { draft.minimum = range.lowerBound; draft.maximum = range.upperBound }
                        }
                    }
                    NumberAdjuster(title: "Minimum age", value: Binding(get: { lo }, set: { draft.minimum = $0 }), bounds: 18...hi)
                    NumberAdjuster(title: "Maximum age", value: Binding(get: { hi }, set: { draft.maximum = $0 }), bounds: lo...70)
                }
                Text("Age and gender match profiles that share those details. Posts are searched by their words.").hint()
                FlowChoices {
                    Button("Apply") { if library.edit({ $0.directoryFilter = draft == DiscoveryFilter() ? nil : draft }) { editing = false } }.buttonStyle(ConsoleButton())
                    ActionLink("Reset") { draft = DiscoveryFilter() }
                    ActionLink("Cancel") { editing = false }
                }
            }
        }
    }

    private func matches(_ values: [String]) -> Bool {
        query.trimmed.isEmpty || values.contains { $0.localizedCaseInsensitiveContains(query.trimmed) }
    }
}

private struct SearchProgramCard: View {
    let program: Program
    let author: String?
    @EnvironmentObject private var nav: DeskNavigation
    @Environment(\.dynamicTypeSize) private var typeSize

    private var typeMark: PaperGlyph {
        switch program.kind {
        case .clip, .stage: return .play
        case .booth: return .mic
        case .photo: return .feed
        }
    }

    var body: some View {
        let excerpt = program.kind == .booth ? program.roomTopic : program.caption
        Button { nav.push(.room(program.id)) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Color.clear.aspectRatio(1.12, contentMode: .fit)
                    .overlay { ProgramArtwork(program: program, feedCover: true) }
                    .clipped()
                    .overlay(alignment: .bottomLeading) {
                        if !typeSize.isAccessibilitySize {
                            HStack(spacing: 5) {
                                Glyph(name: typeMark.rawValue, size: 13)
                                Text(program.kind.label).font(.caption.weight(.semibold))
                            }
                            .foregroundStyle(.white).padding(.horizontal, 8).padding(.vertical, 4)
                            .background(Ink.mediaShade.opacity(0.9), in: Capsule())
                            .padding(8)
                        }
                    }
                VStack(alignment: .leading, spacing: 5) {
                    if typeSize.isAccessibilitySize { Text(program.kind.label).font(.caption).foregroundStyle(Ink.link) }
                    Text(program.title).font(.headline).foregroundStyle(Ink.text)
                    if !excerpt.isEmpty {
                        Text(excerpt).font(.subheadline).foregroundStyle(Ink.subtle)
                            .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                    }
                    if let author {
                        Text(author).font(.caption.weight(.medium)).foregroundStyle(Ink.link)
                            .padding(.top, 4)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Ink.panel)
            .clipShape(RoundedRectangle(cornerRadius: 15))
            .contentShape(Rectangle())
        }
        .multilineTextAlignment(.leading)
        .buttonStyle(PaperPress())
        .accessibilityElement(children: .combine)
    }
}
