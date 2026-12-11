import AVFoundation
import SwiftUI

struct ScreeningRoom: View {
    let program: Program
    let openHost: (String) -> Void
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var playback: PlaybackDesk
    @Environment(\.dismiss) private var dismiss
    @State private var fill = false
    @State private var discussion = false
    @State private var authorAfterDiscussion: String?
    @State private var report: ReportTarget?
    @State private var block = false
    @State private var muted = false

    @State private var more = false
    @State private var nextAction: PlayerAction?
    @Environment(\.scenePhase) private var phase
    private enum PlayerAction { case host(String), discussion, report, block }

    private var movie: URL? {
        library.visibleBooths().first { $0.id == program.id }?.performance.flatMap { MediaCabinet.url($0) }
            ?? lineup.recordingURL(program.video)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            GeometryReader { bounds in
                ZStack {
                    ProgramArtwork(program: program, fit: !fill)
                    if let movie, playback.active == movie {
                        FilmScreen(player: playback.player, fill: fill, revealFirstFrame: true)
                    }
                }
                .frame(width: bounds.size.width, height: bounds.size.height).clipped()
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                GlyphButton(name: "back", label: "Exit full screen") { dismiss() }
                Spacer()
                ActionLink("Options") { more = true }
            }.pageMargins().background(Color.black)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(program.title).font(.headline).lineLimit(2)
                if let movie {
                    if playback.active == movie { FilmTimeline() }
                    FlowChoices(spacing: 10) {
                        ActionLink(playback.active == movie && playback.canPause ? "Pause" : "Play") { toggle(movie) }
                        ActionLink(muted ? "Unmute" : "Mute") {
                            muted.toggle()
                            if playback.active == movie { playback.player.isMuted = muted }
                        }
                        ActionLink(fill ? "Fit video" : "Fill screen") { fill.toggle() }
                    }
                    if let fault = playback.fault { Text(fault).hint() }
                } else { Text("Recording unavailable").hint() }
            }.frame(maxWidth: .infinity, alignment: .leading).pageMargins()
                .padding(.top, 6).foregroundStyle(Ink.text).background(Color.black)
        }
        .onAppear { if let movie, playback.active == movie { muted = playback.player.isMuted } }
        .onChange(of: phase) { _, value in if value != .active { playback.pause() } }
        .studioSheet(isPresented: $more, onDismiss: {
            let action = nextAction
            nextAction = nil
            switch action {
            case .host(let id): openHost(id)
            case .discussion: discussion = true
            case .report: report = .program(program.id)
            case .block: block = true
            case nil: break
            }
        }) {
            Page("Video options") {
                if let host = library.host(program.hostID, in: lineup.list) {
                    RowAction(title: host.name, detail: "View profile") { choose(.host(host.id)) }
                }
                RowAction(title: "Comments", detail: library.commentCount(program.id).formatted()) { choose(.discussion) }
                ActionLink(library.isLiked(program.id) ? "Unlike video" : "Like video") {
                    library.toggleLike(program.id)
                }
                if let movie {
                    ShareLink(item: movie) { Text("Share clip").frame(minHeight: 44) }.buttonStyle(PaperPress())
                } else {
                    ShareLink(item: program.title + "\n" + program.caption) { Text("Share description").frame(minHeight: 44) }.buttonStyle(PaperPress())
                }
                if program.hostID != library.actorID {
                    ActionLink("Report video") { choose(.report) }
                    ActionLink("Block author") { choose(.block) }
                }
            }.presentationDetents([.medium, .large])
        }
        .onChange(of: library.programs(in: lineup.list).contains(where: { $0.id == program.id })) { _, visible in
            if !visible { playback.stop(); dismiss() }
        }
        .studioSheet(isPresented: $discussion, onDismiss: {
            if let author = authorAfterDiscussion { authorAfterDiscussion = nil; openHost(author) }
        }) { ProgramDiscussion(id: program.id, openHost: { authorAfterDiscussion = $0; discussion = false }) }
        .studioSheet(item: $report) { ReportPanel(target: $0) }
        .studioSheet(isPresented: $block) { BlockPerson(id: program.hostID) }
    }

    private func choose(_ action: PlayerAction) {
        nextAction = action
        more = false
    }

    private func toggle(_ movie: URL) {
        playback.toggle(movie)
        playback.player.isMuted = muted
    }
}

struct VideoCoverControlLabel: View {
    let playing: Bool
    var buffering = false

    var body: some View {
        Group {
            if buffering {
                LoadingTrack().padding(.horizontal, 8)
            } else if playing {
                Text("Pause").font(.caption.bold()).foregroundStyle(.white)
                    .padding(.horizontal, 8)
            } else {
                Glyph(name: "play", size: 16).frame(width: 28)
            }
        }.frame(minHeight: 28)
            .background(Ink.mediaShade.opacity(0.8), in: Capsule())
            .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
    }
}

struct FilmTimeline: View {
    @EnvironmentObject private var playback: PlaybackDesk
    @State private var scrub: Double?
    var body: some View {
        if playback.buffering { ResourceActivity("Buffering video…") }
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let end = playback.player.currentItem?.duration.seconds ?? 0
            let t = playback.player.currentTime().seconds
            if end.isFinite, end > 0 {
                let shown = min(end, max(0, scrub ?? (t.isFinite ? t : 0)))
                Slider(value: Binding(get: { shown }, set: { scrub = $0 }), in: 0...end, onEditingChanged: { editing in
                    if !editing, let target = scrub { playback.seek(seconds: target); scrub = nil }
                }).tint(Ink.accent).accessibilityLabel("Playback position")
            }
        }
    }
}

struct BlockPerson: View {
    let id: String
    var backAction: (() -> Void)? = nil
    @EnvironmentObject private var library: StudioLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var saving = false
    @State private var error: String?
    var body: some View {
        Page("Block this person?", backAction: backAction) {
            Text("Their programs and messages will be hidden for this account. You can unblock them in Settings.").hint()
            if let error { Text(error).hint() }
            FlowChoices {
                Button(saving ? "Blocking…" : "Block person") {
                    guard !saving else { return }
                    saving = true; error = nil
                    Task {
                        defer { saving = false }
                        do { try await library.setSafetyBlock(id, blocked: true); dismiss() }
                        catch { self.error = error.localizedDescription }
                    }
                }.buttonStyle(ConsoleButton())
                ActionLink("Cancel") { if let backAction { backAction() } else { dismiss() } }
            }
        }.disabled(saving).interactiveDismissDisabled(saving).presentationDetents([.medium, .large])
    }
}
