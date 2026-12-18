import AppKit
import Carbon.HIToolbox

private struct HotKeyBinding: Codable {
    var keyCode: UInt32
    var modifiers: UInt32
    var label: String
}

final class HotKeyManager {
    private let defaultsKey = "CaptureHotKeys"
    private var bindings: [CaptureMode: HotKeyBinding] = [:]
    private var registrations: [CaptureMode: EventHotKeyRef] = [:]
    private var unavailable: Set<CaptureMode> = []
    private var handler: EventHandlerRef?
    private var suspended = false

    init() {
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let saved = try? JSONDecoder().decode([String: HotKeyBinding].self, from: data) {
            for mode in CaptureMode.allCases { bindings[mode] = saved[mode.rawValue] }
        }
        let textDefaultKey = "DidSetCopyTextShortcut"
        if !UserDefaults.standard.bool(forKey: textDefaultKey) {
            let key = UInt32(kVK_ANSI_2)
            let flags = UInt32(cmdKey | shiftKey)
            if bindings[.text] == nil && !bindings.values.contains(where: { $0.keyCode == key && $0.modifiers == flags }) {
                bindings[.text] = HotKeyBinding(keyCode: key, modifiers: flags, label: "⇧⌘2")
                save()
            }
            UserDefaults.standard.set(true, forKey: textDefaultKey)
        }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var identifier = EventHotKeyID(signature: 0, id: 0)
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier)
            guard status == noErr, identifier.signature == 0x534E4150,
                  identifier.id > 0, Int(identifier.id) <= CaptureMode.allCases.count else { return OSStatus(eventNotHandledErr) }
            let mode = CaptureMode.allCases[Int(identifier.id) - 1]
            (NSApp.delegate as? SnapmarkAppDelegate)?.performHotKey(mode)
            return noErr
        }, 1, &eventType, nil, &handler)
        for mode in CaptureMode.allCases {
            if let binding = bindings[mode] { _ = register(binding, for: mode) }
        }
    }

    deinit {
        unregisterAll()
        if let handler { RemoveEventHandler(handler) }
    }

    func label(for mode: CaptureMode) -> String {
        guard let binding = bindings[mode] else { return "Not set" }
        // Older shortcuts stored shifted characters such as % for Shift-5.
        var label = binding.label
        let digits = [kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4,
                      kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
        if binding.modifiers & UInt32(shiftKey) != 0,
           let index = digits.firstIndex(of: Int(binding.keyCode)) {
            label = String(label.dropLast()) + String(index)
        }
        return label + (unavailable.contains(mode) ? " (in use)" : "")
    }

    func suspend() {
        suspended = true
        unregisterAll()
    }

    func resume() {
        suspended = false
        for mode in CaptureMode.allCases {
            if let binding = bindings[mode] { _ = register(binding, for: mode) }
        }
    }

    func assign(_ event: NSEvent, to mode: CaptureMode) -> String? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var modifiers: UInt32 = 0
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }
        guard flags.contains(.command) || flags.contains(.control) || flags.contains(.option) else {
            return "Use Command, Control, or Option with the shortcut."
        }

        let key = event.characters(byApplyingModifiers: [])?.uppercased() ?? ""
        let displayedKey = key.isEmpty ? "Key \(event.keyCode)" : key
        var label = ""
        if flags.contains(.control) { label += "⌃" }
        if flags.contains(.option) { label += "⌥" }
        if flags.contains(.shift) { label += "⇧" }
        if flags.contains(.command) { label += "⌘" }
        label += displayedKey
        let binding = HotKeyBinding(keyCode: UInt32(event.keyCode), modifiers: modifiers, label: label)
        let previous = bindings[mode]
        if let registered = registrations.removeValue(forKey: mode) { UnregisterEventHotKey(registered) }
        let duplicate = CaptureMode.allCases.first {
            $0 != mode && bindings[$0]?.keyCode == binding.keyCode && bindings[$0]?.modifiers == binding.modifiers
        }
        if let duplicate, let registered = registrations.removeValue(forKey: duplicate) { UnregisterEventHotKey(registered) }
        guard register(binding, for: mode) else {
            if let previous { _ = register(previous, for: mode) }
            if let duplicate, let old = bindings[duplicate] { _ = register(old, for: duplicate) }
            return "That shortcut is already in use by macOS or another app."
        }
        if let duplicate { bindings.removeValue(forKey: duplicate) }
        bindings[mode] = binding
        save()
        return nil
    }

    func clear(_ mode: CaptureMode) {
        if let registered = registrations.removeValue(forKey: mode) { UnregisterEventHotKey(registered) }
        unavailable.remove(mode)
        bindings.removeValue(forKey: mode)
        save()
    }

    private func register(_ binding: HotKeyBinding, for mode: CaptureMode) -> Bool {
        guard !suspended, let index = CaptureMode.allCases.firstIndex(of: mode) else { return false }
        let identifier = EventHotKeyID(signature: 0x534E4150, id: UInt32(index + 1))
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(binding.keyCode, binding.modifiers, identifier, GetApplicationEventTarget(), 0, &reference)
        guard status == noErr, let reference else {
            unavailable.insert(mode)
            return false
        }
        unavailable.remove(mode)
        registrations[mode] = reference
        return true
    }

    private func unregisterAll() {
        for reference in registrations.values { UnregisterEventHotKey(reference) }
        registrations.removeAll()
    }

    private func save() {
        let values = Dictionary(uniqueKeysWithValues: bindings.map { ($0.key.rawValue, $0.value) })
        if let data = try? JSONEncoder().encode(values) { UserDefaults.standard.set(data, forKey: defaultsKey) }
    }
}

private final class ShortcutRecorder: NSView {
    var title = "Not set" { didSet { needsDisplay = true; setAccessibilityValue(title) } }
    var onRecord: ((NSEvent) -> Void)?
    var onClear: (() -> Void)?
    var onBegin: (() -> Void)?
    var onEnd: (() -> Void)?
    private(set) var isRecording = false
    override var acceptsFirstResponder: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 1, dy: 1)
        let path = NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7)
        (isRecording ? NSColor.controlAccentColor.withAlphaComponent(0.26) : NSColor(calibratedWhite: 0.26, alpha: 1)).setFill()
        path.fill()
        (isRecording ? NSColor.controlAccentColor : NSColor(calibratedWhite: 0.40, alpha: 1)).setStroke()
        path.lineWidth = 1
        path.stroke()
        let text = isRecording ? "Press shortcut…" : title
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: NSColor.white]
        let size = text.size(withAttributes: attributes)
        text.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2), withAttributes: attributes)
    }

    override func mouseDown(with event: NSEvent) {
        startRecording()
    }

    override func accessibilityPerformPress() -> Bool { startRecording(); return true }

    private func startRecording() {
        window?.makeFirstResponder(self)
        isRecording = true
        onBegin?()
        needsDisplay = true
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { finish(); return }
        if event.keyCode == 51 { finish(); onClear?(); return }
        finish()
        onRecord?(event)
    }

    override func resignFirstResponder() -> Bool {
        finish()
        return super.resignFirstResponder()
    }

    private func finish() {
        guard isRecording else { return }
        isRecording = false
        onEnd?()
        needsDisplay = true
    }
}

private final class ShortcutSettingsWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let recorder = firstResponder as? ShortcutRecorder, recorder.isRecording {
            recorder.keyDown(with: event)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

final class ShortcutSettingsController: NSWindowController {
    private let manager: HotKeyManager
    private var recorders: [CaptureMode: ShortcutRecorder] = [:]

    init(manager: HotKeyManager) {
        self.manager = manager
        let window = ShortcutSettingsWindow(contentRect: NSRect(x: 0, y: 0, width: 490, height: 265), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Keyboard Shortcuts"
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(calibratedWhite: 0.16, alpha: 1)
        window.center()
        super.init(window: window)
        buildUI()
    }

    required init?(coder: NSCoder) { nil }

    private func buildUI() {
        guard let content = window?.contentView else { return }
        let heading = NSTextField(labelWithString: "Capture shortcuts")
        heading.font = .systemFont(ofSize: 18, weight: .semibold)
        let detail = NSTextField(labelWithString: "Click a shortcut, then press the keys. Delete clears it; Esc cancels.")
        detail.font = .systemFont(ofSize: 12)
        detail.textColor = .secondaryLabelColor
        let stack = NSStackView(views: [heading, detail])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 7
        for (mode, name) in [(CaptureMode.area, "Crosshair Snapshot"), (.window, "Window Snapshot"), (.screen, "Fullscreen Snapshot"), (.text, "Copy Text from Screen")] {
            let label = NSTextField(labelWithString: name)
            label.font = .systemFont(ofSize: 13)
            let recorder = ShortcutRecorder(frame: NSRect(x: 0, y: 0, width: 150, height: 31))
            recorder.setAccessibilityElement(true)
            recorder.setAccessibilityRole(.button)
            recorder.setAccessibilityLabel("\(name) shortcut")
            recorder.title = manager.label(for: mode)
            recorder.widthAnchor.constraint(equalToConstant: 150).isActive = true
            recorder.heightAnchor.constraint(equalToConstant: 31).isActive = true
            recorder.onBegin = { [weak manager] in manager?.suspend() }
            recorder.onEnd = { [weak manager] in manager?.resume() }
            recorder.onClear = { [weak self] in
                self?.manager.clear(mode)
                self?.refreshLabels()
            }
            recorder.onRecord = { [weak self] event in
                guard let self else { return }
                if let error = self.manager.assign(event, to: mode) {
                    let alert = NSAlert()
                    alert.messageText = "Shortcut unavailable"
                    alert.informativeText = error
                    alert.beginSheetModal(for: self.window!)
                }
                self.refreshLabels()
            }
            recorders[mode] = recorder
            let row = NSStackView(views: [label, recorder])
            row.orientation = .horizontal
            row.distribution = .fill
            row.spacing = 12
            label.widthAnchor.constraint(equalToConstant: 250).isActive = true
            stack.addArrangedSubview(row)
        }
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 28),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -28),
            stack.centerYAnchor.constraint(equalTo: content.centerYAnchor)
        ])
    }

    private func refreshLabels() {
        for (mode, recorder) in recorders { recorder.title = manager.label(for: mode) }
    }
}
