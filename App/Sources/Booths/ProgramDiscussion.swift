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
    @State private var owner: String?
    private var draftKey: String { "note." + id }

    var body: some View {
        Page("Discussion") { rows }
            .onAppear { owner = library.actorID; noteDraft = library.mine.drafts[draftKey] ?? "" }
            .onDisappear { retainDraft() }
            .onChange(of: phase) { _, next in if next == .background { retainDraft() } }
            .studioSheet(item: $report) { ReportPanel(target: $0) }
            .studioSheet(isPresented: Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } })) {
                if let person = blocking { BlockPerson(id: person) }
            }
    }

    private func retainDraft() {
        guard owner == library.actorID, editingNote == nil else { return }
        let value: String? = noteDraft.trimmed.isEmpty ? nil : String(noteDraft.prefix(1000))
        if library.mine.drafts[draftKey] != value { library.edit { $0.drafts[draftKey] = value } }
    }

    private var rows: some View {
        let notes = library.notes(for: id)
        return VStack(alignment: .leading, spacing: 12) {
            SectionName("Notes · \(notes.count)")
            if notes.isEmpty { Text("Leave the first note on this device.").hint() }
            ForEach(notes) { note in
                VStack(alignment: .leading, spacing: 4) {
                    if let author = library.host(note.author, in: lineup.list) {
                        ActionLink(author.name) { openHost(author.id) }
                    } else { Text("Studio listener").font(.caption) }
                    Text(note.text)
                    Text(note.created.formatted(date: .abbreviated, time: .shortened)).hint()
                    FlowChoices {
                        let key = "likedNote." + note.id.uuidString
                        ActionLink(library.mine.preference(key) ? "Unlike" : "Like") { library.setPreference(key, !library.mine.preference(key)) }
                        if note.author == library.actorID {
                            ActionLink("Edit") { editingNote = note.id; noteDraft = note.text }
                            ActionLink("Delete") {
                                library.change { $0.notes.removeAll { $0.id == note.id && $0.author == library.actorID } }
                                if editingNote == note.id { editingNote = nil; noteDraft = "" }
                            }
                        } else {
                            ActionLink("Report note") { report = .note(note.id) }
                            ActionLink("Block author") { blocking = note.author }
                        }
                    }
                }
                Divider().overlay(Ink.rule)
            }
            TextField("Write a note", text: $noteDraft, axis: .vertical).lineLimit(1...5).entryStyle()
            FlowChoices {
                ActionLink(editingNote == nil ? "Add note" : "Save changes") { saveNote() }
                if editingNote != nil { ActionLink("Cancel edit") { noteDraft = ""; editingNote = nil } }
            }
        }
    }

    private func saveNote() {
        let text = String(noteDraft.trimmed.prefix(1000))
        guard let author = library.actorID, !text.isEmpty else { return }
        if library.change({ graph in
            if let editingNote {
                guard let i = graph.notes.firstIndex(where: { $0.id == editingNote && $0.author == author }) else { throw StudioIssue("This note is no longer available.") }
                graph.notes[i].text = text
            } else { graph.notes.append(MarginNote(author: author, program: id, text: text)) }
        }) { noteDraft = ""; editingNote = nil; library.edit { $0.drafts[draftKey] = nil } }
    }
}
