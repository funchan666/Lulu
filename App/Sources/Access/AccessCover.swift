import AuthenticationServices
import SwiftUI
import WebKit

enum PolicyLeaf: String, Identifiable {
    case terms = "Terms of use", privacy = "Privacy", rules = "Community rules"
    var id: String { rawValue }
    var paragraphs: [String] {
        switch self {
        case .terms: return [
            "Use Lulu to explore the lineup, keep a running order and rehearse a room. An email account is local to this installation. Apple sign-in identifies you through Apple.",
            "Submit only media you own or have permission to use. Studio posts stay in your private outbox. Local room activity is visible only as described on each screen.",
            "Coin packs are consumable. Confirm the amount and Apple’s local price before purchasing. Your balance and stamps are kept on this device."
        ]
        case .privacy: return [
            "Lulu keeps the active identity and password verifier in the device Keychain. Your profile, notes, follows, wallet and room drafts are stored in protected files on this device.",
            "Library selections and camera recordings enter your studio only when you save them. If you list a profile in the local directory, other accounts on this device can see its name, portrait and bio. Mutual followers can exchange messages on this device.",
            "You can opt in to age and gender filters independently of listing a profile. A listed room can show local visits, room messages and gifts. A daily check-in notification is optional and can be turned off in Settings.",
            "Apple handles sign-in and purchases. When an online lineup is configured, Lulu requests its catalog and media from the configured storage provider. Account deletion in Settings removes your local data and media."
        ]
        case .rules: return [
            "Ask before sharing someone’s image, recording or private information. Use recordings and photographs you have the rights to share.",
            "Harassment, threats, sexual exploitation and hateful content are prohibited. Use Report on a program or note to hide it and record the reason on this device.",
            "Block a person from their profile to remove their work and conversation from your studio. Manage blocked people in Settings."
        ]
        }
    }
    var remote: URL? {
        let config = StudioConfiguration.current
        switch self { case .privacy: return StudioConfiguration.https(config.privacyURL)
        case .terms: return StudioConfiguration.https(config.termsURL)
        case .rules: return nil }
    }
}

struct PolicyView: View {
    let leaf: PolicyLeaf
    @State private var loading = true
    @State private var failed = false
    @State private var retry = 0
    var body: some View {
        if let url = leaf.remote {
            VStack(alignment: .leading) {
                SheetClose(title: leaf.rawValue)
                if failed {
                    Text("This document could not be loaded.").hint()
                    ActionLink("Retry document") { failed = false; loading = true; retry += 1 }
                } else if loading { Text("Loading document…").hint() }
                PolicyBrowser(url: url, loading: $loading, failed: $failed).id(retry)
            }.background(Ink.ground)
        } else {
            Page(leaf.rawValue) {
                ForEach(leaf.paragraphs, id: \.self) { Text($0).lineSpacing(4) }
            }
        }
    }
}

private struct PolicyBrowser: UIViewRepresentable {
    let url: URL
    @Binding var loading: Bool
    @Binding var failed: Bool
    final class Coordinator: NSObject, WKNavigationDelegate {
        var view: PolicyBrowser
        init(_ view: PolicyBrowser) { self.view = view }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { view.loading = false }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failure(error) }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failure(error) }
        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            if navigationResponse.isForMainFrame, let response = navigationResponse.response as? HTTPURLResponse, response.statusCode >= 400 {
                view.failed = true; view.loading = false; decisionHandler(.cancel)
            } else { decisionHandler(.allow) }
        }
        private func failure(_ error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { view.failed = true; view.loading = false }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> WKWebView {
        let settings = WKWebViewConfiguration()
        settings.websiteDataStore = .nonPersistent()
        let browser = WKWebView(frame: .zero, configuration: settings)
        browser.navigationDelegate = context.coordinator
        browser.load(URLRequest(url: url))
        return browser
    }
    func updateUIView(_ uiView: WKWebView, context: Context) { context.coordinator.view = self }
    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) { uiView.navigationDelegate = nil; uiView.stopLoading() }
}

struct SheetClose: View {
    let title: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        HStack { Text(title).font(.headline); Spacer(); ActionLink("Close") { dismiss() } }.padding(.horizontal)
    }
}

struct AccessCover: View {
    @EnvironmentObject private var access: AccessDesk
    @State private var email = ""
    @State private var form: String?
    @State private var confirmation = ""
    @State private var revealed = false
    @State private var password = ""
    @State private var accepted = false
    @State private var policy: PolicyLeaf?
    @State private var authenticatingApple = false
    @FocusState private var focus: Input?
    private enum Input { case email, password }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .center, spacing: 13) {
                    Image("LaunchEmblem").resizable().frame(width: 52, height: 52).clipShape(RoundedRectangle(cornerRadius: 12)).accessibilityHidden(true)
                    Text("Lulu").font(Ink.title(52))
                }.padding(.top, 28)
                Text("Your listening room").font(.title2.weight(.medium)).padding(.bottom, 8)
                if let form {
                    FlowChoices {
                        ActionLink("Back to welcome") { self.form = nil; password = ""; confirmation = ""; revealed = false }
                        ActionLink(form == "Sign in" ? "Create account" : "Sign in") {
                            self.form = form == "Sign in" ? "Create account" : "Sign in"
                            password = ""; confirmation = ""; revealed = false
                        }
                    }
                    Text(form).font(.headline)
                    TextField("Email", text: $email).textContentType(.username).keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().entryStyle()
                        .focused($focus, equals: .email).submitLabel(.next).onSubmit { focus = .password }
                    Group {
                        if revealed { TextField("Password", text: $password).textInputAutocapitalization(.never).autocorrectionDisabled() }
                        else { SecureField("Password", text: $password) }
                    }.textContentType(form == "Sign in" ? .password : .newPassword).entryStyle().focused($focus, equals: .password)
                    if form == "Create account" {
                        SecureField("Confirm password", text: $confirmation).textContentType(.newPassword).entryStyle()
                        Text("Choose 8–128 characters for this device account.").hint()
                    }
                    FlowChoices {
                        ActionLink(revealed ? "Hide password" : "Show password") { revealed.toggle() }
                        if !email.isEmpty || !password.isEmpty { ActionLink("Clear fields") { email = ""; password = ""; confirmation = "" } }
                    }
                } else {
                    Button("Sign in with email") { form = "Sign in" }.buttonStyle(ConsoleButton())
                    ActionLink("Create an account") { form = "Create account" }
                }
                Button { accepted.toggle() } label: {
                    HStack(spacing: 9) {
                        Text(accepted ? "Agreed" : "Agree").font(.subheadline.bold()).padding(.horizontal, 9).padding(.vertical, 5)
                            .background(accepted ? Ink.apricot : Ink.panel, in: RoundedRectangle(cornerRadius: 5))
                            .foregroundStyle(accepted ? Ink.ground : Ink.paper)
                        Text("to the terms and privacy policy").font(.subheadline)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityValue(accepted ? "Selected" : "Not selected")
                HStack(spacing: 22) {
                    ActionLink("Terms of use") { policy = .terms }
                    ActionLink("Privacy") { policy = .privacy }
                }
                if let form {
                    Button { enter() } label: {
                        Text(access.working ? "Opening studio…" : form).frame(maxWidth: .infinity)
                    }.buttonStyle(ConsoleButton())
                }
                SignInWithAppleButton(.continue) { request in
                    authenticatingApple = true
                    request.requestedScopes = [.fullName, .email]
                } onCompletion: { result in
                    authenticatingApple = false
                    if accepted { access.apple(result) }
                }
                .signInWithAppleButtonStyle(.white).frame(height: 48)
                .disabled(!accepted || access.working)
                if authenticatingApple { Text("Waiting for Apple…").hint() }
            }.frame(maxWidth: 480).padding(.horizontal, 24).padding(.vertical, 20).frame(maxWidth: .infinity)
        }.disabled(access.working).scrollDismissesKeyboard(.interactively)
        .background(Ink.ground.ignoresSafeArea()).foregroundStyle(Ink.paper)
        .onAppear {
            if let suggested = access.entryEmail { email = suggested; form = "Sign in" }
        }
        .sheet(item: $policy) { PolicyView(leaf: $0) }
    }

    private func enter() {
        guard !access.working, !authenticatingApple else { return }
        guard accepted else { access.issue = "Read and agree to the terms and privacy policy to continue."; return }
        guard let form else { return }
        if form == "Create account", password != confirmation { access.issue = "The two passwords must match."; return }
        focus = nil
        Task { await access.enter(email: email, password: password, registering: form == "Create account") }
    }
}
