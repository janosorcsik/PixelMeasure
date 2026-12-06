import AppKit
import CoreVideo
import ScreenCaptureKit

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

enum ScreenCapturer {
    enum Failure: Error {
        case noDisplay
        case conversion
    }

    /// One native-resolution still per screen, taken once when measuring starts so nothing
    /// streams while the overlay is up. PixelMeasure's own windows are left out.
    static func captureAll(_ screens: [NSScreen]) async throws -> [CGDirectDisplayID: PixelBuffer] {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let own = content.applications.filter { $0.bundleIdentifier == Bundle.main.bundleIdentifier }

        var buffers: [CGDirectDisplayID: PixelBuffer] = [:]
        for screen in screens {
            guard let id = screen.displayID,
                  let display = content.displays.first(where: { $0.displayID == id })
            else { continue }

            let filter = SCContentFilter(display: display, excludingApplications: own, exceptingWindows: [])
            let config = SCStreamConfiguration()
            config.width = Int((screen.frame.width * screen.backingScaleFactor).rounded())
            config.height = Int((screen.frame.height * screen.backingScaleFactor).rounded())
            config.showsCursor = false
            config.pixelFormat = kCVPixelFormatType_32BGRA
            config.colorSpaceName = CGColorSpace.sRGB

            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            // The real ratio, in case the display hands back a different size than asked for.
            let scale = CGFloat(image.width) / screen.frame.width
            guard let buffer = PixelBuffer(image: image, scale: scale) else { throw Failure.conversion }
            buffers[id] = buffer
        }
        guard !buffers.isEmpty else { throw Failure.noDisplay }
        return buffers
    }
}
