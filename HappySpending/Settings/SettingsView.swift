import SwiftUI
import HappySpendingCore

struct SettingsView: View {
    @Environment(ProStore.self) private var pro

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { pro.showPaywall = true } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "sparkles")
                                .font(.title3)
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ProAccess.title).foregroundStyle(.primary)
                                Text(pro.isUnlocked ? "已开通" : ProAccess.tagline)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .tint(.primary)
                    .appRowBackground()
                }
                Section {
                    NavigationLink {
                        CategoryManagementView()
                    } label: {
                        Label("分类管理", systemImage: "square.grid.2x2")
                    }
                    .appRowBackground()
                    NavigationLink {
                        AutoRecordHelpView()
                    } label: {
                        Label("自动入账", systemImage: "wand.and.stars")
                    }
                    .appRowBackground()
                }
                AppearanceSection()
                BackupSection()
                Section {
                } footer: {
                    VStack(spacing: 4) {
                        Text(ProAccess.settingsNoAds)
                        Text(versionText)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .appListBackground()
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var versionText: String {
        let info = Bundle.main.infoDictionary
        return ProAccess.versionText(
            short: info?["CFBundleShortVersionString"] as? String,
            build: info?["CFBundleVersion"] as? String
        )
    }
}
