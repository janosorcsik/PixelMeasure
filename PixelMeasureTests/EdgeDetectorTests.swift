import CoreGraphics
import Testing

@MainActor
struct EdgeDetectorTests {
    /// A white 100×60 image with a black 20×10 box at (30, 20).
    private func makeBuffer() throws -> PixelBuffer {
        let context = try #require(CGContext(
            data: nil, width: 100, height: 60, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
        ))
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 100, height: 60))
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        // CoreGraphics' origin is bottom-left: y 30 from the bottom is y 20 from the top.
        context.fill(CGRect(x: 30, y: 30, width: 20, height: 10))
        let image = try #require(context.makeImage())
        return try #require(PixelBuffer(image: image, scale: 2))
    }

    @Test func hoverStopsAtElementEdges() throws {
        let buffer = try makeBuffer()
        let m = EdgeDetector.measure(in: buffer, x: 40, y: 25, tolerance: 8, verticalGuides: [], horizontalGuides: [])
        #expect(m.left == 30 && m.right == 50)
        #expect(m.top == 20 && m.bottom == 30)
        #expect(m.width == 20 && m.height == 10)
    }

    @Test func hoverOnBackgroundRunsToScreenEdge() throws {
        let buffer = try makeBuffer()
        let m = EdgeDetector.measure(in: buffer, x: 5, y: 5, tolerance: 8, verticalGuides: [], horizontalGuides: [])
        #expect(m.left == 0 && m.right == 100 && m.top == 0 && m.bottom == 60)
    }

    @Test func guidesStopTheScan() throws {
        let buffer = try makeBuffer()
        let m = EdgeDetector.measure(in: buffer, x: 5, y: 5, tolerance: 8, verticalGuides: [2, 80], horizontalGuides: [10])
        #expect(m.left == 2 && m.right == 80 && m.top == 0 && m.bottom == 10)
    }

    @Test func highToleranceIgnoresTheEdge() throws {
        let buffer = try makeBuffer()
        let m = EdgeDetector.measure(in: buffer, x: 40, y: 25, tolerance: 255, verticalGuides: [], horizontalGuides: [])
        #expect(m.width == 100 && m.height == 60)
    }

    @Test func selectionSnapsToTheElement() throws {
        let buffer = try makeBuffer()
        let snapped = EdgeDetector.snap(PixelRect(x0: 10, y0: 5, x1: 90, y1: 55), in: buffer, tolerance: 8)
        #expect(snapped == PixelRect(x0: 30, y0: 20, x1: 50, y1: 30))
    }

    @Test func emptySelectionStaysAsDrawn() throws {
        let buffer = try makeBuffer()
        let rect = PixelRect(x0: 60, y0: 5, x1: 90, y1: 40)
        #expect(EdgeDetector.snap(rect, in: buffer, tolerance: 8) == rect)
    }

    @Test func unitsFormatRetinaValues() {
        #expect(MeasureUnit.pixels.format(101, scale: 2) == "101")
        #expect(MeasureUnit.points.format(100, scale: 2) == "50")
        #expect(MeasureUnit.points.format(101, scale: 2) == "50.5")
    }
}
