import SwiftUI

@main
struct BleDataViewerApp: App {
    @StateObject private var viewModel = BleViewModel()

    var body: some Scene {
        WindowGroup {
            MainView()
                .environmentObject(viewModel)
        }
    }
}
