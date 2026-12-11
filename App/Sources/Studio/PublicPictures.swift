import SwiftUI

struct PublicPictures: View {
    let hostID: String
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var lineup: LineupDesk
    @State private var selection: String?
    @State private var report: ReportTarget?
    @State private var photoReference = ""
    @State private var block = false
    struct Picture: Identifiable { let id: String; let title: String; let url: URL?; let plate: String }

    init(hostID: String, initialPhoto: String? = nil) {
        self.hostID = hostID
        _selection = State(initialValue: initialPhoto)
    }

    @MainActor static func pictures(_ host: HostCard, library: StudioLibrary, lineup: LineupDesk) -> [Picture] {
        var result: [Picture] = []
        if let member = library.archive.members[host.id] {
            if member.card.discoverable, let avatar = member.card.avatar {
                result.append(Picture(id: "avatar-" + avatar.file, title: "Profile photo", url: MediaCabinet.url(avatar), plate: "PortraitPlate"))
            }
        } else {
            if let url = lineup.artworkURL(host.portrait ?? host.avatar) {
                result.append(Picture(id: "portrait", title: host.name, url: url, plate: "PortraitPlate"))
            }
            for key in host.gallery ?? [] where key != host.portrait && !result.contains(where: { $0.id == key }) {
                if let url = lineup.artworkURL(key) { result.append(Picture(id: key, title: host.name, url: url, plate: "PortraitPlate")) }
            }
        }
        let booths = library.visibleBooths().filter { $0.program.hostID == host.id }
        for program in library.programs(in: lineup.list) where program.hostID == host.id {
            let booth = booths.first { $0.id == program.id }
            if let booth, !booth.listed || library.archive.members[host.id]?.card.discoverable != true { continue }
            let local = booth?.cover.flatMap { MediaCabinet.url($0) } ?? booth?.performance.flatMap { MediaCabinet.url($0, poster: true) }
            if booth != nil && local == nil { continue }
            let cover = local ?? lineup.artworkURL(program.cover)
            guard let cover, !result.contains(where: { $0.url == cover }) else { continue }
            result.append(Picture(id: "cover-" + program.id, title: program.title, url: cover, plate: program.sleeve.artwork))
        }
        return result
    }

    var body: some View {
        Page("Public photos") {
            if let host = library.host(hostID, in: lineup.list) {
                let entries = Self.pictures(host, library: library, lineup: lineup)
                if entries.isEmpty { EmptyMessage(title: "No public photos", detail: "A shared profile photo and covers for listed programs appear here.") }
                else {
                    let i = entries.firstIndex { $0.id == selection } ?? 0
                    let picture = entries[i]
                    Color.clear.aspectRatio(0.95, contentMode: .fit).overlay {
                        TabView(selection: Binding(get: { picture.id }, set: { selection = $0 })) {
                            ForEach(entries) { image in
                                MediaArtwork(url: image.url, plate: image.plate, missing: image.url == nil, fit: true).tag(image.id)
                            }
                        }.tabViewStyle(.page(indexDisplayMode: .never))
                    }
                    if entries.count > 1 {
                        ScrollView(.horizontal) {
                            HStack(spacing: 7) {
                                ForEach(Array(entries.enumerated()), id: \.element.id) { n, thumb in
                                    Button { selection = thumb.id } label: {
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
                        ActionLink("Previous") { selection = entries[max(i - 1, 0)].id }.disabled(i == 0)
                        ActionLink("Next") { selection = entries[min(i + 1, entries.count - 1)].id }.disabled(i == entries.count - 1)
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
            } else if !lineup.catalogReady || lineup.issue != nil {
                DirectoryState(activity: "Loading photos…")
            } else { Text("Profile unavailable.").hint() }
        }.studioSheet(item: $report) { ReportPanel(target: $0, context: photoReference) }
        .studioSheet(isPresented: $block) { BlockPerson(id: hostID) }
    }
}
