import SwiftUI

struct WalletPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var coins: CoinCounter
    @EnvironmentObject private var nav: DeskNavigation
    @State private var rules = false
    var body: some View {
        Page("Wallet") {
            VStack(alignment: .leading, spacing: 4) {
                Text(library.mine.balanceLabel).font(Ink.title(40))
                ActionLink("Open ledger") { nav.push(.ledger) }
            }
            if !library.mine.coins.contains(where: { $0.id == "welcome-studio-credit" }) {
                RowAction(title: "Welcome credit", detail: "Collect 12 studio coins") {
                    library.edit { book in
                        guard !book.coins.contains(where: { $0.id == "welcome-studio-credit" }) else { return }
                        book.coins.append(CoinEntry(id: "welcome-studio-credit", delta: 12, reason: "Welcome credit"))
                        book.events.append(DeskEvent(text: "You collected 12 welcome coins.", actor: nil))
                    }
                }
            }
            ActionLink(rules ? "Hide wallet guide" : "Wallet guide") { rules.toggle() }
            if rules { Text("Collect the welcome credit once per account, check in for 5 coins a day or buy a pack at Apple’s displayed price. Coins pay for sleeve stamps. Your ledger records each change. Restore asks Apple about eligible transactions.").hint() }
            SectionName("Coin packs")
            if coins.loading { Text("Loading Apple prices…").hint() }
            ForEach(coins.offers) { offer in
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(offer.coins.formatted()) coins").font(.headline)
                        if let bonus = offer.bonusCoins, bonus > 0, bonus < offer.coins {
                            Text("\(offer.coins - bonus) base + \(bonus) bonus").hint()
                        }
                    }
                    Spacer()
                    if let product = coins.products[offer.productID] {
                        Button(product.displayPrice) { Task { await coins.purchase(offer) } }
                            .buttonStyle(ConsoleButton()).disabled(coins.purchasing)
                    } else { Text("Unavailable").hint() }
                }.frame(minHeight: 44)
                Divider().overlay(Ink.rule)
            }
            if let status = coins.status { Text(status).hint() }
            if coins.purchasing { Text("Waiting for Apple…").hint() }
            FlowChoices {
                if coins.offers.contains(where: { !$0.productID.isEmpty }) {
                    ActionLink("Refresh prices") { Task { await coins.fetch() } }
                }
                ActionLink("Restore purchases") { Task { await coins.restore() } }
                    .disabled(coins.purchasing || !coins.offers.contains(where: { !$0.productID.isEmpty }))
                ActionLink("Sleeve stamp shop") { nav.push(.shop) }
            }
        }.task { await coins.fetch() }
    }
}

struct LedgerPage: View {
    @EnvironmentObject private var library: StudioLibrary
    var body: some View {
        Page("Coin ledger") {
            if library.mine.coins.isEmpty { EmptyMessage(title: "No entries yet", detail: "Check in or collect a sleeve stamp to start your ledger.") }
            ForEach(library.mine.coins.reversed()) { entry in
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.reason).font(.headline)
                        Text(entry.date.formatted(date: .abbreviated, time: .shortened)).hint()
                    }
                    Spacer()
                    Text((entry.delta >= 0 ? "+" : "") + String(entry.delta)).monospacedDigit()
                }
                Divider().overlay(Ink.rule)
            }
        }
    }
}

struct StampShop: View {
    var bag = false
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var nav: DeskNavigation
    @State private var purchase: RoomStamp?
    @State private var quantity = 1
    @State private var reviewing = false
    @State private var receiptID = UUID()
    @State private var buyer: String?
    @State private var feedback: String?
    var body: some View {
        let catalog = RoomStamp.allCases.filter { !bag || library.mine.stamps[$0.id, default: 0] > 0 }
        Page(bag ? "Stamp bag" : "Stamp shop") {
            RowAction(title: "Wallet", detail: library.mine.balanceLabel) { nav.push(.wallet) }
            ActionLink(bag ? "Browse shop" : "Open stamp bag") { nav.push(bag ? .shop : .bag) }
            if catalog.isEmpty { EmptyMessage(title: "Your bag is empty", detail: "Collect a stamp in the shop to use it in a room.") }
            ForEach(catalog) { stamp in
                HStack(spacing: 12) {
                    Image(stamp.artwork).resizable().scaledToFill().frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 7)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(stamp.name).font(.headline)
                        Text("\(library.mine.stamps[stamp.id, default: 0]) in your bag").hint()
                    }
                    Spacer()
                    if !bag { ActionLink(stamp.cost == 0 ? "Free" : "\(stamp.cost) coins") { purchase = stamp; quantity = 1; reviewing = false; feedback = nil } }
                }
                Divider().overlay(Ink.rule)
            }
            if bag && !catalog.isEmpty { RowAction(title: "Find a room to give a stamp") { nav.push(.roomDirectory(nil)) } }
            if let item = purchase {
                SectionName(item.name)
                if !reviewing { NumberAdjuster(title: "Quantity", value: $quantity, bounds: 1...99) }
                let cost = item.cost * quantity
                Text("\(quantity) stamps · \(cost) coins").hint()
                if cost > 0 && cost > library.mine.balance { Text("Insufficient coins.").hint(); ActionLink("Open wallet") { nav.push(.wallet) } }
                FlowChoices {
                    ActionLink(reviewing ? "Confirm purchase" : "Review purchase") {
                        if reviewing {
                            if buyer == library.actorID, library.buyStamp(item, quantity: quantity, receipt: receiptID) { feedback = "\(quantity) × \(item.name) added to your bag."; purchase = nil }
                        } else { receiptID = UUID(); buyer = library.actorID; reviewing = true }
                    }.disabled(cost > 0 && cost > library.mine.balance)
                    ActionLink("Cancel") { purchase = nil; reviewing = false }
                }
            }
            if let feedback { Text(feedback).hint() }
        }
    }
}
