import AVFoundation
import SwiftUI

enum InputCheckMode {
    case cameraPreview, roomMic

    var title: String { self == .cameraPreview ? "Video call setup" : "Room microphone" }
    var inputs: [AVMediaType] { self == .cameraPreview ? [.video, .audio] : [.audio] }
}

private actor InputMonitor {
    let session = AVCaptureSession()
    private let meter = AVCaptureAudioDataOutput()

    private var audioInput: AVCaptureDeviceInput?
    private var hasCamera = false
    private var muted = false
    private var finished = false

    func start(camera: AVCaptureDevice?) throws {
        guard !finished else { throw CancellationError() }
        session.beginConfiguration()
        do {
            guard let microphone = AVCaptureDevice.default(for: .audio) else {
                throw StudioIssue("A microphone is unavailable.")
            }
            audioInput = try attach(microphone)
            if let camera { _ = try attach(camera); hasCamera = true }
            guard session.canAddOutput(meter) else { throw StudioIssue("The microphone is unavailable.") }
            session.addOutput(meter)
            session.commitConfiguration()
        } catch {
            session.commitConfiguration()
            throw error
        }
        try Task.checkCancellation()
        session.startRunning()
        guard session.isRunning else { throw StudioIssue("Capture could not start. Close the preview and try again.") }
    }

    private func attach(_ device: AVCaptureDevice) throws -> AVCaptureDeviceInput {
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { throw StudioIssue("The input is in use or unavailable.") }
        session.addInput(input)
        return input
    }

    func setMuted(_ value: Bool) throws {
        guard !finished, let audioInput else { throw CancellationError() }
        guard value != muted else { return }
        if hasCamera {
            session.beginConfiguration()
            defer { session.commitConfiguration() }
            if value { session.removeInput(audioInput) }
            else {
                guard session.canAddInput(audioInput) else { throw StudioIssue("The microphone is unavailable.") }
                session.addInput(audioInput)
            }
        } else if value {
            session.stopRunning()
        } else {
            session.startRunning()
            guard session.isRunning else { throw StudioIssue("The microphone could not resume.") }
        }
        muted = value
    }

    func level() throws -> Double {
        if muted { return 0 }
        guard session.isRunning, !session.isInterrupted else {
            throw StudioIssue("The input was interrupted. Open the check again when you’re ready.")
        }
        let channels = meter.connection(with: .audio)?.audioChannels ?? []
        let decibels = channels.map(\.averagePowerLevel).max() ?? -60
        return min(1, max(0, (Double(decibels) + 60) / 60))
    }

    func stop() {
        finished = true
        if session.isRunning { session.stopRunning() }
    }
}

private final class PreviewSurface: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    var rotation: AVCaptureDevice.RotationCoordinator?
    var observation: NSKeyValueObservation?
}

private struct SelfPreview: UIViewRepresentable {
    let session: AVCaptureSession
    let camera: AVCaptureDevice

    func makeUIView(context: Context) -> PreviewSurface {
        let view = PreviewSurface()
        view.preview.videoGravity = .resizeAspect
        view.preview.session = session
        let rotation = AVCaptureDevice.RotationCoordinator(device: camera, previewLayer: view.preview)
        view.rotation = rotation
        view.observation = rotation.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { [weak view] coordinator, _ in
            let angle = coordinator.videoRotationAngleForHorizonLevelPreview
            Task { @MainActor in
                guard let connection = view?.preview.connection, connection.isVideoRotationAngleSupported(angle) else { return }
                connection.videoRotationAngle = angle
            }
        }
        return view
    }

    func updateUIView(_ view: PreviewSurface, context: Context) {}

    static func dismantleUIView(_ view: PreviewSurface, coordinator: ()) {
        view.observation = nil
        view.rotation = nil
        view.preview.session = nil
    }
}

struct LocalInputCheck: View {
    let mode: InputCheckMode
    var peer: HostCard? = nil
    var seatNumber: Int? = nil
    var onReady: () -> Void = {}
    var onStop: () -> Void = {}
    var onLeave: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var playback: PlaybackDesk
    @State private var monitor = InputMonitor()
    @State private var camera: AVCaptureDevice?
    @State private var runningSession: AVCaptureSession?
    @State private var level: Double = 0
    @State private var issue: String?
    @State private var settingsAvailable = false
    @State private var ended = false
    @State private var muted = false
    @State private var changingMic = false

    var body: some View {
        Group {
            if mode == .roomMic {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(seatNumber.map { "Seat " + String($0) } ?? "Microphone").font(.headline)
                        Spacer()
                        ActionLink("Leave seat") { leave() }
                    }
                    inputStatus
                }.padding(.horizontal, 12).padding(.vertical, 6).paperCard(radius: 14)
            } else {
                VStack(spacing: 0) {
                    SheetClose(title: mode.title)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            Text(mode.title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                            if let peer {
                                HStack(spacing: 10) {
                                    HostPortrait(host: peer, size: 44)
                                    VStack(alignment: .leading) {
                                        Text(peer.name).font(.headline)
                                        Text("Not connected").hint()
                                    }
                                }
                            }
                            Text("Only you can see your preview.").hint()
                            inputStatus
                        }.frame(maxWidth: 520, alignment: .leading).pageMargins().padding(.vertical, 10)
                    }
                }
            }
        }
        .task { await check() }
        .onChange(of: phase) { _, phase in if phase == .background { leave() } }
        .onDisappear { end() }
    }

    @ViewBuilder private var inputStatus: some View {
        if let issue {
            Text(issue).font(.subheadline)
            if settingsAvailable {
                ActionLink("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
        } else if let runningSession {
            if let camera {
                SelfPreview(session: runningSession, camera: camera)
                    .aspectRatio(3.0 / 4.0, contentMode: .fit)
                    .frame(maxHeight: 360).frame(maxWidth: .infinity)
                    .background(Color.black).clipShape(RoundedRectangle(cornerRadius: 16))
                    .accessibilityLabel("Your camera preview")
            }
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(muted ? "Mic muted" : "Microphone level").font(.subheadline.bold())
                    ProgressView(value: muted ? 0 : level).tint(Ink.lilac)
                        .accessibilityLabel("Microphone level")
                }
                ActionLink(muted ? "Unmute" : "Mute") { toggleMic() }
                    .disabled(changingMic)
            }
            if mode == .roomMic { Text("Your mic is private. Others in the room can’t hear you.").font(.caption) }
        } else { Text("Preparing input…").hint() }
    }

    private func leave() {
        end()
        if let onLeave { onLeave() } else { dismiss() }
    }

    private func toggleMic() {
        guard !changingMic, !ended else { return }
        changingMic = true
        let next = !muted
        Task { @MainActor in
            defer { changingMic = false }
            do {
                try await monitor.setMuted(next)
                if !ended { muted = next }
            } catch {
                if !ended { issue = error.localizedDescription; end() }
            }
        }
    }

    @MainActor private func check() async {
        let front = mode == .cameraPreview ? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) : nil
        if mode == .cameraPreview && front == nil { issue = "The front camera is unavailable."; return }
        guard AVCaptureDevice.default(for: .audio) != nil else { issue = "A microphone is unavailable."; return }

        let permission = await CapturePermission.check(mode.inputs)
        guard !Task.isCancelled, !ended else { return }
        switch permission {
        case .declined, .cancelled: leave(); return
        case .previouslyDenied(let input):
            issue = input == .video ? "Camera access is off." : "Microphone access is off."
            settingsAvailable = true
            return
        case .restricted(let input):
            issue = input == .video ? "Camera access is restricted." : "Microphone access is restricted."
            return
        case .ready: break
        }

        playback.stop()
        do {
            try await monitor.start(camera: front)
            if !Task.isCancelled && !ended {
                camera = front
                runningSession = await monitor.session
                onReady()
            }
            while !Task.isCancelled && !ended {
                level = try await monitor.level()
                try await Task.sleep(for: .milliseconds(120))
            }
        } catch {
            if !Task.isCancelled && !ended { issue = error.localizedDescription; onStop() }
        }
        await monitor.stop()
        runningSession = nil
    }

    private func end() {
        guard !ended else { return }
        ended = true
        onStop()
        runningSession = nil
        Task { await monitor.stop() }
    }
}
