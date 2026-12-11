import SwiftUI

enum DeskTab: String, CaseIterable {
    case feed = "Feed", rooms = "Rooms", topics = "AI Topics", inbox = "Chat", me = "Me"
    var artwork: PaperGlyph {
        switch self {
        case .feed: return .feed
        case .rooms: return .mic
        case .topics: return .topics
        case .inbox: return .messages
        case .me: return .member
        }
    }
}

enum DeskPage: Hashable {
    case video(String), topic(CreatorTopic), composeTopic(CreatorTopic, String), savedTopics, comments(String)
    case search, chart, room(String), host(String), chat(String), order(String), createRoom
    case framePress(UUID?), create, videoStage, publish, outbox, post(UUID), editProfile, wallet, ledger, collection, relations(String)
    case roomDirectory(String?), publicPhotos(String, initialPhoto: String? = nil), level, bag
    case preferences, reminders, about, security, accounts, storage, bulletin(String)
    case checkIn, shop, settings, blocked, notices, feedback, policy(PolicyLeaf), orders, album
}

@MainActor final class DeskNavigation: ObservableObject {
    @Published var tab: DeskTab = .feed
    @Published var paths: [DeskTab: [DeskPage]] = [:]
    @Published var contactPrompt: PrivateContactRequest?

    @Published var videoSetup: PrivateContactRequest?

    func openChat(with peer: String, in library: StudioLibrary) {
        guard let owner = library.actorID, owner != peer, !library.hasBlock(peer) else { return }
        push(.chat(peer))
    }

    @discardableResult
    func requestContact(_ action: PrivateContactRequest.Action, with peer: String, in library: StudioLibrary) -> Bool {
        guard let owner = library.actorID, owner != peer, !library.hasBlock(peer) else { return false }
        let request = PrivateContactRequest(owner: owner, peer: peer, action: action)
        guard library.mutual(peer) else {
            contactPrompt = request
            return false
        }
        if action == .video { videoSetup = request }
        return true
    }

    func push(_ page: DeskPage) {
        guard paths[tab]?.last != page else { return }
        paths[tab, default: []].append(page)
    }
    func pop(_ page: DeskPage, in owner: DeskTab? = nil) {
        let source = owner ?? tab
        guard paths[source]?.last == page else { return }
        paths[source]?.removeLast()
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

extension EnvironmentValues {
    @Entry var profileTopInset: CGFloat = 0
}

struct RadioShell: View {
    @StateObject private var nav = DeskNavigation()
    @EnvironmentObject private var playback: PlaybackDesk
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    private var immersiveRoom: Bool {
        guard case .room(let id) = nav.paths[nav.tab]?.last else { return false }
        return library.programs(in: lineup.list).first(where: { $0.id == id })?.kind == .booth
    }
    private var photoPage: Bool {
        if case .host = nav.paths[nav.tab]?.last { return true }
        return nav.tab == .me && atRoot
    }

    var body: some View {
        GeometryReader { viewport in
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
            .background { TabBackdrop(detail: !atRoot) }
            .environment(\.profileTopInset, viewport.safeAreaInsets.top)
            .ignoresSafeArea(.container, edges: immersiveRoom ? .vertical : photoPage && !atRoot ? .top : [])
        }
        .accessibilityHidden(nav.contactPrompt != nil)
        .disabled(nav.contactPrompt != nil)
        .overlay {
            if let request = nav.contactPrompt {
                if request.owner == library.actorID, let host = library.host(request.peer, in: lineup.list) {
                    MutualContactNotice(request: request, host: host)
                } else {
                    Color.clear.onAppear { nav.contactPrompt = nil }
                }
            }
        }
        .studioSheet(item: $nav.videoSetup) { request in
            if request.owner == library.actorID, library.mutual(request.peer),
               let person = library.host(request.peer, in: lineup.list) {
                LocalInputCheck(mode: .cameraPreview, peer: person)
            }
        }
        .onChange(of: videoSetupAllowed) { _, allowed in
            if !allowed { nav.videoSetup = nil }
        }
        .environmentObject(nav)
        .onChange(of: nav.tab) { _, _ in playback.stop() }
    }

    private var videoSetupAllowed: Bool {
        guard let request = nav.videoSetup, request.owner == library.actorID else { return false }
        return library.mutual(request.peer) && library.host(request.peer, in: lineup.list) != nil
    }

    private var tabs: some View {
        TabView(selection: $nav.tab) {
            ForEach(DeskTab.allCases, id: \.self) { tab in
                NavigationStack(path: nav.path(for: tab)) {
                    Group {
                        switch tab { case .feed: VideoFeedPage(); case .rooms: RoomsPage(); case .topics: AITopicsPage()
                        case .inbox: LettersPage(); case .me: AccountPage() }
                    }.navigationDestination(for: DeskPage.self) { destination in
                        destinationView(destination).environment(\.detailReturn, { nav.pop(destination, in: tab) })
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
        case .composeTopic(let topic, let idea): TopicWorkshop(topic: topic, initialIdea: idea)
        case .comments(let id): VideoPostDetail(id: id, startsAtComments: true)
        case .roomDirectory(let excluding): RoomDirectory(excluding: excluding)
        case .publicPhotos(let host, let photo): PublicPictures(hostID: host, initialPhoto: photo)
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
        case .video(let id): VideoPostDetail(id: id)
        case .host(let id): HostPage(id: id)
        case .chat(let id):
            if let owner = library.actorID, owner != id, library.host(id, in: lineup.list) != nil {
                ConversationPage(peer: id).id(id)
            } else {
                Page("Conversation") {
                    Text("This conversation is unavailable.").hint()
                }
            }
        case .order(let id): RundownPage(id: id)
        case .createRoom: SetUpBooth()
        case .create: CreationDesk()
        case .videoStage: SetUpBooth(video: true)
        case .framePress(let postID): FramePressPage(privatePostID: postID)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selection
    @EnvironmentObject private var nav: DeskNavigation
    var body: some View {
        if vertical {
            GeometryReader { geo in
                let band = FoldGeometry.availableBand(geo, vertical: true)
                ScrollView { VStack(spacing: 8) { items } }
                    .frame(width: geo.size.width, height: band.height)
                    .position(x: geo.size.width / 2, y: band.midY)
            }.frame(width: 82).background(Color.black)
        } else {
            GeometryReader { geo in
                let band = FoldGeometry.availableBand(geo)
                let width = min(432, max(0, band.width - 16))
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) { items }.frame(minWidth: 220)
                    ScrollView(.horizontal) { HStack(spacing: 0) { items } }.scrollIndicators(.hidden)
                }
                .padding(.horizontal, 4)
                .frame(width: width, height: 48)
                .position(x: band.midX, y: geo.size.height / 2)
            }
            .frame(height: 56).background(Color.black.ignoresSafeArea(edges: .bottom))
        }
    }
    @ViewBuilder private var items: some View {
        ForEach(DeskTab.allCases, id: \.self) { tab in
            let selected = nav.tab == tab
            Button { nav.tab = tab } label: {
                StudioArt(name: tab.artwork.rawValue, collection: .controls, fit: true)
                    .frame(width: 26, height: 26)
                    .saturation(selected ? 1 : 0.55)
                    .frame(width: 44, height: 38)
                    .overlay(alignment: .bottom) {
                        if selected {
                            Capsule().fill(Ink.violet).frame(width: 21, height: 3)
                                .matchedGeometryEffect(id: "dock-selection", in: selection)
                        }
                    }
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: nav.tab)
                    .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }.buttonStyle(PaperPress()).accessibilityLabel(tab.rawValue)
                .accessibilityAddTraits(nav.tab == tab ? .isSelected : [])
        }
    }
}
