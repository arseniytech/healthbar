import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private let state = AppState()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let btn = item.button {
            btn.image = NSImage(systemSymbolName: "heart.fill", accessibilityDescription: "PulseBar")
            btn.image?.isTemplate = true
            btn.title = ""
        }
        statusItem = item

        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentSize = NSSize(width: 340, height: 460)
        popover.contentViewController = NSHostingController(
            rootView: ContentView().environmentObject(state)
        )
        self.popover = popover

        item.button?.action = #selector(togglePopover(_:))
        item.button?.target = self

        state.startup()
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let popover, let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            if state.tip == nil && !state.tipBusy && state.connected {
                state.refreshTip(force: false)
            }
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}