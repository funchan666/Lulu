import SwiftUI

struct ProgramDiscussion: View {
    let id: String
    var publicPost: CommunityPost? = nil
    var coverURL: URL? = nil
    var videoURL: URL? = nil
    let openHost: (String) -> Void
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk

    private var available: Bool {
        if let publicPost {
            return !library.hasBlock(publicPost.authorKey) && !library.mine.hidden.contains(id) && library.threads[id] != nil
        }
        return library.programs(in: lineup.list).contains { $0.id == id }
    }

    var body: some View {
        Page("Discussion") {
            if let program = library.programs(in: lineup.list).first(where: { $0.id == id }) {
                Text(program.title).font(.title2.bold())
            } else if let publicPost, available {
                Text(publicPost.display_name).font(.headline)
                PublishedPostMedia(cover: coverURL, movie: videoURL)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                if !publicPost.caption.isEmpty { Text(publicPost.caption).font(.body) }
            }
            PostComments(id: id, available: available, openHost: openHost)
        }
        .postCommentBar(id: id, available: available)
        .refreshable { await library.refreshThreads([id], details: true) }
    }
}

struct PostComments: View {
    let id: String
    var available = true
    let openHost: (String) -> Void
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @State private var report: ReportTarget?
    @State private var blocking: String?
    @State private var expanded: UUID?
    @State private var editingNote: UUID?
    @State private var editedText = ""
    @State private var deletingNote: UUID?
    @State private var working = false
    @State private var issue: String?
    @State private var refreshed = false
    private var isVoiceRoom: Bool { lineup.list.programs.contains { $0.id == id && $0.kind == .booth } }

    var body: some View {
        let notes = Array(library.notes(for: id).reversed())
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                SectionName("Comments")
                if available && (refreshed || library.threads[id] != nil || !notes.isEmpty) {
                    Text(library.commentCount(id).formatted()).font(.subheadline.monospacedDigit())
                        .foregroundStyle(Ink.subtle)
                }
            }
            if let issue {
                Text(issue).hint()
                ActionLink("Retry") { Task { await refresh() } }
            }
            if available {
                if let snapshot = library.threads[id], snapshot.total > 100 {
                    Text("Showing the latest 100 comments.").hint()
                }
                if notes.isEmpty && issue == nil {
                    if refreshed { Text("Be the first to comment.").hint() }
                    else { ResourceActivity("Loading comments…") }
                }
                ForEach(Array(notes.enumerated()), id: \.element.id) { index, note in
                    let previous = index > 0 ? notes[index - 1] : nil
                    let startsGroup = previous?.author != note.author ||
                        previous?.publicName != note.publicName || previous?.editorial != note.editorial
                    if startsGroup && index > 0 {
                        Divider().overlay(Ink.rule.opacity(0.55)).accessibilityHidden(true)
                    }
                    noteRow(note, showAuthor: startsGroup)
                }
            } else if issue == nil {
                if refreshed { Text("This discussion is unavailable.").hint() }
                else { ResourceActivity("Loading comments…") }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: id) { await refresh() }
        .studioSheet(item: $report) { ReportPanel(target: $0) }
        .studioSheet(isPresented: Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } })) {
            if let person = blocking { BlockPerson(id: person) }
        }
    }

    private func refresh() async {
        issue = nil
        let ok = await library.refreshThreads([id], details: true)
        guard !Task.isCancelled else { return }
        refreshed = ok
        issue = ok ? nil : "Couldn’t refresh comments."
    }

    private func noteRow(_ note: MarginNote, showAuthor: Bool) -> some View {
        let host = library.host(note.author, in: lineup.list)
        let name = note.publicName ?? host?.name ?? "Studio listener"
        let key = "likedNote." + note.id.uuidString
        return VStack(alignment: .leading, spacing: 6) {
            if showAuthor {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if let host {
                        Button { openHost(host.id) } label: {
                            Text(name).font(.subheadline.weight(.semibold))
                                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                        }.buttonStyle(PaperPress()).accessibilityLabel("View " + name)
                    } else { Text(name).font(.subheadline.weight(.semibold)) }
                    if note.editorial == true { Text("Editorial").font(.caption).foregroundStyle(Ink.subtle) }
                }
            }
            if editingNote == note.id {
                TextField("Edit comment", text: $editedText, axis: .vertical).lineLimit(2...5).entryStyle()
                FlowChoices {
                    ActionLink("Save changes") {
                        let text = editedText.trimmed
                        guard library.mayShare(text) else { return }
                        if note.cloudOwned == true { modify(note, operation: "edit", text: text); return }
                        if library.change({ graph in
                            guard let i = graph.notes.firstIndex(where: { $0.id == note.id && $0.author == library.actorID }) else {
                                throw StudioIssue("This comment is unavailable.")
                            }
                            graph.notes[i].text = text
                        }) { editingNote = nil }
                    }.disabled(editedText.trimmed.isEmpty || editedText.trimmed.count > (isVoiceRoom ? 400 : 1000))
                    ActionLink("Cancel edit") { editingNote = nil }
                }
            } else {
                Text(note.text).font(.body).lineSpacing(3).textSelection(.enabled)
                    .accessibilityLabel(name + ", " + note.text)
            }

            HStack {
                Text(note.created, style: .date).font(.caption).foregroundStyle(Ink.subtle)
                Spacer()
                Button { library.setPreference(key, !library.mine.preference(key)) } label: {
                    Glyph(name: "heart", size: 15).saturation(library.mine.preference(key) ? 1 : 0)
                        .frame(minWidth: 44, minHeight: 44)
                }.buttonStyle(PaperPress()).accessibilityLabel(library.mine.preference(key) ? "Unlike comment" : "Like comment")
                Button {
                    expanded = expanded == note.id ? nil : note.id
                    deletingNote = nil
                } label: {
                    Text("•••").font(.headline).foregroundStyle(Ink.subtle).frame(minWidth: 44, minHeight: 44)
                }.buttonStyle(PaperPress()).accessibilityLabel("Comment options for " + name)
            }
            if expanded == note.id {
                FlowChoices(spacing: 8) {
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
            }
        }.disabled(working)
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

}

extension View {
    func postCommentBar(id: String, available: Bool, onSent: @escaping () -> Void = {}) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            if available {
                PostCommentField(id: id, onSent: onSent).id(id)
                    .frame(maxWidth: 680).pageMargins()
                    .padding(.vertical, 5).frame(maxWidth: .infinity)
                    .background(Ink.ground)
                    .overlay(alignment: .top) { Divider().overlay(Ink.rule) }
            }
        }
    }
}

private struct PostCommentField: View {
    let id: String
    let onSent: () -> Void
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @Environment(\.scenePhase) private var phase
    @Environment(\.verticalSizeClass) private var verticalSize
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var draftFocused: Bool
    @State private var noteDraft = ""
    @State private var owner: String?
    @State private var working = false
    @State private var requestID = UUID()
    private var draftKey: String { "note." + id }
    private var limit: Int { lineup.list.programs.contains { $0.id == id && $0.kind == .booth } ? 400 : 1000 }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if noteDraft.trimmed.count > limit {
                Text("Comments can contain up to " + String(limit) + " characters.").hint()
            } else if draftFocused && !library.isPrivateRoom(id) && verticalSize != .compact {
                Text("Your comment and display name are public.").font(.caption).foregroundStyle(Ink.subtle)
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField("Write a comment…", text: $noteDraft, axis: .vertical)
                    .focused($draftFocused).lineLimit(1...(verticalSize == .compact || typeSize.isAccessibilitySize ? 2 : 4))
                    .disabled(working).font(.body).tint(Ink.accent)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .background(Ink.panel, in: RoundedRectangle(cornerRadius: 18))
                    .accessibilityLabel("Write a comment")
                Button(working ? "Sending…" : "Send") { saveNote() }
                    .buttonStyle(ConsoleButton()).accessibilityLabel("Post comment")
                    .disabled(working || noteDraft.trimmed.isEmpty || noteDraft.trimmed.count > limit)
            }
        }
        .onAppear { owner = library.actorID; noteDraft = library.mine.drafts[draftKey] ?? "" }
        .onChange(of: noteDraft) { _, _ in requestID = UUID() }
        .onDisappear { retainDraft() }
        .onChange(of: phase) { _, next in if next == .background { retainDraft() } }
    }

    private func retainDraft() {
        guard owner != nil, owner == library.actorID else { return }
        let value: String? = noteDraft.trimmed.isEmpty ? nil : String(noteDraft.prefix(limit))
        if library.mine.drafts[draftKey] != value { library.edit { $0.drafts[draftKey] = value } }
    }

    private func saveNote() {
        let text = noteDraft.trimmed
        guard !working, let author = library.actorID, owner == author, !text.isEmpty, text.count <= limit else { return }
        guard library.mayShare(text) else { return }
        if !library.isPrivateRoom(id) {
            let item = requestID
            working = true
            Task {
                defer { working = false }
                if await library.writeInteraction(id, operation: "write", item: item, text: text), library.actorID == author {
                    draftFocused = false
                    noteDraft = ""
                    library.edit { $0.drafts[draftKey] = nil }
                    onSent()
                }
            }
            return
        }
        if library.change({ graph in
            graph.notes.append(MarginNote(author: author, program: id, text: text))
            graph.members[author]?.drafts[draftKey] = nil
        }) { draftFocused = false; noteDraft = ""; onSent() }
    }
}
