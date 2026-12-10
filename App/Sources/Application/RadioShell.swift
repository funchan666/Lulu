import SwiftUI

enum DeskTab: String, CaseIterable {
    case live = "Live", rooms = "Rooms", inbox = "Messages", me = "Me"
    var glyph: String {
        switch self { case .live: return "radio"; case .rooms: return "rooms"; case .inbox: return "messages"; case .me: return "member" }
    }
}

enum DeskPage: Hashable {
    case search, chart, room(String), host(String), chat(String), order(String), createRoom
    case create, videoStage, publish, outbox, post(UUID), editProfile, wallet, ledger, collection, relations(String)
    case rankings, roomDirectory(String?), publicPhotos(String), level, bag
    case preferences, reminders, about, security, accounts, storage, bulletin(String)
    case checkIn, shop, settings, blocked, notices, feedback, policy(PolicyLeaf), orders, album
}

@MainActor final class DeskNavigation: ObservableObject {
    @Published var tab: DeskTab = .live
    @Published var paths: [DeskTab: [DeskPage]] = [:]
    func push(_ page: DeskPage) {
        guard paths[tab]?.last != page else { return }
        paths[tab, default: []].append(page)
    }
    func path(for tab: DeskTab) -> Binding<[DeskPage]> {
        Binding(get: { self.paths[tab] ?? [] }, set: { self.paths[tab] = $0 })
    }
    func switchRoom(to id: String) {
        var stack = paths[tab] ?? []
        if case .roomDirectory = stack.last { stack.removeLast() }
        if case .room = stack.last { stack.removeLast() }
        stack.append(.room(id))
        paths[tab] = stack
    }
    func replaceTop(with page: DeskPage) {
        var stack = paths[tab] ?? []
        if !stack.isEmpty { stack.removeLast() }
        stack.append(page)
        paths[tab] = stack
    }
}

struct RadioShell: View {
    @StateObject private var nav = DeskNavigation()
    @EnvironmentObject private var playback: PlaybackDesk
    var body: some View {
        DockPlacement { edge in
            TabView(selection: $nav.tab) {
                ForEach(DeskTab.allCases, id: \.self) { tab in
                    NavigationStack(path: nav.path(for: tab)) {
                        Group {
                            switch tab { case .live: DialPage(); case .rooms: RoomsPage()
                            case .inbox: LettersPage(); case .me: AccountPage() }
                        }.navigationDestination(for: DeskPage.self) { destination in
                            destinationView(destination)
                        }
                    }.tag(tab).toolbar(.hidden, for: .tabBar)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { if edge == nil && atRoot { DialDock(vertical: false) } }
            .safeAreaInset(edge: .leading, spacing: 0) { if edge == .leading && atRoot { DialDock(vertical: true) } }
            .safeAreaInset(edge: .trailing, spacing: 0) { if edge == .trailing && atRoot { DialDock(vertical: true) } }
        }
        .environmentObject(nav)
        .onChange(of: nav.tab) { _, _ in playback.stop() }
    }
    private var atRoot: Bool { nav.paths[nav.tab, default: []].isEmpty }

    @ViewBuilder private func destinationView(_ route: DeskPage) -> some View {
        switch route {
        case .rankings: StudioRankings()
        case .roomDirectory(let excluding): RoomDirectory(excluding: excluding)
        case .publicPhotos(let host): PublicPictures(hostID: host)
        case .level: LevelPage()
        case .bag: StampShop(bag: true)
        case .preferences: PrivacyDesk()
        case .reminders: ReminderPage()
        case .about: AboutStudio()
        case .security: AccountSecurity()
        case .accounts: AccountSwitcher()
        case .storage: StudioStorage()
        case .bulletin(let id): BulletinPage(id: id)
        case .search: SearchPage()
        case .chart: ListeningChart()
        case .room(let id): ProgramPage(id: id).id(id)
        case .host(let id): HostPage(id: id)
        case .chat(let id): ConversationPage(peer: id)
        case .order(let id): RundownPage(id: id)
        case .createRoom: SetUpBooth()
        case .create: CreationDesk()
        case .videoStage: SetUpBooth(video: true)
        case .publish: NewSleevePost()
        case .outbox: OutboxPage()
        case .post(let id): PrivatePostPage(id: id)
        case .editProfile: ProfileEditor()
        case .wallet: WalletPage()
        case .ledger: LedgerPage()
        case .collection: CollectionPage()
        case .relations(let filter): RelationsPage(initial: filter)
        case .checkIn: CheckInPage()
        case .shop: StampShop()
        case .settings: StudioSettings()
        case .blocked: BlockedPage()
        case .notices: StudioNotices()
        case .feedback: FeedbackPage()
        case .policy(let leaf): PolicyView(leaf: leaf)
        case .orders: SavedOrders()
        case .album: AlbumPage()
        }
    }
}

private struct DockPlacement<Content: View>: View {
    @ViewBuilder var content: (HorizontalEdge?) -> Content
    var body: some View {
        #if LULU_DUO_SDK
        if #available(iOS 27.1, *) { SystemDockPreference(content: content) } else { content(nil) }
        #else
        content(nil)
        #endif
    }
}

#if LULU_DUO_SDK
@available(iOS 27.1, *)
private struct SystemDockPreference<Content: View>: View {
    @Environment(\.toolbarVerticalEdge) private var preferredEdge
    let content: (HorizontalEdge?) -> Content
    var body: some View { content(preferredEdge) }
}
#endif

private struct DialDock: View {
    let vertical: Bool
    @EnvironmentObject private var nav: DeskNavigation
    @ScaledMetric(relativeTo: .caption) private var barHeight: CGFloat = 57
    var body: some View {
        if vertical {
            GeometryReader { geo in
                let band = FoldGeometry.availableBand(geo, vertical: true)
                ScrollView { VStack(spacing: 8) { items } }
                    .frame(width: geo.size.width, height: band.height)
                    .position(x: geo.size.width / 2, y: band.midY)
            }.frame(width: 82).background(Ink.ground)
        } else {
            GeometryReader { geo in
                let band = FoldGeometry.availableBand(geo)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) { items }.frame(minWidth: 220)
                    ScrollView(.horizontal) { HStack { items } }.scrollIndicators(.hidden)
                }.frame(width: band.width, height: geo.size.height)
                .position(x: band.midX, y: geo.size.height / 2)
            }
            .frame(height: barHeight).background(Ink.ground)
            .overlay(alignment: .top) { Divider().overlay(Ink.rule).allowsHitTesting(false) }
        }
    }
    @ViewBuilder private var items: some View {
        ForEach(DeskTab.allCases, id: \.self) { tab in
            Button { nav.tab = tab } label: {
                VStack(spacing: 3) {
                    Glyph(name: tab.glyph, size: 20)
                    Text(tab.rawValue).font(.caption2.weight(nav.tab == tab ? .bold : .medium))
                }.frame(minWidth: 44, maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(nav.tab == tab ? Ink.apricot : Ink.subtle).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityAddTraits(nav.tab == tab ? .isSelected : [])
        }
    }
}
