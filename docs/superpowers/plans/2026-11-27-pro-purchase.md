# 开心记 Pro(一次买断)Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 加一个一次买断的"开心记 Pro"内购：自动记账、备份恢复、CSV、相册背景锁在 Pro 后面，免费版不受打扰；app 改名开心记，写明永远没有广告。

**Architecture:** 判断规则和所有固定文字放进 `HappySpendingCore` 的 `ProAccess`(Swift Testing 测)。app 层新建 `ProStore`(StoreKit 2,`@Observable`,通过 environment 注入),它负责读缓存、刷新开通状态、购买、恢复和监听交易。开通页由 RootTabView 统一弹出：任何锁住的入口只要设置 `pro.showPaywall = true`。StoreKit 的真实流程(买、恢复、退款、快捷指令闸门)用一个新的 app 宿主测试 target 加 `SKTestSession` 在模拟器里自动测。

**Tech Stack:** SwiftUI、SwiftData、StoreKit 2、StoreKitTest、App Intents、Swift Testing、XcodeGen 2.46。

**Spec:** `docs/superpowers/specs/2026-11-27-pro-purchase-design.md`

## Global Constraints

- iOS 26,不引入第三方依赖;StoreKit 调用只在 app 层。
- 商品 ID `com.strawturtle.happyspending.pro`,非消耗型;代码不写死价格，显示 `product.displayPrice`。
- 以下文字一字不差(都在 `ProAccess` 里，界面只引用常量):"开心记 Pro"、"一次购买,永久使用"、"<价格> 永久开通"、"恢复购买"、"已开通,感谢支持"、"开心记永远没有广告,免费版和 Pro 都一样。"、"开通 Pro 后可用"、"自动记账是开心记 Pro 的功能。打开开心记 → 设置 → 开心记 Pro 开通后即可使用。"
- 设置页底部:"开心记永远没有广告。"加版本号。
- 不在启动时弹开通页，不反复提示;开通页只在点了锁住的功能或"开心记 Pro"那一行时出现。
- 退款或没买：只锁 Pro 功能，不删除、不改动任何已有数据和已设置的照片背景。
- 改名只改用户看得到的字样;备份文件名、CSV 文件名、备份里的 appID 不变。
- 宿主测试必须跑在 **iPhone 17 / iOS 27.0 模拟器**(`059D0E33-AF31-4B84-9DF7-A3CB01194067`)。iOS 26.5 模拟器的 StoreKit 测试有已知 bug,买东西会报 `notEntitled`(规划时实测过)。
- 基线:Core `swift test` 417 个测试 / 39 个 suite 全绿。

## 规划时定下的事(spec 留给实现者的)

- **开通状态的来源:**`Transaction.currentEntitlements` 读的是设备本地的交易记录，离线也能用，所以刷新结果直接采信并写入缓存(UserDefaults 键 `proUnlocked`)。缓存只用于"启动时、刷新完成前"的显示，这就满足了 spec §3 的"离线沿用缓存"。快捷指令在 perform 里同样直接查一次 StoreKit(`ProStore.currentlyUnlocked()`)。
- **退款生效是异步的:**SKTestSession 退款后，要等 0.1–0.3 秒 `currentEntitlements` 才变;`Transaction.updates` 会送来这笔退款。测试用轮询等待(最多 4 秒)。
- **DEBUG 启动参数 `-proUnlocked`:** 强制显示为已开通，不改缓存，用于截图和手动检查;Release 里编译不进去。
- **开通页图标:** 新增 `PaywallIcon.imageset`,内容是 `AppIcon.png` 缩到 360px(AppIcon 资源在代码里取不到)。

## Review Focus

1. **退款或没买、但以前设过自动备份文件夹的人:** 自动备份必须停掉，设置页不能出现能用的"更换文件夹"或"关闭自动备份"按钮;文件夹书签保留，重新开通后自动备份照常运行。(测试在 Task 4 的手动检查里，代码在 `autoBackupIfNeeded` 的 `isPro` guard。)
2. **快捷指令在 app 没开着时运行:** 闸门要查 StoreKit,不能只看内存里的状态;没开通时返回提示文字，不能 throw,也不能写入任何账。(Task 5 的宿主测试会测三个动作。)
3. **开通页正在弹出时，购买在别处完成(家人共享、另一台设备):** 开通页要自己变成"已开通,感谢支持",不需要关掉重开。(靠 `Transaction.updates` → `refresh()`;Task 2 的 `refundRelocksWithoutRestart` 测了同一条路径的反方向。)
4. **商品取不到**(没网、App Store Connect 里还没建商品):购买按钮不能一直转圈、也不能点了没反应，要显示"暂时连不上 App Store"并能重试。(Task 3 的模拟器检查:simctl 启动时不带 StoreKit 配置，正好是这种情况。)
5. **退款前设好的照片背景:** 背景继续显示，"我的图片"色块和"删除这张图片"仍可用，只有"从相册选"带锁。(Task 4 的手动检查。)

---

### Task 1: Core — 开通判断、文字、徽章进度、备份提醒

**Files:**
- Create: `Packages/HappySpendingCore/Sources/HappySpendingCore/ProAccess.swift`
- Modify: `Packages/HappySpendingCore/Sources/HappySpendingCore/Achievement.swift`(`Achievements.progress`)
- Modify: `Packages/HappySpendingCore/Sources/HappySpendingCore/BackupFiles.swift`(`needsReminder`)
- Test: `Packages/HappySpendingCore/Tests/HappySpendingCoreTests/ProAccessTests.swift`

**Interfaces:**
- Produces:
  - `ProAccess.productID: String`
  - `ProAccess.Grant(productID: String, isVerified: Bool, revocationDate: Date?)`(Equatable, Sendable)
  - `ProAccess.isUnlocked(by: [Grant]) -> Bool`
  - 文字常量:`title`, `tagline`, `restoreTitle`, `unlockedTitle`, `noAdsPromise`, `settingsNoAds`, `badgeLocked`, `autoRecordLocked`;`buyTitle(price: String) -> String`
  - `ProAccess.PurchaseOutcome`:`.purchased`、`.cancelled`、`.pending`、`.unverified`、`.failed(String)`,带 `message: String?`
  - `ProAccess.restoreMessage(found: Bool) -> String?`
  - `ProAccess.versionText(short: String?, build: String?) -> String`
  - `Achievements.progress(_:_:isPro: Bool = true) -> String`
  - `BackupFiles.needsReminder(..., autoBackupFailing: Bool = false, isPro: Bool = true) -> Bool`(新参数放在最后)

- [ ] **Step 1: 写失败的测试** `ProAccessTests.swift`

```swift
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
```

- [ ] **Step 2: 运行，确认失败**

Run: `cd Packages/HappySpendingCore && swift build --build-tests 2>&1 | grep -m1 "error:"`
Expected: `cannot find type 'ProAccess' in scope`

- [ ] **Step 3: 实现**
  - `ProAccess`:一个 `public enum`,里面有上面 Produces 列的全部成员;`isUnlocked` 返回"有任意一笔交易同时满足：已验证、商品 ID 对、`revocationDate == nil`"。`PurchaseOutcome.message` 的文字就是测试里的那几句。
  - `Achievements.progress` 加 `isPro: Bool = true`:`!isPro` 且徽章是 `.firstAuto` 或 `.firstBackup` 时返回 `ProAccess.badgeLocked`,其余照旧(`return switch badge { ... }`)。
  - `BackupFiles.needsReminder` 末尾加 `isPro: Bool = true`,函数开头加 `guard isPro else { return false }`。

- [ ] **Step 4: 运行全部 Core 测试**

Run: `cd Packages/HappySpendingCore && swift test 2>&1 | tail -1`
Expected: `✔ Test run with 424 tests in 40 suites passed`

- [ ] **Step 5: Commit**

```bash
git add Packages/HappySpendingCore
git commit -m "feat(core): Pro entitlement rule, copy, locked badge progress, no backup reminder for free users"
```

---

### Task 2: ProStore(StoreKit 2)+ 本地测试配置 + 宿主测试 target

**Files:**
- Create: `StoreKit/HappySpending.storekit`
- Create: `HappySpending/Pro/ProStore.swift`
- Create: `HappySpendingTests/StoreKitTests.swift`
- Modify: `project.yml`(app target 加 `scheme`;新增 `HappySpendingTests` target)
- Modify: `HappySpending/HappySpendingApp.swift`(注入 `ProStore`)
- Modify: `HappySpending/RootTabView.swift`(启动 / 回前台刷新)

**Interfaces:**
- Consumes: Task 1 的 `ProAccess.productID`、`Grant`、`isUnlocked(by:)`、`PurchaseOutcome`、`restoreMessage(found:)`
- Produces(`@MainActor @Observable final class ProStore`):
  - `init(defaults: UserDefaults = .standard)`:从 `proUnlocked` 读缓存;DEBUG 下带 `-proUnlocked` 启动参数时强制为已开通
  - `private(set) var isUnlocked: Bool`
  - `private(set) var product: Product?`、`private(set) var productLoadFailed: Bool`、`private(set) var isPurchasing: Bool`
  - `var showPaywall: Bool`
  - `func startListening()`:只启动一次的 `Transaction.updates` 循环(已验证的先 `finish()`,然后 `refresh()`)
  - `func refresh() async`
  - `func loadProduct() async`
  - `func purchase() async -> ProAccess.PurchaseOutcome`
  - `func restore() async -> String?`:`AppStore.sync()`,用户取消返回 nil,其他错误返回 `"恢复失败:<原因>"`;然后 `refresh()`,返回 `ProAccess.restoreMessage(found: isUnlocked)`
  - `static func currentlyUnlocked(defaults: UserDefaults = .standard) async -> Bool`:把 `Transaction.currentEntitlements` 映射成 `[Grant]`(`.verified` → isVerified true,`.unverified` → false),交给 `ProAccess.isUnlocked`,写缓存，返回结果
  - environment 里已有 `ProStore`(`.environment(pro)`)

- [ ] **Step 1: 配置文件和 target**
  - `StoreKit/HappySpending.storekit`:version 4.0;settings 为 `_locale: zh_Hans`、`_storefront: CHN`、`_failTransactionsEnabled: false`、`_storeKitErrors: []`;一个 `NonConsumable` 商品，商品 ID 用上面那个，`displayPrice "18.0"`,`familyShareable true`,`internalID "6740000001"`,`referenceName`/`displayName` 都是"开心记 Pro",locale `zh_Hans`,description 为"一次购买,永久使用:自动记账、备份与恢复、导出 CSV、相册背景，以及以后新增的高级功能。"(规划时实测这样配置后价格显示为 `¥18.00`)
  - `project.yml`,加在 app target 的 `settings` 之后:

```yaml
    scheme:
      testTargets:
        - HappySpendingTests
      storeKitConfiguration: StoreKit/HappySpending.storekit
  HappySpendingTests:
    type: bundle.unit-test
    platform: iOS
    sources:
      - path: HappySpendingTests
      - path: StoreKit/HappySpending.storekit
        buildPhase: resources
    dependencies:
      - target: HappySpending
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.strawturtle.happyspending.tests
        SWIFT_VERSION: "5.0"
        GENERATE_INFOPLIST_FILE: YES
        TARGETED_DEVICE_FAMILY: "1"
```

- [ ] **Step 2: 写失败的测试** `HappySpendingTests/StoreKitTests.swift`。这个 suite 必须 `.serialized`:SKTestSession 是全局的，并行会互相干扰(规划时实测：并行时一笔购买报 `unknown`)。Task 5 会往同一个 struct 里加测试。

```swift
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
```

- [ ] **Step 3: 运行，确认失败**

Run: `xcodegen generate --quiet && xcodebuild -project HappySpending.xcodeproj -scheme HappySpending -destination 'id=059D0E33-AF31-4B84-9DF7-A3CB01194067' test -only-testing:HappySpendingTests 2>&1 | grep -m1 "error:"`
Expected: `cannot find 'ProStore' in scope`

- [ ] **Step 4: 实现 `HappySpending/Pro/ProStore.swift`**(接口见上)
  - `purchase()`:`product == nil` 返回 `.failed("暂时连不上 App Store,请稍后再试")`;用 `isPurchasing` 包住;`.success(.verified)` → `finish()` + `refresh()` → `.purchased`;`.success(.unverified)` → `.unverified`;`.pending` → `.pending`;`.userCancelled` 和 `@unknown default` → `.cancelled`;throw → `.failed(error.localizedDescription)`。
  - `loadProduct()`:取不到或 throw 时 `productLoadFailed = true`,取到时为 false。
  - `refresh()`:`isUnlocked = forcedUnlocked || await Self.currentlyUnlocked(defaults: defaults)`(`forcedUnlocked` 只在 DEBUG 下由 `-proUnlocked` 设置，其余情况为 false)。
- [ ] **Step 5: 接进 app**
  - `HappySpendingApp`:加 `@State private var pro = ProStore()` 和 `.environment(pro)`。
  - `RootTabView`:`@Environment(ProStore.self) private var pro`。`.task` 改成先 `pro.startListening()`,再 `await appeared()`,最后 `await pro.loadProduct()`。`appeared()` 的第一行改成 `await pro.refresh()`。

- [ ] **Step 6: 运行宿主测试**

Run: `xcodebuild -project HappySpending.xcodeproj -scheme HappySpending -destination 'id=059D0E33-AF31-4B84-9DF7-A3CB01194067' test -only-testing:HappySpendingTests 2>&1 | grep -E "✘|Test run"`
Expected: `✔ Test run with 5 tests in 1 suite passed`

- [ ] **Step 7: Commit**

```bash
git add StoreKit HappySpending/Pro HappySpendingTests project.yml HappySpending/HappySpendingApp.swift HappySpending/RootTabView.swift
git commit -m "feat: ProStore on StoreKit 2 with local StoreKit config and hosted purchase/restore/refund tests"
```

---

### Task 3: 开通页、设置页入口、"永远没有广告"、改名

**Files:**
- Create: `HappySpending/Pro/PaywallView.swift`
- Create: `HappySpending/Pro/ProLockedRow.swift`
- Create: `HappySpending/Assets.xcassets/PaywallIcon.imageset/`(`PaywallIcon.png` + `Contents.json`)
- Modify: `HappySpending/RootTabView.swift`(sheet)
- Modify: `HappySpending/Settings/SettingsView.swift`
- Modify: `HappySpending/Settings/BackupSection.swift:40`(`SharePreview("开心记 备份")`)
- Modify: `project.yml`(`INFOPLIST_KEY_CFBundleDisplayName: 开心记`)

**Interfaces:**
- Consumes: Task 2 的 `ProStore`(environment);Task 1 的文字常量、`buyTitle`、`PurchaseOutcome.message`、`versionText`
- Produces:
  - `PaywallView`:不需要参数，从 environment 取 `ProStore`
  - `ProLockedRow(title: String, systemImage: String)`:点了 `pro.showPaywall = true`,行尾有 `lock.fill` 锁图标，无障碍提示"需要开心记 Pro"
  - RootTabView 上 `.sheet(isPresented: $pro.showPaywall) { PaywallView() }`,以后任何锁住的入口都只设置 `showPaywall`

- [ ] **Step 1: 开通页**,布局按 spec §4.1:
  - 从上到下：图标 `Image("PaywallIcon")`(96pt,圆角 22),标题 `ProAccess.title`,下面一行 `ProAccess.tagline`。
  - 五行功能(SF Symbol + 一句话):
    - `bolt.fill` 自动记账:Apple Pay、屏幕识别、通知
    - `externaldrive.fill` 备份与恢复、自动备份
    - `tablecells` 导出 CSV
    - `photo.fill` 用相册照片做背景
    - `sparkles` 以后新增的高级功能也包含
  - 按钮区分四种状态:
    - 已开通:`ProAccess.unlockedTitle`
    - 商品已取到:大按钮 `ProAccess.buyTitle(price: product.displayPrice)`,`isPurchasing` 时显示转圈并禁用
    - `productLoadFailed`:"暂时连不上 App Store" 加"重试"按钮(调用 `loadProduct()`)
    - 其余情况(正在取):转圈
  - 未开通时下面再放 `ProAccess.restoreTitle` 按钮。
  - 底部小字 `ProAccess.noAdsPromise`。
  - 购买和恢复返回的非 nil 文字用 alert 显示，按钮"好";右上角放"关闭"。
  - 页面出现时，如果 `product == nil`,调用 `loadProduct()`。
- [ ] **Step 2: 开通页图标**
  - 运行 `sips -Z 360 HappySpending/Assets.xcassets/AppIcon.appiconset/AppIcon.png --out HappySpending/Assets.xcassets/PaywallIcon.imageset/PaywallIcon.png`。
  - `Contents.json` 里只写一个 universal 图，`filename` 为 `PaywallIcon.png`。
- [ ] **Step 3: `ProLockedRow`**,接口见上。
- [ ] **Step 4: 设置页**
  - 最上面新加一个 Section,只有一行 Button(点了 `pro.showPaywall = true`):
    - 左边 `sparkles` 图标和 `ProAccess.title`
    - 副标题：已开通时为"已开通",否则为 `ProAccess.tagline`
    - 行尾放 chevron
  - 最下面加一个空内容的 Section,footer 两行:`ProAccess.settingsNoAds` 和 `ProAccess.versionText(short:build:)`(从 `Bundle.main.infoDictionary` 取 `CFBundleShortVersionString`、`CFBundleVersion`),居中。
- [ ] **Step 5: 改名**
  - `project.yml` 的 `INFOPLIST_KEY_CFBundleDisplayName` 改为 `开心记`。
  - BackupSection 的分享预览标题改为 `"开心记 备份"`。
  - 确认 `grep -rn "Happy Spending" HappySpending --include=*.swift` 没有输出。
- [ ] **Step 6: 编译**

Run: `xcodegen generate --quiet && xcodebuild -project HappySpending.xcodeproj -scheme HappySpending -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build 2>&1 | tail -1`
Expected: `** BUILD SUCCEEDED **`

- [ ] **Step 7: 模拟器检查**(iPhone 17 Pro Max `DC3903CF-…`,用 simctl 装上并启动)
  - 设置页:
    - 顶部能看到"开心记 Pro / 一次购买,永久使用"
    - 底部能看到"开心记永远没有广告。"和"版本 1.0 (1)"
  - 点顶部那一行:
    - 弹出开通页，标题、功能列表、"恢复购买"和底部小字都对
    - simctl 启动时不带 StoreKit 配置，商品取不到，应显示"暂时连不上 App Store"和"重试"(对应 Review Focus 第 4 条)
  - 桌面上图标名显示为"开心记"。
  - 带 `-proUnlocked` 重新启动:
    - 设置页那一行显示"已开通"
    - 开通页显示"已开通,感谢支持",没有购买和恢复按钮
  - 截图留证。

- [ ] **Step 8: Commit**

```bash
git add HappySpending project.yml
git commit -m "feat: 开心记 Pro paywall, settings entry and no-ads footer; rename display name to 开心记"
```

---

### Task 4: 锁住 Pro 功能(备份、CSV、相册背景、徽章、说明页)

**Files:**
- Modify: `HappySpending/Settings/BackupService.swift`(`needsReminder`、`autoBackupIfNeeded`)
- Modify: `HappySpending/Settings/BackupSection.swift`
- Modify: `HappySpending/RootTabView.swift`(设置页签的"!"、`appeared()` 里的自动备份)
- Modify: `HappySpending/Settings/AppearanceSection.swift`
- Modify: `HappySpending/Bills/MonthBillsList.swift:115-125`
- Modify: `HappySpending/Stats/AchievementWallView.swift:89`
- Modify: `HappySpending/Settings/AutoRecordHelpView.swift`

**Interfaces:**
- Consumes: `ProStore.isUnlocked` / `showPaywall`(Task 2);`ProLockedRow`(Task 3);`BackupFiles.needsReminder(isPro:)`、`Achievements.progress(isPro:)`(Task 1)
- Produces:
  - `BackupService.needsReminder(hasEntries: Bool, isPro: Bool, now: Date = .now) -> Bool`
  - `BackupService.autoBackupIfNeeded(context:appearance:isPro: Bool, now:)`

- [ ] **Step 1: BackupService**
  - `needsReminder` 加 `isPro`,原样传给 Core。
  - `autoBackupIfNeeded` 加 `isPro`,在已有的 guard 里加上 `isPro`(文件夹书签不动)。
  - RootTabView 的两处调用都传 `pro.isUnlocked`。
- [ ] **Step 2: BackupSection**
  - 未开通时，整块换成三行 `ProLockedRow`:
    - ("导出备份", "square.and.arrow.up")
    - ("从备份恢复", "arrow.counterclockwise")
    - ("选择自动备份文件夹", "folder.badge.plus")
  - 已设过的文件夹状态行、"更换文件夹"、"关闭自动备份"都不显示。
  - "导出恢复前备份"那行照常显示(那是用户自己的数据)。
  - 标题旁的红点用 `needsReminder(hasEntries:isPro:)`。
  - 未开通时 footer 前面加一句"备份与恢复是开心记 Pro 的功能。"
  - 已开通时和现在完全一样。
- [ ] **Step 3: AppearanceSection**
  - 未开通时,"从相册选"那格换成 Button(点了 `pro.showPaywall = true`):同样的 `tile`,图标用 `lock.fill`,文字仍是"从相册选"。
  - "我的图片"色块、浓淡、"删除这张图片"都不变。
- [ ] **Step 4: MonthBillsList**
  - 未开通时，菜单里的两个 ShareLink 换成两个 Button(点了 `pro.showPaywall = true`):`Label("导出当月 CSV", systemImage: "lock.fill")` 和 `Label("导出全部 CSV", systemImage: "lock.fill")`。
- [ ] **Step 5: AchievementWallView**
  - 改为调用 `Achievements.progress(badge, facts, isPro: pro.isUnlocked)`。
- [ ] **Step 6: AutoRecordHelpView**
  - 未开通时，最前面加一个 Section:
    - 标题"自动记账需要开通 Pro"(headline)
    - 一句"下面的步骤可以先看、先设置，开通后快捷指令就会开始记账。"
    - 按钮"了解开心记 Pro"(点了 `pro.showPaywall = true`)
  - 已开通时不显示这个 Section。
  - 其余部分(包括一键添加按钮)不变。
- [ ] **Step 7: 编译 + Core 测试**

Run: `xcodebuild -project HappySpending.xcodeproj -scheme HappySpending -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build 2>&1 | tail -1 && (cd Packages/HappySpendingCore && swift test 2>&1 | tail -1)`
Expected: `** BUILD SUCCEEDED **` 和 `✔ Test run with 424 tests in 40 suites passed`

- [ ] **Step 8: 模拟器检查**(不带参数启动 = 未开通;用 `-demoData` 让列表有数据)
  - 设置页:
    - 备份三行都带锁，点任意一行都弹出开通页
    - 设置页签上没有"!"
    - "从相册选"带锁，点了弹出开通页
  - 账单页的导出菜单：两项带锁，点了弹出开通页。
  - 徽章墙上"自动驾驶""未雨绸缪"显示"开通 Pro 后可用"。
  - 自动入账说明页顶部有 Pro 卡片。
  - Review Focus 第 1 条：先用 `simctl spawn … defaults write com.strawturtle.happyspending backupFolderBookmark -data 00` 伪造一个已设过的文件夹，再不带 `-proUnlocked` 启动：只看到三行锁，没有"关闭自动备份"。
  - 带 `-proUnlocked` 启动：上面这些全都恢复成原样。
  - 截图留证。

- [ ] **Step 9: Commit**

```bash
git add HappySpending
git commit -m "feat: lock backup, CSV export, photo background behind Pro; Pro card on auto-record help"
```

---

### Task 5: 快捷指令闸门

**Files:**
- Modify: `HappySpending/Intents/RecordApplePayIntent.swift`、`RecordScreenTextIntent.swift`、`RecordNotificationIntent.swift`
- Test: `HappySpendingTests/StoreKitTests.swift`(在同一个 struct 里加测试)

**Interfaces:**
- Consumes: `ProStore.currentlyUnlocked()`(Task 2)、`ProAccess.autoRecordLocked`(Task 1)

- [ ] **Step 1: 写失败的测试**(加进 `StoreKitTests`)

```swift
    private func entryCount() throws -> Int {
        try SharedModelContainer.shared.mainContext.fetchCount(FetchDescriptor<LedgerEntry>())
    }

    @Test func lockedShortcutsRecordNothingAndSayWhy() async throws {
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
    }
```

(参数名已核对:`RecordScreenTextIntent.text`,`RecordNotificationIntent.notificationTitle` 和 `notificationBody`,`LedgerEntry.merchant: String?`。闸门在解析之前，所以上面的文字是否能解析出来不影响锁住时的测试。)

- [ ] **Step 2: 运行，确认失败**

Run: 同 Task 2 Step 6 的命令
Expected: `lockedShortcutsRecordNothingAndSayWhy` 失败(记了账，或者返回的不是那句提示)。`unlockedShortcutStillRecords` 通过。

- [ ] **Step 3: 实现**:三个 `perform()` 的第一行都改为 `guard await ProStore.currentlyUnlocked() else { return .result(value: ProAccess.autoRecordLocked) }`。没开通时不 throw:返回文字，用户如果加了"显示通知"就能看到。
- [ ] **Step 4: 运行宿主测试**

Run: 同 Task 2 Step 6 的命令
Expected: `✔ Test run with 7 tests in 1 suite passed`

- [ ] **Step 5: Commit**

```bash
git add HappySpending/Intents HappySpendingTests
git commit -m "feat: auto-record shortcuts return a Pro hint instead of recording when not unlocked"
```

---

### Task 6: 上架材料、隐私政策、支持页、README、手动检查清单

**Files:**
- Modify: `docs/app-store/listing.md`、`docs/privacy.html`、`docs/index.html`、`README.md`、`docs/manual-test-checklist.md`

- [ ] **Step 1: listing.md**(按 spec §5)
  - 名称：写"开心记",被占用时的备选是"开心记 - 自动记账"。删掉关于桌面名被截断的那段，改成"桌面名已是 开心记"。
  - 副标题、宣传文本、描述里去掉"完全免费"的说法，改为"免费下载,永远没有广告"。描述分成"免费功能"和"开心记 Pro(一次买断)"两段,Pro 那段写明"以后新增的高级功能也包含"。
  - 价格栏写"免费(含 App 内购买)"。
  - 新增"App 内购买项目"一节:
    - 类型：非消耗型
    - 参考名称：开心记 Pro
    - 商品 ID:`com.strawturtle.happyspending.pro`
    - 价格：¥18
    - 显示名称和描述
    - 审核截图：开通页
    - 家人共享：打开
  - 新增提醒：第一个内购项目要和 app 版本一起提交审核;收费前要签"付费 App 协议",并填好银行和税务信息。
  - 英文审核备注:
    - 名称改为 Kaixinji(开心记)
    - 写明 Pro 解锁的功能清单
    - 写明可以用沙盒账号购买，也可以用 Restore Purchases 恢复
    - 删掉 "no data collection" 之外和收费相冲突的说法
  - 截图那一节注明:`6-auto.jpg` 是开通前截的;如果要重截，带 `-proUnlocked` 启动就不会出现 Pro 卡片。
- [ ] **Step 2: privacy.html**
  - 名称全部改为开心记(包括 `<title>` 和 `<h1>`)。
  - "我们收集哪些数据"里加一句"购买由 Apple 处理,我们收不到你的付款信息。"
- [ ] **Step 3: index.html**
  - 名称全部改为开心记，包括 `alt`;tagline 改为"永远没有广告的 iPhone 记账本"。
  - 常见问题加一条"买过 Pro,换手机怎么恢复?":设置 → 开心记 Pro → 恢复购买，用购买时的 Apple 账号;家人共享的成员也一样。
- [ ] **Step 4: README 和清单**
  - README:
    - 开头改为"开心记(仓库名 happy_spending):永远没有广告的 iOS 记账 app"
    - 加上 Pro 设计文档的链接
    - 常用命令里加宿主测试命令，注明必须用 iOS 27.0 模拟器以及原因
  - `manual-test-checklist.md`:加一节"开心记 Pro",写 spec §8 的模拟器检查项和真机沙盒项(快捷指令在后台时能否正确判断开通状态)。
- [ ] **Step 5: 检查**

Run: `grep -n "Happy Spending\|完全免费" docs/app-store/listing.md docs/privacy.html docs/index.html`
Expected: 只剩审核备注里说明旧名 / 仓库名的地方(逐条确认)

- [ ] **Step 6: Commit**

```bash
git add docs README.md
git commit -m "docs: listing, privacy, support and README for 开心记 and Pro"
```
