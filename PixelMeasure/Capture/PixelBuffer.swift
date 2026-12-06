import CoreGraphics

struct PixelColor {
    var b: Int
    var g: Int
    var r: Int
}

/// A screenshot in native pixels, BGRA, row 0 at the top. One per display, alive only while measuring.
final class PixelBuffer {
    let width: Int
    let height: Int
    /// Pixels per point of the display this was captured from (backingScaleFactor).
    let scale: CGFloat
    private nonisolated(unsafe) let data: UnsafeMutablePointer<UInt8>

    init?(image: CGImage, scale: CGFloat) {
        width = image.width
        height = image.height
        self.scale = scale
        let count = width * height * 4
        data = .allocate(capacity: count)
        data.initialize(repeating: 0, count: count)

        guard width > 0, height > 0,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                  space: space,
                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
              )
        else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    }

    deinit {
        data.deallocate()
    }

    @inline(__always) func offset(_ x: Int, _ y: Int) -> Int {
        (y * width + x) * 4
    }

    func color(_ x: Int, _ y: Int) -> PixelColor {
        let p = data + offset(x, y)
        return PixelColor(b: Int(p[0]), g: Int(p[1]), r: Int(p[2]))
    }

    /// Whether two pixels differ by more than `tolerance` in any colour channel.
    @inline(__always) func differs(_ a: Int, _ b: Int, tolerance: Int) -> Bool {
        let p = data + a, q = data + b
        return abs(Int(p[0]) - Int(q[0])) > tolerance
            || abs(Int(p[1]) - Int(q[1])) > tolerance
            || abs(Int(p[2]) - Int(q[2])) > tolerance
    }

    @inline(__always) func differs(_ a: Int, from c: PixelColor, tolerance: Int) -> Bool {
        let p = data + a
        return abs(Int(p[0]) - c.b) > tolerance
            || abs(Int(p[1]) - c.g) > tolerance
            || abs(Int(p[2]) - c.r) > tolerance
    }
}
