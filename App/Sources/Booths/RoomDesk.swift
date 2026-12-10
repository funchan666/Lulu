import SwiftUI

enum RoomTool: String, Identifiable {
    case options = "Room options", chat = "Room chat", audience = "Room visitors", activity = "Room activity", microphone = "Speaking timer", gifts = "Give a stamp", exit = "Leave room"
    var id: String { rawValue }
}

@MainActor final class RehearsalLine: ObservableObject {
    @Published private(set) var start: Date?
    @Published var muted = true
    @Published var cameraCue = false
    @Published var frontCue = true

    func begin() {
        guard start == nil else { return }
        start = .now
    }

    func finish() {
        start = nil
        muted = true
        cameraCue = false
        frontCue = true
    }
}

struct RoomConsole: View {
    let program: Program
    @Binding var panel: RoomTool?
    @EnvironmentObject private var nav: DeskNavigation
    @State private var controls = false
    @State private var composing = false
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            FlowChoices {
                ActionLink(composing ? "Close room chat" : "Room chat") { composing.toggle() }
                ActionLink(controls ? "Fewer room options" : "Room options") { controls.toggle() }
            }
            if controls {
                FlowChoices {
                    ForEach([RoomTool.audience, .activity, .microphone, .gifts], id: \.id) { item in
                        ActionLink(item.rawValue) { panel = item }
                    }
                    ActionLink("Rankings") { nav.push(.rankings) }
                    ShareLink(item: program.title + "\n" + program.summary) { Text("Share room").font(.subheadline.bold()).foregroundStyle(Ink.link).frame(minHeight: 44) }.buttonStyle(.plain)
                    ActionLink("Switch room") { nav.push(.roomDirectory(program.id)) }
                    ActionLink("Leave room") { panel = .exit }
                }
            }
            if composing {
                RoomMessages(program: program)
            }
        }.padding(14).frame(maxWidth: .infinity, alignment: .leading).paperCard()
    }
}

private struct RoomMessages: View {
    let program: Program
    var body: some View {
        RoomReplyComposer(program: program)
        RoomReplies(program: program)
    }
}

struct RoomChatPreview: View {
    let program: Program
    let loaded: Bool?
    let open: () -> Void
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let entries = library.roomMessages(program.id)
        let enabled = library.mine.preference("room.floatingMessages", default: true)
        let animate = enabled && !reduceMotion && !typeSize.isAccessibilitySize
        return Button(action: open) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text("Room chat").font(.caption.weight(.semibold))
                    Glyph(name: "back", size: 9).rotationEffect(.degrees(180))
                }.foregroundStyle(.white.opacity(0.85))
                if enabled, let entry = entries.last {
                    let name = entry.cloudOwned == true || entry.author == library.actorID ? "You" :
                        (entry.publicName ?? library.host(entry.author, in: lineup.list)?.name ?? "Listener")
                    Text("\(Text(name).bold().foregroundStyle(Ink.lilac))  \(entry.text)")
                        .font(.footnote).foregroundStyle(.white).lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
                        .id(entry.id)
                        .transition(animate ? .asymmetric(insertion: .offset(x: 6).combined(with: .opacity), removal: .identity) : .identity)
                } else if enabled {
                    Text(loaded == true ? "Be the first to reply." : (loaded == false ? "Reconnecting…" : "Loading replies…"))
                        .font(.footnote).foregroundStyle(.white.opacity(0.85))
                }
            }
            .animation(animate ? .easeOut(duration: 0.28) : nil, value: entries.last?.id)
            .multilineTextAlignment(.leading).padding(.vertical, 4)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(PaperPress()).accessibilityHint("Opens the full conversation and reply options.")
    }
}

struct RoomReplies: View {
    let program: Program
    var loaded: Bool? = true
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @State private var limit = 12
    @State private var selection: MarginNote?
    @State private var step = ReplyAction.options
    @State private var deleting = false
    private enum ReplyAction { case options, report, block, delete }

    var body: some View {
        let replies = library.roomMessages(program.id, shared: program.kind == .booth)
        VStack(alignment: .leading, spacing: 0) {
            Text("Conversation").font(.system(.title2, design: .rounded).bold())
                .accessibilityAddTraits(.isHeader).padding(.bottom, 8)
            if replies.isEmpty {
                Group {
                    switch loaded {
                    case true: Text("What’s your take? Add the first reply.")
                    case false: Text("Replies couldn’t load. Reconnecting…")
                    case nil: Text("Loading replies…")
                    }
                }.font(.subheadline).foregroundStyle(Ink.subtle).padding(.vertical, 12)
            }
            ForEach(replies.suffix(limit).reversed()) { entry in
                let host = library.host(entry.author, in: lineup.list)
                let name = isMine(entry) ? "You" : (entry.publicName ?? host?.name ?? "Listener")
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        if let host { HostPortrait(host: host, size: 28) }
                        Text(name).font(.subheadline.bold()).foregroundStyle(Ink.link)
                        Text(entry.created, style: .relative).font(.caption).foregroundStyle(Ink.subtle)
                        Spacer()
                        Button { step = .options; selection = entry } label: {
                            Text("•••").font(.headline).foregroundStyle(Ink.subtle)
                                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(PaperPress()).accessibilityLabel("Options for reply by " + name)
                    }
                    if entry.editorial == true {
                        Text("Opening question").font(.caption.bold()).foregroundStyle(Ink.link)
                    }
                    Text(entry.text).font(.body).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }.padding(.horizontal, 14).padding(.bottom, 13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(entry.editorial == true ? Ink.selected : Ink.panel, in: RoundedRectangle(cornerRadius: 16))
                    .padding(.bottom, 8)
            }
            if replies.count > limit { ActionLink("Earlier replies") { limit += 20 } }
        }.frame(maxWidth: .infinity, alignment: .leading)
            .studioSheet(item: $selection) { entry in
                switch step {
                case .report: ReportPanel(target: .roomMessage(entry), backAction: { step = .options })
                case .block: BlockPerson(id: entry.author, backAction: { step = .options })
                case .options:
                    Page("Reply options") {
                        Text(entry.text).lineLimit(4)
                        if isMine(entry) { RowAction(title: "Delete reply") { step = .delete } }
                        else {
                            RowAction(title: "Report reply") { step = .report }
                            RowAction(title: "Block sender") { step = .block }
                        }
                    }.presentationDetents([.medium, .large])
                case .delete:
                    Page("Delete reply", backAction: { step = .options }) {
                        Text("Delete your reply?").font(.headline)
                        Text(entry.text).hint()
                        Button(deleting ? "Deleting…" : "Delete reply") {
                            guard !deleting else { return }
                            deleting = true
                            Task {
                                defer { deleting = false }
                                if entry.cloudOwned == true {
                                    if await library.writeInteraction(program.id, operation: "delete", item: entry.id) { selection = nil }
                                } else if library.deleteRoomReply(entry) { selection = nil }
                            }
                        }.buttonStyle(ConsoleButton())
                    }.disabled(deleting).interactiveDismissDisabled(deleting).presentationDetents([.medium, .large])
                }
            }
    }

    private func isMine(_ entry: MarginNote) -> Bool {
        entry.cloudOwned == true || entry.author == library.actorID
    }
}

struct RoomReplyComposer: View {
    let program: Program
    var focusRequest = 0
    @EnvironmentObject private var library: StudioLibrary
    @FocusState private var focused: Bool
    @State private var message = ""
    @State private var posting = false
    @State private var requestID = UUID()
    @State private var showPhrases = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if focused && program.kind == .booth && !library.isPrivateRoom(program.id) {
                Text("Your name will appear with your reply.").font(.caption).foregroundStyle(Ink.subtle)
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField("Your reply…", text: $message, axis: .vertical)
                    .lineLimit(1...4).entryStyle().focused($focused)
                    .accessibilityLabel("Room reply").disabled(posting)
                    .onChange(of: focusRequest) { _, _ in if !posting { focused = true } }
                    .onChange(of: message) { _, _ in requestID = UUID() }
                Button(action: send) {
                    Glyph(name: "share", size: 23).frame(width: 46, height: 46)
                        .background(Ink.selected, in: Circle()).contentShape(Rectangle())
                }.buttonStyle(PaperPress()).accessibilityLabel(posting ? "Sending reply" : "Send reply")
                    .disabled(posting || message.trimmed.isEmpty || message.trimmed.count > 400)
            }
            if posting { Text("Sending…").font(.caption).foregroundStyle(Ink.subtle) }
            if message.trimmed.count > 400 { Text("Keep your reply to 400 characters.").hint() }
            if program.kind == .stage {
                ActionLink("Quick messages") { showPhrases.toggle() }.disabled(posting)
                if showPhrases {
                    ForEach(["I’m listening.", "What’s playing next?", "That was a great take."], id: \.self) { phrase in
                        ActionLink(phrase) { message = phrase; showPhrases = false }.disabled(posting)
                    }
                }
            }
        }
    }

    private func send() {
        let text = message.trimmed
        guard !posting, !text.isEmpty, text.count <= 400 else { return }
        guard program.kind == .booth, !library.isPrivateRoom(program.id) else {
            if library.say(text, in: program.id) { message = ""; focused = false }
            return
        }
        posting = true
        let key = requestID
        Task {
            defer { posting = false }
            if await library.writeInteraction(program.id, operation: "write", item: key, text: text) {
                message = ""; focused = false
            }
        }
    }
}

struct RoomPanelPage: View {
    let tool: RoomTool
    let program: Program
    @ObservedObject var line: RehearsalLine
    let open: (DeskPage) -> Void
    let leave: () -> Void
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @Environment(\.scenePhase) private var phase
    @Environment(\.dismiss) private var dismiss
    @State private var metric = "Gifts"
    @State private var selectedTool: RoomTool?

    private struct RoomVisitRank: Identifiable {
        let room: Program
        let count: Int
        var id: String { room.id }
    }

    private var visitRanking: [RoomVisitRank] {
        var counts: [String: Int] = [:]
        for (memberID, book) in library.archive.members where !library.hasBlock(memberID) {
            guard let visits = book.roomVisits else { continue }
            for roomID in visits.keys { counts[roomID, default: 0] += 1 }
        }

        var ranks: [RoomVisitRank] = []
        for room in library.programs(in: lineup.list) where room.kind == .stage || room.kind == .booth {
            if let count = counts[room.id] { ranks.append(RoomVisitRank(room: room, count: count)) }
        }
        return ranks.sorted { lhs, rhs in
            if lhs.count == rhs.count { return lhs.room.title < rhs.room.title }
            return lhs.count > rhs.count
        }
    }

    var body: some View {
        Page((selectedTool ?? tool).rawValue, backAction: selectedTool == nil ? nil : { selectedTool = nil }) {
            switch selectedTool ?? tool {
            case .options:
                Text(program.title).font(.system(.title2, design: .rounded).bold())
                PreferenceLine(title: "Floating replies", enabled: library.mine.preference("room.floatingMessages", default: true)) {
                    library.setPreference("room.floatingMessages", !library.mine.preference("room.floatingMessages", default: true))
                }
                ShareLink(item: program.title + "\n" + program.roomTopic) {
                    HStack { Glyph(name: "share", size: 20); Text("Share topic") }.frame(minHeight: 44)
                }
                RowAction(title: "Switch room") { open(.roomDirectory(program.id)) }
                if program.hostID != library.actorID {
                    RowAction(title: "Give a stamp") { selectedTool = .gifts }
                }
                RowAction(title: "Room activity") { selectedTool = .activity }
                RowAction(title: "Visitor history") { selectedTool = .audience }
                ProgramStamps(id: program.id, openShop: { open(.shop) })
                RowAction(title: "My running order") {
                    if library.mine.orders[program.id] != nil || library.edit({ $0.orders[program.id] = .forRoom(program) }) {
                        open(.order(program.id))
                    }
                }
                RoomMusic(programID: program.id)
            case .chat:
                HStack(spacing: 12) {
                    if let host = library.host(program.hostID, in: lineup.list) { HostPortrait(host: host, size: 56) }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(program.title).font(.caption.bold()).foregroundStyle(Ink.link)
                        Text(program.roomTopic).font(.system(.title3, design: .rounded).bold())
                    }
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    .background { StudioArt(name: "VoiceStage").overlay(Ink.ground.opacity(0.74)) }
                    .paperCard(radius: 18, edge: .clear)
                RoomMessages(program: program)
            case .audience:
                let visits = library.archive.members.compactMap { id, book -> HostCard? in
                    guard book.roomVisits?[program.id] != nil else { return nil }
                    return library.host(id, in: lineup.list)
                }.sorted { $0.name < $1.name }
                Text("Recorded visits to this room.").hint()
                if visits.isEmpty { Text("No visible visitors yet.").hint() }
                ForEach(visits) { host in RowAction(title: host.name, detail: host.id == library.actorID ? "You" : "Visitor") { open(.host(host.id)) } }
            case .activity:
                ChoiceStrip(options: ["Gifts", "Visits"], choice: $metric)
                if metric == "Gifts" {
                    let receipts = (library.archive.deliveries ?? []).filter { $0.room == program.id && !library.hasBlock($0.sender) }
                    let scores = Dictionary(grouping: receipts, by: \.sender).mapValues { $0.reduce(0) { $0 + $1.quantity } }
                    if receipts.isEmpty { Text("No stamps recorded in this room.").hint() }
                    ForEach(scores.keys.sorted { a, b in scores[a] == scores[b] ? a < b : (scores[a] ?? 0) > (scores[b] ?? 0) }, id: \.self) { id in
                        Text((library.host(id, in: lineup.list)?.name ?? "Listener") + " · \(scores[id] ?? 0) stamps")
                    }
                    ForEach(receipts.reversed()) { receipt in
                        Text("\(receipt.quantity) × \(RoomStamp(rawValue: receipt.stampID)?.name ?? "Stamp") · " + receipt.date.formatted(date: .abbreviated, time: .shortened)).hint()
                    }
                } else {
                    let count = library.archive.members.filter { !library.hasBlock($0.key) && $0.value.roomVisits?[program.id] != nil }.count
                    Text("\(count) recorded visitors").font(.title2)
                    if let goal = program.goal { Text("Room goal · \(goal) visits").hint() }
                    Text("\(library.roomMessages(program.id, shared: program.kind == .booth).count) room messages").hint()
                    SectionName("Room visit ranking")
                    ForEach(visitRanking) { result in
                        RowAction(title: result.room.title, detail: "\(result.count) visits") {
                            if result.room.id == program.id { dismiss() } else { open(.room(result.room.id)) }
                        }
                    }
                }
            case .microphone:
                Text(program.title).font(.title2.bold())
                Text("Time your turn and keep track of your cues. Audio and video stay off.").hint()
                if let start = line.start {
                    Text(start, style: .timer)
                        .font(.system(.largeTitle, design: .rounded).bold()).monospacedDigit()
                    PreferenceLine(title: "Mute reminder", enabled: line.muted) { line.muted.toggle() }
                    PreferenceLine(title: "Camera reminder", enabled: line.cameraCue) { line.cameraCue.toggle() }
                    if line.cameraCue { ActionLink(line.frontCue ? "Front camera cue · Switch" : "Back camera cue · Switch") { line.frontCue.toggle() } }
                    Button("Finish turn") { line.finish() }.buttonStyle(ConsoleButton())
                } else {
                    Button("Start timer") { line.begin() }.buttonStyle(ConsoleButton())
                }
            case .gifts: RoomGifts(program: program, openWallet: { open(.wallet) })
            case .exit:
                Text("Leave " + program.title + "? Your messages and running order stay saved.").hint()
                FlowChoices { Button("Leave room", action: leave).buttonStyle(ConsoleButton()); ActionLink("Stay here") { dismiss() } }
            }
        }.onChange(of: phase) { _, next in if next == .background { line.finish() } }
    }
}

private struct RoomGifts: View {
    let program: Program
    let openWallet: () -> Void
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @State private var stamp = RoomStamp.sideA
    @State private var source = "Bag"
    @State private var quantity = 1
    @State private var confirming = false
    @State private var receipt: String?
    @State private var receiptID = UUID()
    @State private var buyer: String?
    var body: some View {
        if program.hostID == library.actorID {
            Text("Other listeners can give stamps to this room. Use Room stamps to add a stamp to your own collection for this room.").hint()
        } else if let receipt {
            Text(receipt).font(.headline)
            ActionLink("Choose another stamp") { self.receipt = nil }
        } else if confirming {
            SectionName("Confirm gift")
            Text("\(quantity) × \(stamp.name) for " + program.title)
            Text(source == "Bag" ? "From your stamp bag." : "\(quantity * stamp.cost) coins from your wallet.").hint()
            FlowChoices {
                Button("Confirm") {
                    if buyer == library.actorID, library.deliver(stamp, quantity: quantity, to: program, usingCoins: source == "Wallet", lineup: lineup.list, receipt: receiptID) {
                        receipt = "\(quantity) × \(stamp.name) recorded for " + program.title + "."
                    }
                    confirming = false
                }.buttonStyle(ConsoleButton())
                ActionLink("Cancel") { confirming = false }
            }
        } else {
            ChoiceStrip(options: ["Bag", "Wallet"], choice: $source)
            ForEach(RoomStamp.allCases) { item in
                RowAction(title: item.name, detail: item == stamp ? "Selected" : (item.cost == 0 ? "Free" : "\(item.cost) coins")) { stamp = item }
            }
            NumberAdjuster(title: "Quantity", value: $quantity, bounds: 1...99)
            let available = source == "Wallet" ? (stamp.cost == 0 ? 99 : library.mine.balance / stamp.cost) : library.mine.stamps[stamp.id, default: 0]
            Text(source == "Wallet" ? library.mine.balanceLabel : "\(available) in your bag").hint()
            if library.archive.members[program.hostID] == nil { Text("This gift is recorded in your room history. The host won’t receive a transfer.").hint() }
            Button("Review gift") { receiptID = UUID(); buyer = library.actorID; confirming = true }.buttonStyle(ConsoleButton()).disabled(available < quantity)
            if available < quantity {
                Text(source == "Wallet" ? "Insufficient coins." : "Too few stamps in your bag.").hint()
                ActionLink("Open wallet", action: openWallet)
            }
        }
    }
}

struct RoomSafetyActions: View {
    let id: String
    let host: String
    let roomTitle: String
    @EnvironmentObject private var library: StudioLibrary
    @Environment(\.dismiss) private var dismiss
    private enum Step { case options, report, blockHost, blockRoom }
    @State private var step = Step.options

    var body: some View {
        switch step {
        case .report: ReportPanel(target: .program(id), backAction: { step = .options })
        case .blockHost: BlockPerson(id: host, backAction: { step = .options })
        case .blockRoom:
            Page("Block this room?", backAction: { step = .options }) {
                Text(roomTitle).font(.headline)
                Text("Hide this room from your feed and room directory. You can unblock it in Settings.").hint()
                Button("Block room") {
                    if library.edit({ book in
                        if book.blockedRooms == nil { book.blockedRooms = [:] }
                        book.blockedRooms?[id] = roomTitle
                    }) { dismiss() }
                }.buttonStyle(ConsoleButton())
            }.presentationDetents([.medium, .large])
        case .options:
            Page("Room safety") {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Room safety").font(.caption.bold()).foregroundStyle(Ink.link)
                    Text(roomTitle).font(.system(.title2, design: .rounded).bold())
                }
                RowAction(title: "Report this room") { step = .report }
                RowAction(title: "Block this room") { step = .blockRoom }
                RowAction(title: "Block the host") { step = .blockHost }
            }.presentationDetents([.medium, .large])
        }
    }
}
