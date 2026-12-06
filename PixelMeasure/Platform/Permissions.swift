import AppKit
import CoreGraphics

enum Permissions {
    private static let requestedKey = "screenCaptureRequested"

    static var hasScreenAccess: Bool {
        CGPreflightScreenCaptureAccess()
    }

    static var wasRequested: Bool {
        UserDefaults.standard.bool(forKey: requestedKey)
    }

    // The system shows its own dialog the first time and adds the app to the Screen Recording list.
    @discardableResult
    static func requestScreenAccess() -> Bool {
        UserDefaults.standard.set(true, forKey: requestedKey)
        return CGRequestScreenCaptureAccess()
    }

    static func openScreenRecordingSettings() {
        guard let url = URL(string: "x-apple-systempreferences:com.apple.preference.security?Privacy_ScreenCapture") else { return }
        NSWorkspace.shared.open(url)
    }

    // The grant only reaches a running process after a restart.
    static func relaunch() {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}
