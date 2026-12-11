import SwiftUI
import UserNotifications

struct PrivacyDesk: View {
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    var body: some View {
        Page("Privacy controls") {
            preference("Hide balance", key: "hideBalance")
            preference("Conceal email in account security", key: "concealEmail", fallback: true)
            ActionLink("Manage permissions") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
            RowAction(title: "Profile and search visibility") { nav.push(.editProfile) }
            RowAction(title: "Blocked people", detail: "\(library.mine.blocks.count)") { nav.push(.blocked) }
        }
    }
    private func preference(_ name: String, key: String, fallback: Bool = false) -> some View {
        let value = library.mine.preference(key, default: fallback)
        return PreferenceLine(title: name, enabled: value) { library.setPreference(key, !value) }
    }
}

struct AboutStudio: View {
    @EnvironmentObject private var nav: DeskNavigation
    var body: some View {
        Page("About") {
            let info = Bundle.main.infoDictionary ?? [:]
            Text("Version \(info["CFBundleShortVersionString"] as? String ?? "—") · Build \(info["CFBundleVersion"] as? String ?? "—")").hint()
            Text("Watch short videos, explore voice rooms and AI topics, and chat with your connections.")
            Text("Optional coin packs are available in Me → Wallet. The first saved Frame press print from each clip costs \(FramePress.firstPrintCost) coins. A saved AI suggestion costs \(CreatorTopic.suggestionCost) coins. Collect stamps in the Stamp shop or give one to an eligible recorded video stage host from Room options. Use coins or a stamp from your bag. The host receives a collectible with no cash value.")
            ForEach([PolicyLeaf.website, .terms, .privacy, .rules]) { leaf in RowAction(title: leaf.rawValue) { nav.push(.policy(leaf)) } }
        }
    }
}

struct AccountSecurity: View {
    @EnvironmentObject private var access: AccessDesk
    @EnvironmentObject private var nav: DeskNavigation
    @EnvironmentObject private var library: StudioLibrary
    @State private var reveal = false
    var body: some View {
        Page("Account security") {
            if let member = access.member {
                Text("Email account").font(.headline)
                if let email = member.email {
                    let domain = email.split(separator: "@").last.map(String.init) ?? ""
                    Text(reveal ? email : "•••@" + domain).textSelection(.enabled)
                    ActionLink(reveal ? "Conceal email" : "Reveal email") { reveal.toggle() }
                } else { Text("No email address on file.").hint() }
                RowAction(title: "Edit profile") { nav.push(.editProfile) }
                RowAction(title: "Manage accounts") { nav.push(.accounts) }
            }
        }.onAppear { reveal = !library.mine.preference("concealEmail", default: true) }
    }
}

struct AccountSwitcher: View {
    @EnvironmentObject private var access: AccessDesk
    @EnvironmentObject private var library: StudioLibrary
    @State private var proposed: String?
    var body: some View {
        Page("Saved accounts") {
            ForEach(access.knownAccounts, id: \.id) { identity in
                let name = library.archive.members[identity.key]?.card.name ?? identity.suggestedName
                if identity.id == access.member?.id { Text(name + " · Current").font(.headline) }
                else { RowAction(title: name, detail: "Email sign-in") { proposed = identity.email } }
            }
            ActionLink("Add another account") { proposed = "" }
            if let proposed {
                Text("Sign out and continue to account entry? Each account requires its own sign-in.").hint()
                FlowChoices {
                    Button("Continue to sign-in") { access.switchAccount(email: proposed) }.buttonStyle(ConsoleButton())
                    ActionLink("Stay here") { self.proposed = nil }
                }
            }
        }
    }
}

struct StudioStorage: View {
    @EnvironmentObject private var library: StudioLibrary
    @State private var media: Int64 = 0
    @State private var revision = 0
    var body: some View {
        Page("Storage") {
            Text("This account’s saved media · " + size(media))
            ActionLink("Refresh usage") { revision += 1 }
        }.task(id: revision) {
            guard let me = library.actorID, let owned = try? MediaCabinet.directory(me) else { return }
            let bytes = await Task.detached(priority: .utility) { Self.bytes(owned) }.value
            guard !Task.isCancelled, library.actorID == me else { return }
            media = bytes
        }
    }
    private func size(_ value: Int64) -> String { ByteCountFormatter.string(fromByteCount: value, countStyle: .file) }
    private nonisolated static func bytes(_ folder: URL) -> Int64 {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey])) ?? []
        return urls.reduce(0) { total, url in
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            return total + (values?.isRegularFile == true ? Int64(values?.fileSize ?? 0) : 0)
        }
    }
}
