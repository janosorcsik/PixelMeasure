import AppKit

/// The overlay of one display. Works in view points (top-left origin) for drawing and in the
/// screenshot's native pixels for measuring; `buffer.scale` converts between the two.
final class OverlayView: NSView {
    let buffer: PixelBuffer

    private var guides: [Guide] = [] {
        didSet { if guides.count != oldValue.count { needsDisplay = true } }
    }
    private var mouse: CGPoint?
    private var hover: HoverMeasurement?
    private var anchor: CGPoint?
    private var rawSelection: PixelRect?
    private var selection: PixelRect?
    private var draggingGuide: UUID?
    private var flash: String?
    private var flashTask: Task<Void, Never>?

    private var measureColor: NSColor { Prefs.color(forKey: Prefs.measureColorKey, default: Prefs.measureColorDefault) }
    private var guideColor: NSColor { Prefs.color(forKey: Prefs.guideColorKey, default: Prefs.guideColorDefault) }

    /// Guides start below the menu bar (and notch), where they would only be in the way.
    private var menuBarHeight: CGFloat {
        guard let screen = window?.screen else { return 0 }
        return max(screen.frame.maxY - screen.visibleFrame.maxY, 0)
    }
    private let labelAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
        .foregroundColor: NSColor.white,
    ]

    private var scale: CGFloat { buffer.scale }

    init(buffer: PixelBuffer) {
        self.buffer = buffer
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .mouseEnteredAndExited, .cursorUpdate, .activeAlways, .inVisibleRect],
            owner: self
        ))
        super.updateTrackingAreas()
    }

    // MARK: - Coordinates

    private func pixelX(_ point: CGFloat) -> Int { min(max(Int((point * scale).rounded(.down)), 0), buffer.width - 1) }
    private func pixelY(_ point: CGFloat) -> Int { min(max(Int((point * scale).rounded(.down)), 0), buffer.height - 1) }
    private func points(_ pixels: Int) -> CGFloat { CGFloat(pixels) / scale }

    private func format(_ pixels: Int) -> String { Prefs.unit.format(pixels, scale: scale) }
    private func sizeText(width: Int, height: Int) -> String { "\(format(width)) × \(format(height))" }

    // MARK: - State changes

    /// Applies a change and invalidates only what moved: the old and the new dynamic rectangles.
    private func update(_ change: () -> Void) {
        let old = dynamicRects()
        change()
        for rect in old + dynamicRects() { setNeedsDisplay(rect) }
    }

    private func recomputeHover() {
        guard let mouse, anchor == nil, selection == nil, draggingGuide == nil, guide(at: mouse) == nil else {
            hover = nil
            return
        }
        hover = EdgeDetector.measure(
            in: buffer, x: pixelX(mouse.x), y: pixelY(mouse.y), tolerance: Prefs.tolerance,
            verticalGuides: guides.filter { $0.axis == .vertical }.map(\.pixel),
            horizontalGuides: guides.filter { $0.axis == .horizontal }.map(\.pixel)
        )
    }

    private func guide(at point: CGPoint) -> Guide? {
        guides.last { guide in
            let position = (CGFloat(guide.pixel) + 0.5) / scale
            return abs(position - (guide.axis == .vertical ? point.x : point.y)) <= 4
        }
    }

    func syncToMouse() {
        guard let window else { return }
        let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        guard bounds.contains(point) else { return }
        moved(to: point)
    }

    private func moved(to point: CGPoint) {
        update {
            mouse = point
            recomputeHover()
        }
        updateCursor()
    }

    private func updateCursor() {
        guard let mouse, let guide = guide(at: mouse) else {
            NSCursor.crosshair.set()
            return
        }
        (guide.axis == .vertical ? NSCursor.resizeLeftRight : NSCursor.resizeUpDown).set()
    }

    // MARK: - Mouse

    override func mouseMoved(with event: NSEvent) {
        moved(to: convert(event.locationInWindow, from: nil))
    }

    override func mouseEntered(with event: NSEvent) {
        if let window, !window.isKeyWindow { window.makeKey() }
        moved(to: convert(event.locationInWindow, from: nil))
    }

    override func mouseExited(with event: NSEvent) {
        guard draggingGuide == nil, anchor == nil else { return }
        update {
            mouse = nil
            hover = nil
        }
    }

    override func cursorUpdate(with event: NSEvent) {
        updateCursor()
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        update {
            mouse = point
            hover = nil
            selection = nil
            rawSelection = nil
            if let guide = guide(at: point) {
                draggingGuide = guide.id
            } else {
                anchor = point
            }
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        update {
            mouse = point
            if let id = draggingGuide, let index = guides.firstIndex(where: { $0.id == id }) {
                let pixel = guides[index].axis == .vertical ? pixelX(point.x) : pixelY(point.y)
                guides[index].pixel = pixel
            } else if let anchor, rawSelection != nil || hypot(point.x - anchor.x, point.y - anchor.y) > 2 {
                let raw = PixelRect(
                    x0: pixelX(min(anchor.x, point.x)), y0: pixelY(min(anchor.y, point.y)),
                    x1: pixelX(max(anchor.x, point.x)) + 1, y1: pixelY(max(anchor.y, point.y)) + 1
                )
                rawSelection = raw
                selection = EdgeDetector.snap(raw, in: buffer, tolerance: Prefs.tolerance)
            }
        }
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        update {
            if let id = draggingGuide, !bounds.contains(point) {
                guides.removeAll { $0.id == id }
            }
            draggingGuide = nil
            anchor = nil
            mouse = point
            recomputeHover()
        }
        updateCursor()
    }

    override func rightMouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        update {
            if let guide = guide(at: point) {
                guides.removeAll { $0.id == guide.id }
            } else {
                selection = nil
                rawSelection = nil
            }
            mouse = point
            recomputeHover()
        }
        updateCursor()
    }

    // MARK: - Keys

    func handleKey(_ event: NSEvent) {
        switch event.keyCode {
        case 51, 117: deleteUnderCursor()
        case 126: adjustTolerance(by: event.modifierFlags.contains(.shift) ? 10 : 1)
        case 125: adjustTolerance(by: event.modifierFlags.contains(.shift) ? -10 : -1)
        default:
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "h": addGuide(.horizontal)
            case "v": addGuide(.vertical)
            case "u": toggleUnit()
            case "c": copyMeasurement()
            default: break
            }
        }
    }

    private func addGuide(_ axis: GuideAxis) {
        guard let mouse else { return }
        let pixel = axis == .vertical ? pixelX(mouse.x) : pixelY(mouse.y)
        guard !guides.contains(where: { $0.axis == axis && $0.pixel == pixel }) else { return }
        update {
            guides.append(Guide(axis: axis, pixel: pixel))
            recomputeHover()
        }
        updateCursor()
    }

    private func deleteUnderCursor() {
        update {
            if let mouse, let guide = guide(at: mouse) {
                guides.removeAll { $0.id == guide.id }
            } else {
                selection = nil
                rawSelection = nil
            }
            recomputeHover()
        }
        updateCursor()
    }

    private func adjustTolerance(by delta: Int) {
        Prefs.tolerance += delta
        update {
            if let rawSelection {
                selection = EdgeDetector.snap(rawSelection, in: buffer, tolerance: Prefs.tolerance)
            }
            recomputeHover()
        }
        needsDisplay = true
    }

    private func toggleUnit() {
        Prefs.unit = Prefs.unit == .points ? .pixels : .points
        needsDisplay = true
    }

    private func copyMeasurement() {
        let text: String
        if let selection {
            text = sizeText(width: selection.width, height: selection.height)
        } else if let hover {
            text = sizeText(width: hover.width, height: hover.height)
        } else {
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)

        flash = "Copied \(text) \(Prefs.unit.suffix)"
        needsDisplay = true
        flashTask?.cancel()
        flashTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            self?.flash = nil
            self?.needsDisplay = true
        }
    }

    // MARK: - Layout

    private func textSize(_ text: String) -> CGSize {
        NSAttributedString(string: text, attributes: labelAttributes).size()
    }

    private func pillFrame(_ text: String) -> NSRect {
        let size = textSize(text)
        return NSRect(x: 0, y: 0, width: ceil(size.width) + 16, height: ceil(size.height) + 8)
    }

    /// Next to the cursor, flipped to the other side near the screen edges.
    private func labelFrame(_ text: String, near point: CGPoint) -> NSRect {
        var frame = pillFrame(text)
        frame.origin = CGPoint(x: point.x + 16, y: point.y + 16)
        if frame.maxX > bounds.maxX - 4 { frame.origin.x = point.x - 16 - frame.width }
        if frame.maxY > bounds.maxY - 4 { frame.origin.y = point.y - 16 - frame.height }
        return frame
    }

    private func selectionRect(_ s: PixelRect) -> NSRect {
        NSRect(x: points(s.x0), y: points(s.y0), width: points(s.width), height: points(s.height))
    }

    private func selectionLabelFrame(_ s: PixelRect) -> NSRect {
        let rect = selectionRect(s)
        var frame = pillFrame(sizeText(width: s.width, height: s.height))
        frame.origin = CGPoint(x: min(max(rect.maxX - frame.width, 4), bounds.maxX - frame.width - 4), y: rect.maxY + 6)
        if frame.maxY > bounds.maxY - 4 { frame.origin.y = max(rect.minY - 6 - frame.height, 4) }
        return frame
    }

    private func statusText() -> String {
        if let flash { return flash }
        return "\(Prefs.unit.suffix) · tolerance \(Prefs.tolerance)     H V guide   U unit   ↑↓ tolerance   C copy   ⌫ delete   ⎋ exit"
    }

    private func statusFrame() -> NSRect {
        var frame = pillFrame(statusText())
        frame.origin.x = bounds.midX - frame.width / 2
        frame.origin.y = bounds.maxY - frame.height - 28
        if let mouse, frame.insetBy(dx: -60, dy: -60).contains(mouse) {
            frame.origin.y = 28
        }
        return frame
    }

    /// Everything that moves with the mouse; a change redraws these old and new areas only.
    private func dynamicRects() -> [NSRect] {
        var rects: [NSRect] = []
        if let hover {
            let x = points(hover.x), y = points(hover.y)
            rects.append(NSRect(x: points(hover.left) - 6, y: y - 6, width: points(hover.width) + 12, height: 12))
            rects.append(NSRect(x: x - 6, y: points(hover.top) - 6, width: 12, height: points(hover.height) + 12))
            rects.append(labelFrame(sizeText(width: hover.width, height: hover.height), near: CGPoint(x: x, y: y)).insetBy(dx: -3, dy: -3))
        }
        if let current = selection ?? rawSelection {
            rects.append(selectionRect(current).insetBy(dx: -3, dy: -3))
            rects.append(selectionLabelFrame(current).insetBy(dx: -3, dy: -3))
        }
        if let raw = rawSelection, anchor != nil {
            rects.append(selectionRect(raw).insetBy(dx: -3, dy: -3))
        }
        if let id = draggingGuide, let guide = guides.first(where: { $0.id == id }) {
            let position = points(guide.pixel)
            rects.append(guide.axis == .vertical
                ? NSRect(x: position - 3, y: 0, width: 6, height: bounds.height)
                : NSRect(x: 0, y: position - 3, width: bounds.width, height: 6))
            rects.append(tagFrame(guide).insetBy(dx: -3, dy: -3))
        }
        // The status pill hops to the top when the cursor comes near it.
        rects.append(statusFrame().insetBy(dx: -3, dy: -3))
        return rects
    }

    private func positionText(_ guide: Guide) -> String { format(guide.pixel) }

    /// The tag sits at the screen edge the guide starts from.
    private func tagFrame(_ guide: Guide) -> NSRect {
        var frame = pillFrame(positionText(guide))
        let position = points(guide.pixel) + 0.5 / scale
        if guide.axis == .vertical {
            frame.origin = CGPoint(x: min(max(position - frame.width / 2, 2), bounds.maxX - frame.width - 2), y: menuBarHeight + 4)
        } else {
            frame.origin = CGPoint(x: 4, y: position - frame.height / 2)
        }
        return frame
    }

    private func guideText(_ guide: Guide) -> String {
        "\(guide.axis == .vertical ? "x" : "y") \(format(guide.pixel))"
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        // Windows let clicks through where they are fully transparent, so the "empty" overlay
        // is not quite empty: an alpha of 1% is invisible but catches every click.
        NSColor(white: 0, alpha: 0.01).setFill()
        dirtyRect.fill(using: .copy)

        for guide in guides where intersects(guide, dirtyRect) { drawGuide(guide) }
        if let hover { drawHover(hover) }
        if let selection { drawSelection(selection) }
        for guide in guides { drawPill(positionText(guide), in: tagFrame(guide), color: guideColor) }
        drawPill(statusText(), in: statusFrame(), alpha: 0.7)
    }

    private func intersects(_ guide: Guide, _ rect: NSRect) -> Bool {
        let position = points(guide.pixel)
        return guide.axis == .vertical
            ? rect.maxX >= position - 2 && rect.minX <= position + 2
            : rect.maxY >= position - 2 && rect.minY <= position + 2
    }

    private func drawGuide(_ guide: Guide) {
        guideColor.setFill()
        let thickness = Prefs.lineWidth
        let position = points(guide.pixel) + 0.5 / scale - thickness / 2
        let top = menuBarHeight
        (guide.axis == .vertical
            ? NSRect(x: position, y: top, width: thickness, height: bounds.height - top)
            : NSRect(x: 0, y: position, width: bounds.width, height: thickness)).fill()
    }

    private func drawHover(_ hover: HoverMeasurement) {
        let thickness = Prefs.lineWidth
        let half = thickness / 2
        let x = points(hover.x) + 0.5 / scale, y = points(hover.y) + 0.5 / scale
        let left = points(hover.left), right = points(hover.right)
        let top = points(hover.top), bottom = points(hover.bottom)

        measureColor.setFill()
        NSRect(x: left, y: y - half, width: right - left, height: thickness).fill()
        NSRect(x: x - half, y: top, width: thickness, height: bottom - top).fill()
        // End caps.
        NSRect(x: left, y: y - 5, width: thickness, height: 11).fill()
        NSRect(x: right - thickness, y: y - 5, width: thickness, height: 11).fill()
        NSRect(x: x - 5, y: top, width: 11, height: thickness).fill()
        NSRect(x: x - 5, y: bottom - thickness, width: 11, height: thickness).fill()

        let text = sizeText(width: hover.width, height: hover.height)
        drawPill(text, in: labelFrame(text, near: CGPoint(x: x, y: y)), color: measureColor)
    }

    private func drawSelection(_ selection: PixelRect) {
        let rect = selectionRect(selection)
        NSColor.controlAccentColor.withAlphaComponent(0.14).setFill()
        rect.fill()

        if let rawSelection, anchor != nil {
            let dashed = NSBezierPath(rect: selectionRect(rawSelection).insetBy(dx: 0.5, dy: 0.5))
            dashed.lineWidth = 1
            dashed.setLineDash([4, 3], count: 2, phase: 0)
            NSColor.white.withAlphaComponent(0.6).setStroke()
            dashed.stroke()
        }

        NSColor.controlAccentColor.setFill()
        let t = 1 / scale
        NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: t).fill()
        NSRect(x: rect.minX, y: rect.maxY - t, width: rect.width, height: t).fill()
        NSRect(x: rect.minX, y: rect.minY, width: t, height: rect.height).fill()
        NSRect(x: rect.maxX - t, y: rect.minY, width: t, height: rect.height).fill()

        drawPill(sizeText(width: selection.width, height: selection.height), in: selectionLabelFrame(selection), color: measureColor)
    }

    private func drawPill(_ text: String, in frame: NSRect, alpha: CGFloat = 0.88, color: NSColor? = nil) {
        (color ?? NSColor(white: 0.08, alpha: alpha)).setFill()
        let radius = color == nil ? frame.height / 2 : 4
        NSBezierPath(roundedRect: frame, xRadius: radius, yRadius: radius).fill()
        let string = NSAttributedString(string: text, attributes: labelAttributes)
        let size = string.size()
        string.draw(at: CGPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2))
    }
}
