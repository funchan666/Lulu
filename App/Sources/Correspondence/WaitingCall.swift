import AVFoundation
import Combine
import SwiftUI

private final class FrontLens: @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "studio.lulu.front-lens")

    func start(position: AVCaptureDevice.Position = .front) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async { [self] in
                do {
                    let oldInput = session.inputs.compactMap { $0 as? AVCaptureDeviceInput }.first
                    if oldInput?.device.position != position {
                        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
                        else { throw StudioIssue("The selected camera is unavailable.") }
                        let input = try AVCaptureDeviceInput(device: camera)
                        session.beginConfiguration()
                        if let oldInput { session.removeInput(oldInput) }
                        if session.canSetSessionPreset(.medium) { session.sessionPreset = .medium }
                        guard session.canAddInput(input) else {
                            if let oldInput, session.canAddInput(oldInput) { session.addInput(oldInput) }
                            session.commitConfiguration(); throw StudioIssue("The camera is in use.")
                        }
                        session.addInput(input)
                        session.commitConfiguration()
                    }
                    if !session.isRunning { session.startRunning() }
                    guard session.isRunning else { throw StudioIssue("The camera could not start.") }
                    continuation.resume()
                } catch { continuation.resume(throwing: error) }
            }
        }
    }
    func stop() { queue.async { [self] in if session.isRunning { session.stopRunning() } } }
}

private final class CameraPane: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var mirrorsFront = true
    var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var rotationObservation: NSKeyValueObservation?

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let connection = preview.connection,
              let input = connection.inputPorts.first?.input as? AVCaptureDeviceInput else { return }
        if rotation?.device !== input.device {
            rotationObservation?.invalidate()
            let coordinator = AVCaptureDevice.RotationCoordinator(device: input.device, previewLayer: preview)
            rotation = coordinator
            rotationObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in self?.applyPreviewAngle() }
            }
        }
        applyPreviewAngle()
        if connection.isVideoMirroringSupported { connection.automaticallyAdjustsVideoMirroring = false; connection.isVideoMirrored = mirrorsFront }
    }

    private func applyPreviewAngle() {
        guard let angle = rotation?.videoRotationAngleForHorizonLevelPreview,
              let connection = preview.connection, connection.isVideoRotationAngleSupported(angle),
              connection.videoRotationAngle != angle else { return }
        connection.videoRotationAngle = angle
    }

    func disconnect() {
        rotationObservation?.invalidate()
        rotationObservation = nil
        rotation = nil
        preview.session = nil
    }
}

private struct CameraFeed: UIViewRepresentable {
    let session: AVCaptureSession
    var front: Bool
    func makeUIView(context: Context) -> CameraPane {
        let view = CameraPane()
        view.mirrorsFront = front
        view.preview.videoGravity = .resizeAspectFill; view.preview.session = session
        return view
    }
    func updateUIView(_ uiView: CameraPane, context: Context) { uiView.mirrorsFront = front; uiView.setNeedsLayout() }
    static func dismantleUIView(_ uiView: CameraPane, coordinator: ()) { uiView.disconnect() }
}

/// Keeps the requesting account and recipient together for the lifetime of the presentation.
struct PrivateContactRequest: Identifiable {
    enum Kind { case message, video }
    let kind: Kind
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
        let activity = request.kind == .message ? "send private messages" : "open the video preview"
        if following { return "Once \(host.name) follows you back, you can \(activity)." }
        return "You can \(activity) once you both follow each other."
    }
    private var actionTitle: String {
        if connected { return request.kind == .message ? "Open chat" : "Open video preview" }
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
                if connected { nav.openContact(request.kind, with: host.id, in: library) }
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

struct VideoVisitButton: View {
    let peer: String
    var compact = false
    var profileStyle = false
    @EnvironmentObject private var nav: DeskNavigation
    @EnvironmentObject private var library: StudioLibrary

    var body: some View {
        Button {
            nav.openContact(.video, with: peer, in: library)
        } label: {
            if profileStyle {
                ProfileContactLabel(title: "Video", glyph: "feed")
            } else {
                HStack(spacing: 6) {
                    Glyph(name: "feed", size: compact ? 21 : 17)
                    if !compact { Text("Video").font(.subheadline.weight(.semibold)) }
                }.padding(.horizontal, compact ? 8 : 12).padding(.vertical, 8)
                    .background(Ink.selected, in: Capsule())
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }
        }.buttonStyle(PaperPress()).accessibilityLabel("Video call preview")
    }
}

struct VideoVisitPage: View {
    let visit: PrivateContactRequest
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scene
    @Environment(\.openURL) private var openURL
    @State private var lens = FrontLens()
    @State private var cameraOn = false
    @State private var front = true
    @State private var ready = false
    @State private var issue: String?
    @State private var denied = false
    @State private var generation = 0

    private var available: Bool {
        visit.owner == library.actorID && !library.hasBlock(visit.peer)
            && library.host(visit.peer, in: lineup.list) != nil
    }
    private var permitted: Bool { available && library.mutual(visit.peer) }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                GlyphButton(name: "back", label: "Close video preview") { finish() }
                Spacer()
                Text("Video preview").font(.headline)
                Spacer()
                Color.clear.frame(width: 44, height: 1).accessibilityHidden(true)
            }.pageMargins()
            ScrollView {
                if permitted, let host = library.host(visit.peer, in: lineup.list) {
                    VStack(spacing: 14) {
                        HostPortrait(host: host, size: 92).accessibilityHidden(true)
                        Text(host.name).font(.title.weight(.semibold)).multilineTextAlignment(.center)
                        Text("Check your camera privately. No invitation is sent.")
                            .hint().multilineTextAlignment(.center)
                        ZStack {
                            Ink.panel
                            if ready && cameraOn {
                                CameraFeed(session: lens.session, front: front)
                                    .accessibilityLabel("Your camera preview")
                            } else {
                                Text(issue ?? (cameraOn ? "Opening camera…" : "Camera off"))
                                    .font(.subheadline).multilineTextAlignment(.center).padding()
                            }
                        }.aspectRatio(1.35, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                        FlowChoices(spacing: 8) {
                            if denied {
                                ActionLink("Open Settings") {
                                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                                }
                            }
                            Button(cameraOn ? "Turn camera off" : "Turn camera on") {
                                if cameraOn { stopCamera() }
                                else { cameraOn = true; reloadCamera() }
                            }.buttonStyle(ConsoleButton(filled: !cameraOn))
                            if cameraOn {
                                ActionLink("Flip camera") { front.toggle(); reloadCamera() }.disabled(!ready)
                            }
                        }
                        ActionLink("Done") { finish() }
                    }.padding(.vertical, 18).frame(maxWidth: 480).pageMargins().frame(maxWidth: .infinity)
                }
            }
        }
        .foregroundStyle(Ink.text).background { TabBackdrop() }
        .task(id: generation) { await openCamera(generation) }
        .onChange(of: permitted, initial: true) { _, valid in if !valid { finish() } }
        .onChange(of: scene) { _, phase in
            if phase != .active { ready = false; lens.stop() }
            else if cameraOn && permitted { reloadCamera() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVCaptureSessionWasInterrupted, object: lens.session).receive(on: DispatchQueue.main)) { _ in
            if cameraOn { stopCamera(); issue = "Camera interrupted. Turn it on to try again." }
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVCaptureSessionRuntimeError, object: lens.session).receive(on: DispatchQueue.main)) { _ in
            if cameraOn { stopCamera(); issue = "Camera unavailable. Try again." }
        }
        .onDisappear { stopCamera() }
    }

    private func finish() { stopCamera(); dismiss() }
    private func stopCamera() {
        cameraOn = false; ready = false; generation += 1; lens.stop()
    }
    private func reloadCamera() {
        ready = false; denied = false; issue = nil; generation += 1
    }
    @MainActor private func openCamera(_ ticket: Int) async {
        guard cameraOn, permitted, scene == .active else { return }
        let granted = await CaptureGate.request(.video)
        guard !Task.isCancelled, ticket == generation, cameraOn, permitted, scene == .active else { return }
        guard granted else {
            stopCamera()
            denied = AVCaptureDevice.authorizationStatus(for: .video) == .denied
            issue = denied ? "Allow camera access in Settings to see your preview." : "Camera access is restricted."
            return
        }
        do {
            try await lens.start(position: front ? .front : .back)
            guard !Task.isCancelled, ticket == generation, cameraOn, permitted, scene == .active else { return }
            ready = true
        } catch {
            guard !Task.isCancelled, ticket == generation else { return }
            stopCamera(); issue = error.localizedDescription
        }
    }
}
