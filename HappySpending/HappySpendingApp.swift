import SwiftUI
import SwiftData
import HappySpendingCore

@main
struct HappySpendingApp: App {
    @State private var appearance = AppearanceModel()
    @State private var backup = BackupService()
    @State private var achievements = AchievementCenter()
    @State private var pro = ProStore()

    init() {
        #if DEBUG
        DemoData.seedIfRequested(in: SharedModelContainer.shared.mainContext)
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(appearance)
                .environment(backup)
                .environment(achievements)
                .environment(pro)
        }
        .modelContainer(SharedModelContainer.shared)
    }
}
