import SwiftUI

struct BulletinPage: View {
    let id: String
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    private struct Article: Identifiable { let id: String; let title: String; let copy: String }
    private let articles = [
        Article(id: "welcome", title: "Getting your first room ready", copy: "From Rooms, tap the plus button to set a topic, cover and seats. Open the room’s running order to plan your first take. You can return to saved orders from Me."),
        Article(id: "privacy", title: "Who can see your studio?", copy: "You choose whether to list your profile and rooms. Your album, outbox and drafts stay private. People using accounts on the same iPhone can message each other once both follow back.")
    ]
    var body: some View {
        Page(id == "index" ? "Studio news" : "Message detail") {
            if id == "index" {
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
        }
    }
}
