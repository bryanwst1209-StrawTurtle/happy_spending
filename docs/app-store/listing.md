# App Store 上架信息(简体中文)

填到 App Store Connect 对应的栏目里。括号里是苹果的字数上限。

## 名称(30)

三选一，或者你自己起:

- `开心记账 - Happy Spending`
- `Happy Spending 开心记账`
- `开心记账`

桌面上显示的名字(Info.plist 的 `CFBundleDisplayName`)现在是 `Happy Spending`,在桌面上会被截断成 "HappySpen…"。如果商店名带中文，桌面名建议也改成 `开心记账`(4 个字，能完整显示)。

## 副标题(30)

```
免费无广告，付完款自动记一笔
```

## 宣传文本(170,随时可改，不用重新审核)

```
付完款按一下就记好账:支持 Apple Pay、付款页截图识别和支付通知三种自动记账方式。数据只存在你的手机里，不注册、不联网、没有广告。
```

## 描述(4000)

```
Happy Spending 是一个干净的记账本：免费，没有广告，不用注册，账单只保存在你自己的手机上。

【自动记账】
· Apple Pay:用钱包里的卡付款后，自动记下商户和金额
· 屏幕识别：付款后停在支付成功页或账单详情页，按一下操作按钮或轻点手机背面，识别屏幕上的金额、商户和时间，自动记一笔;在付款消息列表上按，能一次记下一整屏
· 支付通知：在其他 app 里付款收到的支付通知，也能自动记账
· 记住商户：同一个商户归过一次类，以后自动用这个分类
所有识别都在手机本地完成，不保存截图和原文。

【手动记账也很快】
· 大号数字键盘，常用分类排在最前面
· 一级、二级分类，可自定义名称、图标和颜色
· "今天""昨天"一键切换日期，可加备注

【账单与统计】
· 按月查看账单，点标题跳到任意月份，搜索全部历史
· 没有分类的账集中在"待归类"里，随手归好
· 月度和年度统计：分类占比环形图、每日支出
· 导出 CSV,方便在电脑上整理

【备份】
· 一键导出备份文件，换手机时恢复
· 自动备份：每天存一份到你选择的文件夹(比如 iCloud 云盘),保留最近 7 份

【小小的成就感】
· 14 个徽章：第一笔、连续 7 天、待归类清零、比上月花得少……记账更容易坚持

【好看】
· 12 款配色背景，也可以用自己的照片
· 支持深色模式

隐私：不收集任何数据。没有账号、没有广告、没有统计分析，账单永远只在你的手机里。
```

## 关键词(100,用英文逗号分隔，不加空格)

```
记账,账本,自动记账,记账本,支出,花销,开销,消费记录,理财,收支,省钱,月账单,统计,账单,无广告,家庭账本,个人记账,日常开销,截图记账,简洁
```

不要写其他公司或 app 的名字(比如支付宝、微信),苹果审核指南 2.3.7 不允许，会被拒。描述里说明"支持哪些付款方式"不受这条限制，但现在的描述也没有点名。

## 截图(6.9 英寸，1320×2868)

`screenshots/` 里按顺序上传，App Store 会自动缩放给其他尺寸的 iPhone:

1. `1-record.jpg`:记账页
2. `2-bills.jpg`:账单(10 月)
3. `3-stats.jpg`:统计(10 月)
4. `4-badges.jpg`:徽章墙
5. `5-appearance.jpg`:外观配色
6. `6-auto.jpg`:自动入账说明

重新截图：在 iPhone 17 Pro Max 模拟器上全新安装调试版，用 `xcrun simctl launch <设备> com.strawturtle.happyspending -demoData` 启动，会自动填入 4 个月的演示账单(代码在 `HappySpending/Support/DemoData.swift`,只在调试版里有)。截图前用 `xcrun simctl status_bar <设备> override --time 9:41 ...` 把状态栏改整齐。

## 其他栏目

| 栏目 | 填什么 |
|---|---|
| 主要类别 | 财务 |
| 次要类别 | 效率 |
| 价格 | 免费 |
| 年龄分级 | 问卷全部选"无",结果是 4+ |
| App 隐私 | 数据收集:选"否，我们不从此 App 中收集数据" |
| 隐私政策网址 | `https://bryanwst1209-strawturtle.github.io/happy_spending/privacy.html` |
| 技术支持网址 | `https://bryanwst1209-strawturtle.github.io/happy_spending/` |
| 版权 | `2026 <你的名字>` |
| 内容版权 | 不包含第三方内容 |
| 出口合规 | 已在 Info.plist 声明不使用需要申报的加密，上传时不会再问 |

## 审核备注(给审核员看，英文)

```
Happy Spending is an offline bookkeeping app. No account, no network requests, no data collection.

Manual entry: open the app, type an amount on the keypad, pick a category, tap "完成" (Done).

Automatic entry works through the system Shortcuts app and the app's App Intents ("记一笔"):
1. Apple Pay: a personal automation with the Wallet "Transaction" trigger runs "记一笔(Apple Pay)" with the merchant and amount.
2. Screen recognition: a shortcut runs "Take Screenshot" → "Extract Text from Image" → "记一笔(屏幕识别)". The user assigns it to the Action button or Back Tap and runs it on a payment-success screen. The screenshot is passed only to the on-device text recognizer and is not stored.
3. Payment notifications: a personal automation with the "Notification" trigger runs "记一笔(通知)" with the notification title and body.

Step-by-step instructions are in the app under Settings (设置) → 自动入账. No login is required to review any feature.
```
