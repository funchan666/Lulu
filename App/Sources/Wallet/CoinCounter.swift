import Combine
import Foundation
import StoreKit

@MainActor final class CoinCounter: ObservableObject {
    @Published private(set) var offers: [CoinOffer] = []
    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var loading = false
    @Published private(set) var purchasing = false
    @Published private(set) var catalogIssue: String?
    @Published private(set) var status: String?
    private let library: StudioLibrary
    private var updates: Task<Void, Never>?
    private var recovery: Task<Void, Never>?

    init(library: StudioLibrary) { self.library = library }

    func listen() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await event in StoreKit.Transaction.updates {
                guard !Task.isCancelled, let self else { return }
                _ = await self.record(event)
            }
        }
        recovery = Task { [weak self] in await self?.unfinished() }
    }

    private func loadOffers() async throws -> [CoinOffer] {
        let data = try await StudioHTTP.bytes(at: StudioConfiguration.offersURL)
        let packs = try JSONDecoder().decode([CoinOffer].self, from: data)
        guard !packs.isEmpty, Set(packs.map(\.id)).count == packs.count,
              Set(packs.map(\.productID)).count == packs.count,
              packs.allSatisfy({ !$0.productID.isEmpty && (1...1_000_000).contains($0.coins) }) else {
            throw StudioIssue("The coin catalog is unavailable.")
        }
        return packs
    }

    func fetch() async {
        guard !loading else { return }
        loading = true
        catalogIssue = nil
        defer { loading = false }
        do {
            let packs = try await loadOffers()
            try Task.checkCancellation()
            offers = packs
            let ids = Set(packs.map(\.productID))
            let list = try await Product.products(for: ids)
            guard !Task.isCancelled else { return }
            products = Dictionary(uniqueKeysWithValues: list.filter { $0.type == .consumable }.map { ($0.id, $0) })
            if products.isEmpty {
                catalogIssue = "No coin packs are available in this storefront."
            } else if products.count < ids.count {
                catalogIssue = "Only packs available in your storefront are shown."
            }
        } catch {
            if !Task.isCancelled { products = [:]; catalogIssue = "Couldn’t load coin packs. Refresh prices to try again." }
        }
    }

    func purchase(_ offer: CoinOffer) async {
        guard !purchasing, let owner = library.actorID, let token = UUID(uuidString: owner),
              let product = products[offer.productID] else { return }
        purchasing = true
        defer { purchasing = false }
        do {
            let result = try await product.purchase(options: [.appAccountToken(token)])
            let message: String
            switch result {
            case .success(let verification):
                message = await record(verification) ? "Purchase recorded in your coin ledger." : "This purchase has not been credited. Check unfinished purchases again."
            case .pending: message = "Waiting for Apple’s approval."
            case .userCancelled: message = "Purchase cancelled."
            @unknown default: message = "Purchase status is unavailable."
            }
            if owner == library.actorID { status = message }
        } catch { if owner == library.actorID { status = "Purchase could not be completed. Check your Apple account and try again." } }
    }

    func restore() async {
        guard !purchasing else { return }
        purchasing = true
        let owner = library.actorID
        defer { purchasing = false }
        do {
            try await AppStore.sync()
            await unfinished()
            if owner == library.actorID { status = "Finished checking unfinished purchases. Spent consumable coins cannot be restored." }
        } catch { if owner == library.actorID { status = "Apple could not check your purchases." } }
    }

    private func unfinished() async {
        for await result in StoreKit.Transaction.unfinished {
            guard !Task.isCancelled else { return }
            _ = await record(result)
        }
    }

    private func record(_ result: VerificationResult<StoreKit.Transaction>) async -> Bool {
        if offers.isEmpty {
            guard let packs = try? await loadOffers() else { return false }
            offers = packs
        }
        guard case .verified(let transaction) = result,
              transaction.productType == .consumable,
              let offer = offers.first(where: { !$0.productID.isEmpty && $0.productID == transaction.productID && $0.coins > 0 }),
              let owner = transaction.appAccountToken?.uuidString, let book = library.archive.members[owner]
        else { return false }
        let id = "apple-" + String(transaction.id)
        let reversed = id + "-revoked"
        let isRefund = transaction.revocationDate != nil
        let entryID = isRefund ? reversed : id
        if !book.coins.contains(where: { $0.id == entryID }) && (isRefund || !book.coins.contains(where: { $0.id == reversed })) {
            let amount = book.coins.first { $0.id == id }?.delta ?? 0
            let delta = isRefund ? -amount : offer.coins * transaction.purchasedQuantity
            let saved = library.change { graph in
                guard graph.members[owner] != nil else { throw StudioIssue("The purchasing account is unavailable.") }
                graph.members[owner]?.coins.append(CoinEntry(id: entryID, delta: delta, reason: isRefund ? "Apple refund" : "Apple coin purchase"))
            }
            guard saved else { return false }
        }
        await transaction.finish()
        return true
    }

    deinit { updates?.cancel(); recovery?.cancel() }
}
