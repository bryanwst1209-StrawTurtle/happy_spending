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

    /// 点"重试"后要看得出正在加载:转圈,而不是一直停在"暂时连不上 App Store"。
    @Test func loadingTheProductIsVisibleWhileItLoads() async throws {
        let store = ProStore(defaults: freshDefaults())
        #expect(!store.isLoadingProduct)
        let load = Task { await store.loadProduct() }
        await Task.yield()
        #expect(store.isLoadingProduct)
        #expect(!store.productLoadFailed)
        await load.value
        #expect(!store.isLoadingProduct)
        #expect(store.product != nil)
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

    private func entryCount() throws -> Int {
        try SharedModelContainer.shared.mainContext.fetchCount(FetchDescriptor<LedgerEntry>())
    }

    @Test func lockedShortcutsRecordNothingAndSayWhy() async throws {
        UserDefaults.standard.set(false, forKey: ProStore.cacheKey)
        let before = try entryCount()
        var applePay = RecordApplePayIntent()
        applePay.merchant = "Pro测试商户"
        applePay.amount = "12.5"
        var screen = RecordScreenTextIntent()
        screen.text = "支付成功\n¥12.50\n收款方 Pro测试商户"
        var notification = RecordNotificationIntent()
        notification.notificationTitle = "交易提醒"
        notification.notificationBody = "你有一笔12.50元的支出"
        #expect(try await applePay.perform().value == ProAccess.autoRecordLocked)
        #expect(try await screen.perform().value == ProAccess.autoRecordLocked)
        #expect(try await notification.perform().value == ProAccess.autoRecordLocked)
        #expect(try entryCount() == before)
    }

    /// 后台运行时 StoreKit 一时查不到任何交易:沿用缓存里的"已开通",照常记账,也不把缓存改成未开通。
    @Test func shortcutTrustsTheCacheWhenStoreKitShowsNothing() async throws {
        UserDefaults.standard.set(true, forKey: ProStore.cacheKey)
        defer { UserDefaults.standard.set(false, forKey: ProStore.cacheKey) }
        let context = SharedModelContainer.shared.mainContext
        let before = try entryCount()
        var applePay = RecordApplePayIntent()
        applePay.merchant = "Pro测试商户"
        applePay.amount = "8.8"
        let value = try await applePay.perform().value
        let mine = try context.fetch(FetchDescriptor<LedgerEntry>()).filter { $0.merchant == "Pro测试商户" }
        mine.forEach(context.delete)
        try context.save()
        #expect(value != ProAccess.autoRecordLocked)
        #expect(mine.count == 1)
        #expect(try entryCount() == before)
        #expect(UserDefaults.standard.bool(forKey: ProStore.cacheKey))
    }

    @Test func unlockedShortcutStillRecords() async throws {
        _ = try await session.buyProduct(identifier: ProAccess.productID)
        let context = SharedModelContainer.shared.mainContext
        let before = try entryCount()
        var applePay = RecordApplePayIntent()
        applePay.merchant = "Pro测试商户"
        applePay.amount = "12.5"
        #expect(try await applePay.perform().value != ProAccess.autoRecordLocked)
        #expect(try entryCount() == before + 1)
        let mine = try context.fetch(FetchDescriptor<LedgerEntry>()).filter { $0.merchant == "Pro测试商户" }
        mine.forEach(context.delete)
        try context.save()
        UserDefaults.standard.set(false, forKey: ProStore.cacheKey)
    }
}
