import ImageIO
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
        let embeddedNavigation = WKUserScript(source: """
            const theme = document.documentElement.style;
            theme.colorScheme = 'dark';
            const colors = { '--paper': '#0C1120', '--ink': '#F9FBFF', '--sub': '#BDC7E4',
                '--rule': '#53638F', '--accent': '#DAF674', '--hero': '#1B2440',
                '--on-hero': '#F9FBFF', '--hero-copy': '#BDC7E4', '--hero-accent': '#DAF674' };
            for (const [role, value] of Object.entries(colors)) theme.setProperty(role, value);
            for (const link of document.querySelectorAll('a.brand[href="/"]')) {
                link.textContent = 'Home';
                link.setAttribute('aria-label', 'Home');
            }
            """, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        settings.userContentController.addUserScript(embeddedNavigation)
        let browser = WKWebView(frame: .zero, configuration: settings)
        browser.isOpaque = false
        browser.backgroundColor = UIColor(Ink.ground)
        browser.underPageBackgroundColor = UIColor(Ink.ground)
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
        HStack { Spacer(); ActionLink("Close") { dismiss() }.accessibilityHint("Close " + title) }.padding(.horizontal).padding(.top, 14)
    }
}

struct StudioLaunch: View {
    var body: some View {
        Ink.ground.ignoresSafeArea().accessibilityHidden(true)
    }
}

// Welcome artwork has its own public manifest, separate from the community feed.
private struct WelcomeStory: Decodable {
    let filename: String
    let headline: String
    let caption: String
}

private struct WelcomeMoment: Identifiable {
    var id: String { story.filename }
    let story: WelcomeStory
    let image: UIImage
}

private struct WelcomeReveal: ViewModifier {
    let visible: Bool
    let quiet: Bool
    let delay: Double

    func body(content: Content) -> some View {
        let revealed = visible || quiet
        content
            .offset(y: revealed ? 0 : 13)
            .opacity(revealed ? 1 : 0)
            .clipped()
            .animation(quiet ? nil : .easeOut(duration: 0.40).delay(delay), value: visible)
    }
}

private let welcomePhotoDuration: TimeInterval = 5

private struct WelcomePhoto: View {
    let image: UIImage
    let size: CGSize
    let running: Bool
    let reduceMotion: Bool
    @State private var started: Date?
    @State private var elapsed: TimeInterval = 0

    private func elapsedTime(at date: Date) -> TimeInterval {
        min(welcomePhotoDuration, elapsed + (started.map { max(0, date.timeIntervalSince($0)) } ?? 0))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !running)) { frame in
            let fraction = reduceMotion ? 0 : elapsedTime(at: frame.date) / welcomePhotoDuration
            Image(uiImage: image).resizable().scaledToFill()
                .frame(width: size.width, height: size.height)
                .scaleEffect(1 + 0.045 * fraction, anchor: UnitPoint(x: 0.5, y: 0.42))
                .clipped()
        }
        .onChange(of: running, initial: true) { _, moving in
            let now = Date.now
            elapsed = elapsedTime(at: now)
            started = moving ? now : nil
        }
    }
}

private struct WelcomeBackdrop: View {
    let moment: WelcomeMoment?
    let reduceMotion: Bool
    let advancing: Bool

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                LinearGradient(colors: [Color(red: 0.18, green: 0.25, blue: 0.39), Ink.ground],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                if let moment {
                    WelcomePhoto(image: moment.image, size: geometry.size, running: advancing, reduceMotion: reduceMotion)
                        .id(moment.id).transition(.opacity)
                }
                LinearGradient(stops: [
                    .init(color: .clear, location: 0.43),
                    .init(color: Ink.ground.opacity(0.20), location: 0.57),
                    .init(color: Ink.ground.opacity(0.86), location: 0.78),
                    .init(color: Ink.ground.opacity(0.98), location: 1)
                ], startPoint: .top, endPoint: .bottom)
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.55), value: moment?.id)
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct AccessCover: View {
    @EnvironmentObject private var access: AccessDesk
    @EnvironmentObject private var lineup: LineupDesk
    @State private var moments: [WelcomeMoment] = []
    @State private var email = ""
    @State private var registering = false
    @State private var confirmation = ""
    @State private var revealed = false
    @State private var password = ""
    @State private var accepted = false
    @State private var policy: PolicyLeaf?
    @FocusState private var focus: Input?
    private enum Input { case email, password, confirmation }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedID: String?
    @State private var showsForm = false
    @State private var entered = false
    @ScaledMetric(relativeTo: .largeTitle) private var headlineSize: CGFloat = 50
    @ScaledMetric(relativeTo: .title2) private var supportingSize: CGFloat = 29

    private var prefersQuiet: Bool { reduceMotion || voiceOver }

    private var current: WelcomeMoment? {
        moments.first { $0.id == selectedID } ?? moments.first
    }

    private var rotatingID: String? {
        guard moments.count > 1, !showsForm, !prefersQuiet,
              scenePhase == .active else { return nil }
        return current?.id
    }

    var body: some View {
        ZStack {
            WelcomeBackdrop(moment: current, reduceMotion: prefersQuiet, advancing: rotatingID != nil)
            GeometryReader { bounds in
                let area = formArea(in: bounds)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if showsForm {
                            form
                        } else {
                            invitation
                        }
                    }
                    .frame(maxWidth: 460)
                    .padding(.horizontal, area.width < 360 ? 16 : 24)
                    .padding(.top, 20)
                    .padding(.bottom, focus == nil ? 32 : 12)
                    .frame(maxWidth: .infinity, minHeight: area.height, alignment: .bottom)
                    .contentShape(Rectangle())
                    .simultaneousGesture(DragGesture(minimumDistance: 32).onEnded { value in
                        let delta = value.translation
                        guard !showsForm, abs(delta.width) > abs(delta.height) * 1.5 else { return }
                        step(delta.width < 0 ? 1 : -1)
                    })
                }
                .scrollDismissesKeyboard(.interactively)
                .scrollIndicators(.hidden)
                .scrollContentBackground(.hidden)
                .contentMargins(.all, 0, for: .scrollContent)
                .frame(width: area.width, height: area.height)
                .position(x: area.midX, y: area.midY)
            }
        }
        .foregroundStyle(Ink.text).tint(Ink.accent)
        .disabled(access.working)
        .onAppear {
            if email.isEmpty, let suggested = access.entryEmail { email = suggested }
            entered = true
        }
        .task(id: lineup.connected) { await loadMoments() }
        .task(id: rotatingID) {
            guard let id = rotatingID else { return }
            do { try await Task.sleep(for: .seconds(welcomePhotoDuration)) } catch { return }
            guard !Task.isCancelled, rotatingID == id else { return }
            step(1)
        }
        .studioSheet(item: $policy) { PolicyView(leaf: $0) }
    }

    private func step(_ delta: Int) {
        guard moments.count > 1 else { return }
        let index = moments.firstIndex { $0.id == current?.id } ?? 0
        selectedID = moments[(index + delta + moments.count) % moments.count].id
    }

    private var invitation: some View {
        VStack(alignment: .leading, spacing: 30) {
            VStack(alignment: .leading, spacing: 10) {
                Text(current?.story.headline ?? "Share your day.")
                .font(.system(size: headlineSize, weight: .bold, design: .rounded))
                .tracking(-0.9)
                .modifier(WelcomeReveal(visible: entered, quiet: prefersQuiet, delay: 0))

                Text(current?.story.caption ?? "One small moment makes a clip worth sharing.")
                    .font(.system(size: supportingSize, weight: .medium))
                    .modifier(WelcomeReveal(visible: entered, quiet: prefersQuiet, delay: 0.08))
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityActions {
                if moments.count > 1 {
                    Button("Previous illustration") { step(-1) }
                    Button("Next illustration") { step(1) }
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    loginButton
                    registrationButton.fixedSize(horizontal: true, vertical: false)
                }
                VStack(spacing: 8) {
                    loginButton
                    registrationButton
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(WelcomeReveal(visible: entered, quiet: prefersQuiet, delay: 0.16))
        }
    }

    private var loginButton: some View {
        primaryButton("Sign in with email", inset: 12) { openForm(register: false) }
    }

    private var registrationButton: some View {
        Button { openForm(register: true) } label: {
            Text("Create account").font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16).padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Ink.ground.opacity(0.58), in: Capsule())
                .overlay { Capsule().strokeBorder(Ink.text.opacity(0.50), lineWidth: 1) }
        }.buttonStyle(.plain)
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                entryAction("Back", label: "Back to welcome screen") {
                    focus = nil
                    password = ""
                    confirmation = ""
                    revealed = false
                    access.issue = nil
                    showsForm = false
                }
                Spacer()
                entryAction(registering ? "Sign in" : "Create account", label: registering ? "Switch to sign in" : "Switch to registration") {
                    openForm(register: !registering)
                }
            }
            fields
            if !registering {
                Text("Your first sign-in creates your account.")
                    .font(.footnote)
                    .foregroundStyle(Ink.text.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
            }
            consent
            primaryButton(access.working ? (registering ? "Creating account…" : "Signing in…") :
                            (registering ? "Create account" : "Sign in"), action: enter)
        }
        .padding(18)
        .background(Ink.ground.opacity(0.96), in: RoundedRectangle(cornerRadius: 24))
        .environment(\.colorScheme, .dark)
    }

    private func openForm(register: Bool) {
        registering = register
        password = ""
        confirmation = ""
        revealed = false
        focus = nil
        access.issue = nil
        showsForm = true
    }

    private func primaryButton(_ title: String, inset: CGFloat = 0, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.headline)
                .padding(.horizontal, inset)
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(Ink.ground).background(Ink.accent, in: Capsule())
        }.buttonStyle(.plain)
    }

    @MainActor private func loadMoments() async {
        let folder = "welcome-art-v1/"
        guard lineup.connected, let manifest = lineup.object(folder + "share-stories.json"),
              let data = try? await StudioHTTP.bytes(at: manifest),
              let entries = try? JSONDecoder().decode([WelcomeStory].self, from: data),
              !Task.isCancelled else { return }

        let stories = entries.filter {
            $0.filename.hasSuffix(".webp") && !$0.filename.contains("/") &&
            !$0.headline.trimmed.isEmpty && !$0.caption.trimmed.isEmpty
        }
        let cached = moments
        var loaded: [WelcomeMoment] = []
        for story in stories where !loaded.contains(where: { $0.id == story.filename }) {
            guard !Task.isCancelled else { return }
            if let previous = cached.first(where: { $0.id == story.filename }) {
                loaded.append(WelcomeMoment(story: story, image: previous.image))
            } else if let url = lineup.object(folder + story.filename),
                      let bytes = try? await StudioHTTP.bytes(at: url),
                      !Task.isCancelled, let image = Self.thumbnail(bytes, maxPixels: 1752) {
                loaded.append(WelcomeMoment(story: story, image: image))
            }
            if cached.isEmpty && !Task.isCancelled { moments = loaded }
        }
        guard !Task.isCancelled else { return }
        moments = loaded
    }

    private static func thumbnail(_ data: Data, maxPixels: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }

    private func formArea(in bounds: GeometryProxy) -> CGRect {
        let full = CGRect(origin: .zero, size: bounds.size)
        let obstacles = FoldGeometry.obstacles(bounds).filter { full.intersects($0) }
        guard !obstacles.isEmpty else { return full }
        let bands = [FoldGeometry.availableBand(bounds), FoldGeometry.availableBand(bounds, vertical: true)]
        return bands.filter { band in !obstacles.contains(where: { band.intersects($0) }) }
            .max { $0.width * $0.height < $1.width * $1.height } ?? full
    }

    private func field<Content: View>(_ label: String, input: Input, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(Ink.text.opacity(0.82))
            content()
        }
        .padding(.horizontal, 16).padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        .background(Ink.text.opacity(0.09), in: RoundedRectangle(cornerRadius: 15))
        .overlay {
            RoundedRectangle(cornerRadius: 15).strokeBorder(focus == input ? Ink.accent : Ink.text.opacity(0.22), lineWidth: focus == input ? 1.5 : 0.5)
                .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .onTapGesture { focus = input }
    }

    private func entryAction(_ title: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.subheadline.weight(.semibold))
                .foregroundStyle(Ink.accent).frame(minWidth: 44, minHeight: 44)
        }.buttonStyle(.plain).accessibilityLabel(label)
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 9) {
            field("Email address", input: .email) {
                HStack(spacing: 8) {
                    TextField("you@example.com", text: $email)
                        .keyboardType(.emailAddress).textContentType(.username)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityLabel("Email address").focused($focus, equals: .email)
                        .submitLabel(.next).onSubmit { focus = .password }
                    if !email.isEmpty || !password.isEmpty || !confirmation.isEmpty {
                        entryAction("Clear", label: "Clear all fields") {
                            email = ""; password = ""; confirmation = ""; focus = .email
                        }
                    }
                }
            }
            field("Password", input: .password) {
                HStack(spacing: 8) {
                    Group {
                        if revealed { TextField("Your password", text: $password) }
                        else { SecureField("Your password", text: $password) }
                    }
                    .accessibilityLabel("Password")
                    .textContentType(registering ? .newPassword : .password)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .focused($focus, equals: .password)
                    .submitLabel(registering ? .next : .done)
                    .onSubmit { if registering { focus = .confirmation } else { enter() } }
                    entryAction(revealed ? "Hide" : "Show", label: revealed ? "Hide password" : "Show password") {
                        revealed.toggle()
                    }
                }
            }
            if registering {
                field("Confirm password", input: .confirmation) {
                    SecureField("Repeat your password", text: $confirmation)
                        .textContentType(.newPassword).focused($focus, equals: .confirmation)
                        .submitLabel(.done).onSubmit(enter)
                }
                Text("Use 8–128 characters.").font(.footnote).foregroundStyle(Ink.text.opacity(0.82)).padding(.horizontal, 4)
            }
        }
    }

    private var consent: some View {
        HStack(spacing: 14) {
            Text("I agree to the [Terms of use](lulu-policy://terms) and [Privacy policy](lulu-policy://privacy).")
                .font(.subheadline).foregroundStyle(Ink.text.opacity(0.82))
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
                .labelsHidden().toggleStyle(.switch).tint(Ink.accent).frame(minHeight: 44)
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
