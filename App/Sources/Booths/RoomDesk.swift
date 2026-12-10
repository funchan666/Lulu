import SwiftUI

enum RoomTool: String, Identifiable {
    case chat = "Room chat", audience = "Room visitors", activity = "Room activity", microphone = "Mic rehearsal", gifts = "Give a stamp", exit = "Leave room"
    var id: String { rawValue }
}

@MainActor final class RehearsalLine: ObservableObject {
    enum State { case idle, waiting, active }
    @Published private(set) var state = State.idle
    @Published private(set) var start: Date?
    @Published var muted = true
    @Published var cameraCue = false
    @Published var frontCue = true
    private var delay: Task<Void, Never>?
    func join() {
        guard state == .idle else { return }
        state = .waiting
        delay = Task {
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            guard !Task.isCancelled else { return }
            start = Date(); state = .active
        }
    }
    func finish() { delay?.cancel(); state = .idle; start = nil; muted = true; cameraCue = false; frontCue = true }
}

struct RoomConsole: View {
    let program: Program
    @Binding var panel: RoomTool?
    var expanded = false
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var nav: DeskNavigation
    @State private var controls = false
    @State private var composing = false
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if !expanded {
                FlowChoices {
                    ActionLink(composing ? "Close room chat" : "Room chat") { composing.toggle() }
                    ActionLink(controls ? "Fewer room options" : "Room options") { controls.toggle() }
                }
            }
            if controls || expanded {
                FlowChoices {
                    ForEach([RoomTool.audience, .activity, .microphone, .gifts], id: \.id) { item in
                        ActionLink(item.rawValue) { panel = item }
                    }
                    ActionLink("Rankings") { nav.push(.rankings) }
                    ShareLink(item: program.title + "\n" + program.summary) { Text("Share room").font(.subheadline.bold()).foregroundStyle(Ink.accent).frame(minHeight: 44) }.buttonStyle(.plain)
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
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @State private var quick = false
    @State private var message = ""
    var body: some View {
        let messages = library.roomMessages(program.id)
        if messages.isEmpty { Text("No messages yet. Leave a note about the room.").hint() }
        ForEach(messages.suffix(30)) { entry in
            let name = entry.author == library.actorID ? "You" : library.host(entry.author, in: lineup.list)?.name ?? "Listener"
            Text(name + " · " + entry.text).font(.subheadline)
        }
        TextField("Message this room", text: $message, axis: .vertical).entryStyle()
        FlowChoices {
            ActionLink("Send") { if library.say(message, in: program.id) { message = "" } }.disabled(message.trimmed.isEmpty)
            ActionLink("Quick messages") { quick.toggle() }
        }
        if quick {
            ForEach(["I’m listening.", "What’s playing next?", "That was a great take."], id: \.self) { phrase in
                ActionLink(phrase) { message = phrase; quick = false }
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
        Page(tool.rawValue) {
            switch tool {
            case .chat:
                SectionName(program.title)
                RoomMessages(program: program)
            case .audience:
                let visits = library.archive.members.compactMap { id, book -> HostCard? in
                    guard book.roomVisits?[program.id] != nil else { return nil }
                    return library.host(id, in: lineup.list)
                }.sorted { $0.name < $1.name }
                Text("Profiles that opened this room on this device.").hint()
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
                    Text("\(count) local listeners").font(.title2)
                    if let goal = program.goal { Text("Room goal · \(goal) visits").hint() }
                    Text("\(library.roomMessages(program.id).count) room messages").hint()
                    SectionName("Room visit ranking")
                    ForEach(visitRanking) { result in
                        RowAction(title: result.room.title, detail: "\(result.count) visits") {
                            if result.room.id == program.id { dismiss() } else { open(.room(result.room.id)) }
                        }
                    }
                }
            case .microphone:
                Text("Practice a mic handoff locally. These cues stay in the rehearsal.").hint()
                switch line.state {
                case .idle: Button("Join mic queue") { line.join() }.buttonStyle(ConsoleButton())
                case .waiting:
                    Text("First in your rehearsal queue").font(.headline)
                    ActionLink("Cancel request") { line.finish() }
                case .active:
                    if let start = line.start {
                        TimelineView(.periodic(from: .now, by: 1)) { tick in Text("Your mic turn · \(max(0, Int(tick.date.timeIntervalSince(start)))) s").monospacedDigit() }
                    }
                    PreferenceLine(title: "Muted mic cue", enabled: line.muted) { line.muted.toggle() }
                    PreferenceLine(title: "Camera cue", enabled: line.cameraCue) { line.cameraCue.toggle() }
                    if line.cameraCue { ActionLink(line.frontCue ? "Front camera cue · Switch" : "Back camera cue · Switch") { line.frontCue.toggle() } }
                    Button("Finish handoff") { line.finish() }.buttonStyle(ConsoleButton())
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
            if library.archive.members[program.hostID] == nil { Text("Catalog host · This gift stays in this device’s room record.").hint() }
            Button("Review gift") { receiptID = UUID(); buyer = library.actorID; confirming = true }.buttonStyle(ConsoleButton()).disabled(available < quantity)
            if available < quantity {
                Text(source == "Wallet" ? "Insufficient coins." : "Too few stamps in your bag.").hint()
                ActionLink("Open wallet", action: openWallet)
            }
        }
    }
}
