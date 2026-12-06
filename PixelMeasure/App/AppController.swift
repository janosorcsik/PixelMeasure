import AppKit
import KeyboardShortcuts
import Observation
import os
import ScreenCaptureKit

@Observable
final class AppController {
    private(set) var hasScreenAccess = Permissions.hasScreenAccess

    @ObservationIgnored private let session = OverlaySession()
    @ObservationIgnored private var pollTask: Task<Void, Never>?

    init() {
        KeyboardShortcuts.onKeyUp(for: .measure) { [weak self] in
            self?.toggle()
        }
        pollUntilGranted()
    }

    func toggle() {
        if session.isActive {
            session.stop()
        } else {
            start()
        }
    }

    func requestAccess() {
        if Permissions.wasRequested {
            Permissions.openScreenRecordingSettings()
        } else {
            Permissions.requestScreenAccess()
        }
        pollUntilGranted()
    }

    private func start() {
        hasScreenAccess = Permissions.hasScreenAccess
        guard hasScreenAccess else {
            if Permissions.wasRequested {
                showPermissionAlert()
            } else {
                Permissions.requestScreenAccess()
            }
            pollUntilGranted()
            return
        }
        Task {
            do {
                try await session.start()
            } catch {
                Log.capture.error("capture failed: \(error.localizedDescription)")
                if (error as? SCStreamError)?.code == .userDeclined {
                    showPermissionAlert()
                } else {
                    showAlert(title: "Couldn't capture the screen", text: error.localizedDescription)
                }
            }
        }
    }

    // Refreshes the menu once the user has flipped the switch in System Settings.
    private func pollUntilGranted() {
        guard !hasScreenAccess, pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Permissions.hasScreenAccess {
                try? await Task.sleep(for: .seconds(2))
                if Task.isCancelled { return }
            }
            self?.hasScreenAccess = true
            self?.pollTask = nil
        }
    }

    private func showPermissionAlert() {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Screen Recording access is needed"
        alert.informativeText = "PixelMeasure looks at the pixels on your screen to find the edges of elements. Nothing is recorded or leaves your Mac.\n\nAllow it in System Settings › Privacy & Security › Screen & System Audio Recording, then relaunch PixelMeasure."
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Relaunch")
        alert.addButton(withTitle: "Cancel")
        switch alert.runModal() {
        case .alertFirstButtonReturn: Permissions.openScreenRecordingSettings()
        case .alertSecondButtonReturn: Permissions.relaunch()
        default: break
        }
    }

    private func showAlert(title: String, text: String) {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.runModal()
    }
}
