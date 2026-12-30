import AppKit
import SwiftUI
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private let state = AppState()
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        print("[app] didFinishLaunching")
        NSApp.setActivationPolicy(.accessory)

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        print("[ui] item created")
        if let btn = item.button {
            btn.image = NSImage(systemSymbolName: "heart.fill", accessibilityDescription: "PulseBar")
            btn.image?.isTemplate = true
            btn.title = ""
            print("[ui] button configured, image nil=\(btn.image == nil)")
        }
        statusItem = item
        print("[ui] item stored")

        // show the live step count next to the heart so the widget is findable
        state.$steps
            .map { $0 > 0 ? String($0) : "" }
            .receive(on: RunLoop.main)
            .sink { [weak item] title in
                item?.button?.title = title
            }
            .store(in: &cancellables)

        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentSize = NSSize(width: 340, height: 460)
        popover.contentViewController = NSHostingController(
            rootView: ContentView().environmentObject(state)
        )
        print("[ui] popover hosted")
        self.popover = popover

        item.button?.action = #selector(togglePopover(_:))
        item.button?.target = self
        print("[ui] action wired")

        state.startup()
        print("[ui] startup called")
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let popover, let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            state.onOpen()
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}