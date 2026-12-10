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
    @State private var showStamps = false
    @State private var roomPanel: RoomTool?
    @StateObject private var line = RehearsalLine()
    @State private var afterPanel: DeskPage?
    @State private var leaving = false
    @State private var screening = false
    @State private var blocking: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var appPhase
    @State private var seat: Int?

    var body: some View {
        let program = library.programs(in: lineup.list).first { $0.id == id }
        Page(program?.kind.label ?? "Program", backAction: {
            if program?.kind == .booth || program?.kind == .stage { roomPanel = .exit } else { dismiss() }
        }) {
            if let program {
                stage(program)
                if let cues = program.replay, !cues.isEmpty { ReplayNotes(program: program, cues: cues) }
                VStack(alignment: .leading, spacing: 6) {
                    Text(program.title).font(Ink.title(32))
                    Text(program.summary).hint()
                }
                if let host = library.host(program.hostID, in: lineup.list) { HostRow(host: host) }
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
                if program.kind == .booth || program.kind == .stage {
                    if let tags = program.tags, !tags.isEmpty { Text(tags.joined(separator: " · ")).hint() }
                    if let goal = program.goal { Text("Room goal · \(goal) visits").hint() }
                    RoomConsole(program: program, panel: $roomPanel)
                    SectionName("Room seats")
                    Text(program.hostID == library.actorID ? "Your rehearsal on this device." : "Try a seat in this room preview.").hint()
                    let own = library.mine.booths.first { $0.id == id }
                    let currentSeat = own?.seat ?? seat
                    FlowChoices(spacing: 8) {
                        ForEach(1...max(1, min(program.seats, 12)), id: \.self) { number in
                            let credit = program.creditedSeats?.first { $0.number == number }
                            let guest = credit.flatMap { library.host($0.hostID, in: lineup.list) }
                            let label = guest.map { "Seat \(number) · " + $0.name } ?? (credit == nil ? (currentSeat == number ? "Seat \(number) · You" : "Seat \(number)") : "Seat \(number) · Reserved")
                            Button(label) {
                                if let guest { nav.push(.host(guest.id)); return }
                                guard credit == nil else { return }
                                let next: Int? = currentSeat == number ? nil : number
                                if own != nil {
                                    library.edit { book in
                                        if let index = book.booths.firstIndex(where: { $0.id == id }) { book.booths[index].seat = next }
                                    }
                                } else { seat = next }
                            }.buttonStyle(ConsoleButton(filled: currentSeat == number))
                        }
                    }
                    RoomMusic(programID: id)
                }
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
                let notes = library.notes(for: id)
                SectionName("Discussion · \(notes.count)")
                ForEach(notes.suffix(2)) { note in Text(note.text).font(.subheadline).lineLimit(2) }
                ActionLink(notes.isEmpty ? "Write the first note" : "Read or write a note") { notesOpen = true }
            } else {
                DirectoryState()
                EmptyMessage(title: "Program unavailable", detail: "This program may be hidden or the lineup may have changed.")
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
            if leaving { leaving = false; dismiss() }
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
                    let url = lineup.object(program.cover)
                    MediaArtwork(url: url, plate: program.sleeve.artwork, missing: url == nil, fit: true)
                    if url != nil { ActionLink("Reload image") { lineup.refresh() } }
                }.background(Ink.ground)
            }
        }
    }

    @ViewBuilder private func stage(_ program: Program) -> some View {
        let local = library.visibleBooths().first { $0.id == program.id }
        let movie = local?.performance.flatMap { MediaCabinet.url($0) } ?? lineup.object(program.video)
        VStack(alignment: .leading, spacing: 7) {
            Color.black.aspectRatio(program.kind == .booth ? 2.0 : 1.55, contentMode: .fit)
                .overlay {
                    if let movie, playback.active == movie {
                        FilmScreen(player: playback.player)
                    } else { ProgramArtwork(program: program) }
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
    @EnvironmentObject private var library: StudioLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var reason = "Harassment"
    @State private var filed = false
    @State private var issue: String?
    var body: some View {
        Page(filed ? "Report saved" : "Report") {
            if filed {
                Text("The report is stored on this device.").hint()
                Button("Done") { dismiss() }.buttonStyle(ConsoleButton())
            } else {
                Text("Choose the reason for this report.").hint()
                ChoiceStrip(options: ["Harassment", "Hate", "Sexual content", "Spam or scam", "Privacy", "Unsafe content", "Copyright", "Other"], choice: $reason)
                if let issue { Text(issue).hint() }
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
            }
        }.presentationDetents([.medium, .large])
    }
}
