import SwiftUI

@main @MainActor struct LuluApp: App {
    @StateObject private var access = AccessDesk()
    @StateObject private var lineup = LineupDesk()
    @StateObject private var playback = PlaybackDesk()
    @StateObject private var library: StudioLibrary
    @StateObject private var coins: CoinCounter
    @State private var showingLaunch = true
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
                        if showingLaunch || access.restoring {
                            StudioLaunch()
                        } else if access.pendingDeletion != nil {
                            VStack(alignment: .leading, spacing: 12) {
                                if let error = access.deletionIssue {
                                    Text("Account deletion is incomplete").font(.headline)
                                    Text(error).hint()
                                    ActionLink("Retry deletion") { Task { await access.resumeDeletion(in: library) } }
                                } else { ResourceActivity("Removing account data…") }
                            }.padding(24)
                        } else if let id = access.member {
                            if library.actorID == id.key, library.storageIssue == nil {
                                RadioShell().id(id.id)
                            } else {
                                VStack {
                                    Text(library.storageIssue ?? "Your studio is unavailable.")
                                    ActionLink("Retry") {
                                        library.reopen()
                                        library.open(access.member)
                                    }
                                }
                            }
                        } else { AccessCover() }
                    }.studioViewport(hideStatus: access.member == nil || showingLaunch)
                }
            .environmentObject(access).environmentObject(lineup).environmentObject(playback)
            .environmentObject(library).environmentObject(coins)
            .font(Ink.reading)
            .preferredColorScheme(.dark)
            .foregroundStyle(Ink.text).tint(Ink.link)
            .task {
                await access.restore()
                library.open(access.pendingDeletion == nil ? access.member : nil)
                coins.listen()
                showingLaunch = false
                if access.member == nil, library.storageIssue == nil { await StudioReminder.reconcile(library) }
            }
            .task(id: access.pendingDeletion) {
                guard access.pendingDeletion != nil else { return }
                playback.stop()
                library.open(nil)
                await access.resumeDeletion(in: library)
            }
            .onChange(of: access.member?.id) { _, _ in
                playback.stop()
                library.notice = nil
                library.open(access.pendingDeletion == nil ? access.member : nil)
            }
            .task(id: phase) {
                guard phase == .active else { return }
                while !Task.isCancelled {
                    await library.refreshMasks()
                    do { try await Task.sleep(for: .seconds(120)) } catch { return }
                }
            }
            .task(id: [library.actorID ?? "", phase == .active ? "active" : "idle"] + lineup.list.programs.map(\.id)) {
                guard phase == .active, library.actorID != nil else { return }
                while !Task.isCancelled {
                    await library.refreshThreads(lineup.list.programs.map(\.id), details: false)
                    do { try await Task.sleep(for: .seconds(75)) } catch { return }
                }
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
