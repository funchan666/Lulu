import SwiftUI

/// Keeps the requesting account and recipient together for the lifetime of the presentation.
struct PrivateContactRequest: Identifiable {
    let owner: String
    let peer: String
    let id = UUID()
}

struct MutualContactNotice: View {
    let request: PrivateContactRequest
    let host: HostCard
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation

    private var following: Bool { library.mine.follows.contains(host.id) }
    private var followsMe: Bool { library.archive.members[host.id]?.follows.contains(request.owner) == true }
    private var connected: Bool { library.mutual(host.id) }
    private var title: String {
        if connected { return "You’re connected" }
        if following { return "Waiting for a follow back" }
        return followsMe ? "Follow back to connect" : "Follow each other first"
    }
    private var explanation: String {
        if connected { return "You now follow each other." }
        if following { return "Once \(host.name) follows you back, you can send private messages." }
        return "You can send private messages once you both follow each other."
    }
    private var actionTitle: String {
        if connected { return "Open chat" }
        if following { return "Got it" }
        return followsMe ? "Follow back" : "Follow"
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.60).ignoresSafeArea()
                .onTapGesture { nav.contactPrompt = nil }.accessibilityHidden(true)
            ViewThatFits(in: .vertical) {
                cardContent
                ScrollView { cardContent }
            }
            .frame(maxWidth: 350)
            .paperCard(radius: 24)
            .padding(24)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape) { nav.contactPrompt = nil }
        }
    }

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                HostPortrait(host: host, size: 48).accessibilityHidden(true)
                Text(host.name).font(.headline)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.title2.weight(.bold)).accessibilityAddTraits(.isHeader)
                Text(explanation).hint().lineSpacing(2)
            }
            Button {
                guard request.owner == library.actorID, !library.hasBlock(host.id) else {
                    nav.contactPrompt = nil
                    return
                }
                if !following { library.follow(host.id) }
                else if !connected { nav.contactPrompt = nil; return }
                if connected { nav.openChat(with: host.id, in: library) }
            } label: {
                Text(actionTitle).frame(maxWidth: .infinity)
            }.buttonStyle(ConsoleButton())
            if !following {
                Button {
                    nav.contactPrompt = nil
                } label: {
                    Text("Not now").font(.subheadline.weight(.medium)).foregroundStyle(Ink.subtle)
                        .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(PaperPress())
            }
        }
        .foregroundStyle(Ink.text)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(22)
        .fixedSize(horizontal: false, vertical: true)
    }
}
