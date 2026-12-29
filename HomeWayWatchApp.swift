import SwiftUI

@main
struct HomeWayWatchApp: App {
    @StateObject private var model = WatchModel()

    var body: some Scene {
        WindowGroup {
            HomeView(model: model)
                .task { model.start() }
        }
    }
}
