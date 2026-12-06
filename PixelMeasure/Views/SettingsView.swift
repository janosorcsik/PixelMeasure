import KeyboardShortcuts
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    let controller: AppController

    @AppStorage(Prefs.unitKey) private var unit = MeasureUnit.points
    @AppStorage(Prefs.toleranceKey) private var tolerance = Prefs.toleranceDefault
    @AppStorage(Prefs.lineWidthKey) private var lineWidth = Prefs.lineWidthDefault
    @AppStorage(Prefs.measureColorKey) private var measureColor = Prefs.measureColorDefault
    @AppStorage(Prefs.guideColorKey) private var guideColor = Prefs.guideColorDefault
    @State private var launchAtLogin = Self.isRegisteredAtLogin
    @State private var launchAtLoginError: String?

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        setLaunchAtLogin(enabled)
                    }
                if let launchAtLoginError {
                    Text(launchAtLoginError)
                        .font(.callout)
                        .foregroundStyle(.red)
                }
            }

            Section("Measuring") {
                KeyboardShortcuts.Recorder("Start or stop", name: .measure)

                Picker("Units", selection: $unit) {
                    ForEach(MeasureUnit.allCases) { unit in
                        Text(unit.title).tag(unit)
                    }
                }

                LabeledContent("Edge tolerance") {
                    HStack {
                        Slider(
                            value: Binding(get: { Double(tolerance) }, set: { tolerance = Int($0) }),
                            in: 0 ... 255, step: 1
                        )
                        .frame(width: 180)
                        Text("\(tolerance)")
                            .monospacedDigit()
                            .frame(width: 32, alignment: .trailing)
                    }
                }
                Text("How much two neighbouring pixels may differ in colour before it counts as an edge. Raise it for gradients and shadows, lower it for faint borders.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section("Appearance") {
                Stepper("Line width: \(lineWidth) pt", value: $lineWidth, in: 1 ... 6)
                ColorPicker("Measure line", selection: colorBinding($measureColor, fallback: Prefs.measureColorDefault), supportsOpacity: false)
                ColorPicker("Guide line", selection: colorBinding($guideColor, fallback: Prefs.guideColorDefault), supportsOpacity: false)
            }

            Section("Screen Recording") {
                LabeledContent("Access") {
                    if controller.hasScreenAccess {
                        Label("Allowed", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("Allow…") { controller.requestAccess() }
                    }
                }
            }

            Section("While measuring") {
                LabeledContent("H / V", value: "Horizontal / vertical guide at the cursor")
                LabeledContent("Drag", value: "Select an area, snapped to the element inside")
                LabeledContent("Drag a guide", value: "Move it, or drop it off screen to remove")
                LabeledContent("⌫ or right-click", value: "Delete the guide or selection under the cursor")
                LabeledContent("U", value: "Switch between points and pixels")
                LabeledContent("↑ / ↓", value: "Tolerance ±1 (⇧ for ±10)")
                LabeledContent("C", value: "Copy the measurement")
                LabeledContent("⎋", value: "Exit")
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
    }

    private func colorBinding(_ hex: Binding<String>, fallback: String) -> Binding<Color> {
        Binding(
            get: { Color(nsColor: NSColor(hex: hex.wrappedValue) ?? NSColor(hex: fallback) ?? .red) },
            set: { hex.wrappedValue = NSColor($0).hexString }
        )
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        guard enabled != Self.isRegisteredAtLogin else { return }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginError = SMAppService.mainApp.status == .requiresApproval
                ? "Allow PixelMeasure in System Settings › General › Login Items."
                : nil
        } catch {
            launchAtLoginError = error.localizedDescription
            launchAtLogin = Self.isRegisteredAtLogin
        }
    }

    private static var isRegisteredAtLogin: Bool {
        let status = SMAppService.mainApp.status
        return status == .enabled || status == .requiresApproval
    }
}
