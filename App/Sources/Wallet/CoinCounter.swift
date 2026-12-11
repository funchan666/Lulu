import Combine
import Foundation
import StoreKit

extension SKProduct {
    var walletPrice: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = priceLocale
        return formatter.string(from: price) ?? price.description(withLocale: priceLocale)
    }
}

@MainActor final class CoinCounter: NSObject, ObservableObject, SKProductsRequestDelegate, SKPaymentTransactionObserver {
    let offers = StudioCoinPack.catalog
    @Published private(set) var products: [String: SKProduct] = [:]
    @Published private(set) var loading = false
    @Published private(set) var purchasing = false
    @Published private(set) var catalogIssue: String?
    @Published private(set) var status: String?
    private let library: StudioLibrary
    private let queue = SKPaymentQueue.default()
    private var request: SKProductsRequest?
    private var signedUpdates: Task<Void, Never>?
    private var submitted: (owner: String, product: String)?

    init(library: StudioLibrary) { self.library = library; super.init() }

    func listen() {
        guard signedUpdates == nil else { return }
        queue.add(self)
        // Purchases use the original payment queue. Read Apple's signed records for delivery,
        // including refunds and purchases still unfinished after an app update.
        signedUpdates = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                guard !Task.isCancelled else { return }
                _ = await self?.deliver(result)
            }
        }
        Task { await deliverUnfinished() }
    }

    func fetch() {
        guard request == nil else { return }
        loading = true
        catalogIssue = nil
        let lookup = SKProductsRequest(productIdentifiers: Set(offers.map(\.storeProductID)))
        lookup.delegate = self
        request = lookup
        lookup.start()
    }

    nonisolated func productsRequest(_ request: SKProductsRequest, didReceive response: SKProductsResponse) {
        Task { @MainActor in receiveProducts(response, for: request) }
    }

    private func receiveProducts(_ response: SKProductsResponse, for request: SKProductsRequest) {
        guard request === self.request else { return }
        products = Dictionary(uniqueKeysWithValues: response.products.map { ($0.productIdentifier, $0) })
        if products.isEmpty { catalogIssue = "No coin packs are available in this storefront." }
        else if products.count < offers.count { catalogIssue = "Only packs available in your storefront are shown." }
        finishLookup()
    }

    nonisolated func request(_ request: SKRequest, didFailWithError error: Error) {
        Task { @MainActor in lookupFailed(request) }
    }

    private func lookupFailed(_ request: SKRequest) {
        guard request === self.request else { return }
        products = [:]
        catalogIssue = "Apple couldn’t load coin packs. Refresh prices to try again."
        finishLookup()
    }

    private func finishLookup() {
        request?.delegate = nil
        request = nil
        loading = false
    }

    nonisolated func paymentQueueDidChangeStorefront(_ queue: SKPaymentQueue) {
        Task { @MainActor in refreshStorefront() }
    }

    private func refreshStorefront() {
        request?.cancel()
        finishLookup()
        products = [:]
        fetch()
    }

    func purchase(_ offer: StudioCoinPack) {
        guard !purchasing, let owner = library.actorID, let product = products[offer.storeProductID] else { return }
        guard SKPaymentQueue.canMakePayments() else { status = "Purchases are restricted on this device."; return }
        guard !queue.transactions.contains(where: {
            $0.payment.applicationUsername == owner && $0.payment.productIdentifier == offer.storeProductID &&
                $0.transactionState != .failed
        }) else { status = "There is already a purchase in progress for this pack."; return }
        let payment = SKMutablePayment(product: product)
        payment.applicationUsername = owner
        submitted = (owner, offer.storeProductID)
        purchasing = true
        status = nil
        queue.add(payment)
    }

    nonisolated func paymentQueue(_ queue: SKPaymentQueue, updatedTransactions transactions: [SKPaymentTransaction]) {
        Task { @MainActor in receiveTransactions(transactions) }
    }

    private func receiveTransactions(_ transactions: [SKPaymentTransaction]) {
        var needsDelivery = false
        for transaction in transactions {
            let owner = transaction.payment.applicationUsername
            switch transaction.transactionState {
            case .purchased:
                needsDelivery = true
            case .failed:
                let cancelled = (transaction.error as? SKError)?.code == .paymentCancelled
                endPurchase(owner, product: transaction.payment.productIdentifier, message: cancelled ? "Purchase cancelled." : "Apple couldn’t complete this purchase.")
                queue.finishTransaction(transaction)
            case .deferred:
                endPurchase(owner, product: transaction.payment.productIdentifier, message: "Waiting for purchase approval.")
            case .restored:
                // Lulu has only consumables. A restore must never mint a new pack.
                queue.finishTransaction(transaction)
            case .purchasing: break
            @unknown default: break
            }
        }
        if needsDelivery {
            Task {
                await deliverUnfinished()
                for transaction in transactions where transaction.transactionState == .purchased {
                    if queue.transactions.contains(transaction) {
                        endPurchase(transaction.payment.applicationUsername, product: transaction.payment.productIdentifier, message: "Your purchase is awaiting verification. You can check unfinished purchases in Wallet.")
                    }
                }
            }
        }
    }

    func reconcilePurchases() async {
        let owner = library.actorID
        await deliverUnfinished()
        guard owner == library.actorID else { return }
        let pending = queue.transactions.contains { $0.payment.applicationUsername == owner && $0.transactionState == .purchased }
        status = pending ? "Your purchase is awaiting verification. Try again later." : "Finished checking purchases. Spent coins cannot be restored."
    }

    private func deliverUnfinished() async {
        for await result in StoreKit.Transaction.unfinished { _ = await deliver(result) }
    }

    private func endPurchase(_ owner: String?, product: String, message: String) {
        if let owner, submitted?.owner == owner, submitted?.product == product {
            submitted = nil
            purchasing = false
        }
        if let owner, owner == library.actorID { status = message }
    }

    private func deliver(_ result: VerificationResult<StoreKit.Transaction>) async -> Bool {
        guard case .verified(let transaction) = result, transaction.productType == .consumable,
              let offer = offers.first(where: { $0.storeProductID == transaction.productID }),
              let owner = transaction.appAccountToken?.uuidString, let book = library.archive.members[owner],
              transaction.purchasedQuantity > 0 else { return false }
        let id = "apple-" + String(transaction.id)
        let reversed = id + "-revoked"
        let isRefund = transaction.revocationDate != nil
        let entryID = isRefund ? reversed : id
        if !book.coins.contains(where: { $0.id == entryID || $0.id == reversed }) {
            guard library.change({ graph in
                guard var recipient = graph.members[owner] else { throw StudioIssue("The purchasing account is unavailable.") }
                let prior = recipient.coins.first { $0.id == id }?.delta ?? 0
                recipient.coins.append(CoinEntry(id: entryID, delta: isRefund ? -prior : offer.creditedCoins * transaction.purchasedQuantity,
                                                  reason: isRefund ? "Apple refund" : "Apple coin purchase"))
                graph.members[owner] = recipient
            }) else { return false }
        }
        if let purchase = queue.transactions.first(where: { $0.transactionIdentifier == String(transaction.id) && $0.transactionState == .purchased }) {
            queue.finishTransaction(purchase)
        } else {
            await transaction.finish()
        }
        if isRefund {
            if owner == library.actorID { status = "Apple refund recorded." }
        } else {
            endPurchase(owner, product: transaction.productID, message: "Purchase recorded in your wallet.")
        }
        return true
    }

    deinit { signedUpdates?.cancel() }
}
