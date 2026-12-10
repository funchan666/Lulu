import AVFoundation
import Combine
import SwiftUI

@MainActor final class PlaybackDesk: ObservableObject {
    let player = AVPlayer()
    @Published private(set) var active: URL?
    @Published private(set) var playing = false
    @Published private(set) var fault: String?
    private var status: AnyCancellable?
    private var ending: AnyCancellable?
    private var stalledEnd: AnyCancellable?
    private var control: AnyCancellable?
    private var route: AnyCancellable?
    private var interruptions: AnyCancellable?

    init() {
        control = player.publisher(for: \.timeControlStatus).receive(on: DispatchQueue.main).sink { [weak self] in self?.playing = $0 == .playing }
        interruptions = NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification).receive(on: DispatchQueue.main).sink { [weak self] _ in self?.pause() }
        route = NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification).receive(on: DispatchQueue.main).sink { [weak self] note in
            if note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue { self?.pause() }
        }
    }

    func toggle(_ url: URL, loop: Bool = false) {
        if active == url, playing { pause(); return }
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

    func pause() { player.pause(); playing = false }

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
}

struct FilmScreen: UIViewRepresentable {
    let player: AVPlayer
    var fill = false
    func makeUIView(context: Context) -> UIView {
        let surface = FilmSurface()
        surface.film.videoGravity = fill ? .resizeAspectFill : .resizeAspect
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

@MainActor private enum StudioArtStore {
    static let images: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 32
        return cache
    }()
    static var pending: [String: Task<UIImage, Error>] = [:]

    static func image(at url: URL) async throws -> UIImage {
        let name = url.absoluteString
        if let image = images.object(forKey: name as NSString) { return image }
        if let task = pending[name] { return try await task.value }
        let task = Task {
            let data = try await StudioHTTP.bytes(at: url)
            guard let image = UIImage(data: data) else { throw StudioIssue("Artwork could not be opened.") }
            return image
        }
        pending[name] = task
        defer { pending.removeValue(forKey: name) }
        let image = try await task.value
        images.setObject(image, forKey: name as NSString)
        return image
    }
}

enum StudioArtCollection {
    case interface, welcome

    func url(for name: String) -> URL {
        let root = StudioConfiguration.artRoot
        switch self {
        case .interface:
            let ext = name.hasPrefix("Dial-") || name.hasPrefix("Dock") ? "webp" : "jpg"
            return root.appendingPathComponent(name).appendingPathExtension(ext)
        case .welcome:
            return root.deletingLastPathComponent().appendingPathComponent("welcome-art-v1")
                .appendingPathComponent(name).appendingPathExtension("webp")
        }
    }
}

struct StudioArt: View {
    let name: String
    var collection: StudioArtCollection = .interface
    var template = false
    var fit = false
    var fallback: String?
    @EnvironmentObject private var lineup: LineupDesk
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).renderingMode(template ? .template : .original)
                    .resizable().aspectRatio(contentMode: fit ? .fit : .fill)
            } else if let fallback {
                Text(fallback).font(.caption2.weight(.semibold)).minimumScaleFactor(0.55).lineLimit(1)
            } else { Color.clear }
        }
        .task(id: PictureRequest(url: collection.url(for: name), revision: lineup.revision)) {
            failed = false
            do {
                let next = try await StudioArtStore.image(at: collection.url(for: name))
                try Task.checkCancellation()
                image = next
            } catch { if !Task.isCancelled { failed = true } }
        }
        .preference(key: ArtworkReadFailure.self, value: failed)
    }
}

struct MediaArtwork: View {
    let url: URL?
    let plate: String
    var missing = false
    var fit = false
    var cropAlignment: Alignment = .center
    @EnvironmentObject private var lineup: LineupDesk
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        GeometryReader { bounds in
            ZStack {
                Ink.panel
                if let image {
                    Image(uiImage: image).resizable().aspectRatio(contentMode: fit ? .fit : .fill)
                        .frame(width: bounds.size.width, height: bounds.size.height, alignment: cropAlignment)
                } else if url == nil && !missing {
                    StudioArt(name: plate, fit: fit)
                } else if failed || missing {
                    Text("Image unavailable").font(.caption).foregroundStyle(Ink.subtle)
                } else { Text("Loading image…").font(.caption).foregroundStyle(Ink.subtle) }
            }
            .frame(width: bounds.size.width, height: bounds.size.height)
            .clipped()
        }
        .accessibilityHidden(true)
        .preference(key: ArtworkReadFailure.self, value: failed && url?.isFileURL == false)
        .task(id: PictureRequest(url: url, revision: url?.isFileURL == false ? lineup.revision : 0)) {
            image = nil; failed = false
            guard let url else { return }
            do {
                let data: Data
                if url.isFileURL { data = try Data(contentsOf: url, options: .mappedIfSafe) }
                else { data = try await StudioHTTP.bytes(at: url) }
                try Task.checkCancellation()
                guard let decoded = UIImage(data: data) else { throw StudioIssue("Unreadable image.") }
                image = decoded
            } catch { if !Task.isCancelled { failed = true } }
        }
    }
}
