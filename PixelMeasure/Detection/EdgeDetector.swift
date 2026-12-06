import Foundation

/// Edges are pixel boundaries: a span from `left` to `right` is `right - left` pixels wide.
struct HoverMeasurement: Equatable {
    var x: Int
    var y: Int
    var left: Int
    var right: Int
    var top: Int
    var bottom: Int

    var width: Int { right - left }
    var height: Int { bottom - top }
}

struct PixelRect: Equatable {
    var x0: Int
    var y0: Int
    /// Exclusive.
    var x1: Int
    var y1: Int

    var width: Int { x1 - x0 }
    var height: Int { y1 - y0 }
}

enum EdgeDetector {
    /// Scans left, right, up and down from the pixel until the colour jumps by more than
    /// `tolerance` between two neighbouring pixels (so gradients pass, hard edges stop it).
    /// Guides stop a scan like an edge would.
    static func measure(
        in buffer: PixelBuffer, x: Int, y: Int, tolerance: Int, verticalGuides: [Int], horizontalGuides: [Int]
    ) -> HoverMeasurement {
        let x = min(max(x, 0), buffer.width - 1)
        let y = min(max(y, 0), buffer.height - 1)

        let minX = verticalGuides.filter { $0 <= x }.max() ?? 0
        let maxX = verticalGuides.filter { $0 > x }.min() ?? buffer.width
        let minY = horizontalGuides.filter { $0 <= y }.max() ?? 0
        let maxY = horizontalGuides.filter { $0 > y }.min() ?? buffer.height

        var left = x
        while left > minX, !buffer.differs(buffer.offset(left, y), buffer.offset(left - 1, y), tolerance: tolerance) {
            left -= 1
        }
        var right = x
        while right + 1 < maxX, !buffer.differs(buffer.offset(right, y), buffer.offset(right + 1, y), tolerance: tolerance) {
            right += 1
        }
        var top = y
        while top > minY, !buffer.differs(buffer.offset(x, top), buffer.offset(x, top - 1), tolerance: tolerance) {
            top -= 1
        }
        var bottom = y
        while bottom + 1 < maxY, !buffer.differs(buffer.offset(x, bottom), buffer.offset(x, bottom + 1), tolerance: tolerance) {
            bottom += 1
        }
        return HoverMeasurement(x: x, y: y, left: left, right: right + 1, top: top, bottom: bottom + 1)
    }

    /// Pulls each side of the dragged rectangle inwards until it touches something that isn't
    /// background, giving the bounding box of the element inside. Background is the most common
    /// colour along the rectangle's border. With nothing inside, the rectangle is returned as is.
    static func snap(_ rect: PixelRect, in buffer: PixelBuffer, tolerance: Int) -> PixelRect {
        let rect = PixelRect(
            x0: max(rect.x0, 0), y0: max(rect.y0, 0),
            x1: min(rect.x1, buffer.width), y1: min(rect.y1, buffer.height)
        )
        guard rect.width > 0, rect.height > 0 else { return rect }

        let background = dominantBorderColor(of: rect, in: buffer)
        func rowIsBackground(_ y: Int, _ x0: Int, _ x1: Int) -> Bool {
            for x in x0 ..< x1 where buffer.differs(buffer.offset(x, y), from: background, tolerance: tolerance) { return false }
            return true
        }
        func columnIsBackground(_ x: Int, _ y0: Int, _ y1: Int) -> Bool {
            for y in y0 ..< y1 where buffer.differs(buffer.offset(x, y), from: background, tolerance: tolerance) { return false }
            return true
        }

        var (l, t, r, b) = (rect.x0, rect.y0, rect.x1, rect.y1)
        while t < b, rowIsBackground(t, l, r) { t += 1 }
        guard t < b else { return rect }
        while rowIsBackground(b - 1, l, r) { b -= 1 }
        while columnIsBackground(l, t, b) { l += 1 }
        while columnIsBackground(r - 1, t, b) { r -= 1 }
        return PixelRect(x0: l, y0: t, x1: r, y1: b)
    }

    private static func dominantBorderColor(of rect: PixelRect, in buffer: PixelBuffer) -> PixelColor {
        var counts: [Int: (count: Int, color: PixelColor)] = [:]
        func sample(_ x: Int, _ y: Int) {
            let c = buffer.color(x, y)
            let key = (c.b >> 4) << 8 | (c.g >> 4) << 4 | (c.r >> 4)
            counts[key, default: (0, c)].count += 1
        }
        let stepX = max(rect.width / 256, 1)
        let stepY = max(rect.height / 256, 1)
        for x in stride(from: rect.x0, to: rect.x1, by: stepX) {
            sample(x, rect.y0)
            sample(x, rect.y1 - 1)
        }
        for y in stride(from: rect.y0, to: rect.y1, by: stepY) {
            sample(rect.x0, y)
            sample(rect.x1 - 1, y)
        }
        return counts.values.max { $0.count < $1.count }?.color ?? buffer.color(rect.x0, rect.y0)
    }
}
