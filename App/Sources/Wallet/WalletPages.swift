import StoreKit
import SwiftUI

struct WalletPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var coins: CoinCounter
    @EnvironmentObject private var nav: DeskNavigation
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var guideOpen = false

    var body: some View {
        let available = coins.offers.filter { coins.products[$0.storeProductID] != nil }
        Page("Wallet") {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .bottom, spacing: 12) {
                    CoinBalanceSummary()
                    Spacer()
                    transactions
                }
                VStack(alignment: .leading, spacing: 4) { CoinBalanceSummary(); transactions }
            }
            Divider().overlay(Ink.rule)
            VStack(alignment: .leading, spacing: 6) {
                SectionName("Where to spend coins")
                ActionLink("Frame press") { nav.push(.framePress(nil)) }
                Text("The first saved contact sheet from each video costs \(FramePress.firstPrintCost) coins. Previewing and printing the same clip again are free.").hint()
                Text("AI suggestions").font(.subheadline.bold()).padding(.top, 6)
                Text("AI Topics costs \(CreatorTopic.suggestionCost) coins per saved AI result, including captions, shot lists and conversation starters. Opening a saved result is free.").hint()
                Button { nav.push(.shop) } label: {
                    HStack {
                        Text("Stamp shop").font(.subheadline.bold())
                        Glyph(name: "back", size: 10).rotationEffect(.degrees(180))
                    }.foregroundStyle(Ink.link).frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(PaperPress()).accessibilityHint("Browse stamps and prices")
                let prices = RoomStamp.allCases.map(\.cost).filter { $0 > 0 }
                if let low = prices.min(), let high = prices.max() {
                    Text("Paid stamps cost \(low)–\(high) coins each. Free stamps are marked in the shop.").hint()
                }
                Text("Video stage gifts").font(.subheadline.bold()).padding(.top, 6)
                Text("On a stage that accepts gifts, open Room options → Give a stamp. Choose Wallet to pay for the gift, or Bag to use stamps you already own at no extra cost.").hint()
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionName("Coin packs")
                if coins.loading && available.isEmpty {
                    ResourceActivity("Loading App Store prices…")
                } else if !available.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(available) { offer in
                            if offer.id != available.first?.id { Divider().overlay(Ink.rule.opacity(0.6)) }
                            pack(offer)
                        }
                    }.padding(.horizontal, 14).paperCard(radius: 14, edge: .clear)
                }
                if let issue = coins.catalogIssue { Text(issue).hint() }
                if let status = coins.status { Text(status).hint() }
                if coins.purchasing { ResourceActivity("Waiting for Apple…") }
                FlowChoices {
                    ActionLink("Refresh prices") { coins.fetch() }
                        .disabled(coins.loading || coins.purchasing)
                    ActionLink("Check unfinished purchases") { Task { await coins.reconcilePurchases() } }
                        .disabled(coins.purchasing)
                }
            }.padding(.top, 6)
            if !library.mine.coins.contains(where: { $0.id == "welcome-studio-credit" }) {
                RowAction(title: "Welcome credit", detail: "Collect 12 studio coins") {
                    library.edit { book in
                        guard !book.coins.contains(where: { $0.id == "welcome-studio-credit" }) else { return }
                        book.coins.append(CoinEntry(id: "welcome-studio-credit", delta: 12, reason: "Welcome credit"))
                        book.events.append(DeskEvent(text: "You collected 12 welcome coins.", actor: nil))
                    }
                }
            }
            Button { guideOpen.toggle() } label: {
                Text(guideOpen ? "Hide wallet guide" : "Wallet guide")
                    .font(.footnote.weight(.semibold)).foregroundStyle(Ink.link).frame(minHeight: 44)
            }.buttonStyle(PaperPress()).accessibilityValue(guideOpen ? "Expanded" : "Collapsed")
            if guideOpen {
                Text("Daily check-ins earn 5 coins. You can collect the 12-coin welcome credit once. Open Transactions to see purchases, spending and refunds. Check unfinished purchases retries delivery of paid coins.").hint()
            }
        }.task { coins.fetch() }
    }

    private var transactions: some View {
        Button { nav.push(.ledger) } label: {
            Text("Transactions").font(.subheadline.weight(.semibold)).foregroundStyle(Ink.link)
                .frame(minHeight: 44)
        }.buttonStyle(PaperPress())
    }

    @ViewBuilder private func pack(_ offer: StudioCoinPack) -> some View {
        if let product = coins.products[offer.storeProductID] {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(offer.creditedCoins.formatted()) coins").font(.headline).monospacedDigit()
                }.frame(maxWidth: .infinity, alignment: .leading)
                Button { coins.purchase(offer) } label: {
                    Text(product.walletPrice).font(.subheadline.weight(.semibold))
                        .foregroundStyle(Ink.link).padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Ink.link.opacity(0.09), in: Capsule())
                        .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(PaperPress()).disabled(coins.purchasing || coins.loading)
                    .accessibilityLabel("Buy " + offer.creditedCoins.formatted() + " coins for " + product.walletPrice)
            }.padding(.vertical, 6)
        }
    }
}

private struct CoinBalanceSummary: View {
    @EnvironmentObject private var library: StudioLibrary

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Coin balance").font(.subheadline).foregroundStyle(Ink.subtle)
            Text(library.mine.preference("hideBalance") ? "Hidden" : library.mine.balance.formatted())
                .font(.largeTitle.weight(.semibold)).monospacedDigit()
        }.accessibilityElement(children: .combine)
    }
}

struct LedgerPage: View {
    @EnvironmentObject private var library: StudioLibrary
    var body: some View {
        Page("Coin ledger") {
            CoinBalanceSummary()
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
            Text(bag ? "Using a stamp from your bag costs one stamp and no coins." : "Prices are per stamp. You’ll see the total before you confirm.").hint()
            ActionLink(bag ? "Browse shop" : "Open stamp bag") { nav.push(bag ? .shop : .bag) }
            if catalog.isEmpty { EmptyMessage(title: "Your bag is empty", detail: "Pick a stamp in the shop to add it to your bag.") }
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
                        Text("\(quantity) × \(item.cost) coins each · \(cost) coins total").hint()
                        if cost > 0 && cost > library.mine.balance { Text("Insufficient coins.").hint(); ActionLink("Open wallet") { nav.push(.wallet) } }
                        FlowChoices {
                            ActionLink(reviewing ? (cost == 0 ? "Add for free" : "Spend \(cost) coins") : "Review purchase") {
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
            if let feedback { Text(feedback).hint() }
        }
    }
}
