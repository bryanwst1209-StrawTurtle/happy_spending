import StoreKit
import SwiftUI
import HappySpendingCore

/// 开心记 Pro 的开通状态、购买和恢复。判断规则在 Core 的 `ProAccess`,这里只是 StoreKit 的薄壳。
///
/// 开通状态以 `Transaction.currentEntitlements` 为准:它读设备本地的交易记录,离线也能用。
/// 缓存(UserDefaults)只用于启动时、刷新完成前的显示,免得锁闪一下。
@MainActor
@Observable
final class ProStore {
    static let cacheKey = "proUnlocked"

    private let defaults: UserDefaults
    /// DEBUG 下带 `-proUnlocked` 启动时强制显示为已开通(截图、手动检查用),不改缓存。
    private let forcedUnlocked: Bool
    private var listener: Task<Void, Never>?

    private(set) var isUnlocked: Bool
    private(set) var product: Product?
    private(set) var productLoadFailed = false
    /// 正在取商品;开通页据此显示转圈(点"重试"后也看得出在加载)。
    private(set) var isLoadingProduct = false
    private(set) var isPurchasing = false
    /// 任何锁住的入口只要把它设为 true,RootTabView 就会弹出开通页。
    var showPaywall = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        #if DEBUG
        forcedUnlocked = ProcessInfo.processInfo.arguments.contains("-proUnlocked")
        #else
        forcedUnlocked = false
        #endif
        isUnlocked = forcedUnlocked || defaults.bool(forKey: Self.cacheKey)
    }

    /// 查一次 StoreKit,写缓存并返回是否开通(app 自己刷新时用,以 StoreKit 为准)。
    static func currentlyUnlocked(defaults: UserDefaults = .standard) async -> Bool {
        let unlocked = ProAccess.isUnlocked(by: await currentGrants())
        defaults.set(unlocked, forKey: cacheKey)
        return unlocked
    }

    /// 快捷指令在 perform 里调用:StoreKit 一笔都查不到时沿用缓存,也不改缓存(规则见 `ProAccess.shortcutUnlocked`)。
    static func unlockedForShortcut(defaults: UserDefaults = .standard) async -> Bool {
        let grants = await currentGrants()
        let unlocked = ProAccess.shortcutUnlocked(grants: grants, cached: defaults.bool(forKey: cacheKey))
        if !grants.isEmpty { defaults.set(unlocked, forKey: cacheKey) }
        return unlocked
    }

    private static func currentGrants() async -> [ProAccess.Grant] {
        var grants: [ProAccess.Grant] = []
        for await result in Transaction.currentEntitlements {
            switch result {
            case .verified(let transaction):
                grants.append(.init(productID: transaction.productID, isVerified: true,
                                    revocationDate: transaction.revocationDate))
            case .unverified(let transaction, _):
                grants.append(.init(productID: transaction.productID, isVerified: false,
                                    revocationDate: transaction.revocationDate))
            }
        }
        return grants
    }

    /// 监听别的设备上的购买、家人共享、退款、Ask to Buy 通过;只启动一次。
    func startListening() {
        guard listener == nil else { return }
        listener = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result { await transaction.finish() }
                await self?.refresh()
            }
        }
    }

    func refresh() async {
        let unlocked = await Self.currentlyUnlocked(defaults: defaults)
        isUnlocked = forcedUnlocked || unlocked
    }

    func loadProduct() async {
        isLoadingProduct = true
        productLoadFailed = false
        defer { isLoadingProduct = false }
        do {
            product = try await Product.products(for: [ProAccess.productID]).first
            productLoadFailed = product == nil
        } catch {
            productLoadFailed = true
        }
    }

    func purchase() async -> ProAccess.PurchaseOutcome {
        guard let product else { return .failed("暂时连不上 App Store,请稍后再试") }
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                await refresh()
                return .purchased
            case .success(.unverified):
                return .unverified
            case .pending:
                return .pending
            case .userCancelled:
                return .cancelled
            @unknown default:
                return .cancelled
            }
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    /// 恢复购买;返回要提示的话,找到了就不提示(页面会直接变成已开通)。
    func restore() async -> String? {
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {
            return nil
        } catch {
            return "恢复失败:\(error.localizedDescription)"
        }
        await refresh()
        return ProAccess.restoreMessage(found: isUnlocked)
    }
}
