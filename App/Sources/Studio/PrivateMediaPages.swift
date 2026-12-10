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
                ActionLink(playback.active == url && playback.playing ? "Pause" : "Play clip") { playback.toggle(url) }
                if let fault = playback.fault { Text(fault).hint() }
            }
        }.onDisappear { if playback.active == url { playback.stop() } }
    }
}

struct NewSleevePost: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    @State private var caption = ""
    @State private var pick: PickedMedia?
    @State private var busy = false
    @State private var problem: String?
    @State private var openedBy: String?
    @State private var writer: Task<Void, Never>?
    var body: some View {
        Page("New post") {
            if let pick {
                MediaArtwork(url: pick.poster ?? pick.file, plate: "Sleeve-tape", fit: true).frame(height: 190)
                ShareLink(item: pick.file, message: Text(caption)) {
                    Text("Share media").font(.subheadline.bold()).foregroundStyle(Ink.accent).frame(minHeight: 44)
                }.buttonStyle(.plain)
                ActionLink("Remove attachment") { self.pick = nil }.disabled(busy)
            }
            MediaPickerActions(movies: true) { pick = $0 }.disabled(busy)
            if pick == nil { ActionLink("Create a listed video on this device") { nav.push(.videoStage) } }
            TextField("Write a caption", text: $caption, axis: .vertical).lineLimit(2...6).entryStyle().disabled(busy)
            Text("Saved posts go into your private review outbox on this device.").hint()
            if let problem { Text(problem).hint() }
            Button(busy ? "Saving…" : "Save to outbox") {
                guard !busy, let pick, !caption.trimmed.isEmpty else { problem = "Choose a photo or clip and add a caption."; return }
                busy = true
                let text = String(caption.trimmed.prefix(1200))
                writer = Task {
                    let ok = await library.attach(pick) { media in
                        library.edit { $0.posts.insert(SleevePost(caption: text, media: media), at: 0); $0.drafts["post.caption"] = nil }
                    }
                    busy = false
                    if ok { caption = ""; self.pick = nil; nav.replaceTop(with: .outbox) }
                    else { problem = library.notice ?? "The post could not be saved." }
                }
            }.buttonStyle(ConsoleButton()).disabled(busy)
        }
        .onAppear { if openedBy != library.actorID { openedBy = library.actorID; caption = library.mine.drafts["post.caption"] ?? "" } }
        .onDisappear {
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
        Page("Studio outbox") {
            GlyphButton(name: "plus", label: "New post") { nav.push(.publish) }
        } content: {
            if library.mine.posts.isEmpty { EmptyMessage(title: "No saved posts", detail: "Add a photo or record a clip to create your first private post.") }
            ForEach(library.mine.posts) { post in
                Button { nav.push(.post(post.id)) } label: {
                    HStack(spacing: 13) {
                        MediaArtwork(url: MediaCabinet.url(post.media, poster: post.media.kind == .movie), plate: "Sleeve-tape", missing: true)
                            .frame(width: 58, height: 65).clipShape(RoundedRectangle(cornerRadius: 6))
                        VStack(alignment: .leading, spacing: 4) { Text(post.caption).lineLimit(2); Text("Private post").hint() }
                        Spacer()
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                Divider().overlay(Ink.rule)
            }
        }
    }
}

struct PrivatePostPage: View {
    let id: UUID
    @EnvironmentObject private var library: StudioLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var change = ""
    @State private var confirm = false
    var body: some View {
        Page("Your post") {
            if let post = library.mine.posts.first(where: { $0.id == id }) {
                PrivateMedia(attachment: post.media)
                Text("Saved in your private outbox").hint()
                if let file = MediaCabinet.url(post.media) {
                    ShareLink(item: file, message: Text(post.caption)) {
                        Text("Share media").font(.subheadline.bold()).foregroundStyle(Ink.accent).frame(minHeight: 44)
                    }.buttonStyle(.plain)
                }
                if editing {
                    TextField("Caption", text: $change, axis: .vertical).entryStyle()
                    ActionLink("Save caption") {
                        guard !change.trimmed.isEmpty else { return }
                        if library.edit({ book in
                            guard let i = book.posts.firstIndex(where: { $0.id == id }) else { return }
                            book.posts[i].caption = String(change.trimmed.prefix(1200))
                        }) { editing = false }
                    }.disabled(change.trimmed.isEmpty)
                    ActionLink("Cancel edit") { editing = false }
                } else {
                    Text(post.caption)
                    ActionLink("Edit caption") { change = post.caption; editing = true }
                }
                ActionLink(confirm ? "Confirm deletion" : "Delete post") {
                    if confirm {
                        if library.edit({ $0.posts.removeAll { $0.id == id } }) { MediaCabinet.discard(post.media); dismiss() }
                    } else { confirm = true }
                }
                if confirm { ActionLink("Keep post") { confirm = false } }
            } else { EmptyMessage(title: "Post unavailable", detail: "Return to your outbox to choose another post.") }
        }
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
            MediaPickerActions { candidate = $0 }.disabled(busy)
            if let pick = candidate {
                MediaArtwork(url: pick.file, plate: "PortraitPlate", fit: true).frame(height: 160)
                FlowChoices {
                    ActionLink(busy ? "Saving…" : "Save to album") {
                        guard !busy else { return }
                        busy = true
                        writer = Task {
                            let saved = await library.attach(pick) { item in library.edit { $0.album.insert(item, at: 0) } }
                            if saved { candidate = nil }
                            busy = false
                        }
                    }
                    ActionLink("Discard selection") { candidate = nil }
                }.disabled(busy)
            }
            if library.mine.album.isEmpty { EmptyMessage(title: "Your album is empty", detail: "Keep private photos here from the camera or library.") }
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
                    SectionName(day == .distantPast ? "Earlier photos" : day.formatted(date: .long, time: .omitted))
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
                                        if selecting { Text(marked.contains(item.id) ? "Selected" : "Select").font(.caption).padding(4).background(Ink.ground) }
                                    }.clipShape(RoundedRectangle(cornerRadius: 6)).contentShape(Rectangle())
                            }.accessibilityLabel(selecting ? "Select album photo" : "Open album photo")
                                .accessibilityAddTraits(marked.contains(item.id) ? .isSelected : []).buttonStyle(.plain)
                        }
                    }
                }
            }
        }.studioSheet(item: $selected) { item in AlbumPhoto(item: item) }
        .onDisappear { writer?.cancel() }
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
