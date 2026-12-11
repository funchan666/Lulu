import SwiftUI

struct WalletPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @EnvironmentObject private var coins: CoinCounter
    @EnvironmentObject private var nav: DeskNavigation
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var guideOpen = false

    @State private var selectedPackID: String?

    var body: some View {
        Page("Wallet") {
            balanceBanner
            VStack(alignment: .leading, spacing: 10) {
                Text("Coin packs").font(Ink.sectionHeading).accessibilityAddTraits(.isHeader)
                ForEach(coins.offers) { offer in
                    pack(offer)
                    if selectedPackID == offer.id, let status = coins.status { Text(status).hint() }
                }
                if selectedPackID == nil, let status = coins.status { Text(status).hint() }
            }
            coinUses
            if !library.mine.coins.contains(where: { $0.id == "welcome-studio-credit" }) {
                RowAction(title: "Welcome credit", detail: "Collect 12 studio coins") {
                    library.edit { book in
                        guard !book.coins.contains(where: { $0.id == "welcome-studio-credit" }) else { return }
                        book.coins.append(CoinEntry(id: "welcome-studio-credit", delta: 12, reason: "Welcome credit"))
                        book.events.append(DeskEvent(text: "You collected 12 welcome coins.", actor: nil))
                    }
                }
            }
            ActionLink("Check unfinished purchases") { selectedPackID = nil; Task { await coins.reconcilePurchases() } }
                .disabled(coins.busy)
            Button { guideOpen.toggle() } label: {
                Text(guideOpen ? "Hide wallet guide" : "Wallet guide")
                    .font(.footnote.weight(.semibold)).foregroundStyle(Ink.link).frame(minHeight: 44)
            }.buttonStyle(PaperPress()).accessibilityValue(guideOpen ? "Expanded" : "Collapsed")
            if guideOpen {
                Text("Daily check-ins earn 5 coins. You can collect the 12-coin welcome credit once. Open Transactions to see purchases, spending and refunds. Check unfinished purchases retries delivery of paid coins.").hint()
            }
        }.onDisappear { coins.cancelPriceLookup() }
        .onChange(of: library.actorID) { _, _ in coins.cancelPriceLookup() }
    }

    private var balanceBanner: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Coin balance").font(Ink.supporting).foregroundStyle(.white.opacity(0.85))
            Text(library.mine.preference("hideBalance") ? "Hidden" : library.mine.balance.formatted())
                .font(.largeTitle.bold()).monospacedDigit()
            Button { nav.push(.ledger) } label: {
                HStack(spacing: 6) {
                    Text("Transactions").font(Ink.compactAction)
                    Glyph(name: "back", size: 10).rotationEffect(.degrees(180))
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(PaperPress())
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            GeometryReader { bounds in
                ZStack(alignment: .trailing) {
                    Ink.mediaShade
                    StudioArt(name: "CoinPress")
                        .frame(width: bounds.size.width * 0.52, height: bounds.size.height)
                        .clipped()
                        .mask(LinearGradient(colors: [.clear, .black, .black], startPoint: .leading, endPoint: .trailing))
                        .opacity(typeSize.isAccessibilitySize ? 0.2 : 0.8)
                }
            }.accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var coinUses: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Where to spend coins").font(Ink.sectionHeading).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 10) {
                Button { nav.push(.framePress(nil)) } label: {
                    spendLabel("Frame press", detail: "\(FramePress.firstPrintCost) coins for the first sheet from a clip. Previews and reprints are free.", opensPage: true)
                }.buttonStyle(PaperPress())
                Divider()
                spendLabel("AI suggestions", detail: "\(CreatorTopic.suggestionCost) coins per saved suggestion. Reopen it anytime for free.")
                Divider()
                let prices = RoomStamp.allCases.map(\.cost).filter { $0 > 0 }
                if let low = prices.min(), let high = prices.max() {
                    Button { nav.push(.shop) } label: {
                        spendLabel("Stamp shop", detail: "Paid stamps cost \(low)–\(high) coins each. Free stamps are marked in the shop.", opensPage: true)
                    }.buttonStyle(PaperPress())
                    Divider()
                }
                spendLabel("Give a stamp", detail: "Add a stamp to a video stage host’s collection. Use coins or a stamp from your bag. Stamps have no cash value.")
            }.padding(14).paperCard(radius: 14, edge: .clear)
        }
    }

    private func spendLabel(_ title: String, detail: String, opensPage: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title).font(Ink.actionLabel)
                Spacer(minLength: 8)
                if opensPage { Glyph(name: "back", size: 12).rotationEffect(.degrees(180)) }
            }
            Text(detail).hint()
        }.multilineTextAlignment(.leading).frame(minHeight: 44).contentShape(Rectangle())
    }

    private func pack(_ offer: StudioCoinPack) -> some View {
        let checking = coins.checkingPackID == offer.id
        let paying = coins.payingPackID == offer.id
        let label = checking ? "Checking…" : (paying ? "Waiting…" : "View price")
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        return Button {
            selectedPackID = offer.id
            coins.purchase(offer)
        } label: {
            layout {
                HStack(spacing: 12) {
                    StudioArt(name: "TokenSingle").frame(width: 34, height: 34)
                        .clipShape(Circle()).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(offer.creditedCoins.formatted()).font(Ink.sectionHeading).monospacedDigit()
                        Text("coins").font(.caption).foregroundStyle(Ink.subtle)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                Text(label).font(Ink.actionLabel).foregroundStyle(.white)
                    .padding(.horizontal, 16).frame(minHeight: 44)
                    .background(Ink.violet, in: Capsule())
            }.padding(12).paperCard(radius: 14, edge: .clear).contentShape(Rectangle())
        }.buttonStyle(PaperPress()).disabled(coins.busy)
            .accessibilityLabel(offer.creditedCoins.formatted() + " coins. " + label)
            .accessibilityHint("Opens the App Store price and purchase confirmation.")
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
