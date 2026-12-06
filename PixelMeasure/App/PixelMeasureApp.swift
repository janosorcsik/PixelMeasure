import SwiftUI

@main
struct PixelMeasureApp: App {
    @State private var controller = AppController()

    var body: some Scene {
        MenuBarExtra("PixelMeasure", systemImage: "ruler") {
            MenuContentView(controller: controller)
        }

        Settings {
            SettingsView(controller: controller)
        }
        .windowResizability(.contentSize)
    }
}
