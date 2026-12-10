import SwiftUI
import WebKit

enum PolicyLeaf: String, Identifiable {
    case terms = "Terms of use", privacy = "Privacy policy", rules = "Community rules", website = "Official website"
    var id: String { rawValue }
    var remote: URL? {
        let config = StudioConfiguration.current
        switch self {
        case .terms: return StudioConfiguration.https(config.termsURL)
        case .privacy: return StudioConfiguration.https(config.privacyURL)
        case .rules: return StudioConfiguration.https(config.websiteURL)?.appendingPathComponent("community", isDirectory: true)
        case .website: return StudioConfiguration.https(config.websiteURL)
        }
    }
}

struct PolicyView: View {
    let leaf: PolicyLeaf
    @State private var loading = true
    @State private var failed = false
    @State private var retry = 0
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetClose(title: leaf.rawValue)
            if let url = leaf.remote {
                if failed {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("This page could not be loaded. Check your connection and try again.").hint()
                        ActionLink("Retry") { failed = false; loading = true; retry += 1 }
                    }.padding()
                } else if loading {
                    Text("Loading page…").hint().padding(.horizontal)
                }
                PolicyBrowser(url: url, loading: $loading, failed: $failed, openMail: { openURL($0) })
                    .id(retry).opacity(failed ? 0 : 1).accessibilityHidden(failed)
            } else {
                Text("This page address is unavailable.").hint().padding()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Ink.ground)
        .toolbar(.hidden, for: .navigationBar)
    }
}

private struct PolicyBrowser: UIViewRepresentable {
    let url: URL
    @Binding var loading: Bool
    @Binding var failed: Bool
    let openMail: (URL) -> Void
    final class Coordinator: NSObject, WKNavigationDelegate {
        var view: PolicyBrowser
        init(_ view: PolicyBrowser) { self.view = view }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { view.loading = false }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failure(error) }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failure(error) }
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            let target = navigationAction.request.url
            if target?.scheme == "https", target?.host == view.url.host {
                decisionHandler(.allow)
            } else {
                decisionHandler(.cancel)
                if let target, target.scheme == "mailto", navigationAction.navigationType == .linkActivated {
                    view.openMail(target)
                }
            }
        }
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            view.failed = true
            view.loading = false
        }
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
        browser.allowsBackForwardNavigationGestures = true
        browser.scrollView.contentInsetAdjustmentBehavior = .never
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

struct AccessArtwork: View {
    let height: CGFloat

    static func height(in available: CGFloat) -> CGFloat { min(280, max(0, available * 0.36)) }

    var body: some View {
        Color("BoothInk")
            .frame(height: height)
            .overlay {
                Image("Sleeve-vinyl").resizable().scaledToFill().opacity(0.62)
            }
            .clipped()
            .overlay(alignment: .bottomLeading) {
                Text(verbatim: "Lulu")
                    .font(.custom("Georgia-BoldItalic", fixedSize: min(72, height * 0.56)))
                    .foregroundStyle(Ink.paper)
                    .padding(.leading, 24).padding(.bottom, 12)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Lulu")
    }
}

struct StudioLaunch: View {
    var body: some View {
        GeometryReader { bounds in
            AccessArtwork(height: AccessArtwork.height(in: bounds.size.height))
                .frame(maxWidth: 520).frame(maxWidth: .infinity)
        }
        .background(Ink.ground.ignoresSafeArea())
        .accessibilityLabel("Opening Lulu")
    }
}

struct AccessCover: View {
    @EnvironmentObject private var access: AccessDesk
    @State private var email = ""
    @State private var registering = false
    @State private var confirmation = ""
    @State private var revealed = false
    @State private var password = ""
    @State private var accepted = false
    @State private var policy: PolicyLeaf?
    @FocusState private var focus: Input?
    private enum Input { case email, password, confirmation }

    var body: some View {
        GeometryReader { bounds in
            let area = formArea(in: bounds)
            let artHeight = AccessArtwork.height(in: area.height)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    AccessArtwork(height: artHeight)
                    VStack(alignment: .leading, spacing: 20) {
                        formHeading
                        fields
                        VStack(spacing: 10) {
                            consent
                            Button(action: enter) {
                                Text(access.working ? "Opening studio…" : (registering ? "Create account" : "Sign in"))
                                    .frame(maxWidth: .infinity, minHeight: 52)
                            }
                            .buttonStyle(ConsoleButton())
                        }
                        .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                    .padding(.horizontal, 24).padding(.top, 26).padding(.bottom, 24)
                    .frame(minHeight: max(0, area.height - artHeight))
                }
                .frame(maxWidth: 520).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .frame(width: area.width, height: area.height)
            .position(x: area.midX, y: area.midY)
        }
        .disabled(access.working)
        .background(Ink.ground.ignoresSafeArea()).foregroundStyle(Ink.paper)
        .onAppear {
            if email.isEmpty, let suggested = access.entryEmail { email = suggested }
        }
        .sheet(item: $policy) { PolicyView(leaf: $0) }
    }

    private func formArea(in bounds: GeometryProxy) -> CGRect {
        let full = CGRect(origin: .zero, size: bounds.size)
        let obstacles = FoldGeometry.obstacles(bounds).filter { full.intersects($0) }
        guard !obstacles.isEmpty else { return full }
        let bands = [FoldGeometry.availableBand(bounds), FoldGeometry.availableBand(bounds, vertical: true)]
        return bands.filter { band in !obstacles.contains(where: { band.intersects($0) }) }
            .max { $0.width * $0.height < $1.width * $1.height } ?? full
    }

    private var formHeading: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                heading.fixedSize()
                Spacer(minLength: 4)
                modeButton.fixedSize()
            }
            VStack(alignment: .leading, spacing: 0) { heading; modeButton }
        }
    }

    private var heading: some View {
        Text(registering ? "Create account" : "Sign in")
            .font(.largeTitle.weight(.medium)).accessibilityAddTraits(.isHeader)
    }

    private var modeButton: some View {
        ActionLink(registering ? "Sign in instead" : "Create account") {
            registering.toggle()
            password = ""
            confirmation = ""
            revealed = false
            access.issue = nil
            focus = nil
        }
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Email address").font(.subheadline.weight(.medium))
                HStack {
                    TextField("you@example.com", text: $email)
                        .keyboardType(.emailAddress).textContentType(.username)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityLabel("Email address").focused($focus, equals: .email)
                        .submitLabel(.next).onSubmit { focus = .password }
                    if !email.isEmpty || !password.isEmpty || !confirmation.isEmpty {
                        ActionLink("Clear") {
                            email = ""; password = ""; confirmation = ""; focus = .email
                        }.accessibilityLabel("Clear all fields")
                    }
                }.frame(minHeight: 44)
                Divider().overlay(focus == .email ? Ink.apricot : Ink.rule)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Password").font(.subheadline.weight(.medium))
                HStack {
                    Group {
                        if revealed { TextField("Password", text: $password) }
                        else { SecureField("Password", text: $password) }
                    }
                    .textContentType(registering ? .newPassword : .password)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .focused($focus, equals: .password)
                    .submitLabel(registering ? .next : .done)
                    .onSubmit { if registering { focus = .confirmation } else { enter() } }
                    ActionLink(revealed ? "Hide" : "Show") { revealed.toggle() }
                        .accessibilityLabel(revealed ? "Hide password" : "Show password")
                }.frame(minHeight: 44)
                Divider().overlay(focus == .password ? Ink.apricot : Ink.rule)
            }

            if registering {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Confirm password").font(.subheadline.weight(.medium))
                    SecureField("Repeat your password", text: $confirmation)
                        .textContentType(.newPassword).focused($focus, equals: .confirmation)
                        .frame(minHeight: 44).submitLabel(.done).onSubmit(enter)
                    Divider().overlay(focus == .confirmation ? Ink.apricot : Ink.rule)
                    Text("Use 8–128 characters.").hint()
                }
            }
        }
    }

    private var consent: some View {
        HStack(spacing: 14) {
            Text("I agree to the [Terms of use](lulu-policy://terms) and [Privacy policy](lulu-policy://privacy).")
                .font(.subheadline).foregroundStyle(Ink.subtle)
                .fixedSize(horizontal: false, vertical: true)
                .environment(\.openURL, OpenURLAction { url in
                    guard url.scheme == "lulu-policy" else { return .discarded }
                    switch url.host {
                    case "terms": policy = .terms
                    case "privacy": policy = .privacy
                    default: return .discarded
                    }
                    return .handled
                })
            Spacer(minLength: 0)
            Toggle("Agree to the terms and privacy policy", isOn: $accepted)
                .labelsHidden().toggleStyle(.switch).tint(Ink.apricot).frame(minHeight: 44)
        }
    }

    private func enter() {
        guard !access.working else { return }
        guard accepted else { access.issue = "Agree to the terms and privacy policy to continue."; return }
        if registering, password != confirmation { access.issue = "The two passwords must match."; return }
        focus = nil
        Task { await access.enter(email: email, password: password, registering: registering) }
    }
}
