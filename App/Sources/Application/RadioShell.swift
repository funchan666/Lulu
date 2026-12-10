import SwiftUI

enum DeskTab: String, CaseIterable {
    case feed = "Feed", rooms = "Rooms", topics = "AI Topics", inbox = "Chat", me = "Me"
    var artwork: String {
        switch self {
        case .feed: return "DockFeed"
        case .rooms: return "DockRooms"
        case .topics: return "DockTopics"
        case .inbox: return "DockInbox"
        case .me: return "DockMe"
        }
    }
}

enum DeskPage: Hashable {
    case topic(CreatorTopic), savedTopics, comments(String)
    case search, chart, room(String), host(String), chat(String), order(String), createRoom
    case create, videoStage, publish, outbox, post(UUID), editProfile, wallet, ledger, collection, relations(String)
    case rankings, roomDirectory(String?), publicPhotos(String), level, bag
    case preferences, reminders, about, security, accounts, storage, bulletin(String)
    case checkIn, shop, settings, blocked, notices, feedback, policy(PolicyLeaf), orders, album
}

@MainActor final class DeskNavigation: ObservableObject {
    @Published var tab: DeskTab = .feed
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
            HStack(spacing: 0) {
                if atRoot, edge == .leading { DialDock(vertical: true) }
                VStack(spacing: 0) {
                    tabs
                    if atRoot, edge == nil { DialDock(vertical: false) }
                }
                if atRoot, edge == .trailing { DialDock(vertical: true) }
            }
        }
        .ignoresSafeArea(.container)
        .environmentObject(nav)
        .onChange(of: nav.tab) { _, _ in playback.stop() }
    }

    private var tabs: some View {
        TabView(selection: $nav.tab) {
            ForEach(DeskTab.allCases, id: \.self) { tab in
                NavigationStack(path: nav.path(for: tab)) {
                    Group {
                        switch tab { case .feed: VideoFeedPage(); case .rooms: RoomsPage(); case .topics: AITopicsPage()
                        case .inbox: LettersPage(); case .me: AccountPage() }
                    }.navigationDestination(for: DeskPage.self) { destination in
                        destinationView(destination)
                    }
                }.tag(tab).toolbar(.hidden, for: .tabBar)
            }
        }
    }
    private var atRoot: Bool { nav.paths[nav.tab, default: []].isEmpty }

    @ViewBuilder private func destinationView(_ route: DeskPage) -> some View {
        switch route {
        case .savedTopics: SavedTopicIdeas()
        case .topic(let topic): TopicWorkshop(topic: topic)
        case .comments(let id): ProgramDiscussion(id: id, openHost: { nav.push(.host($0)) })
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
            }.frame(width: 82).background(Ink.panel)
        } else {
            GeometryReader { geo in
                let band = FoldGeometry.availableBand(geo)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) { items }.frame(minWidth: 220)
                    ScrollView(.horizontal) { HStack { items } }.scrollIndicators(.hidden)
                }.frame(width: band.width, height: geo.size.height)
                .position(x: band.midX, y: geo.size.height / 2)
            }
            .frame(height: barHeight).padding(.bottom, 8).background(Ink.panel)
            .overlay(alignment: .top) { Divider().overlay(Ink.rule).allowsHitTesting(false) }
        }
    }
    @ViewBuilder private var items: some View {
        ForEach(DeskTab.allCases, id: \.self) { tab in
            Button { nav.tab = tab } label: {
                StudioArt(name: tab.artwork, template: true, fit: true, fallback: tab.rawValue)
                    .frame(width: 25, height: 25)
                    .foregroundStyle(nav.tab == tab ? Ink.onAccent : Ink.lilac)
                    .frame(width: 50, height: 38)
                    .background(nav.tab == tab ? Ink.accent : .clear, in: RoundedRectangle(cornerRadius: 13))
                    .frame(minWidth: 44, maxWidth: .infinity, minHeight: 48)
                    .contentShape(Rectangle())
            }.buttonStyle(PaperPress()).accessibilityLabel(tab.rawValue)
                .accessibilityAddTraits(nav.tab == tab ? .isSelected : [])
        }
    }
}
