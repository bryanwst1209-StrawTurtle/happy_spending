import SwiftUI
import HappySpendingCore

/// 开通页:只在用户点了锁住的功能或设置页的"开心记 Pro"时出现。
struct PaywallView: View {
    @Environment(ProStore.self) private var pro
    @Environment(\.dismiss) private var dismiss
    @State private var message: String?
    @State private var isRestoring = false

    private let features: [(symbol: String, text: String)] = [
        ("bolt.fill", "自动记账:Apple Pay、屏幕识别、通知"),
        ("externaldrive.fill", "备份与恢复、自动备份"),
        ("tablecells", "导出 CSV"),
        ("photo.fill", "用相册照片做背景"),
        ("sparkles", "以后新增的高级功能也包含"),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    VStack(spacing: 10) {
                        Image("PaywallIcon")
                            .resizable()
                            .frame(width: 96, height: 96)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .accessibilityHidden(true)
                        Text(ProAccess.title).font(.largeTitle.weight(.bold))
                        Text(ProAccess.tagline).font(.title3).foregroundStyle(.secondary)
                    }
                    .padding(.top, 8)

                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(features, id: \.text) { feature in
                            HStack(spacing: 14) {
                                Image(systemName: feature.symbol)
                                    .font(.title3)
                                    .foregroundStyle(Color.accentColor)
                                    .frame(width: 30)
                                Text(feature.text)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))

                    actions

                    Text(ProAccess.noAdsPromise)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .task { if pro.product == nil { await pro.loadProduct() } }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("好") {}
        }
    }

    @ViewBuilder
    private var actions: some View {
        if pro.isUnlocked {
            Label(ProAccess.unlockedTitle, systemImage: "checkmark.seal.fill")
                .font(.headline)
                .foregroundStyle(.green)
                .frame(maxWidth: .infinity, minHeight: 50)
        } else {
            VStack(spacing: 14) {
                if pro.isLoadingProduct {
                    ProgressView().frame(minHeight: 50)
                } else if let product = pro.product {
                    Button {
                        Task { message = await pro.purchase().message }
                    } label: {
                        Group {
                            if pro.isPurchasing {
                                ProgressView()
                            } else {
                                Text(ProAccess.buyTitle(price: product.displayPrice))
                            }
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(pro.isPurchasing || isRestoring)
                } else if pro.productLoadFailed {
                    VStack(spacing: 8) {
                        Text("暂时连不上 App Store").foregroundStyle(.secondary)
                        Button("重试") { Task { await pro.loadProduct() } }
                    }
                    .frame(minHeight: 50)
                } else {
                    ProgressView().frame(minHeight: 50)
                }

                Button {
                    Task {
                        isRestoring = true
                        message = await pro.restore()
                        isRestoring = false
                    }
                } label: {
                    if isRestoring { ProgressView() } else { Text(ProAccess.restoreTitle) }
                }
                .disabled(pro.isPurchasing || isRestoring)
            }
        }
    }
}
