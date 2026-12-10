import SwiftUI

struct ProgramPage: View {
    let id: String
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var nav: DeskNavigation
    @EnvironmentObject private var playback: PlaybackDesk
    @State private var report: ReportTarget?
    @State private var notesOpen = false
    @State private var fullImage = false
    @State private var roomPanel: RoomTool?
    @StateObject private var line = RehearsalLine()
    @State private var afterPanel: DeskPage?
    @State private var leaving = false
    @State private var screening = false
    @State private var blocking: String?
    @Environment(\.scenePhase) private var appPhase
    @State private var moreTools = false
    @State private var seat: Int?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let program = library.programs(in: lineup.list).first { $0.id == id }
        if program?.kind == .clip {
            VideoPostDetail(id: id, openedFromRoom: true)
        } else {
            roomContent(program)
        }
    }

    private func roomContent(_ program: Program?) -> some View {
        Page(program?.kind.label ?? "Program", backAction: {
            if program?.kind == .booth || program?.kind == .stage { roomPanel = .exit } else { nav.pop(.room(id)) }
        }) {
            if let program {
                if program.kind == .booth {
                    boothStage(program)
                    ActionLink(moreTools ? "Hide room tools" : "More room tools") { moreTools.toggle() }
                } else {
                    stage(program)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(program.title).font(.system(.title, design: .rounded).bold())
                        Text(program.summary).hint()
                    }
                }
                if program.kind != .booth || moreTools {
                if let cues = program.replay, !cues.isEmpty { ReplayNotes(program: program, cues: cues) }
                if program.kind != .booth, let host = library.host(program.hostID, in: lineup.list) { HostRow(host: host) }
                if program.kind == .booth || program.kind == .stage {
                    if let tags = program.tags, !tags.isEmpty { Text(tags.joined(separator: " · ")).hint() }
                    if let goal = program.goal { Text("Room goal · \(goal) visits").hint() }
                    RoomConsole(program: program, panel: $roomPanel)
                    if program.kind != .booth {
                    SectionName("Room seats")
                    Text(program.hostID == library.actorID ? "Your rehearsal on this device." : "Try a seat in this room preview.").hint()
                    let own = library.mine.booths.first { $0.id == id }
                    let currentSeat = own?.seat ?? seat
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 106), spacing: 8)], spacing: 8) {
                        ForEach(1...max(1, min(program.seats, 12)), id: \.self) { number in
                            let credit = program.creditedSeats?.first { $0.number == number }
                            let guest = credit.flatMap { library.host($0.hostID, in: lineup.list) }
                            let label = guest.map { "Seat \(number) · " + $0.name } ?? (credit == nil ? (currentSeat == number ? "Seat \(number) · You" : "Seat \(number)") : "Seat \(number) · Reserved")
                            Button {
                                if let guest { nav.push(.host(guest.id)); return }
                                guard credit == nil else { return }
                                let next: Int? = currentSeat == number ? nil : number
                                if own != nil {
                                    library.edit { book in
                                        if let index = book.booths.firstIndex(where: { $0.id == id }) { book.booths[index].seat = next }
                                    }
                                } else { seat = next }
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Glyph(name: "mic", size: 16)
                                        Text("Seat " + String(number)).font(.caption.weight(.semibold))
                                    }
                                    Text(guest?.name ?? (credit != nil ? "Reserved" : (currentSeat == number ? "You" : "Available")))
                                        .font(.subheadline.bold()).fixedSize(horizontal: false, vertical: true)
                                }.padding(10).frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
                                    .foregroundStyle(currentSeat == number ? Ink.onAccent : Ink.text)
                                    .paperCard(fill: currentSeat == number ? Ink.lilac : Ink.panel, radius: 14)
                            }.buttonStyle(PaperPress()).accessibilityLabel(label)
                                .disabled(credit != nil && guest == nil)
                                .accessibilityAddTraits(currentSeat == number ? .isSelected : [])
                        }
                    }
                    }
                    RoomMusic(programID: id)
                }
                FlowChoices(spacing: 8) {
                    GlyphButton(name: "heart", label: library.mine.likes.contains(id) ? "Unlike" : "Like", selected: library.mine.likes.contains(id)) {
                        library.edit { if !$0.likes.insert(id).inserted { $0.likes.remove(id) } }
                    }
                    Text("\(library.archive.members.values.filter { $0.likes.contains(id) }.count)").font(.subheadline.monospacedDigit())
                    GlyphButton(name: "save", label: library.mine.saves.contains(id) ? "Remove from collection" : "Save to collection", selected: library.mine.saves.contains(id)) {
                        library.edit { if !$0.saves.insert(id).inserted { $0.saves.remove(id) } }
                    }
                    if program.hostID != library.actorID {
                        ActionLink("Report") { report = .program(id) }
                        ActionLink("Block") { blocking = program.hostID }
                    }
                }
                Button(library.mine.orders[id] == nil ? "Make a running order" : "Open running order") {
                    if library.mine.orders[id] != nil || library.edit({ $0.orders[id] = .forRoom(program) }) { nav.push(.order(id)) }
                }.buttonStyle(ConsoleButton())
                ProgramStamps(id: id)
                let notes = library.notes(for: id)
                SectionName("Discussion · \(notes.count)")
                ForEach(notes.suffix(2)) { note in Text(note.text).font(.subheadline).lineLimit(2) }
                ActionLink(notes.isEmpty ? "Write the first note" : "Read or write a note") { notesOpen = true }
                }
            } else {
                DirectoryState()
                EmptyMessage(title: "Program unavailable", detail: "This program may be hidden or the lineup may have changed.")
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let program, program.kind == .booth {
                let mySeat = selectedSeat
                let freeSeat = seatNumbers(program).first { n in !(program.creditedSeats ?? []).contains { $0.number == n } }
                HStack(spacing: 10) {
                    GlyphButton(name: "messages", label: "Room chat") { roomPanel = .chat }
                    GlyphButton(name: "mic", label: "Mic rehearsal") { roomPanel = .microphone }
                    Button {
                        changeSeat(mySeat == nil ? freeSeat : nil)
                    } label: {
                        Text(mySeat != nil ? "Leave seat" : (freeSeat == nil ? "Seats full" : "Take a seat"))
                            .font(.headline).frame(maxWidth: .infinity, minHeight: 46)
                            .foregroundStyle(Ink.onAccent).background(Ink.accent, in: Capsule())
                    }.buttonStyle(PaperPress()).disabled(mySeat == nil && freeSeat == nil)
                        .accessibilityIdentifier("room.seatAction")
                }.padding(.horizontal, 18).padding(.vertical, 7).frame(maxWidth: 780)
                    .frame(maxWidth: .infinity).background(Ink.ground)
            }
        }
        .refreshable { await lineup.reload() }
        .onChange(of: program?.id) { _, current in
            if current == nil { playback.stop(); line.finish(); screening = false; notesOpen = false; roomPanel = nil; fullImage = false }
        }
        .onAppear { if let program { library.visit(program) } }
        .onChange(of: appPhase) { _, phase in if phase == .background { line.finish() } }
        .onChange(of: program?.id) { _, _ in if let program { library.visit(program) } }
        .onDisappear { if !screening { playback.stop(); line.finish() } }
        .studioSheet(item: $roomPanel, onDismiss: {
            if let destination = afterPanel { afterPanel = nil; nav.push(destination) }
            if leaving { leaving = false; nav.pop(.room(id)) }
        }) { tool in
            if let program {
                RoomPanelPage(tool: tool, program: program, line: line, open: { afterPanel = $0; roomPanel = nil },
                              leave: { leaving = true; roomPanel = nil })
            }
        }
        .studioFullScreenCover(isPresented: $screening, onDismiss: openAfterCover) {
            if let program { ScreeningRoom(program: program, openHost: { afterPanel = .host($0); screening = false }) }
        }
        .studioSheet(isPresented: $notesOpen, onDismiss: openAfterCover) {
            ProgramDiscussion(id: id, openHost: { afterPanel = .host($0); notesOpen = false })
        }
        .studioSheet(isPresented: Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } })) {
            if let person = blocking { BlockPerson(id: person) }
        }
        .studioSheet(item: $report) { target in ReportPanel(target: target) }
        .studioSheet(isPresented: $fullImage) {
            if let program {
                VStack { SheetClose(title: program.title)
                    ProgramArtwork(program: program, fit: true)
                    if lineup.object(program.cover) != nil { ActionLink("Reload image") { lineup.refresh() } }
                }.background(Ink.ground)
            }
        }
    }

    private var selectedSeat: Int? {
        if let booth = library.mine.booths.first(where: { $0.id == id }) { return booth.seat }
        return seat
    }

    private func seatNumbers(_ program: Program) -> ClosedRange<Int> {
        1...max(1, min(program.seats, 12))
    }

    private func changeSeat(_ next: Int?) {
        if library.mine.booths.contains(where: { $0.id == id }) {
            library.edit { book in
                if let index = book.booths.firstIndex(where: { $0.id == id }) { book.booths[index].seat = next }
            }
        } else { seat = next }
    }

    @ViewBuilder private func boothStage(_ program: Program) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(program.genre + "  ·  Room preview").font(.subheadline.weight(.semibold)).foregroundStyle(Ink.lilac)
            Text(program.title).font(.system(.largeTitle, design: .rounded).bold())
            Text(program.summary).font(.body).foregroundStyle(Ink.subtle)
        }
        VStack(spacing: 18) {
            if let host = library.host(program.hostID, in: lineup.list) {
                Button { nav.push(.host(host.id)) } label: {
                    VStack(spacing: 5) {
                        HostPortrait(host: host, size: 72)
                            .overlay(alignment: .bottomTrailing) {
                                Glyph(name: "mic", size: 15).padding(4).background(Ink.lilac, in: Circle())
                            }
                        Text(host.name).font(.headline)
                        Text("Host").font(.caption.bold()).foregroundStyle(Ink.lilac)
                    }
                }.buttonStyle(PaperPress())
            }
            Divider().overlay(Ink.rule)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 120 : 80), spacing: 8)], spacing: 16) {
                ForEach(seatNumbers(program), id: \.self) { number in
                    let credit = program.creditedSeats?.first { $0.number == number }
                    let guest = credit.flatMap { library.host($0.hostID, in: lineup.list) }
                    let mine = selectedSeat == number && credit == nil
                    let name = guest?.name ?? (credit != nil ? "Reserved" : (mine ? "You" : "Open seat"))
                    Button {
                        if let guest { nav.push(.host(guest.id)) }
                        else if credit == nil { changeSeat(mine ? nil : number) }
                    } label: {
                        VStack(spacing: 5) {
                            if let guest { HostPortrait(host: guest, size: 48) }
                            else if mine {
                                MediaArtwork(url: library.mine.card.avatar.flatMap { MediaCabinet.url($0) }, plate: "PortraitPlate")
                                    .frame(width: 48, height: 48).clipShape(Circle())
                            } else {
                                Glyph(name: credit == nil ? "plus" : "mic", size: 17)
                                    .frame(width: 48, height: 48).background(Ink.ground.opacity(0.7), in: Circle())
                                    .overlay { Circle().strokeBorder(Ink.rule) }
                            }
                            Text(name).font(.caption.weight(.semibold)).multilineTextAlignment(.center)
                                .foregroundStyle(mine ? Ink.accent : Ink.text)
                        }.frame(maxWidth: .infinity).contentShape(Rectangle())
                    }.buttonStyle(PaperPress()).disabled(credit != nil && guest == nil)
                        .accessibilityLabel("Seat \(number), " + name)
                }
            }
        }.padding(18).frame(maxWidth: .infinity)
            .background { StudioArt(name: "RoomPoster").overlay(Ink.ground.opacity(0.83)) }
            .paperCard(radius: 22, edge: Ink.rule.opacity(0.6))
    }

    @ViewBuilder private func stage(_ program: Program) -> some View {
        let local = library.visibleBooths().first { $0.id == program.id }
        let movie = local?.performance.flatMap { MediaCabinet.url($0) } ?? lineup.object(program.video)
        VStack(alignment: .leading, spacing: 7) {
            Color.black.aspectRatio(program.kind == .photo ? 0.92 : 1.55, contentMode: .fit)
                .overlay {
                    if let movie, playback.active == movie {
                        FilmScreen(player: playback.player)
                    } else { ProgramArtwork(program: program, fit: true) }
                }.clipShape(RoundedRectangle(cornerRadius: 11))
            if program.kind == .clip || program.kind == .stage {
                FlowChoices {
                    if let movie {
                        ActionLink(playback.active == movie && playback.playing ? "Pause recording" : "Play recording") { playback.toggle(movie) }
                    }
                    ActionLink("Full screen") { screening = true }
                }
                if movie == nil { Text("Video placeholder · No recording attached.").hint() }
                if let fault = playback.fault { Text(fault).hint() }
            } else if program.kind == .photo {
                ActionLink("View full image") { fullImage = true }
            }
        }
    }

    private func openAfterCover() {
        if let destination = afterPanel { afterPanel = nil; nav.push(destination) }
    }
}

private struct ProgramStamps: View {
    let id: String
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    @State private var showStamps = false

    var body: some View {
        ActionLink(showStamps ? "Close room stamps" : "Room stamps · \(library.mine.impressions[id]?.count ?? 0)") { showStamps.toggle() }
        if showStamps {
            Text("Use a stamp from your bag to mark this item in your personal collection.").hint()
            ForEach(RoomStamp.allCases) { item in
                let count = library.mine.stamps[item.id, default: 0]
                RowAction(title: item.name, detail: count > 0 ? "Press one · \(count) owned" : "Shop") {
                    if count > 0 { library.stamp(item, program: id) } else { nav.push(.shop) }
                }
            }
            if let used = library.mine.impressions[id], !used.isEmpty {
                Text(used.compactMap { RoomStamp(rawValue: $0)?.name }.joined(separator: " · ")).hint()
            }
        }
    }
}

struct VideoPostDetail: View {
    let id: String
    var openedFromRoom = false
    @State private var toolsOpen = false
    @EnvironmentObject private var nav: DeskNavigation
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var playback: PlaybackDesk
    @Environment(\.scenePhase) private var phase
    @State private var screening = false
    @State private var options: VideoOptions?
    @State private var afterScreening: String?

    var body: some View {
        let post = library.programs(in: lineup.list).first { $0.id == id }
        let recording = library.visibleBooths().first { $0.id == id }?.performance.flatMap { MediaCabinet.url($0) }
            ?? lineup.object(post?.video)
        VStack(spacing: 0) {
            HStack {
                Button { nav.pop(openedFromRoom ? .room(id) : .video(id)) } label: {
                    HStack(spacing: 6) {
                        Glyph(name: "back", size: 18)
                        Text("Back").font(.subheadline.bold())
                    }.padding(.horizontal, 7).frame(minHeight: 44).contentShape(Rectangle())
                }.accessibilityLabel("Back")
                Spacer()
                if let post, post.hostID != library.actorID {
                    Button("Post options") { options = VideoOptions(post: post) }
                        .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                }
            }.buttonStyle(PaperPress()).foregroundStyle(Ink.lilac).pageMargins()
                .background(Ink.ground).zIndex(1)
            GeometryReader { bounds in
                ScrollView {
                    if let post {
                        VStack(alignment: .leading, spacing: 14) {
                            playerCard(post, recording: recording, height: max(162, min(bounds.size.height * 0.55, bounds.size.width * 1.18, 550)))
                            VStack(alignment: .leading, spacing: 5) {
                                Text(post.title).font(.system(.largeTitle, design: .rounded).weight(.bold))
                                    .fixedSize(horizontal: false, vertical: true)
                                if !post.summary.isEmpty { Text(post.summary).hint() }
                            }
                            if let host = library.host(post.hostID, in: lineup.list) { HostRow(host: host) }
                            ViewThatFits(in: .horizontal) {
                                HStack { reactions(post); Spacer(minLength: 4); save }
                                VStack(alignment: .leading) { reactions(post); save }
                            }
                            Divider().overlay(Ink.rule)
                            let notes = library.notes(for: id)
                            Button { nav.push(.comments(id)) } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("Comments · " + notes.count.formatted()).font(.headline)
                                    Text(notes.last?.text ?? "Write the first comment")
                                        .font(.subheadline).foregroundStyle(Ink.subtle).lineLimit(3)
                                }.padding(14).frame(maxWidth: .infinity, alignment: .leading).paperCard()
                            }.buttonStyle(PaperPress())
                            if post.kind == .stage {
                                ActionLink("Open video stage") { nav.push(.room(id)) }
                            } else {
                                ActionLink(toolsOpen ? "Close post tools" : "Post tools") { toolsOpen.toggle() }
                                if toolsOpen {
                                    ActionLink(library.mine.orders[id] == nil ? "Make a running order" : "Open running order") {
                                        if library.mine.orders[id] != nil || library.edit({ $0.orders[id] = .forRoom(post) }) { nav.push(.order(id)) }
                                    }
                                    ProgramStamps(id: id)
                                    if let cues = post.replay, !cues.isEmpty { ReplayNotes(program: post, cues: cues) }
                                }
                            }
                        }.padding(.vertical, 8).frame(maxWidth: 680, alignment: .leading).pageMargins()
                            .frame(maxWidth: .infinity)
                    } else {
                        VStack(alignment: .leading) {
                            DirectoryState()
                            Text("This post is unavailable.").hint()
                        }.pageMargins().frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }.clipped().contentShape(Rectangle())
        }.foregroundStyle(Ink.text).background { Ink.ground.ignoresSafeArea() }
            .toolbar(.hidden, for: .navigationBar)
            .onDisappear { if !screening, let recording, playback.active == recording { playback.stop() } }
            .onChange(of: phase) { _, value in if value != .active { playback.pause() } }
            .onChange(of: post?.id) { _, value in if value == nil { playback.stop(); screening = false } }
            .studioSheet(item: $options) { VideoOptionsPanel(post: $0.post) }
            .studioFullScreenCover(isPresented: $screening, onDismiss: {
                if let author = afterScreening { afterScreening = nil; nav.push(.host(author)) }
            }) {
                if let post { ScreeningRoom(program: post, openHost: { afterScreening = $0; screening = false }) }
            }
    }

    private func reactions(_ post: Program) -> some View {
        VideoReactions(post: post) { nav.push(.comments(id)) }
    }

    private var save: some View {
        let saved = library.mine.saves.contains(id)
        return Button {
            library.edit { if !$0.saves.insert(id).inserted { $0.saves.remove(id) } }
        } label: {
            HStack(spacing: 6) { Glyph(name: "save", size: 18); Text(saved ? "Saved" : "Save") }
                .font(.subheadline.bold()).frame(minHeight: 44)
        }.buttonStyle(PaperPress()).accessibilityAddTraits(saved ? .isSelected : [])
    }

    private func playerCard(_ post: Program, recording: URL?, height: CGFloat) -> some View {
        VStack(spacing: 0) {
            Button {
                if let recording { playback.toggle(recording) }
            } label: {
                Color.black.frame(height: height)
                    .overlay {
                        if let recording, playback.active == recording { FilmScreen(player: playback.player) }
                        else { ProgramArtwork(program: post, fit: true) }
                    }
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(recording == nil)
                .accessibilityLabel(playback.playing && playback.active == recording ? "Pause video" : "Play video")
            if let recording {
                HStack(spacing: 12) {
                    Button { playback.toggle(recording) } label: {
                        HStack(spacing: 7) {
                            Glyph(name: "play", size: 18)
                            Text(playback.playing && playback.active == recording ? "Pause" : "Play")
                        }.frame(minWidth: 44, minHeight: 44)
                    }
                    Spacer(minLength: 2)
                    Button("Full screen") { screening = true }.frame(minHeight: 44)
                }.padding(.horizontal, 14).font(.subheadline.bold()).buttonStyle(PaperPress())
                if playback.active == recording { FilmTimeline().padding(.horizontal, 14).padding(.bottom, 6) }
            } else { Text("Video unavailable").hint().padding(10) }
            if let fault = playback.fault { Text(fault).hint().padding(8) }
        }.paperCard(radius: 18)
    }
}

enum ReportTarget: Identifiable {
    case program(String), note(UUID), host(String), conversation(String)
    var id: String {
        switch self { case .program(let x): return "program-" + x
        case .note(let x): return "note-" + x.uuidString; case .host(let x): return "host-" + x
        case .conversation(let x): return "chat-" + x }
    }
}

struct ReportPanel: View {
    let target: ReportTarget
    var backAction: (() -> Void)? = nil
    @Environment(\.openURL) private var openURL
    private let support = "Lusenbolwww28256@outlook.com"
    @EnvironmentObject private var library: StudioLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var reason = "Harassment"
    @State private var filed = false
    @State private var issue: String?
    var body: some View {
        Page(filed ? "Report saved" : "Report", backAction: filed ? nil : backAction) {
            if filed {
                Text("Report saved for this account.").font(.headline)
                contactSupport
                Button("Done") { dismiss() }.buttonStyle(ConsoleButton())
            } else {
                Text("Choose the reason for this report.").hint()
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 123), spacing: 8)], spacing: 8) {
                    ForEach(["Harassment", "Hate", "Sexual content", "Spam or scam", "Privacy", "Unsafe content", "Copyright", "Other"], id: \.self) { option in
                        Button { reason = option } label: {
                            Text(option).font(.subheadline.bold()).padding(.horizontal, 8).padding(.vertical, 6)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(reason == option ? Ink.onAccent : Ink.text)
                                .paperCard(fill: reason == option ? Ink.lilac : Ink.panel, radius: 12)
                        }.buttonStyle(PaperPress()).accessibilityAddTraits(reason == option ? .isSelected : [])
                    }
                }
                Button("Save report locally") {
                    let ok: Bool
                    switch target {
                    case .program(let id): ok = library.report(program: id, reason: reason)
                    case .note(let id): ok = library.report(note: id, reason: reason)
                    case .host(let id): ok = library.report(host: id, reason: reason)
                    case .conversation(let id): ok = library.report(conversation: id, reason: reason)
                    }
                    filed = ok
                    if !ok { issue = "The report could not be saved on this device. Try again." }
                }.buttonStyle(ConsoleButton())
                contactSupport
            }
            if let issue { Text(issue).hint().textSelection(.enabled) }
        }.presentationDetents([.medium, .large])
    }

    private var contactSupport: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("For a review by support, email the item reference and your reason. You can edit the message before sending.").hint()
            ActionLink("Email support") {
                var message = URLComponents()
                message.scheme = "mailto"
                message.path = support
                message.queryItems = [
                    URLQueryItem(name: "subject", value: "Content report"),
                    URLQueryItem(name: "body", value: "Item: " + target.id + "\nReason: " + reason)
                ]
                guard let url = message.url else { return }
                openURL(url) { opened in
                    if !opened { issue = "Email \(support) with reference \(target.id) and reason: \(reason)." }
                }
            }
        }
    }
}
