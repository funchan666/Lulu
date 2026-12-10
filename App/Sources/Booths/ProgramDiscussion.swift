import SwiftUI

struct ProgramDiscussion: View {
    let id: String
    let openHost: (String) -> Void
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @Environment(\.scenePhase) private var phase
    @State private var report: ReportTarget?
    @State private var blocking: String?
    @State private var noteDraft = ""
    @State private var editingNote: UUID?
    @State private var editedText = ""
    @State private var deletingNote: UUID?
    @State private var owner: String?
    private var draftKey: String { "note." + id }

    var body: some View {
        Page("Discussion") { rows }
            .onAppear { if owner != library.actorID { owner = library.actorID; noteDraft = library.mine.drafts[draftKey] ?? "" } }
            .onDisappear { retainDraft() }
            .onChange(of: phase) { _, next in if next == .background { retainDraft() } }
            .studioSheet(item: $report) { ReportPanel(target: $0) }
            .studioSheet(isPresented: Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } })) {
                if let person = blocking { BlockPerson(id: person) }
            }
    }

    private func retainDraft() {
        guard owner != nil, owner == library.actorID else { return }
        let value: String? = noteDraft.trimmed.isEmpty ? nil : String(noteDraft.prefix(1000))
        if library.mine.drafts[draftKey] != value { library.edit { $0.drafts[draftKey] = value } }
    }

    private var rows: some View {
        let notes = library.notes(for: id)
        return VStack(alignment: .leading, spacing: 12) {
            if let program = library.programs(in: lineup.list).first(where: { $0.id == id }) {
                HStack(spacing: 12) {
                    ProgramArtwork(program: program, fit: true).frame(width: 54, height: 68)
                        .clipShape(RoundedRectangle(cornerRadius: 8)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Comments · \(notes.count)").font(.caption.bold()).foregroundStyle(Ink.lilac)
                        Text(program.title).font(.system(.title3, design: .rounded).bold())
                    }
                }.padding(12).frame(maxWidth: .infinity, alignment: .leading).paperCard(fill: Ink.selected)
            } else { SectionName("Comments · \(notes.count)") }
            TextField("Write a comment", text: $noteDraft, axis: .vertical)
                .lineLimit(2...5).entryStyle()
            Button("Post comment") { saveNote() }.buttonStyle(ConsoleButton())
                .disabled(noteDraft.trimmed.isEmpty)
            ForEach(notes.reversed()) { note in
                VStack(alignment: .leading, spacing: 4) {
                    if let author = library.host(note.author, in: lineup.list) {
                        ActionLink(author.name) { openHost(author.id) }
                    } else { Text("Studio listener").font(.caption) }
                    if editingNote == note.id {
                        TextField("Edit comment", text: $editedText, axis: .vertical).lineLimit(2...5).entryStyle()
                        FlowChoices {
                            ActionLink("Save changes") {
                                let text = String(editedText.trimmed.prefix(1000))
                                if library.change({ graph in
                                    guard let i = graph.notes.firstIndex(where: { $0.id == note.id && $0.author == library.actorID }) else {
                                        throw StudioIssue("This comment is unavailable.")
                                    }
                                    graph.notes[i].text = text
                                }) { editingNote = nil }
                            }.disabled(editedText.trimmed.isEmpty)
                            ActionLink("Cancel edit") { editingNote = nil }
                        }
                    } else { Text(note.text).textSelection(.enabled) }
                    Text(note.created.formatted(date: .abbreviated, time: .shortened)).hint()
                    FlowChoices {
                        let key = "likedNote." + note.id.uuidString
                        ActionLink(library.mine.preference(key) ? "Unlike" : "Like") { library.setPreference(key, !library.mine.preference(key)) }
                        if note.author == library.actorID {
                            if editingNote != note.id {
                                ActionLink("Edit") { editingNote = note.id; editedText = note.text; deletingNote = nil }
                            }
                            if deletingNote == note.id {
                                ActionLink("Confirm deletion") {
                                    if library.change({ $0.notes.removeAll { $0.id == note.id && $0.author == library.actorID } }) {
                                        deletingNote = nil
                                        if editingNote == note.id { editingNote = nil }
                                    }
                                }
                                ActionLink("Keep comment") { deletingNote = nil }
                            } else { ActionLink("Delete") { deletingNote = note.id } }
                        } else {
                            ActionLink("Report note") { report = .note(note.id) }
                            ActionLink("Block author") { blocking = note.author }
                        }
                    }
                }.padding(14).frame(maxWidth: .infinity, alignment: .leading).paperCard()
            }
        }
    }

    private func saveNote() {
        let text = String(noteDraft.trimmed.prefix(1000))
        guard let author = library.actorID, !text.isEmpty else { return }
        if library.change({ graph in
            graph.notes.append(MarginNote(author: author, program: id, text: text))
            graph.members[author]?.drafts[draftKey] = nil
        }) { noteDraft = "" }
    }
}
