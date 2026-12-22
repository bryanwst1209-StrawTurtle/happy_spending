import Testing
import Foundation
@testable import HappySpendingCore

struct ProAccessTests {
    private func grant(_ id: String = ProAccess.productID, verified: Bool = true, revoked: Date? = nil) -> ProAccess.Grant {
        ProAccess.Grant(productID: id, isVerified: verified, revocationDate: revoked)
    }

    @Test func onlyAVerifiedUnrevokedProPurchaseUnlocks() {
        #expect(ProAccess.productID == "com.strawturtle.happyspending.pro")
        #expect(ProAccess.isUnlocked(by: [grant()]))
        #expect(!ProAccess.isUnlocked(by: []))
        #expect(!ProAccess.isUnlocked(by: [grant(verified: false)]))
        #expect(!ProAccess.isUnlocked(by: [grant("com.strawturtle.happyspending.other")]))
        #expect(!ProAccess.isUnlocked(by: [grant(revoked: .now)]))
    }

    @Test func oneGoodPurchaseIsEnoughAmongBadOnes() {
        #expect(ProAccess.isUnlocked(by: [grant(revoked: .now), grant(verified: false), grant()]))
    }

    /// 快捷指令在后台运行时 StoreKit 可能一时什么都查不到:这时沿用上次确认的结果,不能把付过钱的人挡在外面。
    @Test func shortcutsFallBackToTheCacheOnlyWhenStoreKitShowsNothing() {
        #expect(ProAccess.shortcutUnlocked(grants: [], cached: true))
        #expect(!ProAccess.shortcutUnlocked(grants: [], cached: false))
        #expect(ProAccess.shortcutUnlocked(grants: [grant()], cached: false))
        #expect(!ProAccess.shortcutUnlocked(grants: [grant(revoked: .now)], cached: true))
        #expect(!ProAccess.shortcutUnlocked(grants: [grant(verified: false)], cached: true))
    }

    @Test func copyMatchesTheSpecWordForWord() {
        #expect(ProAccess.title == "开心记 Pro")
        #expect(ProAccess.tagline == "一次购买,永久使用")
        #expect(ProAccess.buyTitle(price: "¥18.00") == "¥18.00 永久开通")
        #expect(ProAccess.restoreTitle == "恢复购买")
        #expect(ProAccess.unlockedTitle == "已开通,感谢支持")
        #expect(ProAccess.noAdsPromise == "开心记永远没有广告,免费版和 Pro 都一样。")
        #expect(ProAccess.settingsNoAds == "开心记永远没有广告。")
        #expect(ProAccess.badgeLocked == "开通 Pro 后可用")
        #expect(ProAccess.autoRecordLocked == "自动记账是开心记 Pro 的功能。打开开心记 → 设置 → 开心记 Pro 开通后即可使用。")
    }

    @Test func purchaseOutcomesTellWhatHappened() {
        #expect(ProAccess.PurchaseOutcome.purchased.message == nil)
        #expect(ProAccess.PurchaseOutcome.cancelled.message == nil)
        #expect(ProAccess.PurchaseOutcome.pending.message == "等待批准,批准后会自动开通。")
        #expect(ProAccess.PurchaseOutcome.unverified.message == "购买没有通过验证,请稍后再试,或点“恢复购买”。")
        #expect(ProAccess.PurchaseOutcome.failed("网络连接已断开").message == "购买失败:网络连接已断开")
        #expect(ProAccess.restoreMessage(found: true) == nil)
        #expect(ProAccess.restoreMessage(found: false) == "没有找到可恢复的购买。请确认登录的是购买时用的 Apple 账号。")
    }

    @Test func versionLineReadsLikeTheAppStore() {
        #expect(ProAccess.versionText(short: "1.0", build: "1") == "版本 1.0 (1)")
        #expect(ProAccess.versionText(short: nil, build: nil) == "版本 - (-)")
    }

    @Test func autoAndBackupBadgesSayProWhenLocked() {
        let none = AchievementFacts()
        #expect(Achievements.progress(.firstAuto, none, isPro: false) == "开通 Pro 后可用")
        #expect(Achievements.progress(.firstBackup, none, isPro: false) == "开通 Pro 后可用")
        #expect(Achievements.progress(.firstAuto, none, isPro: true) == "设置一次自动入账")
        #expect(Achievements.progress(.firstBackup, none, isPro: true) == "导出一次备份")
        for badge in Achievement.allCases where badge != .firstAuto && badge != .firstBackup {
            #expect(Achievements.progress(badge, none, isPro: false) == Achievements.progress(badge, none, isPro: true))
        }
    }

    @Test func freeUsersGetNoBackupReminder() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(BackupFiles.needsReminder(autoBackupOn: false, lastExport: nil, hasEntries: true, now: now, isPro: true))
        #expect(!BackupFiles.needsReminder(autoBackupOn: false, lastExport: nil, hasEntries: true, now: now, isPro: false))
        #expect(!BackupFiles.needsReminder(
            autoBackupOn: true, lastExport: nil, hasEntries: true, now: now,
            lastAutoBackup: nil, autoBackupFailing: true, isPro: false
        ))
    }
}
