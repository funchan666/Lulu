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

    var body: some View {
        let movie = library.visibleBooths().first { $0.id == program.id }?.performance.flatMap { MediaCabinet.url($0) } ?? lineup.object(program.video)
        Page(program.title, back: false) {
            ActionLink("Done") { dismiss() }
        } content: {
            Color.black.aspectRatio(fill ? 0.85 : 1.35, contentMode: .fit).overlay {
                if let movie, playback.active == movie { FilmScreen(player: playback.player, fill: fill) }
                else { ProgramArtwork(program: program) }
            }.clipped().contentShape(Rectangle()).onTapGesture { if let movie { toggle(movie) } }
            if let host = library.host(program.hostID, in: lineup.list) { ActionLink("By " + host.name) { openHost(host.id) } }
            FlowChoices {
                ActionLink(library.mine.likes.contains(program.id) ? "Unlike" : "Like") {
                    library.edit { if !$0.likes.insert(program.id).inserted { $0.likes.remove(program.id) } }
                }
                ActionLink("Discussion (\(library.notes(for: program.id).count))") { discussion = true }
                if program.hostID != library.actorID {
                    ActionLink("Report") { report = .program(program.id) }
                    ActionLink("Block author") { block = true }
                }
            }
            if let movie {
                FlowChoices {
                    ActionLink(playback.active == movie && playback.playing ? "Pause" : "Play") { toggle(movie) }
                    ActionLink(muted ? "Unmute" : "Mute") { muted.toggle(); if playback.active == movie { playback.player.isMuted = muted } }
                    ActionLink(fill ? "Fit image" : "Fill screen") { fill.toggle() }
                    ShareLink(item: movie) { Text("Share clip").font(.subheadline.bold()).frame(minHeight: 44).foregroundStyle(Ink.accent) }.buttonStyle(.plain)
                }
                if playback.active == movie { FilmTimeline() }
                if let issue = playback.fault { Text(issue).hint() }
            } else {
                Text("Reserved for the program recording.").hint()
                ShareLink(item: program.title + "\n" + program.summary) { Text("Share program description").foregroundStyle(Ink.accent).frame(minHeight: 44) }.buttonStyle(.plain)
            }
        }.onAppear { if let movie, playback.active == movie { muted = playback.player.isMuted } }
        .onChange(of: library.programs(in: lineup.list).contains(where: { $0.id == program.id })) { _, visible in
            if !visible { playback.stop(); dismiss() }
        }
        .studioSheet(isPresented: $discussion, onDismiss: {
            if let author = authorAfterDiscussion { authorAfterDiscussion = nil; openHost(author) }
        }) { ProgramDiscussion(id: program.id, openHost: { authorAfterDiscussion = $0; discussion = false }) }
        .studioSheet(item: $report) { ReportPanel(target: $0) }
        .studioSheet(isPresented: $block) { BlockPerson(id: program.hostID) }
    }

    private func toggle(_ movie: URL) {
        playback.toggle(movie)
        playback.player.isMuted = muted
    }
}

struct FilmTimeline: View {
    @EnvironmentObject private var playback: PlaybackDesk
    @State private var scrub: Double?
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let end = playback.player.currentItem?.duration.seconds ?? 0
            let t = playback.player.currentTime().seconds
            if end.isFinite, end > 0 {
                let shown = min(end, max(0, scrub ?? (t.isFinite ? t : 0)))
                VStack(alignment: .leading) {
                    Slider(value: Binding(get: { shown }, set: { scrub = $0 }), in: 0...end, onEditingChanged: { editing in
                        if !editing, let target = scrub { playback.seek(seconds: target); scrub = nil }
                    }).tint(Ink.accent).accessibilityLabel("Playback position")
                    Text(clock(shown) + " / " + clock(end)).font(.caption.monospacedDigit()).foregroundStyle(Ink.subtle)
                }
            }
        }
    }
    private func clock(_ value: Double) -> String { let n = Int(value); return String(format: "%d:%02d", n / 60, n % 60) }
}

struct BlockPerson: View {
    let id: String
    @EnvironmentObject private var library: StudioLibrary
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Page("Block this person?") {
            Text("Their programs and messages will be hidden for this account. You can unblock them in Settings.").hint()
            FlowChoices {
                Button("Block person") { library.block(id); dismiss() }.buttonStyle(ConsoleButton())
                ActionLink("Cancel") { dismiss() }
            }
        }.presentationDetents([.medium, .large])
    }
}
