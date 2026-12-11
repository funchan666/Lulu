import SwiftUI
import UniformTypeIdentifiers

struct CreationDesk: View {
    @EnvironmentObject private var nav: DeskNavigation
    var body: some View {
        Page("Create") {
            RowAction(title: "Frame press", detail: "Make a contact sheet from a clip") { nav.push(.framePress(nil)) }
            RowAction(title: "Video stage", detail: "Choose a recording") { nav.push(.videoStage) }
            RowAction(title: "Voice room", detail: "Start a topic and invite replies") { nav.push(.createRoom) }
            RowAction(title: "New post", detail: "Photo or clip") { nav.push(.publish) }
        }
    }
}

struct SetUpBooth: View {
    var video = false
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    @State private var title = ""
    @State private var topic = ""
    @State private var genre = "Daily life"
    @State private var seats = "6"
    @State private var extraTags: Set<String> = []
    @State private var goal = ""
    @State private var listed = false
    @State private var restored = false
    @State private var created = false
    @State private var openedBy: String?
    @State private var saving = false
    @State private var writer: Task<Void, Never>?
    @State private var feedback: String?
    @Environment(\.scenePhase) private var phase
    private var key: String { video ? "stage" : "booth" }
    private let topics = ["Daily life", "Travel", "Food", "Film", "Open chat"]

    var body: some View {
        let cover = library.mine.setupMedia?[key]
        Page(video ? "New video stage" : "New voice room") {
            VStack(alignment: .leading, spacing: 12) {
                SectionName(video ? "Your stage" : "Your room")
                TextField("Room name", text: $title).entryStyle()
                Text("Discussion topic").font(.subheadline.bold()).foregroundStyle(Ink.link)
                TextField("What should people bring to the conversation?", text: $topic, axis: .vertical)
                    .lineLimit(2...5).entryStyle().accessibilityLabel("Discussion topic")
                    .onChange(of: topic) { _, value in if value.count > 400 { topic = String(value.prefix(400)) } }
            }.padding(16).paperCard(radius: 18)
            TextField("Target visits (optional)", text: $goal).keyboardType(.numberPad).entryStyle()
            SectionName("Category")
            ChoiceStrip(options: topics.contains(genre) ? topics : [genre] + topics, choice: $genre)
            SectionName("Additional tags")
            FlowChoices {
                ForEach(topics.filter { $0 != genre }, id: \.self) { tag in
                    ActionLink(extraTags.contains(tag) ? tag + " · Added" : tag) {
                        if !extraTags.insert(tag).inserted { extraTags.remove(tag) }
                    }
                }
            }
            if video {
                SectionName("Seats")
                ChoiceStrip(options: ["2", "3", "4", "6", "8", "9", "12"], choice: $seats)
            }
            SectionName(video ? "Stage photo or clip" : "Room cover")
            if let cover {
                MediaArtwork(url: MediaCabinet.url(cover, poster: cover.kind == .movie), plate: "Sleeve-microphone", fit: true).frame(height: 150)
                ActionLink("Remove attachment") {
                    if library.edit({ $0.setupMedia?[key] = nil }) { MediaCabinet.discard(cover) }
                }.disabled(saving)
            }
            MediaPickerActions(movies: video) { saveCover($0) }.disabled(saving)
            if library.mine.card.discoverable {
                PreferenceLine(title: "List in the studio directory", enabled: listed) { listed.toggle() }
            }
            if video {
                Text(listed && library.mine.card.discoverable ? "Other accounts on this iPhone can find this stage in the studio directory." : "For the community feed, submit your clip from New post.").hint()
            } else {
                Text(listed && library.mine.card.discoverable ? "Other accounts on this iPhone can enter this room." : "Only you can open this room.").hint()
            }
            if let feedback { Text(feedback).hint() }
            FlowChoices {
                Button(saving ? "Saving media…" : (video ? "Create video stage" : "Create voice room")) { create() }.buttonStyle(ConsoleButton()).disabled(saving)
                ActionLink("Save draft") { if saveDraft() { feedback = "Room draft saved." } }.disabled(saving)
            }
        }.onAppear {
            guard !restored else { return }
            openedBy = library.actorID
            let drafts = library.mine.drafts
            title = drafts[key + ".title"] ?? ""; topic = drafts[key + ".topic"] ?? ""
            genre = drafts[key + ".genre"] ?? genre; seats = drafts[key + ".seats"] ?? seats
            goal = drafts[key + ".goal"] ?? ""; listed = drafts[key + ".listed"] == "yes"
            extraTags = Set((drafts[key + ".tags"] ?? "").split(separator: "|").map(String.init))
            restored = true
        }.onDisappear { writer?.cancel(); _ = saveDraft() }
        .onChange(of: phase) { _, next in if next == .background { _ = saveDraft() } }
    }

    @discardableResult private func saveDraft() -> Bool {
        guard restored, !created, openedBy == library.actorID else { return false }
        let fields = ["title": String(title.prefix(70)), "topic": String(topic.prefix(400)), "goal": goal, "genre": genre,
                      "seats": seats, "tags": extraTags.sorted().joined(separator: "|"), "listed": listed ? "yes" : "no"]
        return library.edit { book in for (name, value) in fields { book.drafts[key + "." + name] = value } }
    }

    private func saveCover(_ picked: PickedMedia) {
        guard !saving, library.actorID == openedBy else { return }
        let previous = library.mine.setupMedia?[key]
        saving = true
        writer = Task {
            let ok = await library.attach(picked) { media in
                library.edit { book in
                    if book.setupMedia == nil { book.setupMedia = [:] }
                    book.setupMedia?[key] = media
                }
            }
            if ok, let previous { MediaCabinet.discard(previous) }
            saving = false
        }
    }

    private func create() {
        guard !saving, let owner = library.actorID, owner == openedBy else { return }
        guard !title.trimmed.isEmpty, !topic.trimmed.isEmpty else { feedback = "Add a name and a topic."; return }
        guard library.mayShare(title + " " + topic) else { return }
        let target = Int(goal.trimmed)
        guard goal.trimmed.isEmpty || (1...1_000_000).contains(target ?? 0) else { feedback = "Use a visit goal from 1 to 1,000,000."; return }
        let program = Program(id: UUID().uuidString, hostID: owner, title: String(title.trimmed.prefix(70)), kind: video ? .stage : .booth,
                              genre: genre, summary: String(topic.trimmed.prefix(400)), sleeve: .microphone, seats: Int(seats) ?? 6,
                              tags: extraTags.subtracting([genre]).sorted(), goal: target)
        let ok = library.edit { book in
            let media = book.setupMedia?.removeValue(forKey: key)
            book.booths.insert(BoothDraft(program: program, cover: media?.kind == .image ? media : nil,
                                          performance: media?.kind == .movie ? media : nil, listed: listed && book.card.discoverable), at: 0)
            book.drafts = book.drafts.filter { !$0.key.hasPrefix(key + ".") }
        }
        if ok { created = true; nav.replaceTop(with: .room(program.id)) }
    }
}

struct RoomMusic: View {
    let programID: String
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var playback: PlaybackDesk
    @State private var importing = false
    @State private var loading = false
    @State private var issue: String?
    @State private var volume: Float = 0.7
    @State private var showingTracks = false
    @State private var tracks: [CueTrack] = []
    @State private var tracksLoading = false
    @State private var tracksFailed = false
    @State private var trackAttempt = 0
    @State private var chosen: CueTrack?
    @State private var copyTask: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) { Glyph(name: "phones", size: 18); SectionName("Booth music") }
            ActionLink(showingTracks ? "Close track list" : "Backing tracks") { showingTracks.toggle() }
            if showingTracks {
                if tracksLoading { ResourceActivity("Loading backing tracks…") }
                if tracksFailed { ActionLink("Reload backing tracks") { trackAttempt += 1 } }
                ForEach(tracks) { track in
                    ActionLink(chosen == track && playback.active == track.url && playback.canPause ? "Pause " + track.title : track.title) {
                        issue = nil
                        chosen = track
                        playback.toggle(track.url, loop: true)
                        playback.player.volume = volume
                    }
                }
            }
            if let item = library.mine.soundtracks[programID], let url = MediaCabinet.url(item) {
                FlowChoices {
                    ActionLink(playback.active == url && playback.canPause ? "Pause loop" : "Play loop") {
                        chosen = nil; playback.toggle(url, loop: true); playback.player.volume = volume
                    }
                }
            }
            if let active = playback.active, active == chosen?.url || active == library.mine.soundtracks[programID].flatMap({ MediaCabinet.url($0) }) {
                FlowChoices {
                    ActionLink("Quieter") { volume = max(0, volume - 0.1); playback.player.volume = volume }
                    ActionLink("Louder") { volume = min(1, volume + 0.1); playback.player.volume = volume }
                    ActionLink(volume == 0 ? "Unmute" : "Mute") { volume = volume == 0 ? 0.7 : 0; playback.player.volume = volume }
                    ActionLink("Stop") { playback.stop(); chosen = nil }
                }
                Text("Volume · \(Int(volume * 100))%").hint()
            }
            ActionLink(loading ? "Importing…" : "Choose an audio file") { importing = true }.disabled(loading)
            if let issue = issue ?? playback.fault { Text(issue).hint() }
        }
        .task(id: showingTracks ? trackAttempt : nil) {
            guard showingTracks else { tracks = []; return }
            tracks = []
            tracksFailed = false
            tracksLoading = true
            do {
                let updated = try await CueTrack.catalog()
                try Task.checkCancellation()
                tracks = updated
            } catch {
                guard !Task.isCancelled else { return }
                tracksFailed = true
            }
            tracksLoading = false
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio]) { result in
            guard case .success(let url) = result, let owner = library.actorID else { return }
            loading = true
            copyTask = Task {
                defer { loading = false }
                do {
                    let item = try await Task.detached(priority: .userInitiated) {
                        let scoped = url.startAccessingSecurityScopedResource()
                        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                        return try MediaCabinet.stage(url, kind: .sound)
                    }.value
                    guard owner == library.actorID, !Task.isCancelled else { return }
                    let old = library.mine.soundtracks[programID]
                    if await library.attach(item, commit: { media in library.edit { $0.soundtracks[programID] = media } }) {
                        playback.stop(); if let old { MediaCabinet.discard(old) }; issue = nil
                    }
                } catch { issue = error.localizedDescription }
            }
        }.onDisappear { copyTask?.cancel() }
    }
}
