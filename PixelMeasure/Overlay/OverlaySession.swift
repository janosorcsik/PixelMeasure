import AppKit

/// One measuring run: captures every display, puts an overlay on each, routes keys, tears it all down.
final class OverlaySession {
    private(set) var isActive = false
    private var isStarting = false
    private var overlays: [(panel: OverlayPanel, view: OverlayView)] = []
    private var keyMonitor: Any?
    private var screenObserver: NSObjectProtocol?

    func start() async throws {
        guard !isActive, !isStarting else { return }
        isStarting = true
        defer { isStarting = false }

        let screens = NSScreen.screens
        let buffers = try await ScreenCapturer.captureAll(screens)

        for screen in screens {
            guard let id = screen.displayID, let buffer = buffers[id] else { continue }
            let view = OverlayView(buffer: buffer)
            overlays.append((OverlayPanel(screen: screen, view: view), view))
        }
        guard !overlays.isEmpty else { return }
        isActive = true

        NSApp.activate()
        let mouse = NSEvent.mouseLocation
        let primary = overlays.first { $0.panel.frame.contains(mouse) } ?? overlays[0]
        for overlay in overlays where overlay.panel !== primary.panel {
            overlay.panel.orderFrontRegardless()
        }
        primary.panel.makeKeyAndOrderFront(nil)
        primary.panel.makeFirstResponder(primary.view)
        for overlay in overlays { overlay.view.syncToMouse() }

        // A local monitor sees every key press whichever overlay is key, and swallows it (no beep).
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
            return nil
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
    }

    func stop() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        keyMonitor = nil
        screenObserver = nil
        for overlay in overlays {
            overlay.panel.orderOut(nil)
            overlay.panel.contentView = nil
        }
        overlays = []
        guard isActive else { return }
        isActive = false
        NSCursor.arrow.set()
        NSApp.deactivate()
    }

    private func handle(_ event: NSEvent) {
        if event.keyCode == 53 {
            stop()
            return
        }
        let mouse = NSEvent.mouseLocation
        let target = overlays.first { $0.panel.frame.contains(mouse) } ?? overlays.first
        target?.view.handleKey(event)
    }
}
