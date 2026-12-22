import SwiftUI

/// 设置页里锁住的一行:点了弹出开通页,不执行原功能。
struct ProLockedRow: View {
    @Environment(ProStore.self) private var pro
    let title: String
    let systemImage: String

    var body: some View {
        Button {
            pro.showPaywall = true
        } label: {
            HStack {
                Label(title, systemImage: systemImage)
                Spacer()
                Image(systemName: "lock.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityHint("需要开心记 Pro")
    }
}
