import SwiftUI

@main
struct LidarScanApp: App {
    @State private var store = ScanStore()

    var body: some Scene {
        WindowGroup {
            HomeView().environment(store)
        }
    }
}
