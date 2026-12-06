import KeyboardShortcuts
import SwiftUI

struct MenuContentView: View {
    let controller: AppController
    @Environment(\.openSettings) private var openSettings
    @AppStorage(Prefs.unitKey) private var unit = MeasureUnit.points

    var body: some View {
        if !controller.hasScreenAccess {
            Button("Allow Screen Recording…") {
                controller.requestAccess()
            }
            Button("Relaunch After Allowing") {
                Permissions.relaunch()
            }
            Divider()
        }

        Button("Start Measuring") {
            controller.toggle()
        }
        // Display only: the app is never active, so this never fires; the Carbon hotkey does.
        .keyboardShortcut(KeyboardShortcuts.getShortcut(for: .measure)?.toSwiftUI)

        Divider()

        Picker("Units", selection: $unit) {
            ForEach(MeasureUnit.allCases) { unit in
                Text(unit.title).tag(unit)
            }
        }
        .pickerStyle(.inline)

        Divider()

        Button("Settings…") {
            NSApp.activate()
            openSettings()
        }
        .keyboardShortcut(",")

        Divider()

        Button("Quit PixelMeasure") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}
