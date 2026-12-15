import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: ComposerWindow?
    private var model: ComposerModel?
    private var finished = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)
        NSApp.mainMenu = makeMainMenu()

        let model = ComposerModel(agent: Self.requestedAgent())
        model.onFinished = { [weak self] launched in self?.finish(launched: launched) }
        model.onBrowse = { [weak self] in self?.browse() }
        self.model = model

        let window = ComposerWindow(model: model)
        window.delegate = self
        window.contentView = NSHostingView(rootView: ComposerView(model: model))
        window.setContentSize(NSSize(width: 880, height: 680))
        window.center(on: CMUX.screenOfFrontWindow() ?? NSScreen.main)
        self.window = window

        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func windowWillClose(_ notification: Notification) {
        if !finished { finished = true; CMUX.activate() }
    }

    /// Close after launching (cmux is already focused on the new workspace)
    /// or after cancelling (focus goes back to cmux).
    private func finish(launched: Bool) {
        guard !finished else { return }
        finished = true
        CMUX.activate()
        window?.orderOut(nil)
        NSApp.terminate(nil)
    }

    private func browse() {
        guard let window, let model else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = "Select"
        panel.message = "Choose a project folder"
        if let current = model.project?.url { panel.directoryURL = current.deletingLastPathComponent() }
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                model.selectFolder(url)
                model.promptFocusToken += 1
            }
        }
    }

    static func requestedAgent() -> AgentID? {
        let args = CommandLine.arguments
        if let index = args.firstIndex(of: "--agent"), index + 1 < args.count {
            return AgentID(argument: args[index + 1])
        }
        return nil
    }

    private func makeMainMenu() -> NSMenu {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Close Session Composer", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = windowMenu
        main.addItem(windowItem)
        return main
    }
}

/// Borderless-looking native window with traffic lights and a unified title bar.
@MainActor
final class ComposerWindow: NSWindow {
    private let model: ComposerModel

    init(model: ComposerModel) {
        self.model = model
        super.init(contentRect: NSRect(x: 0, y: 0, width: 880, height: 680),
                   styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        title = "New Session"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true
        backgroundColor = Theme.Palette.nsWindowBackground
        minSize = NSSize(width: 600, height: 560)
        isReleasedWhenClosed = false
        tabbingMode = .disallowed
        collectionBehavior.insert(.moveToActiveSpace)
        setAccessibilityTitle("New Session")
    }

    func center(on screen: NSScreen?) {
        guard let screen else { center(); return }
        let visible = screen.visibleFrame
        let size = frame.size
        setFrameOrigin(NSPoint(x: visible.midX - size.width / 2,
                               y: visible.midY - size.height / 2 + visible.height * 0.04))
    }

    override func cancelOperation(_ sender: Any?) {
        if model.popover != nil { model.popover = nil } else { model.cancel() }
    }

    /// Window-wide shortcuts, active regardless of which control has focus.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        if flags == .command {
            switch key {
            case "\r": model.start(); return true
            case "o": model.browse(); return true
            case "f": model.popover = .project; return true
            case "1", "2", "3", "4", "5", "6", "7", "8", "9":
                let agents = AgentID.allCases
                if let digit = Int(key), digit <= agents.count {
                    model.selectAgent(agents[digit - 1]); return true
                }
            default: break
            }
        } else if flags == [.command, .shift] {
            switch key {
            case "m": model.toggle(.model); return true
            case "e": model.toggle(.effort); return true
            case "a": model.toggle(.agent); return true
            default: break
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}
