import SwiftUI

private struct PortraitCover<Portrait: View>: View {
    let name: String
    let image: URL?
    @ViewBuilder var portrait: () -> Portrait
    var body: some View {
        VStack(spacing: 12) {
            portrait().padding(3).background(.white, in: Circle())
                .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
            Text(name).font(.system(.largeTitle, design: .rounded).bold())
                .multilineTextAlignment(.center).foregroundStyle(.white)
        }.padding(.horizontal, 16).padding(.top, 28).padding(.bottom, 16)
            .frame(maxWidth: .infinity)
            .background {
                if let image {
                    MediaArtwork(url: image, plate: "PortraitPlate")
                        .overlay { LinearGradient(colors: [Ink.mediaShade.opacity(0.48), Ink.mediaShade.opacity(0.98)], startPoint: .top, endPoint: .bottom) }
                } else {
                    StudioArt(name: "open-windows", collection: .welcome)
                        .overlay { LinearGradient(colors: [Ink.mediaShade.opacity(0.24), Ink.mediaShade], startPoint: .top, endPoint: .bottom) }
                }
            }.clipped()
    }
}

// The photograph owns the full scroll width. Controls and the reading column keep their own insets.
private struct PhotoProfile<Controls: View, Caption: View, BodyContent: View>: View {
    let photo: URL?
    @ViewBuilder let controls: () -> Controls
    @ViewBuilder let caption: () -> Caption
    @ViewBuilder let bodyContent: () -> BodyContent
    @Environment(\.detailReturn) private var detailReturn
    @Environment(\.dismiss) private var dismiss
    @Environment(\.profileTopInset) private var topInset
    @EnvironmentObject private var lineup: LineupDesk
    @State private var artworkFailed = false

    var body: some View {
        GeometryReader { viewport in
            ScrollView {
                VStack(spacing: 0) {
                    VStack(alignment: .leading) {
                        Spacer(minLength: 48)
                        caption()
                    }.padding(.horizontal, 22).padding(.bottom, 18)
                        .frame(maxWidth: .infinity, minHeight: max(220, viewport.size.height * 0.5), alignment: .bottomLeading)
                        .background {
                            MediaArtwork(url: photo, plate: "PortraitPlate", cropAlignment: .top)
                                .overlay { LinearGradient(stops: [.init(color: .clear, location: 0.42), .init(color: .black.opacity(0.46), location: 0.72), .init(color: Ink.ground, location: 1)], startPoint: .top, endPoint: .bottom) }
                        }.clipped()
                    VStack(alignment: .leading, spacing: 15) {
                        if artworkFailed { ActionLink("Reload photos") { lineup.retryArtwork() } }
                        bodyContent()
                    }.padding(.vertical, 16).frame(maxWidth: 780, alignment: .leading).pageMargins()
                }.frame(maxWidth: .infinity)
            }
            .contentMargins(.top, 0, for: .scrollContent)
            .overlay(alignment: .top) {
                HStack {
                    GlyphButton(name: "back", label: "Back") { if let detailReturn { detailReturn() } else { dismiss() } }
                    Spacer()
                    controls()
                }.pageMargins().padding(.top, max(4, topInset + 2))
            }
        }.ignoresSafeArea(.container, edges: .top)
            .onPreferenceChange(ArtworkReadFailure.self) { artworkFailed = $0 }
            .foregroundStyle(Ink.text).background(Ink.ground).toolbar(.hidden, for: .navigationBar)
    }
}

struct AccountPage: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    var body: some View {
        let book = library.mine
        Page("My profile", back: false) {
            TabHeading(title: "My profile") {
                ActionLink("Settings") { nav.push(.settings) }
            }
            VStack(alignment: .leading, spacing: 8) {
                    Button { nav.push(.editProfile) } label: {
                        HStack(spacing: 12) {
                            MediaArtwork(url: book.card.avatar.flatMap { MediaCabinet.url($0) }, plate: "PortraitPlate")
                                .frame(width: 70, height: 70).clipShape(Circle())
                                .overlay { Circle().strokeBorder(Ink.lilac, lineWidth: 2) }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(book.card.name).font(.headline.bold())
                                Text("Level " + String(book.listeningLevel)).font(.caption.weight(.semibold)).foregroundStyle(Ink.link)
                                if !book.card.bio.isEmpty { Text(book.card.bio).font(.caption).lineLimit(2) }
                                if !book.card.interests.isEmpty { Text(book.card.interests.joined(separator: " · ")).font(.caption).foregroundStyle(Ink.subtle) }
                            }
                            Spacer()
                            Text("Edit").font(.subheadline.weight(.medium)).foregroundStyle(Ink.link)
                        }.contentShape(Rectangle())
                    }.buttonStyle(PaperPress()).accessibilityHint("Edit profile and photo")
                    Divider().overlay(Ink.rule)
                    HStack {
                        metric("Following", book.follows.count, .relations("Following"))
                        metric("Saved", book.saves.count, .collection)
                        metric("Private posts", book.posts.count, .outbox)
                    }.padding(.top, 5)
            }
            let shortcutsLayout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
            VStack(alignment: .leading, spacing: 8) {
                Button { nav.push(.checkIn) } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Check-in journal").font(.headline)
                            Spacer()
                            Text("Open").font(.caption.bold()).foregroundStyle(Ink.link)
                        }
                        Text("\(book.checkIns.count) check-ins  ·  Level \(book.listeningLevel)").font(.caption).foregroundStyle(Ink.subtle)
                        ProgressView(value: Double(book.studioVisits % 5), total: 5)
                            .tint(Ink.lilac).accessibilityLabel("Progress to next level")
                    }.padding(14).paperCard(radius: 12)
                }.buttonStyle(PaperPress())
                wallet(balance: book.balanceLabel)
            }
            if let post = book.posts.max(by: { $0.created < $1.created }) {
                Button { nav.push(.post(post.id)) } label: {
                    HStack(spacing: 12) {
                        MediaArtwork(url: MediaCabinet.url(post.media, poster: post.media.kind == .movie), plate: "Sleeve-tape")
                            .frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Latest post").font(.caption.bold()).foregroundStyle(Ink.link)
                            Text(post.caption.isEmpty ? "View post" : post.caption).font(.headline).lineLimit(2)
                        }
                        Spacer(minLength: 4)
                        Glyph(name: "back", size: 12).rotationEffect(.degrees(180))
                    }.padding(10).paperCard()
                }.buttonStyle(PaperPress())
            }
            shortcutsLayout {
                profileTool(.topics, "Topic ideas", .savedTopics)
                profileTool(.plus, "Create", .create)
                profileTool(.messages, "Connections", .relations("Following"))
            }
            SectionName("Library")
            VStack(spacing: 6) {
                libraryRow("Collection", book.saves.count, .collection)
                libraryRow("Photo album", book.album.count, .album)
                libraryRow("My posts", nil, .outbox)
                libraryRow("Running orders", book.orders.count, .orders)
                libraryRow("Listening chart", nil, .chart)
            }
            SectionName("Rewards")
            VStack(spacing: 6) {
                libraryRow("Listening level", book.listeningLevel, .level)
                libraryRow("Stamp bag", book.stamps.values.reduce(0, +), .bag)
                libraryRow("Stamp shop", nil, .shop)
            }
        }
    }
    private func libraryRow(_ title: String, _ count: Int?, _ route: DeskPage) -> some View {
        Button { nav.push(route) } label: {
            HStack(spacing: 10) {
                Text(title).font(.body.weight(.medium))
                Spacer()
                if let count { Text(count.formatted()).font(.subheadline.monospacedDigit()).foregroundStyle(Ink.subtle) }
                Glyph(name: "back", size: 11).rotationEffect(.degrees(180))
            }.padding(.horizontal, 12).padding(.vertical, 7).frame(minHeight: 48)
                .background(Ink.panel, in: RoundedRectangle(cornerRadius: 8)).contentShape(Rectangle())
        }.buttonStyle(PaperPress())
    }

    private func profileTool(_ mark: PaperGlyph, _ label: String, _ route: DeskPage) -> some View {
        Button { nav.push(route) } label: {
            VStack(spacing: 8) {
                Glyph(name: mark.rawValue, size: 28)
                Text(label).font(.caption.weight(.semibold))
            }.frame(maxWidth: .infinity, minHeight: 60).contentShape(Rectangle())
        }.buttonStyle(PaperPress())
    }

    private func metric(_ title: String, _ count: Int, _ page: DeskPage) -> some View {
        Button { nav.push(page) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(count)).font(.title2.bold()).monospacedDigit()
                Text(title).font(.caption)
            }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(PaperPress())
    }
    private func wallet(balance: String) -> some View {
        Button { nav.push(.wallet) } label: {
            HStack(spacing: 12) {
                StudioArt(name: "TokenSingle", fit: true).frame(width: 36, height: 36).clipShape(Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text("My balance").font(.caption)
                    Text(balance).font(.title3.weight(.bold)).monospacedDigit()
                }
                Spacer()
                Text("Wallet").font(.caption.bold()).padding(.horizontal, 10).padding(.vertical, 5)
                    .foregroundStyle(Ink.onAccent).background(.white, in: Capsule())
            }.padding(.horizontal, 13).padding(.vertical, 10).foregroundStyle(.white)
                .background {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(LinearGradient(colors: [Ink.violet, Ink.cobalt],
                                             startPoint: .leading, endPoint: .trailing))
                }.contentShape(Rectangle())
        }.buttonStyle(PaperPress())
    }

}

struct HostPage: View {
    let id: String
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var nav: DeskNavigation
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var shelf = "Posts"
    @State private var report: ReportTarget?
    @State private var blocking = false

    var body: some View {
        Group {
            if let host = library.host(id, in: lineup.list) {
                let programs = library.programs(in: lineup.list).filter { $0.hostID == id }
                let portrait = library.archive.members[id]?.card.avatar.flatMap { MediaCabinet.url($0) }
                    ?? lineup.object(host.portrait) ?? lineup.object(host.avatar)
                PhotoProfile(photo: portrait) {
                    if id != library.actorID {
                        Button { blocking = true } label: {
                            StudioArt(name: "ProfileBlock", fit: true)
                                .frame(width: 20, height: 20).frame(width: 38, height: 38)
                                .background(Ink.ground, in: Circle())
                                .frame(width: 44, height: 44).contentShape(Rectangle())
                        }.buttonStyle(PaperPress()).accessibilityLabel("Block " + host.name)
                            .accessibilityIdentifier("profile.block")
                    }
                } caption: {
                    identity(host)
                } bodyContent: {
                    if !host.bio.isEmpty { Text(host.bio).font(.subheadline).lineSpacing(3) }
                    if let interests = library.archive.members[id]?.card.interests, !interests.isEmpty {
                        Text(interests.joined(separator: " · ")).font(.caption).foregroundStyle(Ink.link)
                    }
                    if id == library.actorID {
                        Button("Edit profile") { nav.push(.editProfile) }.buttonStyle(ConsoleButton())
                    } else {
                        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
                        layout {
                            Button { nav.openContact(.message, with: id, in: library) } label: { ProfileContactLabel(title: "Message", glyph: "messages") }
                                .buttonStyle(PaperPress())
                            VideoVisitButton(peer: id, profileStyle: true)
                        }
                    }
                    ChoiceStrip(options: ["Posts", "Rooms", "Photos"], choice: $shelf)
                    mediaShelf(programs: programs, host: host)
                    if id != library.actorID {
                        ActionLink("Report profile") { report = .host(id) }
                    }
                }
            } else {
                Page("Profile") {
                    if !lineup.catalogReady || lineup.issue != nil {
                        DirectoryState(activity: "Loading profile…")
                    } else {
                        EmptyMessage(title: "Profile unavailable", detail: "You can manage blocked people in Settings.")
                    }
                }
            }
        }.refreshable { await lineup.reload() }
        .studioSheet(item: $report) { ReportPanel(target: $0) }
        .studioSheet(isPresented: $blocking) { BlockPerson(id: id) }
    }

    private func identity(_ host: HostCard) -> some View {
        let counts = library.profileCounts(for: id, in: lineup.list)
        let metadata = [host.region, host.language].filter { !$0.isEmpty }.joined(separator: " · ")
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))
        return VStack(alignment: .leading, spacing: 8) {
            layout {
                Text(host.name).font(.largeTitle.weight(.bold)).foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                if id != library.actorID {
                    FollowButton(isFollowing: library.mine.follows.contains(id)) { library.follow(id) }
                }
            }
            if !metadata.isEmpty { Text(metadata).font(.subheadline).foregroundStyle(.white.opacity(0.88)) }
            FlowChoices(spacing: 18, lineSpacing: 4) {
                metric(counts.followers, "Followers")
                metric(counts.following, "Following")
            }
        }
    }

    private func metric(_ value: Int, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(value.formatted()).font(.headline.bold()).monospacedDigit().foregroundStyle(.white)
            Text(label).font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.85))
        }.accessibilityElement(children: .combine)
    }

    @ViewBuilder private func mediaShelf(programs: [Program], host: HostCard) -> some View {
        let columns = [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 220 : 136), spacing: 9, alignment: .top)]
        if shelf == "Photos" {
            let photos = PublicPictures.pictures(host, library: library, lineup: lineup)
            if photos.isEmpty { Text("No public photos yet.").hint() }
            LazyVGrid(columns: columns, spacing: 9) {
                ForEach(photos) { photo in
                    Button { nav.push(.publicPhotos(id, initialPhoto: photo.id)) } label: {
                        Color.clear.aspectRatio(0.91, contentMode: .fit).overlay {
                            MediaArtwork(url: photo.url, plate: photo.plate, cropAlignment: .top)
                        }.clipShape(RoundedRectangle(cornerRadius: 12))
                    }.buttonStyle(PaperPress()).accessibilityLabel("Open photo · " + photo.title)
                }
            }
        } else {
            let rooms = shelf == "Rooms"
            let entries = programs.filter { rooms ? ($0.kind == .booth || $0.kind == .stage) : $0.kind != .booth }
            if entries.isEmpty { Text(rooms ? "No public rooms yet." : "No public posts yet.").hint() }
            LazyVGrid(columns: columns, alignment: .leading, spacing: 13) {
                ForEach(entries) { item in
                    let isVideo = !rooms && (item.kind == .clip || item.kind == .stage)
                    Button { nav.push(isVideo ? .video(item.id) : .room(item.id)) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Color.clear.aspectRatio(rooms ? 1.15 : 0.91, contentMode: .fit)
                                .overlay { ProgramArtwork(program: item, cropAlignment: .top) }
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(alignment: .bottomTrailing) {
                                    if rooms || isVideo {
                                        Glyph(name: rooms ? "mic" : "play", size: 14).frame(width: 28, height: 28)
                                            .background(Ink.mediaShade.opacity(0.85), in: Circle()).padding(7)
                                    }
                                }
                            Text(item.title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                            if rooms && item.kind == .booth { Text(item.openSeatLabel).font(.caption).foregroundStyle(Ink.subtle) }
                        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(PaperPress())
                }
            }
        }
    }
}

struct ProfileContactLabel: View {
    let title: String
    let glyph: String

    var body: some View {
        HStack(spacing: 7) {
            Glyph(name: glyph, size: 19)
            Text(title).font(.subheadline.weight(.semibold))
        }.padding(.horizontal, 10).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44).foregroundStyle(Ink.text)
            .paperCard(radius: 13, edge: .clear).contentShape(Rectangle())
    }
}

struct RelationsPage: View {
    @EnvironmentObject private var nav: DeskNavigation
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
                Text("\(people.count) mutual connections").hint()
            }
            if people.isEmpty { EmptyMessage(title: "No \(selection.lowercased()) yet", detail: "Follow a profile to start building your connections.") }
            ForEach(people) { person in
                if selection == "Friends" {
                    HStack(spacing: 8) {
                        Button { nav.push(.host(person.id)) } label: {
                            HStack(spacing: 10) {
                                HostPortrait(host: person, size: 42)
                                Text(person.name).font(.headline).multilineTextAlignment(.leading)
                            }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                        }.buttonStyle(PaperPress())
                        GlyphButton(name: "messages", label: "Message " + person.name) { nav.openContact(.message, with: person.id, in: library) }
                        VideoVisitButton(peer: person.id, compact: true)
                    }.padding(10).paperCard(radius: 14, edge: .clear)
                } else { HostRow(host: person) }
            }
        }
    }
}

struct CollectionPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @State private var filter = "Saved"
    @State private var query = ""
    var body: some View {
        let ids = filter == "Saved" ? library.mine.saves : library.mine.likes
        let items = library.programs(in: lineup.list).filter { ids.contains($0.id) }
        let term = query.trimmed
        let matches = items.filter { program in
            term.isEmpty || program.title.localizedStandardContains(term)
                || library.host(program.hostID, in: lineup.list)?.name.localizedStandardContains(term) == true
        }
        Page("Collection") {
            ChoiceStrip(options: ["Saved", "Liked"], choice: $filter)
            if items.isEmpty { EmptyMessage(title: "Your \(filter.lowercased()) shelf is empty", detail: "Use the bookmark or heart in a program to keep it here.") }
            if !items.isEmpty || !query.isEmpty {
                TextField("Find by title or creator", text: $query).entryStyle()
                    .autocorrectionDisabled().submitLabel(.search)
            }
            if !items.isEmpty && matches.isEmpty {
                Text("No matches in this list.").hint()
                ActionLink("Clear search") { query = "" }
            }
            ForEach(matches) { ProgramRow(program: $0) }
        }
    }
}

struct ProfileEditor: View {
    var welcome = false
    @EnvironmentObject private var library: StudioLibrary
    @Environment(\.dismiss) private var dismiss
    @Environment(\.detailReturn) private var detailReturn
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
            if let issue { Text(issue).hint().fixedSize(horizontal: false, vertical: true) }
            Button(saving ? "Saving…" : "Save profile") { save() }
                .buttonStyle(ConsoleButton())
        } content: {
            if welcome { ActionLink("Set up later") { if library.edit({ $0.needsProfile = false }) { dismiss() } } }
            photoSection
            TextField("Display name", text: $card.name).entryStyle()
            TextField("Short bio", text: $card.bio, axis: .vertical).lineLimit(2...4).entryStyle()
            TextField("Country or region", text: $card.region).entryStyle()
            TextField("Language (optional)", text: Binding(get: { card.language ?? "" }, set: { card.language = String($0.prefix(60)) })).entryStyle()
            FlowChoices {
                ForEach(["Daily life", "Travel", "Food", "Photography", "Sports", "Movies"], id: \.self) { tag in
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
                PreferenceLine(title: "Include age and gender in profile searches", enabled: card.searchableDetails == true) {
                    card.searchableDetails = !(card.searchableDetails ?? false)
                }
                Text("Your full birthday stays private. Search can use age and gender only when you enable this option and list your profile.").hint()
            }
            Button { card.discoverable.toggle() } label: {
                HStack { Text("List my profile in the studio directory"); Spacer(); Text(card.discoverable ? "On" : "Off").foregroundStyle(card.discoverable ? Ink.link : Ink.subtle) }
                    .frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityValue(card.discoverable ? "On" : "Off")
            Text("Profiles are visible to accounts sharing this installation. Your private album and outbox are hidden.").hint()
        }.disabled(saving)
        .onAppear {
            if !initialized {
                card = library.mine.card
                interests = card.interests.joined(separator: ", ")
                birthday = card.birthday ?? ""
                gender = card.gender ?? ""
                initialized = true
            }
        }.onDisappear { writer?.cancel() }
        .studioSheet(isPresented: $pickingDate) { BirthdayEntry(value: $birthday) }
    }

    private var photoSection: some View {
        let current = removeAvatar ? nil : card.avatar.flatMap { MediaCabinet.url($0) }
        return VStack(spacing: 0) {
            PortraitCover(name: card.name, image: nil) {
                MediaArtwork(url: pick?.file ?? current, plate: "PortraitPlate")
                    .frame(width: 106, height: 106).clipShape(Circle())
            }
            VStack(spacing: 4) {
                MediaPickerActions(profilePhoto: true) { image in
                    pick = image
                    removeAvatar = false
                }
                if pick != nil || current != nil {
                    ActionLink("Remove photo") { pick = nil; removeAvatar = true }
                }
            }.padding(12)
        }.frame(maxWidth: .infinity).paperCard(radius: 22, edge: Ink.rule.opacity(0.5))
    }

    private func save() {
        guard !saving, let account = library.actorID else { return }
        issue = nil
        guard !card.name.trimmed.isEmpty else { issue = "Add a display name."; return }
        guard library.mayShare([card.name, card.bio, card.region, interests, gender].joined(separator: " ")) else { return }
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
            guard !Task.isCancelled, library.actorID == account else { saving = false; return }
            @MainActor func update(_ media: Attachment?) -> Bool {
                edited.avatar = media
                return library.edit { $0.card = edited; $0.needsProfile = false }
            }
            let ok: Bool
            if let pick { ok = await library.attach(pick, commit: { update($0) }) }
            else { ok = update(removeAvatar ? nil : old) }
            saving = false
            if ok {
                if let old, old != edited.avatar { MediaCabinet.discard(old) }
                if !welcome, let detailReturn { detailReturn() } else { dismiss() }
            } else { issue = "Your profile could not be saved." }
        }
    }
}
