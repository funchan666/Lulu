import SwiftUI
import AVFoundation

/// The catalog may supply actual time-coded, attributed lines from a recording.
struct ReplayNotes: View {
    let program: Program
    let cues: [ReplayCue]
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @EnvironmentObject private var playback: PlaybackDesk
    @State private var transcript = false
    var body: some View {
        let visible = cues.filter { !library.hasBlock($0.hostID) }.sorted { $0.second == $1.second ? $0.id < $1.id : $0.second < $1.second }
        let movie = lineup.recordingURL(program.video)
        if !visible.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ActionLink(transcript ? "Close replay notes" : "Replay notes") { transcript.toggle() }
                if transcript {
                    ForEach(visible) { cue in
                        HStack(alignment: .top) {
                            Text(String(format: "%d:%02d", cue.second / 60, cue.second % 60)).font(.caption.monospacedDigit())
                            Text((library.host(cue.hostID, in: lineup.list)?.name ?? "Studio") + " · " + cue.text).font(.subheadline)
                        }
                    }
                } else if let movie, playback.active == movie {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        let elapsed = playback.player.currentTime().seconds
                        if elapsed.isFinite, let line = visible.last(where: { Double($0.second) <= elapsed && elapsed - Double($0.second) < 8 }) {
                            Text("Replay · " + (library.host(line.hostID, in: lineup.list)?.name ?? "Studio") + " · " + line.text).hint()
                        }
                    }
                }
            }
        }
    }
}
