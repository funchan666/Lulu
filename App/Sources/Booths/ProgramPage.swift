import SwiftUI

struct ProgramPage: View {
    let id: String
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var nav: DeskNavigation
    @EnvironmentObject private var playback: PlaybackDesk
    @State private var report: ReportTarget?
    @State private var roomSafety = false
    @State private var safetyRoom: Program?
    @State private var fullImage = false
    @State private var roomPanel: RoomTool?
    @State private var repliesLoaded: Bool?
    @StateObject private var line = RehearsalLine()
    @State private var afterPanel: DeskPage?
    @State private var leaving = false
    @State private var screening = false
    @State private var blocking: String?
    @Environment(\.scenePhase) private var appPhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedMicSeat: Int?
    @State private var micOwner: String?
    @State private var requestedMicSeat: Int?
    @State private var occupiedMicSeat: Int?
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
        Group {
            if let program, program.kind == .booth {
                boothScene(program)
            } else {
                programDetails(program)
            }
        }
        .task(id: [id, appPhase == .active ? "active" : "paused", program?.kind.rawValue ?? ""]) {
            guard program?.kind == .booth, appPhase == .active, !library.isPrivateRoom(id) else { return }
            while !Task.isCancelled {
                let loaded = await library.refreshThreads([id], details: true)
                guard !Task.isCancelled else { return }
                repliesLoaded = loaded
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
            }
        }
        .studioSheet(isPresented: $roomSafety, onDismiss: {
            if !library.programs(in: lineup.list).contains(where: { $0.id == id }) { nav.pop(.room(id)) }
        }) {
            if let room = safetyRoom { RoomSafetyActions(id: room.id, host: room.hostID, roomTitle: room.title) }
        }
        .refreshable { await lineup.reload() }
        .onChange(of: program?.id) { _, current in
            if current == nil { playback.stop(); line.finish(); screening = false; roomPanel = nil; fullImage = false; leaveMicSeat() }
        }
        .onAppear { if let program { library.visit(program) } }
        .onChange(of: appPhase) { _, phase in if phase == .background { line.finish() } }
        .onChange(of: program?.id) { _, _ in if let program { library.visit(program) } }
        .onDisappear { leaveMicSeat(); if !screening { playback.stop(); line.finish() } }
        .onChange(of: program?.roomSeats.filter { $0.occupant == nil }.map(\.number)) { _, available in
            if let requestedMicSeat, available?.contains(requestedMicSeat) != true { leaveMicSeat() }
        }
        .onChange(of: library.mine.micRequests?[id]) { _, request in
            if requestedMicSeat != nil, library.isPrivateRoom(id), request?.decision != .approved { leaveMicSeat() }
        }
        .onChange(of: library.actorID) { _, _ in selectedMicSeat = nil; leaveMicSeat() }
        .studioSheet(item: $roomPanel, onDismiss: {
            if let destination = afterPanel { afterPanel = nil; nav.push(destination) }
            if leaving { leaving = false; nav.pop(.room(id)) }
        }) { tool in
            if let program {
                let loaded: Bool? = program.kind != .booth || library.isPrivateRoom(id) ? true : repliesLoaded
                RoomPanelPage(tool: tool, repliesLoaded: loaded, program: program, line: line, open: { afterPanel = $0; roomPanel = nil },
                              leave: { leaving = true; roomPanel = nil })
            }
        }
        .studioFullScreenCover(isPresented: $screening, onDismiss: openAfterCover) {
            if let program { ScreeningRoom(program: program, openHost: { afterPanel = .host($0); screening = false }) }
        }
        .studioSheet(isPresented: Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } })) {
            if let person = blocking { BlockPerson(id: person) }
        }
        .studioSheet(item: $report) { target in ReportPanel(target: target) }
        .studioSheet(isPresented: $fullImage) {
            if let program {
                VStack { SheetClose(title: program.title)
                    ProgramArtwork(program: program, fit: true)
                    if lineup.artworkURL(program.cover) != nil { ActionLink("Reload image") { lineup.retryArtwork() } }
                }.background(Ink.ground)
            }
        }
    }

    private func programDetails(_ program: Program?) -> some View {
        Page(program?.kind.label ?? "Program", backAction: {
            if program?.kind == .stage { roomPanel = .exit } else { nav.pop(.room(id)) }
        }) {
            if let program {
                stage(program)
                VStack(alignment: .leading, spacing: 6) {
                    Text(program.title).font(.system(.title, design: .rounded).bold())
                    if !program.caption.isEmpty { Text(program.caption).font(.body).lineSpacing(3) }
                }
                if let cues = program.replay, !cues.isEmpty { ReplayNotes(program: program, cues: cues) }
                if let host = library.host(program.hostID, in: lineup.list) { HostRow(host: host) }
                if program.kind == .stage {
                    if let tags = program.tags, !tags.isEmpty { Text(tags.joined(separator: " · ")).hint() }
                    if let goal = program.goal { Text("Room goal · \(goal) visits").hint() }
                    RoomConsole(program: program, panel: $roomPanel)
                    SectionName("Room seats")
                    Text("Choose an open seat.").hint()
                    seatGrid(program)
                    RoomMusic(programID: id)
                }
                FlowChoices(spacing: 8) {
                    GlyphButton(name: "heart", label: library.isLiked(id) ? "Unlike" : "Like", selected: library.isLiked(id)) {
                        library.toggleLike(id)
                    }
                    Text("\(library.likeCount(for: id))").font(.subheadline.monospacedDigit())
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
                PostComments(id: id) { nav.push(.host($0)) }
            } else {
                if lineup.loading || lineup.issue != nil || lineup.extraRoomsUnavailable {
                    DirectoryState(activity: "Loading program…", includeExtraRooms: true)
                } else {
                    EmptyMessage(title: "Program unavailable", detail: "This program may be hidden or the lineup may have changed.")
                }
            }
        }.postCommentBar(id: id, available: program != nil)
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

    private func boothScene(_ program: Program) -> some View {
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                GlyphButton(name: "back", label: "Leave room") { nav.pop(.room(id)) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(program.title).font(.headline).fixedSize(horizontal: false, vertical: true)
                    Text(program.genre).font(.caption.weight(.medium)).foregroundStyle(Ink.lilac)
                }
                Spacer(minLength: 0)
                GlyphButton(name: "save", label: library.mine.saves.contains(id) ? "Unsave room" : "Save room",
                            selected: library.mine.saves.contains(id)) {
                    library.edit { if !$0.saves.insert(id).inserted { $0.saves.remove(id) } }
                }
                if program.hostID != library.actorID {
                    ActionLink("Safety") { safetyRoom = program; roomSafety = true }
                }
            }.padding(.vertical, 4).frame(maxWidth: 680).pageMargins()

            GeometryReader { viewport in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Room topic").font(.caption.bold()).foregroundStyle(Ink.accent)
                            Text(program.roomTopic)
                                .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                                .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                        }.padding(.top, 19).shadow(color: .black.opacity(0.65), radius: 4)

                        roomSeatLayout(program)
                            .padding(.top, 16).padding(.bottom, 12)
                        micSeatControls(program)
                    }.padding(.bottom, 12).frame(maxWidth: 680).pageMargins()
                        .frame(maxWidth: .infinity, minHeight: viewport.size.height, alignment: .top)
                }.scrollDismissesKeyboard(.interactively)
            }

            if let requestedMicSeat {
                LocalInputCheck(mode: .roomMic, seatNumber: requestedMicSeat, onReady: {
                    if self.requestedMicSeat == requestedMicSeat, library.isPrivateRoom(id) { occupiedMicSeat = requestedMicSeat }
                }, onStop: {
                    if occupiedMicSeat == requestedMicSeat { occupiedMicSeat = nil }
                }, onLeave: leaveMicSeat)
                    .id(requestedMicSeat).frame(maxWidth: 680).pageMargins()
            }
            RoomChatPreview(program: program, loaded: library.isPrivateRoom(id) ? true : repliesLoaded,
                            unobstructed: roomPanel == nil && !roomSafety)
                .frame(maxWidth: 680).pageMargins()
            let dock = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 6))
            dock {
                RoomReplyComposer(program: program)
                Button { roomPanel = .options } label: {
                    Text("•••").font(.body.bold()).foregroundStyle(.white)
                        .frame(width: 42, height: 36).background(Ink.mediaShade.opacity(0.85), in: Capsule())
                        .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(PaperPress()).accessibilityLabel("Room controls")
            }.padding(.vertical, 7).frame(maxWidth: 680).pageMargins()
        }
        .foregroundStyle(.white).tint(Ink.lilac)
        .background { RoomPrintBackdrop().ignoresSafeArea(.container) }
        .environment(\.colorScheme, .dark)
        .toolbar(.hidden, for: .navigationBar)
    }

    private func roomSeatLayout(_ program: Program) -> some View {
        let guests = program.roomSeats.filter { $0.occupant != program.hostID }
        let reservations = library.seatRequests(in: program).filter { $0.request.decision == .approved }
        let minimumWidth: CGFloat = typeSize.isAccessibilitySize ? 106 : 68
        let columns = [GridItem(.adaptive(minimum: minimumWidth), spacing: 10, alignment: .top)]
        return VStack(spacing: 12) {
            if let host = library.host(program.hostID, in: lineup.list) {
                stageSeat(host, role: "Host", lead: true)
            }
            if !guests.isEmpty {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(guests) { seat in
                        if let occupant = seat.occupant {
                            if let person = library.host(occupant, in: lineup.list) {
                                stageSeat(person, role: "Guest", lead: false)
                            } else {
                                unfilledSeat(seat.number, reserved: true)
                            }
                        } else {
                            if let booking = reservations.first(where: { $0.request.seat == seat.number && $0.member != library.actorID }) {
                                if let guest = library.host(booking.member, in: lineup.list) {
                                    stageSeat(guest, role: "Reserved", lead: false)
                                } else { unfilledSeat(seat.number, reserved: true) }
                            } else { unfilledSeat(seat.number, reserved: false) }
                        }
                    }
                }
                .frame(maxWidth: CGFloat(min(guests.count, 4)) * (minimumWidth + 14))
            }
            let remaining = max(0, program.openSeatCount - reservations.count)
            Text(remaining == 1 ? "1 open seat" : "\(remaining) open seats").font(.caption.weight(.semibold))
                .foregroundStyle(.white).padding(.horizontal, 10).padding(.vertical, 4)
                .background(Ink.mediaShade.opacity(0.62), in: Capsule())
        }.frame(maxWidth: .infinity)
    }

    private func unfilledSeat(_ number: Int, reserved: Bool) -> some View {
        let mine = occupiedMicSeat == number
        let approved = library.mine.micRequests?[id] == MicSeatRequest(seat: number, decision: .approved)
        return Button {
            if mine { leaveMicSeat() }
            else if requestedMicSeat == nil { selectedMicSeat = number }
        } label: {
            VStack(spacing: 5) {
                if mine || approved {
                    MediaArtwork(url: library.mine.card.avatar.flatMap { MediaCabinet.url($0) }, plate: "PortraitPlate")
                        .frame(width: 48, height: 48).clipShape(Circle())
                } else {
                    StudioArt(name: "OpenRoomSeat", fit: true)
                        .frame(width: 32, height: 32).frame(width: 48, height: 48)
                        .background(Ink.mediaShade.opacity(0.64), in: Circle())
                        .overlay { Circle().strokeBorder(Ink.lilac.opacity(0.68), lineWidth: 1) }
                }
                Text("Seat \(number)").font(.caption.weight(.semibold))
                Text(reserved ? "Reserved" : (mine ? "You" : (approved ? "Approved" : "Open"))).font(.caption2).foregroundStyle(.white.opacity(0.86))
            }.frame(maxWidth: .infinity).contentShape(Rectangle())
        }.buttonStyle(PaperPress()).disabled(reserved || (requestedMicSeat != nil && !mine))
            .accessibilityLabel("Seat \(number), " + (reserved ? "reserved" : (mine ? "leave seat" : "seat options")))
            .accessibilityHint(reserved ? "" : "View seat and host approval options.")
    }

    @ViewBuilder private func micSeatControls(_ room: Program) -> some View {
        if library.actorID == room.hostID {
            let requests = library.seatRequests(in: room).filter { $0.request.decision != .declined }
            if !requests.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Mic requests").font(.headline)
                    ForEach(requests, id: \.member) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text((library.archive.members[item.member]?.card.name ?? "Guest") + " · Seat " + String(item.request.seat))
                                .font(.subheadline.bold())
                            FlowChoices {
                                if item.request.decision == .pending {
                                    ActionLink("Approve") { library.decideMic(for: item.member, in: room, approve: true) }
                                }
                                ActionLink(item.request.decision == .approved ? "Release seat" : "Decline") {
                                    library.decideMic(for: item.member, in: room, approve: false)
                                }
                            }
                        }
                    }
                }.padding(12).paperCard(radius: 14)
            }
            if selectedMicSeat != nil, requestedMicSeat == nil {
                VStack(alignment: .leading, spacing: 6) {
                    Text("You host this room. Approve guest requests here.").hint()
                    if let hostSeat = room.roomSeats.first(where: { $0.occupant == room.hostID }) {
                        ActionLink("Check host mic") { startMicCheck(hostSeat.number) }
                    }
                    ActionLink("Done") { selectedMicSeat = nil }
                }
            }
        } else if requestedMicSeat == nil {
            let stored = library.mine.micRequests?[id]
            if let number = stored?.seat ?? selectedMicSeat {
                VStack(alignment: .leading, spacing: 5) {
                    if stored?.decision == .approved {
                        Text("Host approved · Seat " + String(number)).font(.headline)
                        ActionLink("Take mic") { startMicCheck(number) }
                    } else if stored?.decision == .pending {
                        Text("Seat " + String(number) + " · Waiting for host approval").font(.subheadline.bold())
                    } else if stored?.decision == .declined {
                        Text("Seat request declined").font(.subheadline.bold())
                    } else {
                        Text("Seat " + String(number) + " · Host approval required").font(.subheadline.bold())
                        if library.isPrivateRoom(id) {
                            ActionLink("Request seat") {
                                if !library.requestMic(number, in: room) { library.notice = "This seat is unavailable." }
                            }
                        } else {
                            Text("This guest lineup is fixed. You can check your mic privately.").hint()
                            ActionLink("Check my mic") { startMicCheck(number) }
                        }
                    }
                    ActionLink(stored?.decision == .approved ? "Release seat" : (stored?.decision == .pending ? "Cancel request" : "Dismiss")) {
                        if stored != nil { library.edit { $0.micRequests?[id] = nil } }
                        selectedMicSeat = nil
                    }
                }.padding(12).frame(maxWidth: .infinity, alignment: .leading).paperCard(radius: 14)
            }
        }
    }

    private func startMicCheck(_ number: Int) {
        micOwner = library.actorID
        selectedMicSeat = nil
        requestedMicSeat = number
    }

    private func leaveMicSeat() {
        if requestedMicSeat != nil, let micOwner, micOwner == library.actorID, library.mine.micRequests?[id]?.decision == .approved {
            library.edit { $0.micRequests?[id] = nil }
        }
        micOwner = nil
        occupiedMicSeat = nil
        requestedMicSeat = nil
    }

    private func stageSeat(_ person: HostCard, role: String, lead: Bool) -> some View {
        Button { nav.push(.host(person.id)) } label: {
            VStack(spacing: 5) {
                HostPortrait(host: person, size: lead ? 78 : 54)
                    .padding(3).overlay { Circle().strokeBorder(lead ? Ink.accent : .white.opacity(0.85), lineWidth: 2) }
                Text(person.name).font(.subheadline.bold())
                Text(role).font(.caption2.bold()).foregroundStyle(lead ? Ink.onAccent : .white)
                    .padding(.horizontal, 9).padding(.vertical, 3)
                    .background(lead ? Ink.accent : Ink.mediaShade.opacity(0.8), in: Capsule())
            }.shadow(color: .black.opacity(0.5), radius: 3)
        }.buttonStyle(PaperPress()).accessibilityLabel(person.name + ", " + role)
    }

    private func seatGrid(_ program: Program) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 112 : 61), spacing: 8)], spacing: 16) {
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
                                .overlay { Circle().strokeBorder(Ink.accent, lineWidth: 2) }
                                .transition(reduceMotion ? .identity : .scale(scale: 0.86).combined(with: .opacity))
                        } else {
                            Glyph(name: credit == nil ? "mic" : "member", size: 22)
                                .frame(width: 48, height: 48).background(Ink.ground.opacity(0.7), in: Circle())
                                .overlay { Circle().strokeBorder(Ink.rule) }
                        }
                        Text(credit == nil && !mine ? "Seat " + String(number) : name).font(.caption.weight(.semibold)).multilineTextAlignment(.center)
                            .foregroundStyle(mine ? Ink.link : Ink.text)
                    }.frame(maxWidth: .infinity).contentShape(Rectangle())
                        .animation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.18), value: mine)
                }.buttonStyle(PaperPress()).disabled(credit != nil && guest == nil)
                    .accessibilityLabel("Seat \(number), " + name)
            }
        }
    }

    @ViewBuilder private func stage(_ program: Program) -> some View {
        let local = library.visibleBooths().first { $0.id == program.id }
        let movie = local?.performance.flatMap { MediaCabinet.url($0) } ?? lineup.recordingURL(program.video)
        VStack(alignment: .leading, spacing: 7) {
            Color.black.aspectRatio(program.kind == .photo ? 0.92 : 1.55, contentMode: .fit)
                .overlay {
                    ZStack {
                        ProgramArtwork(program: program, fit: true)
                        if let movie, playback.active == movie {
                            FilmScreen(player: playback.player, revealFirstFrame: true)
                        }
                    }
                }.clipShape(RoundedRectangle(cornerRadius: 11))
            if program.kind == .clip || program.kind == .stage {
                FlowChoices {
                    if let movie {
                        ActionLink(playback.active == movie && playback.canPause ? "Pause recording" : "Play recording") { playback.toggle(movie) }
                    }
                    ActionLink("Full screen") { screening = true }
                }
                if let movie, playback.active == movie && playback.buffering { ResourceActivity("Buffering video…") }
                if movie == nil { Text("No video attached.").hint() }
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

struct ProgramStamps: View {
    let id: String
    var openShop: (() -> Void)? = nil
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    @State private var showStamps = false

    var body: some View {
        ActionLink(showStamps ? "Close room stamps" : "Room stamps · \(library.mine.impressions[id]?.count ?? 0)") { showStamps.toggle() }
        if showStamps {
            Text("Mark this item with one stamp from your bag. This costs 0 coins.").hint()
            ForEach(RoomStamp.allCases) { item in
                let count = library.mine.stamps[item.id, default: 0]
                RowAction(title: item.name, detail: count > 0 ? "Press one · \(count) owned" : "Shop") {
                    if count > 0 { library.stamp(item, program: id) } else if let openShop { openShop() } else { nav.push(.shop) }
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
    var startsAtComments = false
    @Environment(\.detailReturn) private var detailReturn
    @State private var commentSent = 0
    @State private var openedComments = false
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
            ?? lineup.recordingURL(post?.video)
        VStack(spacing: 0) {
            HStack {
                GlyphButton(name: "back", label: "Back") {
                    if let detailReturn { detailReturn() } else { nav.pop(openedFromRoom ? .room(id) : .video(id)) }
                }
                Spacer()
                if let post, post.hostID != library.actorID {
                    ActionLink("Post options") { options = VideoOptions(post: post) }
                }
            }.pageMargins().zIndex(1)
            GeometryReader { bounds in
                ScrollViewReader { scroll in
                    ScrollView {
                        if let post {
                            VStack(alignment: .leading, spacing: 14) {
                                if let host = library.host(post.hostID, in: lineup.list) { HostRow(host: host) }
                                playerCard(post, recording: recording, height: max(162, min(bounds.size.height * 0.50, bounds.size.width * 1.18, 550)))
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(post.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                                    if !post.caption.isEmpty {
                                        Text(post.caption).font(.body).lineSpacing(3).textSelection(.enabled)
                                    }
                                }.fixedSize(horizontal: false, vertical: true)
                                ViewThatFits(in: .horizontal) {
                                    HStack {
                                        VideoReactions(post: post) { scroll.scrollTo("post-comments", anchor: .top) }
                                        Spacer(minLength: 8)
                                        save
                                        toolsButton(post)
                                    }
                                    VStack(alignment: .leading) {
                                        VideoReactions(post: post) { scroll.scrollTo("post-comments", anchor: .top) }
                                        FlowChoices { save; toolsButton(post) }
                                    }
                                }
                                if toolsOpen {
                                    ActionLink(library.mine.orders[id] == nil ? "Make a running order" : "Open running order") {
                                        if library.mine.orders[id] != nil || library.edit({ $0.orders[id] = .forRoom(post) }) { nav.push(.order(id)) }
                                    }
                                    ProgramStamps(id: id)
                                    if let cues = post.replay, !cues.isEmpty { ReplayNotes(program: post, cues: cues) }
                                }
                                Divider().overlay(Ink.rule)
                                PostComments(id: id) { nav.push(.host($0)) }.id("post-comments")
                            }
                            .padding(.top, 4).padding(.bottom, 16)
                            .frame(maxWidth: 680, alignment: .leading).pageMargins().frame(maxWidth: .infinity)
                        } else {
                            VStack(alignment: .leading) {
                                if !lineup.catalogReady || lineup.issue != nil {
                                    DirectoryState(activity: "Loading post…")
                                } else { Text("This post is unavailable.").hint() }
                            }.pageMargins().frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: commentSent) { _, _ in scroll.scrollTo("post-comments", anchor: .top) }
                    .task(id: post?.id) {
                        guard startsAtComments, post != nil, !openedComments else { return }
                        await Task.yield()
                        guard !Task.isCancelled else { return }
                        scroll.scrollTo("post-comments", anchor: .top)
                        openedComments = true
                    }
                }
            }.clipped()
        }.foregroundStyle(Ink.text).background { TabBackdrop(detail: true) }
            .postCommentBar(id: id, available: post != nil) { commentSent += 1 }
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

    @ViewBuilder private func toolsButton(_ post: Program) -> some View {
        if post.kind == .stage {
            ActionLink("Video stage") { nav.push(.room(id)) }
        } else {
            ActionLink(toolsOpen ? "Close tools" : "Tools") { toolsOpen.toggle() }
        }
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
                        ZStack {
                            ProgramArtwork(program: post, fit: true)
                            if let recording, playback.active == recording {
                                FilmScreen(player: playback.player, revealFirstFrame: true)
                            }
                        }
                    }
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(recording == nil)
                .accessibilityLabel(playback.canPause && playback.active == recording ? "Pause video" : "Play video")
                .overlay {
                    if let recording, !(playback.canPause && playback.active == recording) {
                        Glyph(name: "play", size: 24).frame(width: 50, height: 50)
                            .background(.black.opacity(0.55), in: Circle())
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if recording != nil {
                        Button { screening = true } label: {
                            Text("Full screen").font(.caption.weight(.semibold)).foregroundStyle(.white)
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(.black.opacity(0.70), in: Capsule())
                                .frame(minHeight: 44)
                        }.buttonStyle(PaperPress()).padding(.trailing, 8)
                    }
                }
            if let recording, playback.active == recording {
                FilmTimeline().padding(.horizontal, 14).padding(.vertical, 6)
            } else if recording == nil { Text("Video unavailable").hint().padding(10) }
            if let fault = playback.fault { Text(fault).hint().padding(8) }
        }.paperCard(radius: 18)
    }
}

enum ReportTarget: Identifiable {
    case publicComment(MarginNote), roomMessage(MarginNote)
    case program(String), note(UUID), host(String), conversation(String), message(UUID), post(CommunityPost)

    var subject: String {
        switch self {
        case .program(let value), .host(let value), .conversation(let value): return value
        case .note(let value), .message(let value): return value.uuidString
        case .publicComment(let note), .roomMessage(let note): return note.id.uuidString
        case .post(let value): return value.folder
        }
    }
    var kind: String {
        switch self {
        case .publicComment: return "note"
        case .roomMessage: return "room_message"
        case .program: return "program"
        case .host: return "host"
        case .conversation: return "conversation"
        case .note: return "note"
        case .message: return "message"
        case .post: return "post"
        }
    }
    var id: String { kind + "-" + subject }
}

struct ReportPanel: View {
    let target: ReportTarget
    var backAction: (() -> Void)? = nil
    var context: String = ""
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @Environment(\.dismiss) private var dismiss
    @State private var category = ""
    @State private var detail = ""
    @State private var receipt: UUID?
    @State private var sending = false
    @State private var issue: String?

    private var evidence: String {
        if !context.isEmpty { return context }
        switch target {
        case .post(let post): return post.display_name + " · " + post.caption
        case .program(let id):
            let p = library.programs(in: lineup.list).first { $0.id == id }
            return [p?.title, p?.summary].compactMap { $0 }.joined(separator: " · ")
        case .host(let id):
            let host = library.host(id, in: lineup.list)
            return [host?.name, host?.bio].compactMap { $0 }.joined(separator: " · ")
        case .conversation(let peer): return library.host(peer, in: lineup.list)?.name ?? ""
        case .roomMessage(let note):
            return "Author: " + note.author + "\nRoom: " + note.program + "\n" + note.text
        case .publicComment(let note):
            return "Author: " + note.author + "\nPost: " + note.program + "\n" + note.text
        case .note(let id):
            let note = library.archive.notes.first { $0.id == id } ?? library.archive.airMessages?.first { $0.id == id }
            return note.map { "Author: " + $0.author + "\nRoom or post: " + $0.program + "\n" + $0.text } ?? ""
        case .message(let id):
            guard let letter = library.archive.letters.first(where: { $0.id == id && $0.to == library.actorID }) else { return "" }
            return "Sender: " + letter.from + "\n" + letter.body + (letter.attachment == nil ? "" : "\nIncludes a media attachment (file not sent).")
        }
    }

    var body: some View {
        Page(receipt == nil ? "Report" : "Report received", backAction: receipt == nil ? backAction : nil) {
            if let receipt {
                Text("Your report is in the moderation queue.").font(.headline)
                Text("Reference: " + receipt.uuidString).hint().textSelection(.enabled)
                Text("Check progress in Settings → Safety and reports.").hint()
                Button("Done") { dismiss() }.buttonStyle(ConsoleButton())
            } else {
                Text("Why are you reporting this?").font(.system(.title2, design: .rounded).bold())
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 124), spacing: 8)], spacing: 8) {
                    ForEach(["Harassment", "Hate", "Sexual content", "Child safety", "Threats or violence", "Spam or scam", "Privacy", "Copyright", "Other"], id: \.self) { option in
                        Button { category = option } label: {
                            Text(option).font(.subheadline.bold()).padding(7)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(category == option ? Ink.onAccent : Ink.text)
                                .paperCard(fill: category == option ? Ink.lilac : Ink.panel, radius: 12)
                        }.buttonStyle(PaperPress()).accessibilityAddTraits(category == option ? .isSelected : [])
                    }
                }
                TextField("Add details (optional)", text: $detail, axis: .vertical).lineLimit(2...5).entryStyle()
                    .onChange(of: detail) { _, value in if value.count > 500 { detail = String(value.prefix(500)) } }
                VStack(alignment: .leading, spacing: 9) {
                    Text("Included in your report").font(.headline)
                    Text("The moderation team receives the account and item references, your reason and any details you add.").hint()
                    if !evidence.isEmpty {
                        Divider().overlay(Ink.rule)
                        Text(String(evidence.prefix(1000))).font(.subheadline).textSelection(.enabled)
                    }
                }.padding(15).frame(maxWidth: .infinity, alignment: .leading).paperCard(radius: 16)
                if let issue { Text(issue).hint() }
                Button(sending ? "Sending…" : "Submit report") { submit() }.buttonStyle(ConsoleButton()).disabled(category.isEmpty)
            }
            SafetyContact()
        }.disabled(sending).interactiveDismissDisabled(sending).presentationDetents([.large])
    }

    private func submit() {
        guard !sending, !category.isEmpty, let account = library.actorID else { return }
        sending = true; issue = nil
        let kind: String
        if case .note(let id) = target, library.archive.airMessages?.contains(where: { $0.id == id }) == true { kind = "room_message" }
        else { kind = target.kind }
        let excerpt = String(evidence.prefix(1000))
        Task { @MainActor in
            defer { sending = false }
            do {
                let ticket = try await CommunityPublishing.submitReport(account: account, kind: kind, subject: target.subject,
                    category: category, detail: detail.trimmed, excerpt: excerpt)
                guard account == library.actorID else { return }
                switch target {
                case .program(let id): library.report(program: id, reason: category)
                case .roomMessage(let note), .publicComment(let note): library.report(note: note.id, reason: category)
                case .post(let post): library.report(program: post.folder, reason: category)
                case .note(let id), .message(let id): library.report(note: id, reason: category)
                case .host(let id): library.report(host: id, reason: category)
                case .conversation(let id): library.report(conversation: id, reason: category)
                }
                receipt = ticket
            } catch { issue = error.localizedDescription }
        }
    }
}

struct SafetyContact: View {
    static let email = "Lusenbolwww28256@outlook.com"
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Safety support").font(.headline)
            Link(Self.email, destination: URL(string: "mailto:" + Self.email)!)
                .font(.subheadline).foregroundStyle(Ink.link).frame(minHeight: 44)
                .textSelection(.enabled)
        }
    }
}
