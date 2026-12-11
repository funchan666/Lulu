import Combine
import Foundation
import StoreKit

@MainActor final class CoinCounter: NSObject, ObservableObject, SKProductsRequestDelegate, SKPaymentTransactionObserver {
    let offers = StudioCoinPack.catalog
    @Published private(set) var checkingPackID: String?
    @Published private(set) var payingPackID: String?
    @Published private(set) var status: String?
    var busy: Bool { checkingPackID != nil || payingPackID != nil }
    private let library: StudioLibrary
    private let queue = SKPaymentQueue.default()
    private var lookup: (request: SKProductsRequest, owner: String)?
    private var signedUpdates: Task<Void, Never>?
    private var submitted: (owner: String, product: String)?

    init(library: StudioLibrary) { self.library = library; super.init() }

    func listen() {
        guard signedUpdates == nil else { return }
        queue.add(self)
        signedUpdates = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                guard !Task.isCancelled else { return }
                _ = await self?.deliver(result)
            }
        }
        Task { await deliverUnfinished() }
    }

    func purchase(_ offer: StudioCoinPack) {
        guard !busy else { return }
        guard let owner = library.actorID else { status = "Sign in to buy coins."; return }
        guard maySubmit(owner: owner, productID: offer.id) else { return }
        let request = SKProductsRequest(productIdentifiers: [offer.storeProductID])
        request.delegate = self
        lookup = (request, owner)
        checkingPackID = offer.id
        status = nil
        request.start()
    }

    private func maySubmit(owner: String, productID: String) -> Bool {
        guard SKPaymentQueue.canMakePayments() else {
            status = "Purchases are restricted on this device."
            return false
        }
        if queue.transactions.contains(where: {
            $0.payment.applicationUsername == owner && $0.payment.productIdentifier == productID &&
                $0.transactionState != .failed
        }) {
            status = "There is already a purchase in progress for this pack."
            return false
        }
        return true
    }

    nonisolated func productsRequest(_ request: SKProductsRequest, didReceive response: SKProductsResponse) {
        Task { @MainActor in receiveProducts(response, for: request) }
    }

    private func receiveProducts(_ response: SKProductsResponse, for request: SKProductsRequest) {
        guard let lookup, lookup.request === request, let productID = checkingPackID else { return }
        clearLookup()
        guard lookup.owner == library.actorID else { return }
        guard let product = response.products.first(where: { $0.productIdentifier == productID }) else {
            status = "This coin pack is unavailable in your App Store region."
            return
        }
        guard maySubmit(owner: lookup.owner, productID: productID) else { return }
        let payment = SKMutablePayment(product: product)
        payment.applicationUsername = lookup.owner
        submitted = (lookup.owner, productID)
        payingPackID = productID
        queue.add(payment)
    }

    nonisolated func request(_ request: SKRequest, didFailWithError error: Error) {
        Task { @MainActor in
            guard let lookup = self.lookup, lookup.request === request else { return }
            clearLookup()
            if lookup.owner == library.actorID {
                status = "Apple couldn’t load the price. Tap the pack to try again."
            }
        }
    }

    private func clearLookup() {
        lookup?.request.delegate = nil
        lookup = nil
        checkingPackID = nil
    }

    func cancelPriceLookup() {
        guard let request = lookup?.request else { return }
        clearLookup()
        request.cancel()
    }

    nonisolated func paymentQueueDidChangeStorefront(_ queue: SKPaymentQueue) {
        Task { @MainActor in
            guard lookup != nil else { return }
            cancelPriceLookup()
            status = "Your App Store region changed. Tap the pack to see its price."
        }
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
            payingPackID = nil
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
