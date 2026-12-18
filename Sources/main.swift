import AppKit
import CoreGraphics
import UniformTypeIdentifiers

enum CaptureMode: String, CaseIterable { case area, window, screen, text }

final class SnapmarkAppDelegate: NSObject, NSApplicationDelegate {
    private var editors: [UUID: EditorWindowController] = [:]
    private var welcomeWindow: NSWindow?
    private var recentMenu = NSMenu(title: "Recent Captures")
    private var statusItem: NSStatusItem?
    private var textNotice: NSPanel?
    private var textCaptureID = UUID()
    private let updater = Updater()
    private var hotKeys: HotKeyManager?
    private var shortcutSettings: ShortcutSettingsController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        buildMenus()
        buildStatusItem()
        hotKeys = HotKeyManager()
        showWelcome()
        NSApp.activate(ignoringOtherApps: true)
        clearOldDragExports()
        updater.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows && editors.isEmpty {
            showWelcome()
            return false
        }
        return true
    }

    private func buildMenus() {
        let main = NSMenu()
        NSApp.mainMenu = main

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Snapmark", action: #selector(showAbout), keyEquivalent: "")
        appMenu.addItem(withTitle: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "").target = self
        let settings = appMenu.addItem(withTitle: "Keyboard Shortcuts…", action: #selector(showShortcutSettings), keyEquivalent: ",")
        settings.target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Snapmark", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenu.items.first?.target = self
        appMenu.items.last?.target = NSApp
        appItem.submenu = appMenu
        main.addItem(appItem)

        let file = NSMenuItem(title: "File", action: nil, keyEquivalent: "")
        let fileMenu = NSMenu(title: "File")
        fileMenu.addItem(withTitle: "New Screen Snap", action: #selector(captureArea), keyEquivalent: "n")
        fileMenu.addItem(withTitle: "Open Image…", action: #selector(openImage), keyEquivalent: "o")
        let recentItem = NSMenuItem(title: "Recent Captures", action: nil, keyEquivalent: "")
        recentItem.submenu = recentMenu
        fileMenu.addItem(recentItem)
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "Export PNG…", action: #selector(exportCurrent), keyEquivalent: "e")
        fileMenu.addItem(withTitle: "Close", action: #selector(closeCurrent), keyEquivalent: "w")
        file.submenu = fileMenu
        main.addItem(file)

        let edit = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: #selector(undoCurrent), keyEquivalent: "z")
        let redo = editMenu.addItem(withTitle: "Redo", action: #selector(redoCurrent), keyEquivalent: "Z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        let copyImage = editMenu.addItem(withTitle: "Copy Image", action: #selector(copyCurrent), keyEquivalent: "c")
        copyImage.keyEquivalentModifierMask = [.command, .shift]
        edit.submenu = editMenu
        main.addItem(edit)

        let capture = NSMenuItem(title: "Capture", action: nil, keyEquivalent: "")
        let captureMenu = NSMenu(title: "Capture")
        captureMenu.addItem(withTitle: "Crosshair Snapshot", action: #selector(captureArea), keyEquivalent: "")
        captureMenu.addItem(withTitle: "Copy Text from Screen…", action: #selector(captureText), keyEquivalent: "")
        captureMenu.addItem(withTitle: "Fullscreen Snapshot", action: #selector(captureScreen), keyEquivalent: "")
        captureMenu.addItem(withTitle: "Window Snapshot…", action: #selector(captureWindow), keyEquivalent: "")
        captureMenu.addItem(withTitle: "Open an Image…", action: #selector(openImage), keyEquivalent: "")
        capture.submenu = captureMenu
        main.addItem(capture)

        for menu in [fileMenu, editMenu, captureMenu] {
            menu.items.filter { $0.action != nil }.forEach { $0.target = self }
        }

        refreshRecentMenu()
    }

    private func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem?.button?.image = NSImage(systemSymbolName: "viewfinder", accessibilityDescription: "Snapmark")
        let menu = NSMenu()
        menu.addItem(withTitle: "Crosshair Snapshot", action: #selector(captureArea), keyEquivalent: "")
        menu.addItem(withTitle: "Copy Text from Screen…", action: #selector(captureText), keyEquivalent: "")
        menu.addItem(withTitle: "Fullscreen Snapshot", action: #selector(captureScreen), keyEquivalent: "")
        menu.addItem(withTitle: "Window Snapshot…", action: #selector(captureWindow), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Open Snapmark", action: #selector(showWelcome), keyEquivalent: "")
        menu.addItem(withTitle: "Keyboard Shortcuts…", action: #selector(showShortcutSettings), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
        let quit = menu.addItem(withTitle: "Quit Snapmark", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        menu.items.filter { $0.action != nil }.forEach { $0.target = self }
        quit.target = NSApp
        statusItem?.menu = menu
    }

    @objc private func checkForUpdates() { updater.check(manually: true) }

    @objc private func showAbout() {
        let alert = NSAlert()
        alert.messageText = "Snapmark \(Updater.version)"
        alert.informativeText = "Native screenshot markup for Apple silicon. Captures and edits stay on this Mac."
        alert.runModal()
    }

    @objc private func showShortcutSettings() {
        guard let hotKeys else { return }
        if shortcutSettings == nil { shortcutSettings = ShortcutSettingsController(manager: hotKeys) }
        shortcutSettings?.showWindow(nil)
        shortcutSettings?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func showWelcome() {
        if let welcomeWindow {
            welcomeWindow.makeKeyAndOrderFront(nil)
            return
        }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 940, height: 780), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = "Snapmark"
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(calibratedWhite: 0.14, alpha: 1)
        window.minSize = NSSize(width: 740, height: 600)
        window.center()
        let content = NSView()
        window.contentView = content
        let top = ChromeView(NSColor(calibratedWhite: 0.20, alpha: 1))
        let rail = ChromeView(NSColor(calibratedWhite: 0.15, alpha: 1))
        let bottom = ChromeView(NSColor(calibratedWhite: 0.19, alpha: 1))
        let canvas = ChromeView(NSColor(calibratedWhite: 0.13, alpha: 1))
        for view in [top, rail, bottom, canvas] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        let screenSnap = AccentButton(title: "▧  Screen Snap", target: self, action: #selector(captureArea))
        screenSnap.isBordered = false
        screenSnap.widthAnchor.constraint(equalToConstant: 130).isActive = true
        screenSnap.heightAnchor.constraint(equalToConstant: 27).isActive = true
        let captureMore = AccentButton(title: "⌄", target: self, action: #selector(showWelcomeCaptureMenu(_:)))
        captureMore.isBordered = false
        captureMore.widthAnchor.constraint(equalToConstant: 28).isActive = true
        captureMore.heightAnchor.constraint(equalToConstant: 27).isActive = true
        let captureGroup = NSStackView(views: [screenSnap, captureMore])
        captureGroup.orientation = .horizontal
        captureGroup.spacing = 3
        captureGroup.translatesAutoresizingMaskIntoConstraints = false
        top.addSubview(captureGroup)
        let library = NSButton(title: "▦  Captures", target: self, action: #selector(showLibrary(_:)))
        library.bezelStyle = .inline
        library.font = .systemFont(ofSize: 12, weight: .medium)
        library.translatesAutoresizingMaskIntoConstraints = false
        top.addSubview(library)
        let toolSymbols = ["arrow.up.right", "textformat", "square", "pencil", "checkmark.seal", "square.grid.3x3.fill", "crop.rotate"]
        let toolStack = NSStackView()
        toolStack.orientation = .vertical
        toolStack.spacing = 2
        toolStack.translatesAutoresizingMaskIntoConstraints = false
        rail.addSubview(toolStack)
        for symbol in toolSymbols {
            let button = RailButton(frame: .zero)
            button.symbol = symbol
            button.isBordered = false
            button.isEnabled = false
            button.alphaValue = 0.55
            button.widthAnchor.constraint(equalToConstant: 42).isActive = true
            button.heightAnchor.constraint(equalToConstant: 38).isActive = true
            toolStack.addArrangedSubview(button)
        }
        let color = RailButton(frame: .zero)
        color.symbol = "circle.fill"
        color.tint = .systemRed
        color.isEnabled = false
        color.translatesAutoresizingMaskIntoConstraints = false
        rail.addSubview(color)
        let icon = NSImageView(image: NSImage(systemSymbolName: "viewfinder", accessibilityDescription: "Screen Snap") ?? NSImage())
        icon.contentTintColor = NSColor(srgbRed: 0.36, green: 0.70, blue: 0.74, alpha: 1)
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 42, weight: .ultraLight)
        let title = NSTextField(labelWithString: "Ready for a screen snap")
        title.font = .systemFont(ofSize: 19, weight: .medium)
        title.textColor = NSColor(calibratedWhite: 0.83, alpha: 1)
        let subtitle = NSTextField(labelWithString: "Choose Screen Snap above, or open an image.")
        subtitle.font = .systemFont(ofSize: 13)
        subtitle.textColor = NSColor(calibratedWhite: 0.54, alpha: 1)
        let open = NSButton(title: "Open Image…", target: self, action: #selector(openImage))
        open.bezelStyle = .rounded
        let stack = NSStackView(views: [icon, title, subtitle, open])
        stack.orientation = .vertical
        stack.spacing = 14
        stack.alignment = .centerX
        stack.translatesAutoresizingMaskIntoConstraints = false
        canvas.addSubview(stack)
        let zoom = NSTextField(labelWithString: "100%⌄")
        zoom.font = .systemFont(ofSize: 11)
        zoom.textColor = .secondaryLabelColor
        zoom.translatesAutoresizingMaskIntoConstraints = false
        bottom.addSubview(zoom)
        let drag = ExportDragView(frame: .zero)
        drag.alphaValue = 0.5
        drag.translatesAutoresizingMaskIntoConstraints = false
        bottom.addSubview(drag)
        NSLayoutConstraint.activate([
            top.topAnchor.constraint(equalTo: content.topAnchor),
            top.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            top.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            top.heightAnchor.constraint(equalToConstant: 42),
            library.leadingAnchor.constraint(equalTo: top.leadingAnchor, constant: 14),
            library.centerYAnchor.constraint(equalTo: top.centerYAnchor),
            captureGroup.centerXAnchor.constraint(equalTo: top.centerXAnchor),
            captureGroup.centerYAnchor.constraint(equalTo: top.centerYAnchor),
            bottom.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            bottom.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            bottom.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            bottom.heightAnchor.constraint(equalToConstant: 46),
            rail.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            rail.topAnchor.constraint(equalTo: top.bottomAnchor),
            rail.bottomAnchor.constraint(equalTo: bottom.topAnchor),
            rail.widthAnchor.constraint(equalToConstant: 56),
            toolStack.centerXAnchor.constraint(equalTo: rail.centerXAnchor),
            toolStack.centerYAnchor.constraint(equalTo: rail.centerYAnchor, constant: 40),
            color.centerXAnchor.constraint(equalTo: rail.centerXAnchor),
            color.bottomAnchor.constraint(equalTo: rail.bottomAnchor, constant: -14),
            color.widthAnchor.constraint(equalToConstant: 42),
            color.heightAnchor.constraint(equalToConstant: 38),
            canvas.leadingAnchor.constraint(equalTo: rail.trailingAnchor),
            canvas.topAnchor.constraint(equalTo: top.bottomAnchor),
            canvas.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            canvas.bottomAnchor.constraint(equalTo: bottom.topAnchor),
            stack.centerXAnchor.constraint(equalTo: canvas.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: canvas.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 56),
            icon.heightAnchor.constraint(equalToConstant: 56),
            zoom.leadingAnchor.constraint(equalTo: bottom.leadingAnchor, constant: 12),
            zoom.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),
            drag.centerXAnchor.constraint(equalTo: bottom.centerXAnchor),
            drag.centerYAnchor.constraint(equalTo: bottom.centerYAnchor),
            drag.widthAnchor.constraint(equalToConstant: 132),
            drag.heightAnchor.constraint(equalToConstant: 27)
        ])
        welcomeWindow = window
        window.makeKeyAndOrderFront(nil)
    }

    @objc func captureArea() { capture(.area) }
    @objc func captureText() { capture(.text) }
    @objc func captureWindow() { capture(.window) }
    @objc func captureScreen() { capture(.screen) }
    func performHotKey(_ mode: CaptureMode) { capture(mode) }

    @objc private func showWelcomeCaptureMenu(_ sender: NSButton) {
        let menu = NSMenu()
        menu.addItem(withTitle: "Crosshair Snapshot", action: #selector(captureArea), keyEquivalent: "")
        menu.addItem(withTitle: "Copy Text from Screen…", action: #selector(captureText), keyEquivalent: "")
        menu.addItem(withTitle: "Fullscreen Snapshot", action: #selector(captureScreen), keyEquivalent: "")
        menu.addItem(withTitle: "Window Snapshot…", action: #selector(captureWindow), keyEquivalent: "")
        menu.addItem(withTitle: "Open an Image…", action: #selector(openImage), keyEquivalent: "")
        menu.items.forEach { $0.target = self }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY), in: sender)
    }

    @objc func showLibrary(_ sender: NSButton) {
        refreshRecentMenu()
        recentMenu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY), in: sender)
    }

    private func capture(_ mode: CaptureMode) {
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            showScreenRecordingAccessAlert()
            return
        }
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("png")
        textNotice?.orderOut(nil)
        if mode != .text { NSApp.hide(nil) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            let errors = Pipe()
            process.standardError = errors
            switch mode {
            case .area, .text: process.arguments = ["-i", "-s", "-x", destination.path]
            case .window: process.arguments = ["-i", "-w", "-x", destination.path]
            case .screen: process.arguments = ["-x", destination.path]
            }
            process.terminationHandler = { [weak self] process in
                let errorText = String(data: errors.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                DispatchQueue.main.async {
                    if mode != .text {
                        NSApp.unhide(nil)
                        NSApp.activate(ignoringOtherApps: true)
                    }
                    defer { try? FileManager.default.removeItem(at: destination) }
                    guard process.terminationStatus == 0,
                          (try? destination.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) ?? 0 > 0 else {
                        if !CGPreflightScreenCaptureAccess() { self?.showScreenRecordingAccessAlert() }
                        else if mode == .screen || !errorText.isEmpty { self?.showCaptureFailureAlert() }
                        return
                    }
                    do {
                        if mode == .text {
                            self?.copyText(from: try Data(contentsOf: destination))
                            return
                        }
                        let title = "Screenshot " + DateFormatter.localizedString(from: Date(), dateStyle: .short, timeStyle: .short)
                        let draft = try DraftStore.create(imageAt: destination, title: title)
                        self?.refreshRecentMenu()
                        self?.open(draft)
                    } catch { self?.showError(error) }
                }
            }
            do { try process.run() }
            catch {
                if mode != .text {
                    NSApp.unhide(nil)
                    NSApp.activate(ignoringOtherApps: true)
                }
                self.showError(error)
            }
        }
    }

    private func copyText(from image: Data) {
        let id = UUID()
        textCaptureID = id
        showTextNotice("Reading text…", persistent: true)
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try ScreenText.recognize(image) }
            DispatchQueue.main.async {
                // A slower capture should never replace a more recent selection.
                guard self.textCaptureID == id else { return }
                switch result {
                case .success(let text?):
                    let clipboard = NSPasteboard.general
                    clipboard.clearContents()
                    let copied = clipboard.setString(text, forType: .string)
                    self.showTextNotice(copied ? "✓  Text copied to clipboard" : "Couldn’t copy text")
                case .success(nil):
                    self.showTextNotice("No text found")
                case .failure(let error):
                    NSLog("Text recognition failed: %@ (%ld)", (error as NSError).domain, (error as NSError).code)
                    self.showTextNotice("Couldn’t read text")
                }
            }
        }
    }

    private func showTextNotice(_ message: String, persistent: Bool = false) {
        textNotice?.orderOut(nil)
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return }
        let label = NSTextField(labelWithString: message)
        label.font = .systemFont(ofSize: 14, weight: .medium)
        label.textColor = .white
        label.sizeToFit()
        label.setFrameOrigin(NSPoint(x: 16, y: 11))
        let size = NSSize(width: label.frame.width + 32, height: label.frame.height + 22)
        let frame = screen.visibleFrame
        let rect = NSRect(x: frame.midX - size.width / 2, y: frame.maxY - size.height - 20,
                          width: size.width, height: size.height)
        let panel = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.contentView?.wantsLayer = true
        panel.contentView?.layer?.backgroundColor = NSColor(white: 0.1, alpha: 0.95).cgColor
        panel.contentView?.layer?.cornerRadius = 12
        panel.contentView?.addSubview(label)
        textNotice = panel
        panel.orderFrontRegardless()
        if !persistent {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak panel] in
                panel?.orderOut(nil)
            }
        }
    }

    private func showScreenRecordingAccessAlert() {
        let alert = NSAlert()
        alert.messageText = "Allow Snapmark to record the screen"
        alert.informativeText = "Screen & System Audio Recording access is needed to take a screenshot. If you just enabled it, quit and reopen Snapmark."
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn,
           let settings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(settings)
        }
    }

    private func showCaptureFailureAlert() {
        let alert = NSAlert()
        alert.messageText = "Snapmark couldn't take the screenshot"
        alert.informativeText = "Quit and reopen Snapmark, then try again. If it still fails, check Screen & System Audio Recording in System Settings."
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    @objc func openImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .tiff, .heic]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let draft = try DraftStore.create(imageAt: url, title: url.deletingPathExtension().lastPathComponent)
            refreshRecentMenu()
            open(draft)
        } catch { showError(error) }
    }

    private func open(_ draft: Draft) {
        if let existing = editors[draft.id] {
            welcomeWindow?.orderOut(nil)
            existing.showWindow(nil)
            existing.window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        do {
            let editor = try EditorWindowController(draft: draft)
            editor.onClose = { [weak self] in
                self?.editors.removeValue(forKey: draft.id)
                self?.refreshRecentMenu()
            }
            editors[draft.id] = editor
            welcomeWindow?.orderOut(nil)
            editor.showWindow(nil)
            editor.window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        } catch { showError(error) }
    }

    func refreshRecentMenu() {
        do { try DraftStore.pruneHistory(keepingOpen: Set(editors.keys)) }
        catch { showError(error) }
        recentMenu.removeAllItems()
        for draft in DraftStore.recent().prefix(DraftStore.historyLimit) {
            let item = NSMenuItem(title: draft.title, action: #selector(openRecent(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = draft.id.uuidString
            recentMenu.addItem(item)
        }
        if recentMenu.items.isEmpty {
            let empty = NSMenuItem(title: "No captures yet", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            recentMenu.addItem(empty)
        }
    }

    @objc private func openRecent(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let id = UUID(uuidString: raw) else { return }
        do { open(try DraftStore.load(id)) } catch { showError(error) }
    }

    private var currentEditor: EditorWindowController? { NSApp.keyWindow?.windowController as? EditorWindowController }
    @objc private func exportCurrent() { currentEditor?.savePNG() }
    @objc private func copyCurrent() { currentEditor?.copyPNG() }
    @objc private func undoCurrent() { currentEditor?.undoMark() }
    @objc private func redoCurrent() { currentEditor?.redoMark() }
    @objc private func closeCurrent() { NSApp.keyWindow?.performClose(nil) }

    private func clearOldDragExports() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Snapmark-Drag", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
    }

    private func showError(_ error: Error) { NSAlert(error: error).runModal() }
}

let app = NSApplication.shared
let delegate = SnapmarkAppDelegate()
app.delegate = delegate
app.run()
