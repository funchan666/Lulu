import SwiftUI

struct BulletinPage: View {
    let id: String
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    private struct Article: Identifiable { let id: String; let title: String; let copy: String }
    private let articles = [
        Article(id: "welcome", title: "Getting your first room ready", copy: "From Rooms, tap the plus button to set a topic, cover and seats. Open the room’s running order to plan your first take. You can return to saved orders from Me."),
        Article(id: "privacy", title: "Who can see your studio?", copy: "Your album, outbox and drafts belong to this account. You choose whether to list your profile and rooms. Two accounts on this device can exchange messages once they follow each other.")
    ]
    var body: some View {
        Page(id == "index" ? "Studio news" : "Message detail") {
            if id == "index" {
                ForEach(articles) { article in RowAction(title: article.title, detail: "Studio guide") { nav.push(.bulletin(article.id)) } }
            } else if let article = articles.first(where: { $0.id == id }) {
                SectionName(article.title)
                Text(article.copy).lineSpacing(4)
            } else if let event = library.mine.events.first(where: { $0.id.uuidString == id && ($0.actor.map { !library.hasBlock($0) } ?? true) }) {
                Text(event.date.formatted(date: .long, time: .shortened)).hint()
                Text(event.text).font(.headline)
                if let person = event.actor { ActionLink("View profile") { nav.push(.host(person)) } }
            } else { Text("This message is unavailable.").hint() }
        }
    }
}
