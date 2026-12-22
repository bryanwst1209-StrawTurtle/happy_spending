import Foundation

/// 开心记 Pro(一次买断)的判断规则和界面文字。StoreKit 的调用在 app 层,这里只放能测的部分。
public enum ProAccess {
    public static let productID = "com.strawturtle.happyspending.pro"

    /// 一笔交易里判断开通所需的信息(由 app 层从 StoreKit 的交易里取出)。
    public struct Grant: Equatable, Sendable {
        public var productID: String
        public var isVerified: Bool
        public var revocationDate: Date?

        public init(productID: String, isVerified: Bool, revocationDate: Date?) {
            self.productID = productID
            self.isVerified = isVerified
            self.revocationDate = revocationDate
        }
    }

    /// 只认验证通过、商品对、没有退款的交易;有一笔就算开通。
    public static func isUnlocked(by grants: [Grant]) -> Bool {
        grants.contains { $0.isVerified && $0.productID == productID && $0.revocationDate == nil }
    }

    /// 快捷指令用的判断。后台运行时 StoreKit 可能一时一笔交易都查不到(刚装好、刚恢复设备、家人共享还没同步):
    /// 这时沿用上次确认的结果,免得付过钱的人的账被悄悄拒记。查到了交易就以交易为准。
    /// 代价:退款后、下次打开 app 之前,快捷指令可能还会记账;打开 app 时的刷新会把缓存改掉。
    public static func shortcutUnlocked(grants: [Grant], cached: Bool) -> Bool {
        grants.isEmpty ? cached : isUnlocked(by: grants)
    }

    public static let title = "开心记 Pro"
    public static let tagline = "一次购买,永久使用"
    public static let restoreTitle = "恢复购买"
    public static let unlockedTitle = "已开通,感谢支持"
    public static let noAdsPromise = "开心记永远没有广告,免费版和 Pro 都一样。"
    public static let settingsNoAds = "开心记永远没有广告。"
    public static let badgeLocked = "开通 Pro 后可用"
    public static let autoRecordLocked = "自动记账是开心记 Pro 的功能。打开开心记 → 设置 → 开心记 Pro 开通后即可使用。"

    public static func buyTitle(price: String) -> String { "\(price) 永久开通" }

    public enum PurchaseOutcome: Equatable, Sendable {
        case purchased, cancelled, pending, unverified
        case failed(String)

        /// 要提示给用户的话;买成功和用户自己取消都不提示。
        public var message: String? {
            switch self {
            case .purchased, .cancelled: nil
            case .pending: "等待批准,批准后会自动开通。"
            case .unverified: "购买没有通过验证,请稍后再试,或点“恢复购买”。"
            case .failed(let reason): "购买失败:\(reason)"
            }
        }
    }

    public static func restoreMessage(found: Bool) -> String? {
        found ? nil : "没有找到可恢复的购买。请确认登录的是购买时用的 Apple 账号。"
    }

    public static func versionText(short: String?, build: String?) -> String {
        "版本 \(short ?? "-") (\(build ?? "-"))"
    }
}
