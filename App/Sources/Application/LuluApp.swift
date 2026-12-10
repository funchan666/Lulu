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
            // Keep the notice anchored to the window's safe area while pages draw edge to edge.
            Color.clear
                .overlay {
                    Group {
                        if access.restoring {
                            StudioLaunch()
                        } else if let id = access.member {
                            if library.actorID == id.key, library.storageIssue == nil {
                                RadioShell().id(id.id)
                            } else {
                                VStack {
                                    Text(library.storageIssue ?? "Your studio is unavailable.")
                                    ActionLink("Retry") {
                                        library.reopen()
                                        access.resumeDeletion(in: library)
                                        library.open(access.member, rehearsal: access.activeRehearsal)
                                    }
                                }
                            }
                        } else { AccessCover() }
                    }.studioViewport()
                }
                .statusBarHidden(true)
            .environmentObject(access).environmentObject(lineup).environmentObject(playback)
            .environmentObject(library).environmentObject(coins)
            .preferredColorScheme(.dark)
            .foregroundStyle(Ink.text).tint(Ink.accent)
            .task {
                await access.restore()
                access.resumeDeletion(in: library)
                library.open(access.member, rehearsal: access.activeRehearsal)
                coins.listen()
                if access.member == nil, library.storageIssue == nil { await StudioReminder.reconcile(library) }
            }
            .onChange(of: access.member?.id) { _, _ in
                playback.stop()
                library.notice = nil
                library.open(access.member, rehearsal: access.activeRehearsal)
            }
            .task(id: library.actorID) {
                guard !access.restoring, library.storageIssue == nil else { return }
                await StudioReminder.reconcile(library)
            }
            .onChange(of: phase) { _, next in
                if next != .active { playback.pause() }
                if next == .active {
                    Task {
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

struct StudioNoticesInset: ViewModifier {
    @EnvironmentObject private var access: AccessDesk
    @EnvironmentObject private var library: StudioLibrary

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .top, spacing: 0) {
            if let message = access.issue ?? library.notice {
                StudioNoticeBanner(message: message) {
                    if access.issue != nil { access.issue = nil } else { library.notice = nil }
                }
            }
        }
    }
}

private struct StudioNoticeBanner: View {
    let message: String
    let close: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(message).font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            ActionLink("Close", action: close).fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 14).padding(.vertical, 6)
        .frame(maxWidth: 540)
        .paperCard(radius: 14)
        .padding(.horizontal).padding(.top, 8)
        .accessibilityElement(children: .contain)
    }
}
