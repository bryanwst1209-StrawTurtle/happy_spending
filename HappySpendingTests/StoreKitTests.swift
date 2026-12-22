import Testing
import Foundation
import SwiftData
import StoreKitTest
import HappySpendingCore
@testable import HappySpending

private final class BundleToken {}

@MainActor
@Suite(.serialized) struct StoreKitTests {
    let session: SKTestSession

    init() throws {
        let url = try #require(Bundle(for: BundleToken.self).url(forResource: "HappySpending", withExtension: "storekit"))
        session = try SKTestSession(contentsOf: url)
        session.disableDialogs = true
        session.clearTransactions()
    }

    private func freshDefaults() -> UserDefaults { UserDefaults(suiteName: UUID().uuidString)! }

    /// 退款等变化是异步到达的。
    private func eventually(_ condition: () -> Bool) async throws -> Bool {
        for _ in 0..<40 {
            if condition() { return true }
            try await Task.sleep(for: .milliseconds(100))
        }
        return condition()
    }

    @Test func lockedUntilBought() async {
        let store = ProStore(defaults: freshDefaults())
        #expect(!store.isUnlocked)
        await store.refresh()
        #expect(!store.isUnlocked)
    }

    @Test func purchaseUnlocksAndIsRemembered() async throws {
        let defaults = freshDefaults()
        let store = ProStore(defaults: defaults)
        await store.loadProduct()
        #expect(store.product?.displayPrice == "¥18.00")
        #expect(await store.purchase() == .purchased)
        #expect(store.isUnlocked)
        #expect(ProStore(defaults: defaults).isUnlocked)
    }

    @Test func refundRelocksWithoutRestart() async throws {
        let defaults = freshDefaults()
        let store = ProStore(defaults: defaults)
        store.startListening()
        await store.loadProduct()
        #expect(await store.purchase() == .purchased)
        for t in session.allTransactions() { try session.refundTransaction(identifier: t.identifier) }
        #expect(try await eventually { !store.isUnlocked })
        #expect(!ProStore(defaults: defaults).isUnlocked)
    }

    @Test func restoreFindsAnEarlierPurchase() async throws {
        _ = try await session.buyProduct(identifier: ProAccess.productID)
        let store = ProStore(defaults: freshDefaults())
        #expect(!store.isUnlocked)
        #expect(await store.restore() == nil)
        #expect(store.isUnlocked)
    }

    @Test func restoreWithNothingToRestoreSaysSo() async {
        let store = ProStore(defaults: freshDefaults())
        #expect(await store.restore() == ProAccess.restoreMessage(found: false))
        #expect(!store.isUnlocked)
    }
}
