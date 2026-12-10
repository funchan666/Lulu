import SwiftUI

struct AccountPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    var body: some View {
        let book = library.mine
        Page("Me", back: false) {
            ActionLink("Settings") { nav.push(.settings) }
        } content: {
            HStack(spacing: 15) {
                MediaArtwork(url: book.card.avatar.flatMap { MediaCabinet.url($0) }, plate: "PortraitPlate")
                    .frame(width: 76, height: 76).clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(book.card.name).font(.title2.bold())
                    ActionLink("Edit profile") { nav.push(.editProfile) }
                }
                Spacer()
            }
            if !book.card.bio.isEmpty { Text(book.card.bio).hint() }
            if !book.card.interests.isEmpty { Text(book.card.interests.joined(separator: " · ")).hint() }
            SectionName("My studio")
            VStack(spacing: 0) {
                RowAction(title: "Running orders", detail: "\(book.orders.count)") { nav.push(.orders) }
                RowAction(title: "Collection", detail: "\(book.saves.count)") { nav.push(.collection) }
                RowAction(title: "Studio outbox", detail: "\(book.posts.count)") { nav.push(.outbox) }
                RowAction(title: "Photo album", detail: "\(book.album.count)") { nav.push(.album) }
                RowAction(title: "Connections", detail: "\(book.follows.count) following") { nav.push(.relations("Following")) }
            }
            SectionName("Listening desk")
            VStack(spacing: 0) {
                RowAction(title: "Wallet", detail: book.balanceLabel) { nav.push(.wallet) }
                RowAction(title: "Check-in journal", detail: "Level \(book.listeningLevel)") { nav.push(.checkIn) }
                RowAction(title: "Listening level", detail: "\(book.listeningLevel)") { nav.push(.level) }
                RowAction(title: "Stamp bag", detail: "\(book.stamps.values.reduce(0, +)) owned") { nav.push(.bag) }
                RowAction(title: "Stamp shop") { nav.push(.shop) }
            }
        }
    }
}

struct HostPage: View {
    let id: String
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var nav: DeskNavigation
    @State private var shelf = "All programs"
    @State private var report: ReportTarget?
    @State private var blocking = false
    @State private var call: CallKind?
    @EnvironmentObject private var playback: PlaybackDesk
    var body: some View {
        Page("Profile") {
            if let host = library.host(id, in: lineup.list) {
                if library.archive.members[id] == nil {
                    let url = lineup.object(host.portrait)
                    Color.clear.aspectRatio(2.5, contentMode: .fit)
                        .overlay { MediaArtwork(url: url, plate: "PortraitPlate", missing: !lineup.preview && url == nil) }
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                HStack(spacing: 13) {
                    HostPortrait(host: host, size: 62)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(host.name).font(.title2.bold())
                        Text([host.region, host.language].filter { !$0.isEmpty }.joined(separator: " · ")).hint()
                    }
                }
                if !host.bio.isEmpty { Text(host.bio) }
                if let interests = library.archive.members[id]?.card.interests, !interests.isEmpty {
                    Text(interests.joined(separator: " · ")).hint()
                }
                if library.archive.members[id] == nil && lineup.preview { Text("Preview host · Reserved portrait").hint() }
                if id == library.actorID {
                    ActionLink("Edit profile") { nav.push(.editProfile) }
                } else {
                    FlowChoices {
                        Button(library.mine.follows.contains(id) ? "Following" : "Follow") { library.follow(id) }
                            .buttonStyle(ConsoleButton(filled: !library.mine.follows.contains(id)))
                        ActionLink("Message") { nav.push(.chat(id)) }
                        ActionLink("Video call") {
                            guard library.mutual(id) else { library.notice = "Follow each other before preparing a video call."; return }
                            playback.stop(); call = .video
                        }
                    }
                }
                let programs = library.programs(in: lineup.list).filter { $0.hostID == id }
                RowAction(title: "Public photos", detail: "View gallery") { nav.push(.publicPhotos(id)) }
                let following = library.archive.members[id]?.follows.filter { !library.hasBlock($0) }.count ?? 0
                let followers = library.archive.members.filter { !library.hasBlock($0.key) && $0.value.follows.contains(id) }.count
                Text("\(following) following · \(followers) local followers").hint()
                SectionName("Programs")
                ChoiceStrip(options: ["All programs", "Rooms", "Clips", "Photo posts"], choice: $shelf)
                let selected = programs.filter { item in
                    switch shelf {
                    case "Rooms": return item.kind == .booth || item.kind == .stage
                    case "Clips": return item.kind == .clip
                    case "Photo posts": return item.kind == .photo
                    default: return true
                    }
                }
                if selected.isEmpty { Text("No listed items in this category.").hint() }
                ForEach(selected) { ProgramRow(program: $0) }
                if id != library.actorID {
                    Divider().overlay(Ink.rule)
                    FlowChoices {
                        ActionLink("Report profile") { report = .host(id) }
                        ActionLink(blocking ? "Confirm block" : "Block") {
                            if blocking { library.block(id); blocking = false } else { blocking = true }
                        }
                        if blocking { ActionLink("Cancel") { blocking = false } }
                    }
                }
            } else { EmptyMessage(title: "Profile unavailable", detail: "You can manage blocked people in Settings.") }
        }.refreshable { await lineup.reload() }
        .sheet(item: $report) { ReportPanel(target: $0) }.sheet(item: $call) { WaitingCall(peer: id, kind: $0) }
    }
}

struct RelationsPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @State private var selection: String
    init(initial: String) { _selection = State(initialValue: initial) }
    var body: some View {
        let people = library.hosts(in: lineup.list).filter { person in
            switch selection {
            case "New": return library.actorID.map { library.archive.members[person.id]?.follows.contains($0) == true && !library.mutual(person.id) } ?? false
            case "Friends": return library.mutual(person.id)
            case "Followers": return library.actorID.map { library.archive.members[person.id]?.follows.contains($0) == true } ?? false
            default: return library.mine.follows.contains(person.id)
            }
        }
        Page("Connections") {
            ChoiceStrip(options: ["Following", "Followers", "Friends", "New"], choice: $selection)
            if selection == "Friends" {
                let attempts = (library.mine.callAttempts ?? []).filter { !library.hasBlock($0.peer) }
                Text("\(attempts.count) local call preparations · \(people.count) mutual connections").hint()
            }
            if people.isEmpty { EmptyMessage(title: "No \(selection.lowercased()) yet", detail: "Connections reflect follows made by listeners on this device.") }
            ForEach(people) { HostRow(host: $0) }
        }
    }
}

struct CollectionPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @State private var filter = "Saved"
    var body: some View {
        let ids = filter == "Saved" ? library.mine.saves : library.mine.likes
        let items = library.programs(in: lineup.list).filter { ids.contains($0.id) }
        Page("Collection") {
            ChoiceStrip(options: ["Saved", "Liked"], choice: $filter)
            if items.isEmpty { EmptyMessage(title: "Your \(filter.lowercased()) shelf is empty", detail: "Use the bookmark or heart in a program to keep it here.") }
            ForEach(items) { ProgramRow(program: $0) }
        }
    }
}

struct ProfileEditor: View {
    var welcome = false
    @EnvironmentObject private var library: StudioLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var card = PersonalCard(name: "")
    @State private var interests = ""
    @State private var birthday = ""
    @State private var gender = ""
    @State private var details = false
    @State private var pickingDate = false
    @State private var pick: PickedMedia?
    @State private var removeAvatar = false
    @State private var saving = false
    @State private var initialized = false
    @State private var writer: Task<Void, Never>?
    @State private var issue: String?
    var body: some View {
        Page(welcome ? "Your first profile" : "Edit profile", back: !welcome) {
            if welcome { ActionLink("Set up later") { if library.edit({ $0.needsProfile = false }) { dismiss() } } }
            HStack(spacing: 14) {
                let old = removeAvatar ? nil : card.avatar.flatMap { MediaCabinet.url($0) }
                MediaArtwork(url: pick?.file ?? old, plate: "PortraitPlate").frame(width: 70, height: 70).clipShape(Circle())
                if pick != nil || old != nil { ActionLink("Remove photo") { pick = nil; removeAvatar = true } }
            }
            MediaPickerActions { pick = $0; removeAvatar = false }
            TextField("Display name", text: $card.name).entryStyle()
            TextField("Short bio", text: $card.bio, axis: .vertical).lineLimit(2...4).entryStyle()
            TextField("Country or region", text: $card.region).entryStyle()
            TextField("Language (optional)", text: Binding(get: { card.language ?? "" }, set: { card.language = String($0.prefix(60)) })).entryStyle()
            FlowChoices {
                ForEach(["Vinyl", "Live music", "Storytelling", "Radio"], id: \.self) { tag in
                    let values = interests.split(separator: ",").map { String($0).trimmed }.filter { !$0.isEmpty }
                    ActionLink(values.contains(tag) ? tag + " · Added" : tag) {
                        interests = (values.contains(tag) ? values.filter { $0 != tag } : values + [tag]).joined(separator: ", ")
                    }
                }
            }
            TextField("Interests, separated by commas", text: $interests).entryStyle()
            ActionLink(details ? "Hide personal details" : "Personal details") { details.toggle() }
            if details {
                TextField("Birthday (YYYY-MM-DD)", text: $birthday).keyboardType(.numbersAndPunctuation).entryStyle()
                ActionLink("Choose birthday") { pickingDate = true }
                TextField("Gender (optional)", text: $gender).entryStyle()
                FlowChoices {
                    ForEach(["Woman", "Man", "Nonbinary", "Clear"], id: \.self) { option in
                        ActionLink(option) { gender = option == "Clear" ? "" : option }
                    }
                }
                PreferenceLine(title: "Use age and gender in local search", enabled: card.searchableDetails == true) {
                    card.searchableDetails = !(card.searchableDetails ?? false)
                }
                Text("Your full birthday stays private. Search can use age and gender only when you enable this option and list your profile.").hint()
            }
            Button { card.discoverable.toggle() } label: {
                HStack { Text("List me in the local directory"); Spacer(); Text(card.discoverable ? "On" : "Off").foregroundStyle(Ink.apricot) }
                    .frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityValue(card.discoverable ? "On" : "Off")
            Text("Listed profiles can be found by other accounts on this device. Your private album and outbox stay yours.").hint()
            if let issue { Text(issue).hint() }
            Button(saving ? "Saving…" : "Save profile") { save() }.buttonStyle(ConsoleButton()).disabled(saving)
        }.onAppear {
            if !initialized {
                card = library.mine.card
                interests = card.interests.joined(separator: ", ")
                birthday = card.birthday ?? ""
                gender = card.gender ?? ""
                initialized = true
            }
        }.onDisappear { writer?.cancel() }
        .sheet(isPresented: $pickingDate) { BirthdayEntry(value: $birthday) }
    }

    private func save() {
        guard !saving, !card.name.trimmed.isEmpty else { issue = "Add a display name."; return }
        var edited = card
        let date = birthday.trimmed
        if !date.isEmpty {
            let format = DateFormatter()
            format.locale = Locale(identifier: "en_US_POSIX")
            format.calendar = Calendar(identifier: .gregorian)
            format.dateFormat = "yyyy-MM-dd"
            format.isLenient = false
            guard let value = format.date(from: date), value <= Date(), format.string(from: value) == date else {
                issue = "Enter a valid birthday in YYYY-MM-DD format."; return
            }
        }
        edited.birthday = date.isEmpty ? nil : date
        edited.gender = gender.trimmed.isEmpty ? nil : String(gender.trimmed.prefix(40))
        edited.name = String(card.name.trimmed.prefix(40))
        edited.bio = String(card.bio.trimmed.prefix(180))
        edited.region = String(card.region.trimmed.prefix(60))
        edited.interests = interests.split(separator: ",").map { String($0).trimmed }.filter { !$0.isEmpty }.prefix(8).map { String($0.prefix(30)) }
        let old = library.mine.card.avatar
        saving = true
        writer = Task { @MainActor in
            guard !Task.isCancelled else { saving = false; return }
            func update(_ media: Attachment?) -> Bool {
                edited.avatar = media
                return library.edit { $0.card = edited; $0.needsProfile = false }
            }
            let ok: Bool
            if let pick { ok = await library.attach(pick, commit: { update($0) }) }
            else { ok = update(removeAvatar ? nil : old) }
            saving = false
            if ok {
                if let old, old != edited.avatar { MediaCabinet.discard(old) }
                dismiss()
            } else { issue = "Your profile could not be saved." }
        }
    }
}
