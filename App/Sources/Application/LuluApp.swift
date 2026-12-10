import SwiftUI

@main @MainActor struct LuluApp: App {
    @StateObject private var access = AccessDesk()
    @StateObject private var lineup = LineupDesk()
    @StateObject private var playback = PlaybackDesk()
    @StateObject private var library: StudioLibrary
    @StateObject private var coins: CoinCounter
    @Environment(\.scenePhase) private var phase

    init() {
        MediaCabinet.clearAbandonedPicks()
        let store = StudioLibrary()
        _library = StateObject(wrappedValue: store)
        _coins = StateObject(wrappedValue: CoinCounter(library: store))
    }

    var body: some Scene {
        WindowGroup {
            ZStack(alignment: .top) {
                Ink.ground.ignoresSafeArea()
                Group {
                    if access.restoring {
                        VStack(spacing: 12) { Image("LaunchEmblem").resizable().frame(width: 76, height: 76).clipShape(RoundedRectangle(cornerRadius: 16)); Text("Opening Lulu…").hint() }
                    } else if let id = access.member {
                        if library.actorID == id.key, library.storageIssue == nil {
                            RadioShell().id(id.id)
                        } else {
                            VStack {
                                Text(library.storageIssue ?? "Your studio is unavailable.")
                                ActionLink("Retry") {
                                    library.reopen()
                                    access.resumeDeletion(in: library)
                                    library.open(access.member)
                                }
                            }
                        }
                    } else { AccessCover() }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                if let message = access.issue ?? library.notice {
                    HStack(alignment: .firstTextBaseline) {
                        Text(message).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
                        ActionLink("Close") { access.issue = nil; library.notice = nil }
                    }.padding(.horizontal, 14).background(Ink.panel, in: RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal).accessibilityElement(children: .contain)
                }
            }
            .environmentObject(access).environmentObject(lineup).environmentObject(playback)
            .environmentObject(library).environmentObject(coins)
            .foregroundStyle(Ink.paper).tint(Ink.apricot).preferredColorScheme(.dark)
            .task {
                await access.restore()
                access.resumeDeletion(in: library)
                library.open(access.member)
                coins.listen()
                if access.member == nil, library.storageIssue == nil { await StudioReminder.reconcile(library) }
            }
            .onChange(of: access.member?.id) { _, _ in
                playback.stop()
                library.notice = nil
                library.open(access.member)
            }
            .task(id: library.actorID) {
                guard !access.restoring, library.storageIssue == nil else { return }
                await StudioReminder.reconcile(library)
            }
            .onChange(of: phase) { _, next in
                if next != .active { playback.pause() }
                if next == .active {
                    Task {
                        await access.validateApple()
                        if !access.restoring, library.storageIssue == nil { await StudioReminder.reconcile(library) }
                    }
                }
            }
            .onChange(of: lineup.connected) { _, connected in
                if !connected, let url = playback.active, !url.isFileURL { playback.stop() }
            }
        }
    }
}
