import SwiftUI

@main
struct HomeWayApp: App {
    @StateObject private var store = ProfileStore()
    @StateObject private var session = PhoneSession()

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                SetupView()
            }
            .environmentObject(store)
            .environmentObject(session)
        }
    }
}
