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
            preference("Pause the featured carousel", key: "pauseCarousel")
            ActionLink("Photo and device permissions") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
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
        Page("About Lulu") {
            Image("LaunchEmblem").resizable().frame(width: 58, height: 58).clipShape(RoundedRectangle(cornerRadius: 10)).accessibilityHidden(true)
            Text("Lulu").font(Ink.title(36))
            let info = Bundle.main.infoDictionary ?? [:]
            Text("Version \(info["CFBundleShortVersionString"] as? String ?? "—") · Build \(info["CFBundleVersion"] as? String ?? "—")").hint()
            Text("A night radio studio for listening together and rehearsing your own shows.")
            ForEach([PolicyLeaf.terms, .privacy, .rules]) { leaf in RowAction(title: leaf.rawValue) { nav.push(.policy(leaf)) } }
        }
    }
}

struct AccountSecurity: View {
    @EnvironmentObject private var access: AccessDesk
    @EnvironmentObject private var nav: DeskNavigation
    @EnvironmentObject private var library: StudioLibrary
    @State private var reveal = false
    @State private var status: String?
    @State private var checking = false
    var body: some View {
        Page("Account security") {
            if let member = access.member {
                Text(member.appleUser == nil ? "Email account" : "Sign in with Apple").font(.headline)
                if let email = member.email {
                    let domain = email.split(separator: "@").last.map(String.init) ?? ""
                    Text(reveal ? email : "•••@" + domain).textSelection(.enabled)
                    ActionLink(reveal ? "Conceal email" : "Reveal email") { reveal.toggle() }
                } else { Text("No email shared with Lulu.").hint() }
                if member.appleUser != nil {
                    ActionLink(checking ? "Checking…" : "Check Apple credential") {
                        checking = true
                        Task { status = await access.validateApple(); checking = false }
                    }.disabled(checking)
                    if let status { Text(status).hint() }
                }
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
        Page("Accounts on this device") {
            ForEach(access.knownAccounts, id: \.id) { identity in
                let name = library.archive.members[identity.key]?.card.name ?? identity.suggestedName
                if identity.id == access.member?.id { Text(name + " · Current").font(.headline) }
                else { RowAction(title: name, detail: identity.appleUser == nil ? "Email sign-in" : "Apple sign-in") { proposed = identity.appleUser == nil ? (identity.email ?? "") : "" } }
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
    @EnvironmentObject private var playback: PlaybackDesk
    @State private var media: Int64 = 0
    @State private var cache: Int64 = 0
    @State private var confirm = false
    @State private var message: String?
    @State private var revision = 0
    var body: some View {
        Page("Storage") {
            Text("This account’s saved media · " + size(media))
            Text("Reusable rehearsal audio · " + size(cache))
            Text("Clearing the audio cache keeps your recordings, messages, wallet and drafts.").hint()
            Button(confirm ? "Confirm clear cache" : "Clear audio cache") {
                if confirm {
                    if playback.active?.deletingLastPathComponent() == CueTrack.directory { playback.stop() }
                    Task {
                        do { try await CueTrack.clearCache(); message = "Audio cache cleared."; revision += 1 }
                        catch { message = error.localizedDescription }
                    }
                }
                confirm.toggle()
            }.buttonStyle(ConsoleButton(filled: false)).disabled(cache == 0)
            if confirm { ActionLink("Cancel") { confirm = false } }
            if let message { Text(message).hint() }
            ActionLink("Refresh usage") { revision += 1 }
        }.task(id: revision) {
            guard let me = library.actorID, let owned = try? MediaCabinet.directory(me) else { return }
            let bytes = await Task.detached(priority: .utility) { (Self.bytes(owned), Self.bytes(CueTrack.directory)) }.value
            guard !Task.isCancelled, library.actorID == me else { return }
            media = bytes.0; cache = bytes.1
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
