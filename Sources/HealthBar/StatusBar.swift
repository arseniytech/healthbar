import AppKit
import SwiftUI
import Combine
import Carbon

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    private var statusItem: NSStatusItem?
    private var window: NSWindow?
    private let state = AppState()
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        print("[app] didFinishLaunching")
        NSApp.setActivationPolicy(.accessory)

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        print("[ui] item created")
        if let btn = item.button {
            btn.image = NSImage(systemSymbolName: "heart.fill", accessibilityDescription: "HealthBar")
            btn.image?.isTemplate = true
            btn.title = ""
            print("[ui] button configured, image nil=\(btn.image == nil)")
        }
        statusItem = item

        // show the live step count next to the heart so the widget is findable
        state.$steps
            .map { $0 > 0 ? String($0) : "" }
            .receive(on: RunLoop.main)
            .sink { [weak item] title in
                item?.button?.title = title
            }
            .store(in: &cancellables)

        // Window-based popover (more reliable than NSPopover on macOS 14+)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 460),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "HealthBar"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.level = .popUpMenu
        window.contentView = NSHostingView(
            rootView: ContentView().environmentObject(state)
        )
        window.minSize = NSSize(width: 340, height: 460)
        window.animationBehavior = .alertPanel
        print("[ui] window created")
        self.window = window

        // Register hotkey: ⌘⌥H
        registerHotkey()

        item.button?.action = #selector(toggleWindow(_:))
        item.button?.target = self
        print("[ui] action wired")

        state.startup()
        print("[ui] startup called")
    }

    private func registerHotkey() {
        // ⌘⌥H — open/close the window
        // NSEvent monitor (Carbon is deprecated)
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.modifierFlags.contains(.command),
                  event.modifierFlags.contains(.option),
                  event.keyCode == 4 else { return event }
            self.toggleWindow(nil)
            return nil
        }
    }

    @objc private func toggleWindow(_ sender: Any?) {
        guard let window else { return }
        if window.isVisible {
            window.orderOut(nil)
        } else {
            window.makeKeyAndOrderFront(nil)
            if let button = statusItem?.button,
               let buttonWindow = button.window {
                window.setFrameOrigin(
                    NSPoint(
                        x: buttonWindow.frame.minX + buttonWindow.frame.width / 2 - window.frame.width / 2,
                        y: buttonWindow.frame.minY - window.frame.height - 8
                    )
                )
            }
            state.onWindowOpen()
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}
