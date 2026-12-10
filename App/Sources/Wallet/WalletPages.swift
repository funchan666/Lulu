import SwiftUI

struct WalletPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var coins: CoinCounter
    @EnvironmentObject private var nav: DeskNavigation
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var rules = false
    var body: some View {
        Page("Wallet", actions: {
            ActionLink("Transactions") { nav.push(.ledger) }
        }) {
            CoinBalanceCard()
            VStack(alignment: .leading, spacing: 4) {
                SectionName("Coin packs")
                Text("Use coins in the stamp shop to collect stamps for posts, or in a room to send a host a gift.")
                    .font(.subheadline).foregroundStyle(Ink.subtle).fixedSize(horizontal: false, vertical: true)
                ActionLink("Browse stamp shop", icon: .save) { nav.push(.shop) }
            }
            if coins.offers.isEmpty && coins.loading { Text("Loading coin packs…").hint() }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 270 : 148), spacing: 10)], alignment: .leading, spacing: 10) {
                ForEach(coins.offers) { offer in pack(offer) }
            }
            if let status = coins.status { Text(status).hint() }
            if coins.purchasing { Text("Waiting for Apple…").hint() }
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
            if rules { Text("Collect the welcome credit once per account, check in for 5 coins a day or buy a pack at Apple’s displayed price. Your ledger records each change. Restore asks Apple about eligible transactions.").hint() }
            FlowChoices {
                ActionLink("Refresh prices") { Task { await coins.fetch() } }.disabled(coins.loading || coins.purchasing)
                ActionLink("Restore purchases") { Task { await coins.restore() } }
                    .disabled(coins.purchasing)
            }
        }.task { await coins.fetch() }
    }
    private func pack(_ offer: CoinOffer) -> some View {
        let product = coins.products[offer.productID]
        let illustration: String
        switch offer.coins {
        case ..<200: illustration = "TokenSingle"
        case ..<500: illustration = "TokenStack"
        case ..<1000: illustration = "TokenBox"
        default: illustration = "TokenEnvelope"
        }
        return VStack(alignment: .leading, spacing: 0) {
            Color.clear.aspectRatio(1.75, contentMode: .fit)
                .overlay { StudioArt(name: illustration) }.clipped().accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text("\(offer.coins.formatted()) coins").font(.system(.title3, design: .rounded).bold())
                    .monospacedDigit().fixedSize(horizontal: false, vertical: true)
            if let bonus = offer.bonusCoins, bonus > 0, bonus < offer.coins {
                Text("\(offer.coins - bonus) + \(bonus) bonus").font(.caption).foregroundStyle(Ink.subtle)
            }
            Divider().overlay(Ink.rule)
            if let product {
                Button {
                    Task { await coins.purchase(offer) }
                } label: {
                    HStack {
                        Text(product.displayPrice).font(.headline)
                        Spacer(minLength: 4)
                        Glyph(name: "back", size: 12).rotationEffect(.degrees(180))
                    }.padding(.horizontal, 10).frame(minHeight: 44)
                        .foregroundStyle(Ink.onAccent).background(Ink.accent, in: RoundedRectangle(cornerRadius: 11))
                }.buttonStyle(PaperPress()).disabled(coins.purchasing)
                    .accessibilityLabel("Buy " + offer.coins.formatted() + " coins for " + product.displayPrice)
            } else {
                Text(coins.loading ? "Checking price…" : "Unavailable")
                    .font(.caption.weight(.semibold)).foregroundStyle(Ink.subtle)
                    .padding(.top, 4)
            }
            }.padding(11)
        }.frame(maxWidth: .infinity, alignment: .topLeading)
            .paperCard(radius: 16, edge: Ink.rule.opacity(0.60))
    }

}

private struct CoinBalanceCard: View {
    @EnvironmentObject private var library: StudioLibrary
    @ScaledMetric(relativeTo: .largeTitle) private var amountSize: CGFloat = 48
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Coin balance").font(.headline).foregroundStyle(.white)
            Text(library.mine.preference("hideBalance") ? "Hidden" : library.mine.balance.formatted())
                .font(.system(size: amountSize, weight: .heavy, design: .rounded))
                .foregroundStyle(.white).monospacedDigit()
                .shadow(color: Ink.ground, radius: 2)
        }.padding(20).frame(maxWidth: .infinity, minHeight: 146, alignment: .leading)
            .background {
                StudioArt(name: "CoinPress").accessibilityHidden(true)
                    .overlay { LinearGradient(colors: [Ink.mediaShade.opacity(0.75), .clear], startPoint: .leading, endPoint: .trailing) }
            }
            .paperCard(radius: 21, edge: Ink.rule.opacity(0.55))
    }
}

struct LedgerPage: View {
    @EnvironmentObject private var library: StudioLibrary
    var body: some View {
        Page("Coin ledger") {
            CoinBalanceCard()
            SectionName("Transactions")
            if library.mine.coins.isEmpty { EmptyMessage(title: "No entries yet", detail: "Collect your welcome coins or check in to see your first entry.") }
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
                    StudioArt(name: stamp.artwork).frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 7)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(stamp.name).font(.headline)
                        Text("\(library.mine.stamps[stamp.id, default: 0]) in your bag").hint()
                    }
                    Spacer()
                    if !bag { ActionLink(stamp.cost == 0 ? "Free" : "\(stamp.cost) coins") { purchase = stamp; quantity = 1; reviewing = false; feedback = nil } }
                }
                if let item = purchase, item == stamp {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionName("Review " + item.name)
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
                    }.padding(14).frame(maxWidth: .infinity, alignment: .leading).paperCard()
                }
                Divider().overlay(Ink.rule)
            }
            if bag && !catalog.isEmpty { RowAction(title: "Find a room to give a stamp") { nav.push(.roomDirectory(nil)) } }
            if let feedback { Text(feedback).hint() }
        }
    }
}
