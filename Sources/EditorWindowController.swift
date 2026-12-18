import AppKit
import UniformTypeIdentifiers

final class ExportDragView: NSView, NSDraggingSource {
    var makeFile: (() -> URL?)?
    var formatLabel = "PNG" { didSet { toolTip = "Drag the \(formatLabel) into Finder or another app" } }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        toolTip = "Drag the finished PNG into Finder or another app"
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        let pill = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 13, yRadius: 13)
        NSColor(srgbRed: 0.24, green: 0.28, blue: 0.29, alpha: 1).setFill()
        pill.fill()
        NSColor(srgbRed: 0.37, green: 0.41, blue: 0.42, alpha: 1).setStroke()
        pill.lineWidth = 1
        pill.stroke()

        NSColor(srgbRed: 0.72, green: 0.78, blue: 0.79, alpha: 1).setFill()
        for x in [13.0, 17.0] {
            for y in [8.0, 12.0, 16.0] {
                NSBezierPath(ovalIn: NSRect(x: x, y: y, width: 2, height: 2)).fill()
            }
        }

        let text = "Drag image"
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor(calibratedWhite: 0.94, alpha: 1)
        ]
        let size = text.size(withAttributes: attributes)
        text.draw(at: NSPoint(x: 29, y: (bounds.height - size.height) / 2), withAttributes: attributes)

        let arrow = NSBezierPath()
        arrow.lineWidth = 1.6
        arrow.lineCapStyle = .round
        arrow.lineJoinStyle = .round
        arrow.move(to: NSPoint(x: bounds.maxX - 20, y: 9))
        arrow.line(to: NSPoint(x: bounds.maxX - 12, y: 17))
        arrow.move(to: NSPoint(x: bounds.maxX - 18, y: 17))
        arrow.line(to: NSPoint(x: bounds.maxX - 12, y: 17))
        arrow.line(to: NSPoint(x: bounds.maxX - 12, y: 11))
        NSColor(srgbRed: 0.56, green: 0.78, blue: 0.81, alpha: 1).setStroke()
        arrow.stroke()
    }

    override func mouseDown(with event: NSEvent) {
        guard let url = makeFile?() else { return }
        let item = NSPasteboardItem()
        item.setString(url.absoluteString, forType: .fileURL)
        let draggingItem = NSDraggingItem(pasteboardWriter: item)
        draggingItem.setDraggingFrame(bounds, contents: snapshot())
        beginDraggingSession(with: [draggingItem], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }

    private func snapshot() -> NSImage {
        let image = NSImage(size: bounds.size)
        image.lockFocus()
        draw(bounds)
        image.unlockFocus()
        return image
    }
}

final class ChromeView: NSView {
    var color: NSColor
    init(_ color: NSColor) {
        self.color = color
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { nil }
    override func draw(_ dirtyRect: NSRect) {
        color.setFill()
        bounds.fill()
    }
}

final class AccentButton: NSButton {
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 7, yRadius: 7)
        let top = NSColor(srgbRed: 0.24, green: 0.64, blue: 0.69, alpha: 1)
        let bottom = NSColor(srgbRed: 0.15, green: 0.48, blue: 0.54, alpha: 1)
        NSGradient(starting: isHighlighted ? bottom : top, ending: bottom)?.draw(in: path, angle: -90)
        NSColor.white.withAlphaComponent(0.22).setStroke()
        path.lineWidth = 1
        path.stroke()
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let size = title.size(withAttributes: attributes)
        title.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2), withAttributes: attributes)
    }
}

final class RailButton: NSButton {
    var symbol: String = ""
    var selected = false { didSet { needsDisplay = true } }
    var tint: NSColor = NSColor(calibratedWhite: 0.62, alpha: 1)
    private var hovered = false
    private var hoverArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseEntered(with event: NSEvent) { hovered = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovered = false; needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) {
        if selected || hovered {
            (selected ? NSColor(srgbRed: 0.20, green: 0.50, blue: 0.56, alpha: 0.60) : NSColor(calibratedWhite: 0.29, alpha: 1)).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 3, dy: 2), xRadius: 8, yRadius: 8).fill()
        }
        let iconTint = selected && symbol != "circle.fill" ? NSColor.white : tint
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: toolTip)?.withSymbolConfiguration(.init(pointSize: 20, weight: .medium))
        if let image {
            let colored = image.withSymbolConfiguration(.init(paletteColors: [iconTint])) ?? image
            colored.draw(in: NSRect(x: (bounds.width - 25) / 2, y: (bounds.height - 25) / 2, width: 25, height: 25))
        } else {
            let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 23, weight: .bold), .foregroundColor: iconTint]
            let size = symbol.size(withAttributes: attributes)
            symbol.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2), withAttributes: attributes)
        }
    }
}

final class EditorWindowController: NSWindowController, NSWindowDelegate {
    private enum ExportFormat: String, CaseIterable {
        case png, jpeg, tiff
        var extensionName: String { self == .jpeg ? "jpg" : rawValue }
        var bitmapType: NSBitmapImageRep.FileType {
            switch self {
            case .png: return .png
            case .jpeg: return .jpeg
            case .tiff: return .tiff
            }
        }
        var contentType: UTType {
            switch self {
            case .png: return .png
            case .jpeg: return .jpeg
            case .tiff: return .tiff
            }
        }
    }
    private(set) var draft: Draft
    private let canvas: CanvasView
    private let scrollView = NSScrollView()
    private var railButtons: [RailButton] = []
    private var colorButton = RailButton(frame: .zero)
    private var sizeButton = RailButton(frame: .zero)
    private var popover: NSPopover?
    private var zoomButton = NSButton()
    private var titleField = NSTextField()
    private var dimensions = NSTextField()
    private var formatButton = NSButton()
    private weak var dragControl: ExportDragView?
    private var exportFormat: ExportFormat = .png
    private var undoStack: [(marks: [Mark], crop: CanvasRect?)] = []
    private var redoStack: [(marks: [Mark], crop: CanvasRect?)] = []
    private var isTrashing = false
    var onClose: (() -> Void)?

    init(draft: Draft) throws {
        self.draft = draft
        canvas = try CanvasView(imageURL: DraftStore.imageURL(for: draft.id))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1050, height: 760), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = draft.title
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(calibratedWhite: 0.18, alpha: 1)
        window.titlebarAppearsTransparent = true
        window.center()
        window.minSize = NSSize(width: 740, height: 600)
        super.init(window: window)
        window.delegate = self
        buildUI()
        canvas.marks = draft.marks
        canvas.cropRect = draft.crop?.rect
        canvas.onMark = { [weak self] mark in self?.add(mark) }
        canvas.onUpdateMark = { [weak self] index, mark in self?.updateMark(at: index, to: mark) }
        canvas.onCrop = { [weak self] rect in self?.applyCrop(rect) }
    }

    required init?(coder: NSCoder) { nil }

    private func buildUI() {
        guard let window else { return }
        let root = NSView()
        window.contentView = root
        let top = ChromeView(NSColor(calibratedWhite: 0.20, alpha: 1))
        let rail = ChromeView(NSColor(calibratedWhite: 0.15, alpha: 1))
        let bottom = ChromeView(NSColor(calibratedWhite: 0.19, alpha: 1))
        for view in [top, rail, bottom] {
            view.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(view)
        }
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.contentView = CenteringClipView()
        scrollView.documentView = canvas
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.backgroundColor = NSColor(calibratedWhite: 0.13, alpha: 1)
        scrollView.allowsMagnification = true
        scrollView.minMagnification = 0.1
        scrollView.maxMagnification = 4
        root.addSubview(scrollView)
        NSLayoutConstraint.activate([
            top.topAnchor.constraint(equalTo: root.topAnchor),
            top.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            top.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            top.heightAnchor.constraint(equalToConstant: 42),
            bottom.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            bottom.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            bottom.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            bottom.heightAnchor.constraint(equalToConstant: 46),
            rail.topAnchor.constraint(equalTo: top.bottomAnchor),
            rail.bottomAnchor.constraint(equalTo: bottom.topAnchor),
            rail.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            rail.widthAnchor.constraint(equalToConstant: 56),
            scrollView.topAnchor.constraint(equalTo: top.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: rail.trailingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottom.topAnchor)
        ])
        buildTopBar(top)
        buildToolRail(rail)
        buildBottomBar(bottom)
        let fit = min(1, min(980 / canvas.pixelSize.width, 650 / canvas.pixelSize.height))
        scrollView.magnification = fit
        zoomButton.title = "\(Int(fit * 100))%⌄"
    }

    private func buildTopBar(_ top: NSView) {
        let library = NSButton(title: "▦  Captures", target: NSApp.delegate, action: #selector(SnapmarkAppDelegate.showLibrary(_:)))
        library.bezelStyle = .inline
        library.font = .systemFont(ofSize: 12, weight: .medium)
        let capture = AccentButton(title: "▧  Screen Snap", target: self, action: #selector(captureArea))
        capture.isBordered = false
        capture.widthAnchor.constraint(equalToConstant: 130).isActive = true
        capture.heightAnchor.constraint(equalToConstant: 27).isActive = true
        let more = AccentButton(title: "⌄", target: self, action: #selector(showCaptureMenu(_:)))
        more.isBordered = false
        more.widthAnchor.constraint(equalToConstant: 28).isActive = true
        more.heightAnchor.constraint(equalToConstant: 27).isActive = true
        let copy = NSButton(title: "Copy", target: self, action: #selector(copyPNG))
        copy.bezelStyle = .inline
        copy.font = .systemFont(ofSize: 12, weight: .medium)
        copy.toolTip = "Copy the finished image"
        let share = NSButton(title: "Export…", target: self, action: #selector(savePNG))
        share.bezelStyle = .rounded
        share.font = .systemFont(ofSize: 12, weight: .medium)
        share.toolTip = "Export the finished image"
        let trash = NSButton(image: NSImage(systemSymbolName: "trash", accessibilityDescription: "Move to Trash") ?? NSImage(), target: self, action: #selector(trashDraft))
        trash.bezelStyle = .inline
        trash.toolTip = "Move this capture to Trash"
        let captureGroup = NSStackView(views: [capture, more])
        captureGroup.orientation = .horizontal
        captureGroup.spacing = 3
        for view in [library, captureGroup, copy, share, trash] {
            view.translatesAutoresizingMaskIntoConstraints = false
            top.addSubview(view)
        }
        NSLayoutConstraint.activate([
            library.leadingAnchor.constraint(equalTo: top.leadingAnchor, constant: 10),
            library.centerYAnchor.constraint(equalTo: top.centerYAnchor),
            captureGroup.centerXAnchor.constraint(equalTo: top.centerXAnchor),
            captureGroup.centerYAnchor.constraint(equalTo: top.centerYAnchor),
            copy.trailingAnchor.constraint(equalTo: share.leadingAnchor, constant: -8),
            copy.centerYAnchor.constraint(equalTo: top.centerYAnchor),
            share.trailingAnchor.constraint(equalTo: trash.leadingAnchor, constant: -8),
            share.centerYAnchor.constraint(equalTo: top.centerYAnchor),
            trash.trailingAnchor.constraint(equalTo: top.trailingAnchor, constant: -9),
            trash.centerYAnchor.constraint(equalTo: top.centerYAnchor)
        ])
    }

    private func buildToolRail(_ rail: NSView) {
        let definitions: [(String, String)] = [
            ("arrow.up.right", "Add arrows to your image"),
            ("textformat", "Add text to your image"),
            ("square", "Add shapes to your image"),
            ("pencil", "Draw on your image"),
            ("checkmark.seal", "Add stamps to your image"),
            ("square.grid.3x3.fill", "Pixelate your image"),
            ("rectangle.fill", "Redact an area with a solid black box"),
            ("crop.rotate", "Crop your image")
        ]
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        rail.addSubview(stack)
        for (index, definition) in definitions.enumerated() {
            let button = RailButton(frame: .zero)
            button.symbol = definition.0
            button.toolTip = definition.1
            button.tag = index
            button.target = self
            button.action = #selector(railClicked(_:))
            button.isBordered = false
            button.widthAnchor.constraint(equalToConstant: 42).isActive = true
            button.heightAnchor.constraint(equalToConstant: 38).isActive = true
            stack.addArrangedSubview(button)
            railButtons.append(button)
        }
        railButtons[0].selected = true
        let divider = ChromeView(NSColor(calibratedWhite: 0.75, alpha: 1))
        colorButton.symbol = "circle.fill"
        colorButton.tint = .systemRed
        colorButton.toolTip = "Color"
        colorButton.target = self
        colorButton.action = #selector(showColors(_:))
        sizeButton.symbol = "line.diagonal"
        sizeButton.toolTip = "Size"
        sizeButton.target = self
        sizeButton.action = #selector(showSizes(_:))
        for view in [divider, colorButton, sizeButton] {
            view.translatesAutoresizingMaskIntoConstraints = false
            rail.addSubview(view)
        }
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: rail.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: rail.centerYAnchor, constant: 40),
            divider.leadingAnchor.constraint(equalTo: rail.leadingAnchor, constant: 7),
            divider.trailingAnchor.constraint(equalTo: rail.trailingAnchor, constant: -7),
            divider.bottomAnchor.constraint(equalTo: colorButton.topAnchor, constant: -8),
            divider.heightAnchor.constraint(equalToConstant: 2),
            colorButton.centerXAnchor.constraint(equalTo: rail.centerXAnchor),
            colorButton.bottomAnchor.constraint(equalTo: sizeButton.topAnchor, constant: -2),
            colorButton.widthAnchor.constraint(equalToConstant: 42),
            colorButton.heightAnchor.constraint(equalToConstant: 38),
            sizeButton.centerXAnchor.constraint(equalTo: rail.centerXAnchor),
            sizeButton.bottomAnchor.constraint(equalTo: rail.bottomAnchor, constant: -10),
            sizeButton.widthAnchor.constraint(equalToConstant: 42),
            sizeButton.heightAnchor.constraint(equalToConstant: 38)
        ])
    }

    private func buildBottomBar(_ bottom: NSView) {
        zoomButton = NSButton(title: "100%⌄", target: self, action: #selector(showZoomMenu(_:)))
        zoomButton.bezelStyle = .inline
        zoomButton.font = .systemFont(ofSize: 11)
        titleField = NSTextField(string: draft.title)
        titleField.isBordered = false
        titleField.drawsBackground = false
        titleField.font = .systemFont(ofSize: 12)
        titleField.textColor = NSColor(calibratedWhite: 0.78, alpha: 1)
        titleField.target = self
        titleField.action = #selector(renameDraft)
        formatButton = NSButton(title: ".png⌄", target: self, action: #selector(showFormatMenu(_:)))
        formatButton.bezelStyle = .inline
        formatButton.font = .systemFont(ofSize: 11)
        dimensions = NSTextField(labelWithString: "\(Int(canvas.pixelSize.width)) × \(Int(canvas.pixelSize.height))")
        dimensions.font = .systemFont(ofSize: 11)
        dimensions.textColor = .tertiaryLabelColor
        let drag = ExportDragView(frame: .zero)
        dragControl = drag
        drag.makeFile = { [weak self] in self?.temporaryExport() }
        for view in [zoomButton, titleField, formatButton, dimensions, drag] {
            view.translatesAutoresizingMaskIntoConstraints = false
            bottom.addSubview(view)
        }
        NSLayoutConstraint.activate([
            zoomButton.leadingAnchor.constraint(equalTo: bottom.leadingAnchor, constant: 8),
            zoomButton.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),
            titleField.leadingAnchor.constraint(equalTo: zoomButton.trailingAnchor, constant: 10),
            titleField.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),
            titleField.widthAnchor.constraint(equalToConstant: 165),
            formatButton.leadingAnchor.constraint(equalTo: titleField.trailingAnchor, constant: 4),
            formatButton.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),
            dimensions.trailingAnchor.constraint(equalTo: bottom.trailingAnchor, constant: -10),
            dimensions.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),
            drag.centerXAnchor.constraint(equalTo: bottom.centerXAnchor),
            drag.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),
            drag.widthAnchor.constraint(equalToConstant: 132),
            drag.heightAnchor.constraint(equalToConstant: 27)
        ])
    }

    private func add(_ mark: Mark) {
        undoStack.append((draft.marks, draft.crop))
        redoStack.removeAll()
        draft.marks.append(mark)
        updateMarks()
    }

    private func updateMark(at index: Int, to mark: Mark) {
        guard draft.marks.indices.contains(index) else { return }
        undoStack.append((draft.marks, draft.crop))
        redoStack.removeAll()
        draft.marks[index] = mark
        updateMarks()
    }

    private func applyCrop(_ rect: NSRect) {
        guard rect.width > 10, rect.height > 10 else { return }
        undoStack.append((draft.marks, draft.crop))
        redoStack.removeAll()
        draft.crop = CanvasRect(rect)
        updateMarks()
    }

    private func updateMarks() {
        canvas.marks = draft.marks
        canvas.cropRect = draft.crop?.rect
        dimensions.stringValue = "\(Int(canvas.pixelSize.width)) × \(Int(canvas.pixelSize.height))"
        do { try DraftStore.save(draft) } catch { showError(error) }
    }

    @objc func undoMark() {
        canvas.commitInlineText()
        guard let previous = undoStack.popLast() else { return }
        redoStack.append((draft.marks, draft.crop))
        draft.marks = previous.marks
        draft.crop = previous.crop
        updateMarks()
    }

    @objc func redoMark() {
        canvas.commitInlineText()
        guard let next = redoStack.popLast() else { return }
        undoStack.append((draft.marks, draft.crop))
        draft.marks = next.marks
        draft.crop = next.crop
        updateMarks()
    }

    @objc private func railClicked(_ sender: RailButton) {
        switch sender.tag {
        case 0: choose(.arrow, category: 0)
        case 1: choose(.text, category: 1)
        case 2: showToolChoices(sender, choices: ["Rectangle", "Rounded Rectangle", "Oval", "Line"])
        case 3: showToolChoices(sender, choices: ["Pen", "Highlighter"])
        case 4: showToolChoices(sender, choices: ["✓", "✕", "?", "!", "♥"])
        case 5: choose(.pixelate, category: 5)
        case 6: choose(.redact, category: 6)
        default: choose(.crop, category: 7)
        }
    }

    private func choose(_ tool: MarkTool, category: Int) {
        canvas.tool = tool
        for (index, button) in railButtons.enumerated() { button.selected = index == category }
        popover?.close()
    }

    private func showToolChoices(_ sender: NSView, choices: [String]) {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 4
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        for choice in choices {
            let button = NSButton(title: choice, target: self, action: #selector(subtoolClicked(_:)))
            button.bezelStyle = .inline
            button.identifier = NSUserInterfaceItemIdentifier(choice)
            button.widthAnchor.constraint(equalToConstant: 135).isActive = true
            stack.addArrangedSubview(button)
        }
        showPopover(stack, from: sender)
    }

    @objc private func subtoolClicked(_ sender: NSButton) {
        let choice = sender.identifier?.rawValue ?? sender.title
        switch choice {
        case "Rectangle": choose(.rectangle, category: 2)
        case "Rounded Rectangle": choose(.roundedRectangle, category: 2)
        case "Oval": choose(.oval, category: 2)
        case "Line": choose(.line, category: 2)
        case "Pen": choose(.pen, category: 3)
        case "Highlighter": choose(.highlighter, category: 3)
        default:
            canvas.stampSymbol = choice
            choose(.stamp, category: 4)
        }
    }

    private func showPopover(_ view: NSView, from source: NSView) {
        popover?.close()
        let controller = NSViewController()
        controller.view = view
        let popover = NSPopover()
        popover.contentViewController = controller
        popover.contentSize = view.fittingSize
        popover.behavior = .transient
        popover.appearance = NSAppearance(named: .darkAqua)
        popover.show(relativeTo: source.bounds, of: source, preferredEdge: .maxX)
        self.popover = popover
    }

    @objc private func showColors(_ sender: NSView) {
        let palette: [NSColor] = [.systemRed, .systemOrange, .systemYellow, .systemGreen, .systemBlue, .systemPink, .white, .black]
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 1
        stack.edgeInsets = NSEdgeInsets(top: 6, left: 6, bottom: 6, right: 6)
        for (index, color) in palette.enumerated() {
            let button = RailButton(frame: .zero)
            button.symbol = "circle.fill"
            button.tint = color
            button.tag = index
            button.toolTip = "Color"
            button.target = self
            button.action = #selector(colorPicked(_:))
            button.widthAnchor.constraint(equalToConstant: 40).isActive = true
            button.heightAnchor.constraint(equalToConstant: 36).isActive = true
            stack.addArrangedSubview(button)
        }
        let more = NSButton(title: "More…", target: self, action: #selector(moreColors))
        more.bezelStyle = .inline
        stack.addArrangedSubview(more)
        showPopover(stack, from: sender)
    }

    @objc private func colorPicked(_ sender: RailButton) {
        let palette: [NSColor] = [.systemRed, .systemOrange, .systemYellow, .systemGreen, .systemBlue, .systemPink, .white, .black]
        canvas.inkColor = palette[sender.tag]
        colorButton.tint = canvas.inkColor
        colorButton.needsDisplay = true
        popover?.close()
    }

    @objc private func moreColors() {
        popover?.close()
        let panel = NSColorPanel.shared
        panel.color = canvas.inkColor
        panel.setTarget(self)
        panel.setAction(#selector(customColorChanged))
        panel.makeKeyAndOrderFront(nil)
    }

    @objc private func customColorChanged() {
        canvas.inkColor = NSColorPanel.shared.color
        colorButton.tint = canvas.inkColor
        colorButton.needsDisplay = true
    }

    @objc private func showSizes(_ sender: NSView) {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 3
        stack.edgeInsets = NSEdgeInsets(top: 7, left: 7, bottom: 7, right: 7)
        for width in [2, 4, 8, 14, 22] {
            let button = NSButton(title: "━  \(width)", target: self, action: #selector(sizePicked(_:)))
            button.bezelStyle = .inline
            button.tag = width
            button.widthAnchor.constraint(equalToConstant: 80).isActive = true
            stack.addArrangedSubview(button)
        }
        showPopover(stack, from: sender)
    }

    @objc private func sizePicked(_ sender: NSButton) {
        canvas.lineWidth = Double(sender.tag)
        popover?.close()
    }

    @objc private func showCaptureMenu(_ sender: NSButton) {
        let menu = NSMenu()
        menu.addItem(withTitle: "Crosshair Snapshot", action: #selector(captureArea), keyEquivalent: "")
        menu.addItem(withTitle: "Copy Text from Screen…", action: #selector(captureText), keyEquivalent: "")
        menu.addItem(withTitle: "Fullscreen Snapshot", action: #selector(captureScreen), keyEquivalent: "")
        menu.addItem(withTitle: "Window Snapshot…", action: #selector(captureWindow), keyEquivalent: "")
        menu.addItem(withTitle: "Open an Image…", action: #selector(openImage), keyEquivalent: "")
        menu.items.forEach { $0.target = self }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY), in: sender)
    }

    @objc private func captureText() { (NSApp.delegate as? SnapmarkAppDelegate)?.captureText() }
    @objc private func captureScreen() { (NSApp.delegate as? SnapmarkAppDelegate)?.captureScreen() }
    @objc private func captureWindow() { (NSApp.delegate as? SnapmarkAppDelegate)?.captureWindow() }
    @objc private func openImage() { (NSApp.delegate as? SnapmarkAppDelegate)?.openImage() }

    @objc private func showZoomMenu(_ sender: NSButton) {
        let menu = NSMenu()
        for (title, value) in [("Fit", 0), ("25%", 25), ("50%", 50), ("75%", 75), ("100%", 100), ("200%", 200)] {
            let item = NSMenuItem(title: title, action: #selector(zoomPicked(_:)), keyEquivalent: "")
            item.tag = value
            item.target = self
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY), in: sender)
    }

    @objc private func zoomPicked(_ sender: NSMenuItem) {
        let value = sender.tag == 0 ? min(1, min(scrollView.contentSize.width / canvas.pixelSize.width, scrollView.contentSize.height / canvas.pixelSize.height)) : Double(sender.tag) / 100
        scrollView.magnification = value
        zoomButton.title = "\(Int(value * 100))%⌄"
    }

    @objc private func showFormatMenu(_ sender: NSButton) {
        let menu = NSMenu()
        for format in ExportFormat.allCases {
            let item = NSMenuItem(title: format.rawValue.uppercased(), action: #selector(formatPicked(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = format.rawValue
            item.state = format == exportFormat ? .on : .off
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY), in: sender)
    }

    @objc private func formatPicked(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String, let format = ExportFormat(rawValue: name) else { return }
        exportFormat = format
        formatButton.title = ".\(format.extensionName)⌄"
        dragControl?.formatLabel = format.rawValue.uppercased()
    }

    @objc private func renameDraft() {
        let name = titleField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { titleField.stringValue = draft.title; return }
        draft.title = name
        window?.title = name
        do {
            try DraftStore.save(draft)
            (NSApp.delegate as? SnapmarkAppDelegate)?.refreshRecentMenu()
        } catch { showError(error) }
    }

    @objc private func trashDraft() {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = "Move this capture to Trash?"
        alert.addButton(withTitle: "Move to Trash")
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn, let self else { return }
            do {
                try FileManager.default.trashItem(at: DraftStore.folder(for: self.draft.id), resultingItemURL: nil)
                self.isTrashing = true
                window.close()
            } catch { self.showError(error) }
        }
    }

    @objc private func captureArea() {
        (NSApp.delegate as? SnapmarkAppDelegate)?.captureArea()
    }

    @objc func copyPNG() {
        guard let data = canvas.pngData() else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(data, forType: .png)
    }

    @objc func savePNG() {
        guard let window else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = draft.title + "." + exportFormat.extensionName
        panel.allowedContentTypes = [exportFormat.contentType]
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let destination = panel.url, let data = self?.renderedData() else { return }
            do { try data.write(to: destination, options: .atomic) }
            catch { self?.showError(error) }
        }
    }

    private func renderedData() -> Data? {
        guard let png = canvas.pngData() else { return nil }
        guard exportFormat != .png, let bitmap = NSBitmapImageRep(data: png) else { return png }
        return bitmap.representation(using: exportFormat.bitmapType, properties: exportFormat == .jpeg ? [.compressionFactor: 0.9] : [:])
    }

    private func temporaryExport() -> URL? {
        guard let data = renderedData() else { return nil }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("Snapmark-Drag", isDirectory: true)
        let folder = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let safeTitle = draft.title.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        let url = folder.appendingPathComponent(safeTitle).appendingPathExtension(exportFormat.extensionName)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            showError(error)
            return nil
        }
    }

    private func showError(_ error: Error) {
        guard let window else { return }
        let alert = NSAlert(error: error)
        alert.beginSheetModal(for: window)
    }

    func windowWillClose(_ notification: Notification) {
        if !isTrashing { canvas.commitInlineText() }
        onClose?()
    }
}
