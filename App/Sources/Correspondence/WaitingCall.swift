import AVFoundation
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
                // AVFoundation delivers preview angle changes on the main queue.
                MainActor.assumeIsolated { self?.applyPreviewAngle() }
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

struct WaitingCall: View {
    let peer: String
    let kind: CallKind
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @State private var lens = FrontLens()
    @State private var position = CGPoint(x: 0.78, y: 0.27)
    @State private var started: Date?
    @State private var ended = false
    @State private var ready = false
    @State private var problem: String?
    @State private var attempt = 0
    @State private var mounted = true
    @State private var cameraOn = true
    @State private var front = true
    @State private var changing = false
    @State private var logged = false

    var body: some View {
        let host = library.host(peer, in: lineup.list)
        Page(kind == .video ? "Video waiting room" : "Voice waiting room", back: false) {
            if let host { HStack(spacing: 12) { HostPortrait(host: host); Text(host.name).font(.title2.weight(.medium)) } }
            if let problem {
                Text(problem).hint()
                FlowChoices {
                    ActionLink("Retry") { attempt += 1 }
                    ActionLink("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                }
            }
            else if ended { Text("Waiting time ended.").font(.headline) }
            else if let started {
                TimelineView(.periodic(from: .now, by: 1)) { tick in
                    Text("Waiting · \(max(0, 45 - Int(tick.date.timeIntervalSince(started)))) s").font(.headline.monospacedDigit())
                }
            } else { Text("Preparing \(kind == .video ? "camera and microphone" : "microphone")…").hint() }
            if kind == .video && ready && !ended && cameraOn {
                GeometryReader { geo in
                    let size = CGSize(width: min(112, geo.size.width * 0.46), height: min(148, geo.size.height * 0.8))
                    let desired = CGPoint(x: position.x * geo.size.width, y: position.y * geo.size.height)
                    let point = FoldGeometry.previewCenter(desired, in: geo.size, size: size, avoiding: FoldGeometry.obstacles(geo))
                    ZStack {
                        Ink.panel
                        CameraFeed(session: lens.session, front: front).frame(width: size.width, height: size.height)
                            .clipShape(RoundedRectangle(cornerRadius: 9)).position(point)
                            .gesture(DragGesture(coordinateSpace: .named("call-preview")).onChanged { value in
                                position = CGPoint(x: value.location.x / max(1, geo.size.width), y: value.location.y / max(1, geo.size.height))
                            })
                            .accessibilityLabel("Your camera preview").accessibilityAction(named: "Move preview") {
                                position = CGPoint(x: position.x > 0.5 ? 0.22 : 0.78, y: position.y > 0.5 ? 0.25 : 0.75)
                            }
                    }.coordinateSpace(name: "call-preview")
                }.aspectRatio(1.6, contentMode: .fit)
            }
            if kind == .video, ready, !ended {
                FlowChoices {
                    ActionLink(cameraOn ? "Turn camera off" : "Turn camera on") {
                        if cameraOn { lens.stop(); cameraOn = false }
                        else { changeCamera(toFront: front) }
                    }
                    ActionLink("Flip camera") { changeCamera(toFront: !front) }.disabled(!cameraOn)
                }.disabled(changing)
            }
            Text("This is a local waiting room. The other person is not being called.").hint()
            Button(ended || problem != nil ? "Close" : "Cancel call") { lens.stop(); dismiss() }.buttonStyle(ConsoleButton())
        }
        .task(id: attempt) { await prepare() }
        .onDisappear { mounted = false; lens.stop() }
        .onChange(of: library.mutual(peer)) { _, allowed in if !allowed { lens.stop(); dismiss() } }
        .onChange(of: phase) { _, next in if next == .background { mounted = false; lens.stop(); dismiss() } }
        .onReceive(NotificationCenter.default.publisher(for: .AVCaptureSessionWasInterrupted, object: lens.session)) { _ in
            ready = false; problem = "Camera interrupted. Retry when it is available."; lens.stop()
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVCaptureSessionRuntimeError, object: lens.session)) { _ in
            ready = false; problem = "Camera unavailable. You can retry."; lens.stop()
        }
    }

    private func changeCamera(toFront next: Bool) {
        guard !changing else { return }
        changing = true
        Task {
            defer { changing = false }
            do {
                try await lens.start(position: next ? .front : .back)
                guard mounted, !ended, ready else { lens.stop(); return }
                front = next; cameraOn = true
            } catch { if mounted { library.notice = error.localizedDescription } }
        }
    }

    @MainActor private func prepare() async {
        guard library.mutual(peer) else { dismiss(); return }
        problem = nil; ended = false; ready = false; started = nil; front = true; cameraOn = true
        let mic = await CaptureGate.request(.audio)
        guard mounted, !Task.isCancelled, library.mutual(peer) else { return }
        guard mic else { problem = "Microphone access is required. Allow it in Settings."; return }
        if kind == .video {
            let camera = await CaptureGate.request(.video)
            guard mounted, !Task.isCancelled, library.mutual(peer) else { return }
            guard camera else { problem = "Camera access is required. Allow it in Settings."; return }
            do { try await lens.start() } catch { problem = error.localizedDescription; return }
        }
        guard mounted, !Task.isCancelled, library.mutual(peer) else { lens.stop(); return }
        started = Date(); ready = true
        if !logged {
            logged = library.edit { book in
                if book.callAttempts == nil { book.callAttempts = [] }
                book.callAttempts?.append(LocalCallAttempt(peer: peer, kind: kind.rawValue))
            }
        }
        do { try await Task.sleep(for: .seconds(45)) } catch { return }
        guard mounted, !Task.isCancelled else { return }
        ended = true; ready = false; lens.stop()
    }
}
