import AppKit

final class CenteringClipView: NSClipView {
    override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
        var result = super.constrainBoundsRect(proposedBounds)
        guard let documentView else { return result }
        if documentView.frame.width < proposedBounds.width {
            result.origin.x = (documentView.frame.width - proposedBounds.width) / 2
        }
        if documentView.frame.height < proposedBounds.height {
            result.origin.y = (documentView.frame.height - proposedBounds.height) / 2
        }
        return result
    }
}

enum MarkTool: String, CaseIterable {
    case arrow = "Arrow"
    case rectangle = "Rectangle"
    case oval = "Oval"
    case pen = "Pen"
    case text = "Text"
    case pixelate = "Pixelate"
    case redact = "Redact"
    case roundedRectangle = "Rounded Rectangle"
    case line = "Line"
    case highlighter = "Highlighter"
    case stamp = "Stamp"
    case crop = "Crop"

    var kind: Mark.Kind {
        switch self {
        case .arrow: return .arrow
        case .rectangle: return .rectangle
        case .oval: return .oval
        case .pen: return .pen
        case .text: return .text
        case .pixelate: return .pixelate
        case .redact: return .redact
        case .roundedRectangle: return .roundedRectangle
        case .line: return .line
        case .highlighter: return .highlighter
        case .stamp: return .stamp
        case .crop: return .rectangle
        }
    }
}

final class CanvasView: NSView, NSTextFieldDelegate {
    let baseImage: NSImage
    let sourceSize: NSSize
    var pixelSize: NSSize { cropRect?.size ?? sourceSize }
    var cropRect: NSRect? {
        didSet {
            frame.size = pixelSize
            needsDisplay = true
        }
    }
    var marks: [Mark] = [] { didSet { needsDisplay = true } }
    var tool: MarkTool = .arrow {
        didSet {
            if tool != oldValue {
                commitInlineText()
                selectedMark = nil
                needsDisplay = true
            }
        }
    }
    var inkColor: NSColor = .systemRed
    var lineWidth: Double = 4
    var onMark: ((Mark) -> Void)?
    var onUpdateMark: ((Int, Mark) -> Void)?
    var onCrop: ((NSRect) -> Void)?
    var stampSymbol = "✓"
    private var pending: Mark?
    private var selectedMark: Int?
    private var editingField: NSTextField?
    private var editingMark: Int?
    private var editingPoint: NSPoint?
    private var dragStart: NSPoint?
    private var dragOriginal: Mark?
    private var resizing = false

    init(imageURL: URL) throws {
        let data = try Data(contentsOf: imageURL)
        guard let bitmap = NSBitmapImageRep(data: data) else {
            throw NSError(domain: "Snapmark", code: 2, userInfo: [NSLocalizedDescriptionKey: "The saved image could not be opened."])
        }
        sourceSize = NSSize(width: bitmap.pixelsWide, height: bitmap.pixelsHigh)
        baseImage = NSImage(size: sourceSize)
        baseImage.addRepresentation(bitmap)
        super.init(frame: NSRect(origin: .zero, size: sourceSize))
        wantsLayer = true
    }

    required init?(coder: NSCoder) { nil }

    override var acceptsFirstResponder: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
        baseImage.draw(in: bounds, from: cropRect ?? NSRect(origin: .zero, size: sourceSize), operation: .copy, fraction: 1)
        NSGraphicsContext.current?.cgContext.saveGState()
        NSGraphicsContext.current?.cgContext.clip(to: bounds)
        if let cropRect { NSGraphicsContext.current?.cgContext.translateBy(x: -cropRect.minX, y: -cropRect.minY) }
        for (index, mark) in marks.enumerated() where mark.kind != .redact && index != editingMark { draw(mark) }
        if let pending, tool != .crop && tool != .redact { draw(pending) }
        for mark in marks where mark.kind == .redact { draw(mark) }
        if let pending, tool == .redact { draw(pending) }
        NSGraphicsContext.current?.cgContext.restoreGState()
        if let selectedMark, selectedMark < marks.count, editingField == nil,
           (marks[selectedMark].kind == .text || marks[selectedMark].kind == .stamp) {
            drawSelection(for: marks[selectedMark])
        }
        if let pending, tool == .crop {
            let start = local(pending.start.point)
            let end = local(pending.end.point)
            let rect = NSRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
            NSColor.white.setStroke()
            let outline = NSBezierPath(rect: rect)
            outline.lineWidth = 2
            outline.stroke()
        }
    }

    override func mouseDown(with event: NSEvent) {
        let localPoint = convert(event.locationInWindow, from: nil)
        guard bounds.contains(localPoint) else { return }
        let location = source(localPoint)
        if tool == .text || tool == .stamp {
            if editingField != nil { commitInlineText() }
            if let selectedMark, selectedMark < marks.count,
               handleRect(for: marks[selectedMark]).insetBy(dx: -5, dy: -5).contains(localPoint) {
                beginDrag(index: selectedMark, at: location, resizing: true)
                return
            }
            if let index = marks.indices.reversed().first(where: {
                let mark = marks[$0]
                return (mark.kind == .text || mark.kind == .stamp) &&
                    markRect(mark).insetBy(dx: -6, dy: -6).contains(localPoint)
            }) {
                selectedMark = index
                needsDisplay = true
                if event.clickCount > 1, marks[index].kind == .text {
                    beginText(at: marks[index].start.point, editing: index)
                } else {
                    beginDrag(index: index, at: location, resizing: false)
                }
                return
            }
            selectedMark = nil
            needsDisplay = true
            if tool == .text { beginText(at: location, editing: nil); return }
            let mark = Mark(kind: .stamp, start: CanvasPoint(location), end: CanvasPoint(location), points: [], color: InkColor(inkColor), width: lineWidth, text: stampSymbol)
            onMark?(mark)
            selectedMark = marks.indices.last
            needsDisplay = true
            return
        }
        pending = Mark(kind: tool.kind, start: CanvasPoint(location), end: CanvasPoint(location), points: [CanvasPoint(location)], color: InkColor(inkColor), width: lineWidth, text: nil)
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        if let selectedMark, let dragStart, let original = dragOriginal {
            let point = source(convert(event.locationInWindow, from: nil))
            let dx = point.x - dragStart.x
            let dy = point.y - dragStart.y
            var updated = original
            if resizing {
                let rect = markRect(original)
                let scale = max(0.25, 1 + max(dx / max(rect.width, 1), dy / max(rect.height, 1)))
                updated.width = min(24, max(1.5, original.width * scale))
            } else {
                updated.start = CanvasPoint(NSPoint(x: original.start.x + dx, y: original.start.y + dy))
                updated.end = updated.start
            }
            marks[selectedMark] = updated
            return
        }
        guard pending != nil else { return }
        let point = convert(event.locationInWindow, from: nil)
        let clamped = source(NSPoint(x: max(0, min(point.x, bounds.maxX)), y: max(0, min(point.y, bounds.maxY))))
        pending?.end = CanvasPoint(clamped)
        if tool == .pen || tool == .highlighter { pending?.points.append(CanvasPoint(clamped)) }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if let selectedMark, let original = dragOriginal {
            dragStart = nil
            dragOriginal = nil
            let updated = marks[selectedMark]
            if updated.start.x != original.start.x || updated.start.y != original.start.y || updated.width != original.width {
                onUpdateMark?(selectedMark, updated)
            }
            return
        }
        guard let mark = pending else { return }
        pending = nil
        let start = mark.start.point
        let end = mark.end.point
        if hypot(end.x - start.x, end.y - start.y) > 2 || mark.points.count > 2 {
            if tool == .crop {
                let rect = NSRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
                onCrop?(rect)
            } else { onMark?(mark) }
        }
        needsDisplay = true
    }

    func pngData() -> Data? {
        commitInlineText()
        let width = Int(pixelSize.width)
        let height = Int(pixelSize.height)
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        let output = NSRect(origin: .zero, size: pixelSize)
        baseImage.draw(in: output, from: cropRect ?? NSRect(origin: .zero, size: sourceSize), operation: .copy, fraction: 1)
        context.cgContext.clip(to: output)
        if let cropRect { context.cgContext.translateBy(x: -cropRect.minX, y: -cropRect.minY) }
        for mark in marks where mark.kind != .redact { draw(mark) }
        for mark in marks where mark.kind == .redact { draw(mark) }
        context.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.representation(using: .png, properties: [:])
    }

    private func draw(_ mark: Mark) {
        let start = mark.start.point
        let end = mark.end.point
        let rect = NSRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
        mark.color.color.setStroke()
        mark.color.color.setFill()
        let path = NSBezierPath()
        path.lineWidth = mark.width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round

        switch mark.kind {
        case .arrow:
            path.move(to: start)
            path.line(to: end)
            let angle = atan2(end.y - start.y, end.x - start.x)
            let head = max(12, mark.width * 4)
            for offset in [-Double.pi / 6, Double.pi / 6] {
                path.move(to: end)
                path.line(to: NSPoint(x: end.x - head * cos(angle + offset), y: end.y - head * sin(angle + offset)))
            }
            path.stroke()
        case .rectangle:
            path.appendRect(rect)
            path.stroke()
        case .roundedRectangle:
            path.appendRoundedRect(rect, xRadius: 12, yRadius: 12)
            path.stroke()
        case .oval:
            path.appendOval(in: rect)
            path.stroke()
        case .line:
            path.move(to: start)
            path.line(to: end)
            path.stroke()
        case .pen, .highlighter:
            if mark.kind == .highlighter {
                mark.color.color.withAlphaComponent(0.35).setStroke()
                path.lineWidth = max(mark.width, 16)
            }
            guard let first = mark.points.first else { return }
            path.move(to: first.point)
            for point in mark.points.dropFirst() { path.line(to: point.point) }
            path.stroke()
        case .text:
            (mark.text ?? "").draw(at: start, withAttributes: textAttributes(for: mark))
        case .stamp:
            let diameter = max(22, mark.width * 11)
            let stampRect = NSRect(x: start.x - diameter / 2, y: start.y - diameter / 2, width: diameter, height: diameter)
            let circle = NSBezierPath(ovalIn: stampRect)
            circle.lineWidth = diameter * 5 / 44
            circle.stroke()
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: diameter * 25 / 44, weight: .bold),
                .foregroundColor: mark.color.color
            ]
            let symbol = mark.text ?? "✓"
            let size = symbol.size(withAttributes: attributes)
            symbol.draw(at: NSPoint(x: start.x - size.width / 2, y: start.y - size.height / 2), withAttributes: attributes)
        case .redact:
            guard let context = NSGraphicsContext.current?.cgContext else { return }
            context.saveGState()
            context.setBlendMode(.copy)
            context.setShouldAntialias(false)
            context.setFillColor(NSColor.black.cgColor)
            context.fill(CGRect(x: floor(rect.minX), y: floor(rect.minY), width: ceil(rect.maxX) - floor(rect.minX), height: ceil(rect.maxY) - floor(rect.minY)))
            context.restoreGState()
        case .pixelate:
            guard rect.width > 2, rect.height > 2,
                  let image = baseImage.cgImage(forProposedRect: nil, context: nil, hints: nil),
                  let crop = image.cropping(to: CGRect(x: rect.minX, y: sourceSize.height - rect.maxY, width: rect.width, height: rect.height)),
                  let context = NSGraphicsContext.current?.cgContext else { return }
            context.saveGState()
            context.interpolationQuality = .none
            let tile = max(1, Int(min(rect.width, rect.height) / 12))
            let smallWidth = max(1, Int(rect.width) / tile)
            let smallHeight = max(1, Int(rect.height) / tile)
            guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
                  let bitmap = CGContext(data: nil, width: smallWidth, height: smallHeight, bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
                context.restoreGState()
                return
            }
            bitmap.interpolationQuality = .low
            bitmap.draw(crop, in: CGRect(x: 0, y: 0, width: smallWidth, height: smallHeight))
            if let pixelated = bitmap.makeImage() { context.draw(pixelated, in: rect) }
            context.restoreGState()
        }
    }

    private func textAttributes(for mark: Mark) -> [NSAttributedString.Key: Any] {
        [
            .font: NSFont.systemFont(ofSize: max(9, mark.width * 6), weight: .semibold),
            .foregroundColor: mark.color.color
        ]
    }

    private func markRect(_ mark: Mark) -> NSRect {
        let start = local(mark.start.point)
        if mark.kind == .stamp {
            let diameter = max(22, mark.width * 11)
            return NSRect(x: start.x - diameter / 2, y: start.y - diameter / 2, width: diameter, height: diameter)
        }
        let size = (mark.text ?? "").size(withAttributes: textAttributes(for: mark))
        return NSRect(origin: start, size: NSSize(width: max(12, size.width), height: max(18, size.height)))
    }

    private func handleRect(for mark: Mark) -> NSRect {
        let rect = markRect(mark)
        return NSRect(x: rect.maxX - 5, y: rect.maxY - 5, width: 10, height: 10)
    }

    private func drawSelection(for mark: Mark) {
        let rect = markRect(mark).insetBy(dx: -4, dy: -4)
        let outline = NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4)
        outline.lineWidth = 1.5
        NSColor.white.withAlphaComponent(0.9).setStroke()
        outline.stroke()
        let handle = NSBezierPath(roundedRect: handleRect(for: mark), xRadius: 2, yRadius: 2)
        NSColor.systemBlue.setFill()
        handle.fill()
        NSColor.white.setStroke()
        handle.stroke()
    }

    private func beginDrag(index: Int, at point: NSPoint, resizing: Bool) {
        selectedMark = index
        dragStart = point
        dragOriginal = marks[index]
        self.resizing = resizing
        needsDisplay = true
    }

    private func beginText(at point: NSPoint, editing index: Int?) {
        let mark = index.map { marks[$0] }
        let font = NSFont.systemFont(ofSize: max(9, (mark?.width ?? lineWidth) * 6), weight: .semibold)
        let field = NSTextField(string: mark?.text ?? "")
        field.font = font
        field.textColor = mark?.color.color ?? inkColor
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.delegate = self
        field.cell?.wraps = false
        let origin = local(point)
        field.frame = NSRect(x: origin.x - 2, y: origin.y - 2, width: 160, height: font.pointSize + 10)
        editingField = field
        editingMark = index
        editingPoint = point
        selectedMark = index
        addSubview(field)
        resizeTextField()
        window?.makeFirstResponder(field)
        field.selectText(nil)
        needsDisplay = true
    }

    private func resizeTextField() {
        guard let field = editingField, let font = field.font else { return }
        let textWidth = (field.stringValue.isEmpty ? "Text" : field.stringValue).size(withAttributes: [.font: font]).width
        let maximum = max(40, bounds.maxX - field.frame.minX + 2)
        field.frame.size.width = min(maximum, max(80, textWidth + 18))
    }

    func controlTextDidChange(_ notification: Notification) { resizeTextField() }

    func controlTextDidEndEditing(_ notification: Notification) { commitInlineText() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch NSStringFromSelector(commandSelector) {
        case "insertNewline:":
            commitInlineText()
            return true
        case "cancelOperation:":
            cancelInlineText()
            return true
        default: return false
        }
    }

    func commitInlineText() {
        guard let field = editingField, let point = editingPoint else { return }
        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let index = editingMark
        editingField = nil
        editingMark = nil
        editingPoint = nil
        field.removeFromSuperview()
        if !text.isEmpty {
            if let index {
                var mark = marks[index]
                if mark.text != text {
                    mark.text = text
                    onUpdateMark?(index, mark)
                }
                selectedMark = index
            } else {
                let mark = Mark(kind: .text, start: CanvasPoint(point), end: CanvasPoint(point), points: [], color: InkColor(inkColor), width: lineWidth, text: text)
                onMark?(mark)
                selectedMark = marks.indices.last
            }
        }
        needsDisplay = true
    }

    private func cancelInlineText() {
        let field = editingField
        editingField = nil
        editingMark = nil
        editingPoint = nil
        field?.removeFromSuperview()
        needsDisplay = true
    }

    private func source(_ point: NSPoint) -> NSPoint {
        NSPoint(x: point.x + (cropRect?.minX ?? 0), y: point.y + (cropRect?.minY ?? 0))
    }

    private func local(_ point: NSPoint) -> NSPoint {
        NSPoint(x: point.x - (cropRect?.minX ?? 0), y: point.y - (cropRect?.minY ?? 0))
    }
}
