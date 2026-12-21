import SwiftUI

@main
struct GreasyAdminApp: App {
    @StateObject private var store = AdminStore()

    var body: some Scene {
        WindowGroup {
            AdminRootView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .tint(AdminTheme.accent)
        }
    }
}
