import AVFoundation
import Combine
import SwiftUI

@MainActor final class PlaybackDesk: ObservableObject {
    let player = AVPlayer()
    @Published private(set) var active: URL?
    @Published private(set) var transport = AVPlayer.TimeControlStatus.paused
    var canPause: Bool { transport != .paused }
    var buffering: Bool { transport == .waitingToPlayAtSpecifiedRate }
    @Published private(set) var fault: String?
    private var status: AnyCancellable?
    private var ending: AnyCancellable?
    private var stalledEnd: AnyCancellable?
    private var control: AnyCancellable?
    private var route: AnyCancellable?
    private var interruptions: AnyCancellable?

    init() {
        control = player.publisher(for: \.timeControlStatus).receive(on: DispatchQueue.main).sink { [weak self] in self?.transport = $0 }
        interruptions = NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification).receive(on: DispatchQueue.main).sink { [weak self] _ in self?.pause() }
        route = NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification).receive(on: DispatchQueue.main).sink { [weak self] note in
            if note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue { self?.pause() }
        }
    }

    func toggle(_ url: URL, loop: Bool = false) {
        if active == url, player.timeControlStatus != .paused { pause(); return }
        if active != url || fault != nil {
            stop()
            active = url
            let item = AVPlayerItem(url: url)
            status = item.publisher(for: \.status).receive(on: DispatchQueue.main).sink { [weak self, weak item] phase in
                guard let self, let item, self.player.currentItem === item, phase == .failed else { return }
                self.stop()
                self.fault = "Playback stopped. Check the file or connection and retry."
            }
            ending = NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime, object: item).receive(on: DispatchQueue.main).sink { [weak self] _ in
                guard let self, self.active == url else { return }
                self.player.seek(to: .zero)
                if loop { self.player.play() }
            }
            stalledEnd = NotificationCenter.default.publisher(for: .AVPlayerItemFailedToPlayToEndTime, object: item).receive(on: DispatchQueue.main).sink { [weak self, weak item] _ in
                guard let self, let item, self.player.currentItem === item else { return }
                self.stop()
                self.fault = "The recording stopped early. Check your connection and play it again."
            }
            player.replaceCurrentItem(with: item)
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            player.play()
        } catch { stop(); fault = "Audio output is unavailable. Try again." }
    }

    func seek(seconds: Double) {
        guard let end = player.currentItem?.duration.seconds, end.isFinite, end > 0, seconds.isFinite else { return }
        player.seek(to: CMTime(seconds: min(max(seconds, 0), end), preferredTimescale: 600))
    }

    func pause() { player.pause(); transport = .paused }

    func stop() {
        status = nil
        ending = nil
        stalledEnd = nil
        pause()
        player.replaceCurrentItem(with: nil)
        if active != nil { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        active = nil
        player.isMuted = false
        player.volume = 1
        fault = nil
    }
}

private final class FilmSurface: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var film: AVPlayerLayer { layer as! AVPlayerLayer }
    var readiness: NSKeyValueObservation?
}

struct FilmScreen: UIViewRepresentable {
    let player: AVPlayer
    var fill = false
    var revealFirstFrame = false
    func makeUIView(context: Context) -> UIView {
        let surface = FilmSurface()
        surface.isUserInteractionEnabled = false
        surface.film.videoGravity = fill ? .resizeAspectFill : .resizeAspect
        if revealFirstFrame {
            surface.alpha = 0
            surface.readiness = surface.film.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak surface] _, _ in
                Task { @MainActor in
                    guard let surface else { return }
                    surface.alpha = surface.film.isReadyForDisplay ? 1 : 0
                }
            }
        }
        surface.film.player = player
        return surface
    }
    func updateUIView(_ uiView: UIView, context: Context) {
        guard let surface = uiView as? FilmSurface else { return }
        surface.film.player = player
        surface.film.videoGravity = fill ? .resizeAspectFill : .resizeAspect
    }
    static func dismantleUIView(_ uiView: UIView, coordinator: ()) { (uiView as? FilmSurface)?.film.player = nil }
}

struct ArtworkReadFailure: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

private struct PictureRequest: Equatable {
    let url: URL?
    let revision: Int
}

/// Keep the upper third of portrait frames visible as the feed changes from a still to playback.
private func feedVerticalOverflow(source: CGSize, viewport: CGSize) -> CGFloat {
    guard source.width > 0, source.height > 0, viewport.width > 0 else { return 0 }
    return max(0, source.height * viewport.width / source.width - viewport.height)
}

struct FeedFilm: View {
    let player: AVPlayer
    @State private var pictureSize = CGSize.zero

    var body: some View {
        GeometryReader { proxy in
            let excess = feedVerticalOverflow(source: pictureSize, viewport: proxy.size)
            FilmScreen(player: player, fill: true, revealFirstFrame: true)
                .frame(width: proxy.size.width, height: proxy.size.height + excess)
                .offset(y: -excess * 0.25)
        }.clipped().allowsHitTesting(false)
        .onReceive(player.publisher(for: \.currentItem).map { item -> AnyPublisher<CGSize, Never> in
            guard let item else { return Just(.zero).eraseToAnyPublisher() }
            return item.publisher(for: \.presentationSize).eraseToAnyPublisher()
        }.switchToLatest().receive(on: RunLoop.main)) { size in
            if pictureSize != size { pictureSize = size }
        }
    }
}

enum StudioArtCollection {
    case interface, welcome, controls

    func assetName(for name: String) -> String {
        switch self {
        case .interface: return name
        case .welcome: return "Welcome-" + name
        case .controls: return "Cut-" + name
        }
    }
}

struct StudioArt: View {
    let name: String
    var collection: StudioArtCollection = .interface
    var template = false
    var fit = false

    var body: some View {
        Image(collection.assetName(for: name), bundle: .main)
            .renderingMode(template ? .template : .original)
            .resizable()
            .aspectRatio(contentMode: fit ? .fit : .fill)
    }
}

struct MediaArtwork: View {
    let url: URL?
    let plate: String
    var missing = false
    var fit = false
    var cropAlignment: Alignment = .center
    var extendBackdrop = false
    var feedCover = false
    var onImageSize: ((CGSize) -> Void)? = nil
    @EnvironmentObject private var lineup: LineupDesk
    @State private var image: UIImage?
    @State private var displayedURL: URL?
    @State private var failed = false

    var body: some View {
        GeometryReader { bounds in
            ZStack {
                Ink.panel
                if displayedURL == url, let image {
                    if extendBackdrop {
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(width: bounds.size.width, height: bounds.size.height).clipped()
                            .blur(radius: 16).opacity(0.55)
                    }
                    Image(uiImage: image).resizable().aspectRatio(contentMode: fit ? .fit : .fill)
                        .offset(y: feedCover ? feedVerticalOverflow(source: image.size, viewport: bounds.size) * 0.25 : 0)
                        .frame(width: bounds.size.width, height: bounds.size.height, alignment: cropAlignment)
                } else if fit && (failed || (missing && url == nil)) {
                    Text("Image unavailable").font(.caption).foregroundStyle(Ink.subtle)
                } else if url == nil || failed || plate == "PortraitPlate" {
                    StudioArt(name: plate, fit: fit)
                }
            }
            .frame(width: bounds.size.width, height: bounds.size.height)
            .clipped()
        }
        .accessibilityHidden(true)
        .preference(key: ArtworkReadFailure.self, value: failed && url?.isFileURL == false)
        .task(id: PictureRequest(url: url, revision: url?.isFileURL == false ? lineup.revision : 0)) {
            if displayedURL == url, image != nil { return }
            image = nil
            displayedURL = nil
            failed = false
            guard let url else { return }
            do {
                let data: Data
                if url.isFileURL { data = try Data(contentsOf: url, options: .mappedIfSafe) }
                else { data = try await StudioHTTP.bytes(at: url) }
                try Task.checkCancellation()
                guard let decoded = UIImage(data: data) else { throw StudioIssue("Unreadable image.") }
                displayedURL = url
                image = decoded
                onImageSize?(decoded.size)
            } catch { if !Task.isCancelled { failed = true } }
        }
    }
}
