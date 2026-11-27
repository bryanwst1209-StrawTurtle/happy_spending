#if DEBUG
import Foundation
import SwiftData
import HappySpendingCore

/// 只在调试版里有:带 `-demoData` 启动参数、并且账本是空的时候,填入最近 4 个月的演示账单,用来截商店截图。
/// 随机数用固定种子,每次生成的数据都一样。
enum DemoData {
    static func seedIfRequested(in context: ModelContext, now: Date = .now) {
        guard ProcessInfo.processInfo.arguments.contains("-demoData"),
              (try? context.fetchCount(FetchDescriptor<LedgerEntry>())) == 0,
              let categories = try? context.fetch(FetchDescriptor<LedgerCategory>())
        else { return }

        func category(_ name: String, _ child: String? = nil) -> LedgerCategory? {
            guard let top = categories.first(where: { $0.parent == nil && $0.name == name }) else { return nil }
            guard let child else { return top }
            return top.children.first(where: { $0.name == child }) ?? top
        }

        var random = SeededRandom(seed: 20261103)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        var learned = Set<String>()

        func add(
            _ yuan: Double, _ top: String?, _ child: String? = nil, day: Date, hour: Int,
            merchant: String? = nil, auto: EntrySource? = nil, note: String = "", kind: EntryKind = .expense
        ) {
            let category = top.flatMap { category($0, child) }
            let date = calendar.date(byAdding: .hour, value: hour, to: day) ?? day
            context.insert(LedgerEntry(
                amountInCents: Int((yuan * 100).rounded()), kind: kind, date: day, note: note,
                category: category, createdAt: date, calendar: calendar, autoSource: auto, merchant: merchant
            ))
            if auto != nil, let merchant, let category, !learned.contains(merchant) {
                learned.insert(merchant)
                try? MerchantMemory.learn(merchant: merchant, categoryID: MerchantMemory.topLevel(of: category).id, in: context, now: date)
            }
        }

        for offset in 0..<120 {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            let monthsAgo = calendar.dateComponents([.month], from: calendar.dateInterval(of: .month, for: day)!.start,
                                                    to: calendar.dateInterval(of: .month, for: today)!.start).month ?? 0
            // 越早的月份花得越多,每个月都比上个月少一点。
            let scale = 1 + 0.07 * Double(monthsAgo)
            func amount(_ low: Double, _ high: Double) -> Double { (random.next(in: low...high) * scale * 2).rounded() / 2 }
            let weekday = calendar.component(.weekday, from: day)
            let weekend = weekday == 1 || weekday == 7
            let dayOfMonth = calendar.component(.day, from: day)

            if random.chance(0.7) {
                add(amount(9, 22), "餐饮", "早餐", day: day, hour: 8,
                    merchant: random.pick(["楼下咖啡店", "早餐铺"]), auto: random.chance(0.6) ? .screenText : nil)
            }
            if random.chance(0.9) {
                add(amount(18, 42), "餐饮", "午餐", day: day, hour: 12,
                    merchant: random.pick(["公司食堂", "兰州拉面", "轻食沙拉"]), auto: random.chance(0.7) ? .screenText : nil)
            }
            if random.chance(0.55) {
                add(amount(28, 88), "餐饮", "晚餐", day: day, hour: 19,
                    merchant: random.pick(["家门口小馆", "生鲜超市"]), auto: random.chance(0.5) ? .applePay : nil,
                    note: random.chance(0.1) ? "和朋友聚餐" : "")
            }
            if !weekend {
                add(5, "交通", "公交地铁", day: day, hour: 9, merchant: "地铁", auto: .applePay)
                add(5, "交通", "公交地铁", day: day, hour: 18, merchant: "地铁", auto: .applePay)
            }
            if random.chance(0.12) { add(amount(16, 48), "交通", "打车", day: day, hour: 22, merchant: "打车", auto: .screenText) }
            if random.chance(0.25) { add(amount(5, 18), "餐饮", "零食", day: day, hour: 15, merchant: "便利店", auto: .applePay) }
            if random.chance(0.12) { add(amount(30, 160), "日用", day: day, hour: 20, merchant: "生活超市", auto: .applePay) }
            if weekend && random.chance(0.2) { add(amount(45, 90), "娱乐", "电影", day: day, hour: 16, merchant: "电影院", auto: .screenText) }
            if random.chance(0.06) { add(amount(150, 480), "服饰", day: day, hour: 17, merchant: "服装店", auto: .applePay) }
            if random.chance(0.09) { add(amount(60, 200), "宠物", day: day, hour: 11, merchant: "宠物店", auto: .screenText) }
            if random.chance(0.03) { add(amount(300, 1500), "购物", "数码", day: day, hour: 21, merchant: "数码专卖店", auto: .applePay) }
            if random.chance(0.03) { add(amount(20, 80), "医疗", "药品", day: day, hour: 10, merchant: "药店", auto: .applePay) }

            switch dayOfMonth {
            case 1: add(3500, "居住", "房租", day: day, hour: 10, note: "\(calendar.component(.month, from: day)) 月房租")
            case 5:
                add(amount(160, 240), "居住", "水电燃气", day: day, hour: 20)
                add(100, "居住", "网费", day: day, hour: 20)
            case 10: add(15000, "工资", day: day, hour: 9, kind: .income)
            default: break
            }
        }
        // 两笔只有金额的通知账,放在"待归类"里。
        add(32.5, nil, day: today, hour: 13, auto: .notification)
        add(18, nil, day: calendar.date(byAdding: .day, value: -1, to: today) ?? today, hour: 20, auto: .notification)

        // 最近 15 天每天都打开过。
        for offset in 0..<15 {
            if let day = calendar.date(byAdding: .day, value: -offset, to: today) {
                context.insert(OpenDay(day: DayStamp.stamp(day, in: calendar)))
            }
        }
        try? context.save()
    }
}

/// 固定种子的伪随机数(线性同余),让演示数据每次都一样。
private struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func nextUnit() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 11) / Double(1 << 53)
    }
    mutating func next(in range: ClosedRange<Double>) -> Double { range.lowerBound + (range.upperBound - range.lowerBound) * nextUnit() }
    mutating func chance(_ p: Double) -> Bool { nextUnit() < p }
    mutating func pick<T>(_ items: [T]) -> T { items[min(items.count - 1, Int(nextUnit() * Double(items.count)))] }
}
#endif
