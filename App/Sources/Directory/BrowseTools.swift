import SwiftUI

struct FeaturedSleeves: View {
    let programs: [Program]
    @EnvironmentObject private var nav: DeskNavigation
    @EnvironmentObject private var library: StudioLibrary
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var phase
    @State private var page = 0
    @GestureState private var dragging = false

    var body: some View {
        let index = min(page, max(0, programs.count - 1))
        if programs.indices.contains(index) {
            VStack(alignment: .leading, spacing: 6) {
                Color.clear.aspectRatio(1.95, contentMode: .fit).overlay {
                    TabView(selection: $page) {
                        ForEach(Array(programs.enumerated()), id: \.element.id) { i, program in
                            Button { nav.push(.room(program.id)) } label: { ProgramArtwork(program: program) }
                                .buttonStyle(.plain).accessibilityLabel(program.title).tag(i)
                        }
                    }.tabViewStyle(.page(indexDisplayMode: .never))
                    .simultaneousGesture(DragGesture(minimumDistance: 8).updating($dragging) { _, state, _ in state = true })
                }.clipShape(RoundedRectangle(cornerRadius: 10))
                Button { nav.push(.room(programs[index].id)) } label: {
                    Text(programs[index].title).font(Ink.title(30)).multilineTextAlignment(.leading)
                }.buttonStyle(.plain)
                if programs.count > 1 {
                    FlowChoices {
                        Text("\(index + 1) / \(programs.count)").hint()
                        ActionLink("Previous") { page = (index + programs.count - 1) % programs.count }
                        ActionLink("Next") { page = (index + 1) % programs.count }
                    }
                }
            }
            .onChange(of: programs.map(\.id)) { _, _ in page = 0 }
            .task(id: Rotation(ids: programs.map(\.id), page: page, paused: dragging || reduceMotion || voiceOver || phase != .active || nav.tab != .live || !nav.paths[.live, default: []].isEmpty || library.mine.preference("pauseCarousel"))) {
                guard programs.count > 1, !dragging, !reduceMotion, !voiceOver, phase == .active, nav.tab == .live,
                      nav.paths[.live, default: []].isEmpty, !library.mine.preference("pauseCarousel") else { return }
                do { try await Task.sleep(for: .seconds(7)) } catch { return }
                withAnimation(.easeOut(duration: 0.2)) { page = (index + 1) % programs.count }
            }
        }
    }
    private struct Rotation: Equatable { let ids: [String]; let page: Int; let paused: Bool }
}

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
            (query.trimmed.isEmpty || [$0.title, $0.genre, $0.summary].contains { $0.localizedCaseInsensitiveContains(query.trimmed) })
        }
        Page(excluding == nil ? "All rooms" : "Switch room") {
            TextField("Find a room or topic", text: $query).entryStyle()
            ChoiceStrip(options: ["All", "Voice", "Video"], choice: $kind)
            DirectoryState()
            if rooms.isEmpty { Text("No other matching rooms.").hint() }
            ForEach(rooms) { program in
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
    @State private var query = ""
    @State private var facet = "All"
    private var filter: DiscoveryFilter { library.mine.directoryFilter ?? DiscoveryFilter() }
    @State private var draft = DiscoveryFilter()
    @State private var editing = false

    var body: some View {
        let hosts = library.hosts(in: lineup.list)
        let eligible = hosts.filter(filter.includes)
        let people = eligible.filter { matches([$0.name, $0.bio, $0.region, $0.language]) }
        let programs = library.programs(in: lineup.list).filter { program in
            let post = program.kind == .photo || program.kind == .clip
            return (facet == "All" || (facet == "Rooms" && !post) || (facet == "Posts" && post) || (facet == "Clips" && program.kind == .clip)) &&
                library.matchesDiscoveryHost(program, in: lineup.list) &&
                matches([program.title, program.genre, program.summary, library.host(program.hostID, in: lineup.list)?.name ?? ""] + (program.tags ?? []))
        }
        Page("Search") {
            TextField("Search titles, hosts or topics", text: $query).entryStyle().submitLabel(.search)
            ChoiceStrip(options: ["All", "People", "Rooms", "Posts", "Clips"], choice: $facet)
            ActionLink(filter == DiscoveryFilter() ? "Filters" : "Edit active filters") { draft = filter; editing = true }
            DirectoryState()
            if facet == "All" || facet == "People" {
                SectionName("People")
                if people.isEmpty { Text("No matching people.").hint() }
                ForEach(people) { HostRow(host: $0) }
            }
            if facet != "People" {
                SectionName(facet == "All" ? "Programs and posts" : facet)
                if programs.isEmpty { Text("No matching items.").hint() }
                ForEach(programs) { ProgramRow(program: $0) }
            }
        }.sheet(isPresented: $editing) {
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

struct StudioRankings: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var nav: DeskNavigation
    @State private var section = "All hosts"
    @State private var guide = false
    @State private var edition = "On this device"
    var body: some View {
        let programs = library.programs(in: lineup.list).filter {
            section == "All hosts" || (section == "Video stages" ? $0.kind == .stage : $0.kind == .booth)
        }
        let ids = Set(programs.map(\.id))
        let receipts = (library.archive.deliveries ?? []).filter { ids.contains($0.room) && !library.hasBlock($0.sender) }
        let local = Dictionary(grouping: receipts, by: \.host).mapValues { $0.reduce(0) { $0 + $1.quantity } }
        let published = lineup.list.standings ?? []
        let group = section == "All hosts" ? "all" : (section == "Video stages" ? "stage" : "booth")
        let rows = published.filter { $0.group == group && !library.hasBlock($0.hostID) }
        let usingPublished = edition == "Published" && !published.isEmpty
        let scores = usingPublished ? Dictionary(uniqueKeysWithValues: rows.map { ($0.hostID, $0.stamps) }) : local
        let ranked = scores.keys.sorted { a, b in scores[a] == scores[b] ? a < b : (scores[a] ?? 0) > (scores[b] ?? 0) }
        Page("Rankings") {
            if !published.isEmpty { ChoiceStrip(options: ["On this device", "Published"], choice: $edition) }
            ChoiceStrip(options: ["All hosts", "Video stages", "Voice rooms"], choice: $section)
            ActionLink(guide ? "Close guide" : "How ranks work") { guide.toggle() }
            if guide && usingPublished { Text("The published list comes from the studio catalog. Local wallet activity is counted in the device list.").hint() }
            if guide && !usingPublished { Text("Each list counts sleeve stamps recorded in eligible rooms on this device. A gift of three adds three. Your place appears after your first gift as host.").hint() }
            if ranked.isEmpty { EmptyMessage(title: "No ranked hosts yet", detail: usingPublished ? "No results were published for this category." : "Room gifts recorded on this device will appear here.") }
            ForEach(Array(ranked.enumerated()), id: \.element) { i, id in
                if let host = library.host(id, in: lineup.list) {
                    RowAction(title: "\(i + 1). " + host.name, detail: "\(scores[id] ?? 0) stamps") { nav.push(.host(id)) }
                }
            }
            if let me = library.actorID, let i = ranked.firstIndex(of: me) { Text("Your place · \(i + 1)").hint() }
        }
    }
}
