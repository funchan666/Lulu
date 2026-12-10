import SwiftUI

struct ProgramDiscussion: View {
    let id: String
    var publicPost: CommunityPost? = nil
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
    @State private var composing = false
    @FocusState private var draftFocused: Bool
    @State private var working = false
    @State private var requestID = UUID()
    @State private var issue: String?
    @State private var refreshed = false
    private var isVoiceRoom: Bool { lineup.list.programs.contains { $0.id == id && $0.kind == .booth } }
    private var limit: Int { isVoiceRoom ? 400 : 1000 }
    private var draftKey: String { "note." + id }

    var body: some View {
        Page("Discussion") {
            if let issue { Text(issue).hint(); ActionLink("Retry") { Task { await refresh() } } }
            if let publicPost {
                if !library.hasBlock(publicPost.authorKey), !library.mine.hidden.contains(id), library.threads[id] != nil { rows }
                else if issue == nil { Text(refreshed ? "This discussion is unavailable." : "Loading comments…").hint() }
            } else if library.programs(in: lineup.list).contains(where: { $0.id == id }) { rows }
            else { Text("This discussion is unavailable.").hint() }
        }
            .task(id: id) { await refresh() }
            .refreshable { await refresh() }
            .onAppear { if owner != library.actorID { owner = library.actorID; noteDraft = library.mine.drafts[draftKey] ?? "" } }
            .onDisappear { retainDraft() }
            .onChange(of: phase) { _, next in if next == .background { retainDraft() } }
            .studioSheet(item: $report) { ReportPanel(target: $0) }
            .studioSheet(isPresented: Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } })) {
                if let person = blocking { BlockPerson(id: person) }
            }
    }

    private func refresh() async {
        let ok = await library.refreshThreads([id], details: true)
        if !Task.isCancelled {
            refreshed = ok
            issue = ok ? nil : "Couldn’t refresh comments."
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
                    ProgramArtwork(program: program, fit: true, extendBackdrop: true).frame(width: 82, height: 100)
                        .clipShape(RoundedRectangle(cornerRadius: 8)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Comments · \(library.commentCount(id))").font(.caption.bold()).foregroundStyle(Ink.link)
                        Text(program.title).font(.system(.title3, design: .rounded).bold())
                        if !program.caption.isEmpty {
                            Text(program.caption).font(.caption).foregroundStyle(Ink.subtle).lineLimit(2)
                        }
                    }
                }.padding(10).frame(maxWidth: .infinity, alignment: .leading).paperCard(fill: Ink.panel, radius: 19, edge: Ink.rule.opacity(0.55))
            } else { SectionName("Comments · \(library.commentCount(id))") }
            if let snapshot = library.threads[id] {
                let editors = snapshot.picked.compactMap { library.host($0, in: lineup.list)?.name }
                if !editors.isEmpty { Text("Editor picks · " + editors.joined(separator: ", ")).hint() }
                if snapshot.total > 100, refreshed { Text("Showing the latest 100 comments.").hint() }
            }
            if composing || !noteDraft.isEmpty || (notes.isEmpty && refreshed) {
                VStack(alignment: .leading, spacing: 10) {
                    if !library.isPrivateRoom(id) { Text("Your comment and display name are public.").hint() }
                    TextField("Write a comment", text: $noteDraft, axis: .vertical)
                        .disabled(working).onChange(of: noteDraft) { _, _ in requestID = UUID() }
                        .focused($draftFocused).accessibilityLabel("Write a comment").lineLimit(2...5).entryStyle()
                    if noteDraft.trimmed.count > limit { Text("Comments can contain up to " + String(limit) + " characters.").hint() }
                    Button(working ? "Saving…" : "Post comment") { saveNote() }.buttonStyle(ConsoleButton())
                        .disabled(working || noteDraft.trimmed.isEmpty || noteDraft.trimmed.count > limit)
                }.padding(14).paperCard(radius: 16)
            } else {
                Button {
                    composing = true
                    draftFocused = true
                } label: {
                    HStack(spacing: 10) {
                        Glyph(name: "messages", size: 20)
                        Text("Write a comment").font(.subheadline.weight(.semibold))
                        Spacer()
                        Glyph(name: "plus", size: 15)
                    }.padding(.horizontal, 14).frame(minHeight: 46).paperCard(fill: Ink.panel, radius: 14)
                }.buttonStyle(PaperPress())
            }
            ForEach(notes.reversed()) { note in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 9) {
                        if let author = library.host(note.author, in: lineup.list) {
                            HostPortrait(host: author, size: 40).accessibilityHidden(true)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            if let name = note.publicName {
                                Text(note.editorial == true ? name + " · Editorial" : name).font(.subheadline.bold()).foregroundStyle(Ink.link)
                            } else if let author = library.host(note.author, in: lineup.list) {
                                ActionLink(author.name) { openHost(author.id) }
                            } else { Text("Studio listener").font(.caption) }
                            Text(note.created, style: .date).font(.caption).foregroundStyle(Ink.subtle)
                        }
                    }
                    if editingNote == note.id {
                        TextField("Edit comment", text: $editedText, axis: .vertical).lineLimit(2...5).entryStyle()
                        FlowChoices {
                            ActionLink("Save changes") {
                                let text = String(editedText.trimmed.prefix(1000))
                                guard library.mayShare(text) else { return }
                                if note.cloudOwned == true { modify(note, operation: "edit", text: text); return }
                                if library.change({ graph in
                                    guard let i = graph.notes.firstIndex(where: { $0.id == note.id && $0.author == library.actorID }) else {
                                        throw StudioIssue("This comment is unavailable.")
                                    }
                                    graph.notes[i].text = text
                                }) { editingNote = nil }
                            }.disabled(editedText.trimmed.isEmpty)
                            ActionLink("Cancel edit") { editingNote = nil }
                        }
                    } else { Text(note.text).font(.body).lineSpacing(3).textSelection(.enabled) }
                    FlowChoices {
                        let key = "likedNote." + note.id.uuidString
                        ActionLink(library.mine.preference(key) ? "Unlike" : "Like", icon: .heart) { library.setPreference(key, !library.mine.preference(key)) }
                        if note.author == library.actorID || note.cloudOwned == true {
                            if editingNote != note.id {
                                ActionLink("Edit") { editingNote = note.id; editedText = note.text; deletingNote = nil }
                            }
                            if deletingNote == note.id {
                                ActionLink("Confirm deletion") {
                                    if note.cloudOwned == true { modify(note, operation: "delete"); return }
                                    if library.change({ $0.notes.removeAll { $0.id == note.id && $0.author == library.actorID } }) {
                                        deletingNote = nil
                                        if editingNote == note.id { editingNote = nil }
                                    }
                                }
                                ActionLink("Keep comment") { deletingNote = nil }
                            } else { ActionLink("Delete") { deletingNote = note.id } }
                        } else {
                            ActionLink("Report comment") { report = isVoiceRoom && note.publicName != nil ? .roomMessage(note) : .publicComment(note) }
                            ActionLink("Block author") { blocking = note.author }
                        }
                    }
                }.disabled(working).padding(14).frame(maxWidth: .infinity, alignment: .leading).paperCard()
            }
        }
    }

    private func modify(_ note: MarginNote, operation: String, text: String = "") {
        guard !working else { return }
        working = true
        Task {
            defer { working = false }
            if await library.writeInteraction(id, operation: operation, item: note.id, text: text) {
                editingNote = nil; deletingNote = nil
            }
        }
    }

    private func saveNote() {
        let text = String(noteDraft.trimmed.prefix(1000))
        guard let author = library.actorID, !text.isEmpty else { return }
        guard library.mayShare(text) else { return }
        if !library.isPrivateRoom(id) {
            guard !working else { return }
            working = true
            Task {
                defer { working = false }
                if await library.writeInteraction(id, operation: "write", item: requestID, text: text), library.actorID == author {
                    composing = false; draftFocused = false; noteDraft = ""; library.edit { $0.drafts[draftKey] = nil }
                }
            }
            return
        }
        if library.change({ graph in
            graph.notes.append(MarginNote(author: author, program: id, text: text))
            graph.members[author]?.drafts[draftKey] = nil
        }) { composing = false; draftFocused = false; noteDraft = "" }
    }
}
