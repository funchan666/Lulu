import SwiftUI

struct BulletinPage: View {
    let id: String
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    private struct Article: Decodable, Identifiable { let id: String; let title: String; let copy: String }
    @State private var articles: [Article] = []
    @State private var attempt = 0
    @State private var loading = true
    @State private var failed = false
    private var isGuide: Bool { UUID(uuidString: id) == nil }

    var body: some View {
        Page(id == "index" ? "Studio news" : "Message detail") {
            if isGuide && loading {
                ResourceActivity("Loading studio guide…")
            } else if isGuide && failed {
                ActionLink("Reload studio guide") { attempt += 1 }
            } else if id == "index" {
                ForEach(articles) { article in RowAction(title: article.title, detail: "Studio guide") { nav.push(.bulletin(article.id)) } }
            } else if let article = articles.first(where: { $0.id == id }) {
                VStack(alignment: .leading, spacing: 14) {
                    StudioArt(name: "InboxBell", fit: true).frame(width: 44, height: 48).accessibilityHidden(true)
                    Text(article.title).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                    Text(article.copy).font(.body).lineSpacing(5).textSelection(.enabled)
                }.padding(18).frame(maxWidth: .infinity, alignment: .leading).paperCard(radius: 16, edge: .clear)
            } else if let event = library.mine.events.first(where: { $0.id.uuidString == id && ($0.actor.map { !library.hasBlock($0) } ?? true) }) {
                VStack(alignment: .leading, spacing: 10) {
                    StudioArt(name: "InboxBell", fit: true).frame(width: 36, height: 40).accessibilityHidden(true)
                    Text(event.date.formatted(date: .long, time: .shortened)).font(.caption).foregroundStyle(Ink.subtle)
                    Text(event.text).font(.title3.weight(.semibold)).textSelection(.enabled)
                }.padding(18).frame(maxWidth: .infinity, alignment: .leading).paperCard(radius: 16, edge: .clear)
                if let person = event.actor { ActionLink("View profile") { nav.push(.host(person)) } }
            } else { Text("This message is unavailable.").hint() }
        }.task(id: attempt) {
            guard isGuide else { return }
            articles = []
            loading = true
            failed = false
            do {
                let url = StudioConfiguration.editorialRoot.appendingPathComponent("studio-guides.json")
                let data = try await StudioHTTP.bytes(at: url)
                let updated = try JSONDecoder().decode([Article].self, from: data)
                try Task.checkCancellation()
                articles = updated
            } catch {
                guard !Task.isCancelled else { return }
                failed = true
            }
            loading = false
        }
    }
}
