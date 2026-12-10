import SwiftUI

struct PublicPictures: View {
    let hostID: String
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @State private var selected = 0
    @State private var report: ReportTarget?
    @State private var photoReference = ""
    @State private var block = false
    private struct Picture: Identifiable { let id: String; let title: String; let url: URL?; let plate: String }

    private func pictures(_ host: HostCard) -> [Picture] {
        var result: [Picture] = []
        if let member = library.archive.members[host.id] {
            if member.card.discoverable, let avatar = member.card.avatar {
                result.append(Picture(id: "avatar-" + avatar.file, title: "Profile photo", url: MediaCabinet.url(avatar), plate: "PortraitPlate"))
            }
        } else {
            result.append(Picture(id: "portrait", title: host.name, url: lineup.object(host.portrait), plate: "PortraitPlate"))
            for key in host.gallery ?? [] where key != host.portrait && !result.contains(where: { $0.id == key }) {
                result.append(Picture(id: key, title: host.name, url: lineup.object(key), plate: "PortraitPlate"))
            }
        }
        for program in library.programs(in: lineup.list) where program.hostID == host.id {
            let booth = library.visibleBooths().first { $0.id == program.id }
            if let booth, !booth.listed || library.archive.members[host.id]?.card.discoverable != true { continue }
            let local = booth?.cover.flatMap { MediaCabinet.url($0) } ?? booth?.performance.flatMap { MediaCabinet.url($0, poster: true) }
            if booth != nil && local == nil { continue }
            let cover = local ?? lineup.object(program.cover)
            if let cover, result.contains(where: { $0.url == cover }) { continue }
            result.append(Picture(id: "cover-" + program.id, title: program.title, url: cover, plate: program.sleeve.artwork))
        }
        return result
    }

    var body: some View {
        Page("Public photos") {
            if let host = library.host(hostID, in: lineup.list) {
                let entries = pictures(host)
                if entries.isEmpty { EmptyMessage(title: "No public photos", detail: "A shared profile photo and covers for listed programs appear here.") }
                else {
                    let i = min(selected, entries.count - 1)
                    let picture = entries[i]
                    Color.clear.aspectRatio(0.95, contentMode: .fit).overlay {
                        TabView(selection: $selected) {
                            ForEach(Array(entries.enumerated()), id: \.element.id) { index, image in
                                MediaArtwork(url: image.url, plate: image.plate, missing: image.url == nil, fit: true).tag(index)
                            }
                        }.tabViewStyle(.page(indexDisplayMode: .never))
                    }
                    if entries.count > 1 {
                        ScrollView(.horizontal) {
                            HStack(spacing: 7) {
                                ForEach(Array(entries.enumerated()), id: \.element.id) { n, thumb in
                                    Button { selected = n } label: {
                                        MediaArtwork(url: thumb.url, plate: thumb.plate, missing: thumb.url == nil)
                                            .frame(width: 54, height: 54).clipShape(RoundedRectangle(cornerRadius: 5))
                                    }.buttonStyle(.plain).accessibilityLabel("Photo \(n + 1), \(thumb.title)")
                                    .accessibilityAddTraits(n == i ? .isSelected : [])
                                }
                            }
                        }.scrollIndicators(.hidden)
                    }
                    Text(picture.title).font(.headline)
                    FlowChoices {
                        Text("\(i + 1) / \(entries.count)").hint()
                        ActionLink("Previous") { selected = max(i - 1, 0) }.disabled(i == 0)
                        ActionLink("Next") { selected = min(i + 1, entries.count - 1) }.disabled(i == entries.count - 1)
                    }
                    let key = hostID + "/" + picture.id
                    let liked = library.mine.likedPhotos?.contains(key) == true
                    FlowChoices {
                        ActionLink(liked ? "Unlike photo" : "Like photo") {
                            library.edit { book in
                                var items = book.likedPhotos ?? []
                                if !items.insert(key).inserted { items.remove(key) }
                                book.likedPhotos = items
                            }
                        }
                        if hostID != library.actorID {
                            ActionLink(library.mine.follows.contains(hostID) ? "Unfollow" : "Follow") { library.follow(hostID) }
                            ActionLink("Report photo") { photoReference = "Photo: " + picture.id + " · " + picture.title; report = .host(hostID) }
                            ActionLink("Block") { block = true }
                        }
                    }
                }
            } else { Text("Profile unavailable.").hint() }
        }.studioSheet(item: $report) { ReportPanel(target: $0, context: photoReference) }
        .studioSheet(isPresented: $block) { BlockPerson(id: hostID) }
    }
}
