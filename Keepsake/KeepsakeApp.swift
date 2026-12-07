import SwiftUI

@main
struct KeepsakeApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            SearchView()
                .environment(model)
                .tint(Color(red: 0.45, green: 0.35, blue: 0.75))
                .onChange(of: phase, initial: true) { _, phase in
                    guard phase == .active, !ProcessInfo.processInfo.isRunningTests else { return }
                    #if DEBUG
                    // Lets a script open the app on a search: -demoQuery "dogs"
                    if let demo = UserDefaults.standard.string(forKey: "demoQuery"), model.query.isEmpty { model.query = demo }
                    #endif
                    Task { await model.refresh() }
                }
        }
    }
}

extension ProcessInfo {
    var isRunningTests: Bool { environment["XCTestConfigurationFilePath"] != nil }
}
