import SwiftUI

struct PrivateMedia: View {
    let attachment: Attachment
    var height: CGFloat = 220
    @EnvironmentObject private var playback: PlaybackDesk
    var body: some View {
        let url = MediaCabinet.url(attachment)
        VStack(alignment: .leading, spacing: 3) {
            ZStack {
                if attachment.kind == .movie, let url, playback.active == url {
                    FilmScreen(player: playback.player)
                } else {
                    let picture = attachment.kind == .movie ? MediaCabinet.url(attachment, poster: true) : url
                    MediaArtwork(url: picture, plate: "PortraitPlate", missing: picture == nil, fit: true)
                }
            }.frame(height: height).clipShape(RoundedRectangle(cornerRadius: 9))
            if attachment.kind == .movie, let url {
                ActionLink(playback.active == url && playback.canPause ? "Pause" : "Play clip") { playback.toggle(url) }
                if let fault = playback.fault { Text(fault).hint() }
            }
        }.onDisappear { if playback.active == url { playback.stop() } }
    }
}

struct NewSleevePost: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    @EnvironmentObject private var playback: PlaybackDesk
    @State private var caption = ""
    @State private var pick: PickedMedia?
    @State private var busy = false
    @State private var savingPrivately = false
    @State private var problem: String?
    @State private var openedBy: String?
    @State private var writer: Task<Void, Never>?
    var body: some View {
        Page("New post") {
            if let pick {
                VStack(alignment: .leading, spacing: 8) {
                    ZStack {
                        MediaArtwork(url: pick.poster ?? pick.file, plate: "Sleeve-tape", fit: true)
                        if pick.kind == .movie && playback.active == pick.file { FilmScreen(player: playback.player) }
                    }.frame(height: 200).clipped()
                    HStack {
                        if pick.kind == .movie {
                            ActionLink(playback.active == pick.file && playback.canPause ? "Pause" : "Preview video") { playback.toggle(pick.file) }
                        }
                        Spacer()
                        ActionLink("Remove attachment") { self.pick = nil }
                    }.padding(.horizontal, 12)
                }.paperCard(radius: 14).disabled(busy)
            }
            MediaPickerActions(movies: true, postComposer: true) { pick = $0; problem = nil }.disabled(busy)
            HStack(alignment: .firstTextBaseline) {
                SectionName("Post caption")
                Spacer()
                Text(caption.count.formatted() + "/1200").font(.caption.monospacedDigit()).foregroundStyle(Ink.subtle)
            }
            TextField("What’s the story behind this photo or clip?", text: $caption, axis: .vertical)
                .lineLimit(2...6).entryStyle().accessibilityLabel("Post caption").disabled(busy)
                .onChange(of: caption) { _, value in if value.count > 1200 { caption = String(value.prefix(1200)) } }
            Text("Include a caption to publish. Your media, caption and display name are reviewed together. Up to 50 MB per post.").hint()
            if let problem { Text(problem).hint() }
            Button(busy && !savingPrivately ? "Submitting…" : "Submit for review") {
                guard !busy, let pick, let owner = library.actorID, owner == openedBy else { return }
                guard library.mayShare(caption) else { return }
                let name = library.mine.card.name.trimmed
                if playback.active == pick.file { playback.stop() }
                busy = true; problem = nil
                writer = Task { @MainActor in
                    defer { busy = false }
                    do {
                        try await CommunityPublishing.publish(pick, name: name.isEmpty ? "Creator" : name, caption: caption.trimmed, account: owner)
                        guard !Task.isCancelled, library.actorID == owner else { return }
                        caption = ""; self.pick = nil
                        library.edit { $0.drafts["post.caption"] = nil }
                        library.notice = "Submitted for review. You can track its status in My posts."
                        if nav.paths[nav.tab]?.dropLast().last == .outbox { nav.pop(.publish) }
                        else { nav.replaceTop(with: .outbox) }
                    } catch { if !Task.isCancelled { problem = error.localizedDescription } }
                }
            }.buttonStyle(ConsoleButton()).disabled(busy || pick == nil || caption.trimmed.isEmpty)
            ActionLink(savingPrivately ? "Saving…" : "Save privately") {
                guard !busy, let pick, let owner = openedBy, owner == library.actorID else { return }
                busy = true; savingPrivately = true; problem = nil
                let text = caption.trimmed
                writer = Task { @MainActor in
                    defer { busy = false; savingPrivately = false }
                    let saved = await library.attach(pick) { media in
                        library.edit {
                            $0.posts.insert(SleevePost(caption: text, media: media), at: 0)
                            $0.drafts["post.caption"] = nil
                        }
                    }
                    guard !Task.isCancelled, owner == library.actorID else { return }
                    if saved {
                        caption = ""
                        self.pick = nil
                        library.notice = "Saved to your private outbox."
                        if nav.paths[nav.tab]?.dropLast().last == .outbox { nav.pop(.publish) }
                        else { nav.replaceTop(with: .outbox) }
                    } else { problem = "Could not save your post. Your selection is still here." }
                }
            }.disabled(busy || pick == nil)
        }
        .onAppear { if openedBy != library.actorID { openedBy = library.actorID; caption = library.mine.drafts["post.caption"] ?? "" } }
        .onChange(of: pick?.file) { old, _ in if let old, playback.active == old { playback.stop() } }
        .onDisappear {
            if let pick, playback.active == pick.file { playback.stop() }
            writer?.cancel()
            guard openedBy != nil, openedBy == library.actorID else { return }
            let draft = caption.trimmed.isEmpty ? nil : String(caption.prefix(1200))
            if library.mine.drafts["post.caption"] != draft { library.edit { $0.drafts["post.caption"] = draft } }
        }
    }
}

struct OutboxPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    var body: some View {
        Page("My posts") {
            GlyphButton(name: "plus", label: "New post") { nav.push(.publish) }
        } content: {
            Button { nav.push(.framePress(nil)) } label: {
                HStack(spacing: 12) {
                    StudioArt(name: "ContactPrinterBench").frame(width: 84, height: 68).clipped()
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Frame press").font(Ink.sectionHeading)
                        Text("Print three stills from a clip").hint()
                    }
                    Spacer()
                }.paperCard(radius: 12).clipShape(RoundedRectangle(cornerRadius: 12))
            }.buttonStyle(PaperPress())
            CommunityPosts(own: true)
            if !library.mine.posts.isEmpty { SectionName("Private outbox") }
            ForEach(library.mine.posts) { post in
                Button { nav.push(.post(post.id)) } label: {
                    HStack(spacing: 13) {
                        MediaArtwork(url: MediaCabinet.url(post.media, poster: post.media.kind == .movie), plate: "Sleeve-tape", missing: true)
                            .frame(width: 58, height: 65).clipShape(RoundedRectangle(cornerRadius: 6))
                        VStack(alignment: .leading, spacing: 4) { Text(post.caption.isEmpty ? (post.media.kind == .movie ? "Video" : "Photo") : post.caption).lineLimit(2); Text("Private post").hint() }
                        Spacer()
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                Divider().overlay(Ink.rule)
            }
        }
    }
}

struct PrivatePostPage: View {
    @EnvironmentObject private var nav: DeskNavigation
    let id: UUID
    @EnvironmentObject private var library: StudioLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var change = ""
    @State private var confirm = false
    @State private var confirmingCopy = false
    @State private var sendingCopy = false
    @State private var copyError: String?
    @State private var copyTask: Task<Void, Never>?
    var body: some View {
        Page("Your post") {
            if let post = library.mine.posts.first(where: { $0.id == id }) {
                PrivateMedia(attachment: post.media)
                if post.media.kind == .movie {
                    ActionLink("Make a three-frame print") { nav.push(.framePress(post.id)) }
                }
                Text("Saved in your private outbox").hint()
                if let file = MediaCabinet.url(post.media) {
                    ShareLink(item: file, message: Text(post.caption)) {
                        Text("Share media").font(.subheadline.bold()).foregroundStyle(Ink.link).frame(minHeight: 44)
                    }.buttonStyle(.plain)
                }
                if post.submittedCopy == true {
                    Text("A copy was submitted. Check its status in My posts.").hint()
                } else if confirmingCopy {
                    Text("Send this media, caption and your display name for review? An approved copy will appear in the community feed.").hint()
                    FlowChoices {
                        Button(sendingCopy ? "Submitting…" : "Submit copy for review") {
                            guard !sendingCopy, let owner = library.actorID, library.mayShare(post.caption) else { return }
                            sendingCopy = true
                            copyError = nil
                            let name = library.mine.card.name
                            copyTask = Task { @MainActor in
                                defer { sendingCopy = false }
                                do {
                                    try await CommunityPublishing.submitCopy(of: post, name: name, account: owner)
                                    guard library.actorID == owner else { return }
                                    if library.edit({ book in
                                        guard let index = book.posts.firstIndex(where: { $0.id == post.id }) else { return }
                                        book.posts[index].submittedCopy = true
                                    }) { confirmingCopy = false }
                                } catch { if !Task.isCancelled, library.actorID == owner { copyError = error.localizedDescription } }
                            }
                        }.buttonStyle(ConsoleButton())
                        ActionLink("Keep private") { confirmingCopy = false; copyError = nil }
                    }.disabled(sendingCopy)
                    if let copyError { Text(copyError).hint() }
                } else if !editing {
                    ActionLink(post.caption.trimmed.isEmpty ? "Add a caption to publish" : "Publish a copy") {
                        if post.caption.trimmed.isEmpty { change = post.caption; editing = true }
                        else { confirmingCopy = true; confirm = false }
                    }
                }
                if editing {
                    TextField("Caption", text: $change, axis: .vertical).entryStyle()
                    ActionLink("Save caption") {
                        if library.edit({ book in
                            guard let i = book.posts.firstIndex(where: { $0.id == id }) else { return }
                            book.posts[i].caption = String(change.trimmed.prefix(1200))
                        }) { editing = false }
                    }.disabled(change.trimmed == post.caption)
                    ActionLink("Cancel edit") { editing = false }
                } else {
                    Text(post.caption)
                    ActionLink("Edit caption") { change = post.caption; editing = true; confirmingCopy = false }.disabled(sendingCopy)
                }
                ActionLink(confirm ? "Confirm deletion" : "Delete post") {
                    if confirm {
                        if library.edit({ $0.posts.removeAll { $0.id == id } }) { MediaCabinet.discard(post.media); dismiss() }
                    } else { confirm = true }
                }
                .disabled(sendingCopy)
                if confirm { ActionLink("Keep post") { confirm = false } }
            } else { EmptyMessage(title: "Post unavailable", detail: "Return to your outbox to choose another post.") }
        }.onDisappear { copyTask?.cancel() }
    }
}

struct AlbumPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @State private var selected: Attachment?
    @State private var selecting = false
    @State private var marked: Set<String> = []
    @State private var confirming = false
    @State private var busy = false
    @State private var candidate: PickedMedia?
    @State private var writer: Task<Void, Never>?
    var body: some View {
        Page("Photo album") {
            if let pick = candidate {
                VStack(alignment: .leading, spacing: 14) {
                    MediaArtwork(url: pick.file, plate: "PortraitPlate", fit: true)
                        .frame(height: 240)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    FlowChoices {
                        Button(busy ? "Saving…" : "Save to album") { save(pick) }
                            .buttonStyle(ConsoleButton())
                        ActionLink("Discard") { candidate = nil }
                    }.disabled(busy)
                }
            } else if !selecting {
                if library.mine.album.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        Color.clear.aspectRatio(1.9, contentMode: .fit)
                            .frame(maxHeight: 255)
                            .overlay { StudioArt(name: "ContactPrinterBench") }
                            .clipped().accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Add your first photo")
                                .font(Ink.title(30)).accessibilityAddTraits(.isHeader)
                            Text("Photos you save here are only visible to you.").hint()
                            MediaPickerActions(privateAlbum: true) { candidate = $0 }
                                .padding(.top, 10)
                        }.padding(20)
                    }
                    .background(Ink.panel)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                } else {
                    MediaPickerActions(privateAlbum: true) { candidate = $0 }
                }
            }
            if !library.mine.album.isEmpty {
                FlowChoices {
                    ActionLink(selecting ? "Done" : "Select photos") { selecting.toggle(); marked = []; confirming = false }
                    if selecting {
                        let ids = Set(library.mine.album.map(\.id))
                        ActionLink(marked == ids ? "Deselect all" : "Select all") { marked = marked == ids ? [] : ids; confirming = false }
                        ActionLink(confirming ? "Confirm removal" : "Remove \(marked.count)") {
                            if confirming {
                                let removed = library.mine.album.filter { marked.contains($0.id) }
                                if library.edit({ $0.album.removeAll { marked.contains($0.id) } }) {
                                    removed.forEach(MediaCabinet.discard); selecting = false; marked = []
                                }
                                confirming = false
                            } else { confirming = true }
                        }.disabled(marked.isEmpty)
                    }
                }
                if confirming { Text("Remove the selected photos from this account’s private album?").hint() }
                let groups = Dictionary(grouping: library.mine.album) { $0.added.map { Calendar.current.startOfDay(for: $0) } ?? Date.distantPast }
                ForEach(groups.keys.sorted(by: >), id: \.self) { day in
                    HStack(alignment: .firstTextBaseline) {
                        Text(day == .distantPast ? "Earlier photos" : day.formatted(date: .long, time: .omitted))
                            .font(Ink.sectionHeading).accessibilityAddTraits(.isHeader)
                        Spacer()
                        Text((groups[day]?.count ?? 0).formatted()).font(Ink.compactAction)
                            .foregroundStyle(Ink.subtle)
                            .accessibilityLabel("\(groups[day]?.count ?? 0) photos")
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96, maximum: 180), spacing: 8)], spacing: 8) {
                        ForEach(groups[day] ?? [], id: \.id) { item in
                            Button {
                                if selecting {
                                    if !marked.insert(item.id).inserted { marked.remove(item.id) }; confirming = false
                                } else { selected = item }
                            } label: {
                                Color.clear.aspectRatio(1, contentMode: .fit)
                                    .overlay { MediaArtwork(url: MediaCabinet.url(item), plate: "PortraitPlate", missing: true) }
                                    .overlay(alignment: .bottomLeading) {
                                        if selecting {
                                            Text(marked.contains(item.id) ? "Selected" : "Select")
                                                .font(.caption.bold()).foregroundStyle(.white)
                                                .padding(.horizontal, 7).padding(.vertical, 4)
                                                .background(marked.contains(item.id) ? Ink.violet : Ink.mediaShade, in: Capsule())
                                                .padding(5)
                                        }
                                    }.clipShape(RoundedRectangle(cornerRadius: 10)).contentShape(Rectangle())
                            }.accessibilityLabel(selecting ? "Select album photo" : "Open album photo")
                                .accessibilityAddTraits(marked.contains(item.id) ? .isSelected : []).buttonStyle(.plain)
                        }
                    }
                }
            }
        }.studioSheet(item: $selected) { item in AlbumPhoto(item: item) }
        .onDisappear { writer?.cancel() }
    }

    private func save(_ pick: PickedMedia) {
        guard !busy else { return }
        busy = true
        writer = Task {
            let saved = await library.attach(pick) { item in library.edit { $0.album.insert(item, at: 0) } }
            if saved { candidate = nil }
            busy = false
        }
    }
}

extension Attachment: Identifiable { var id: String { owner + "/" + file } }

private struct AlbumPhoto: View {
    let item: Attachment
    @EnvironmentObject private var library: StudioLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var confirm = false
    @State private var currentID: String?
    var body: some View {
        let photos = library.mine.album
        Page("Album photo") {
            if let index = photos.firstIndex(where: { $0.id == (currentID ?? item.id) }) {
                let photo = photos[index]
                PrivateMedia(attachment: photo, height: 350)
                FlowChoices {
                    Text("\(index + 1) / \(photos.count)").hint()
                    ActionLink("Previous") { currentID = photos[index - 1].id; confirm = false }.disabled(index == 0)
                    ActionLink("Next") { currentID = photos[index + 1].id; confirm = false }.disabled(index + 1 >= photos.count)
                }
                ActionLink(confirm ? "Confirm removal" : "Remove from album") {
                    if confirm {
                        if library.edit({ $0.album.removeAll { $0.id == photo.id } }) { MediaCabinet.discard(photo); dismiss() }
                    } else { confirm = true }
                }
                if confirm { ActionLink("Keep photo") { confirm = false } }
            }
        }
    }
}
