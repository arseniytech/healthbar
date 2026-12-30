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
            btn.image = Self.ringIcon(progress: 0, color: .systemRed)
            btn.image?.isTemplate = false
            btn.title = ""
            print("[ui] button configured, image nil=\(btn.image == nil)")
        }
        statusItem = item

        // live step count next to the icon
        state.$steps
            .map { $0 > 0 ? String($0) : "" }
            .receive(on: RunLoop.main)
            .sink { [weak item] title in
                item?.button?.title = title
            }
            .store(in: &cancellables)

        // redraw the ring icon as progress changes (11 frames per second is overkill, we re-render on change only)
        state.$steps
            .combineLatest(state.$stepsGoal, state.$connected)
            .receive(on: RunLoop.main)
            .sink { [weak item] steps, goal, connected in
                let p = goal > 0 ? min(1, max(0, Double(steps) / Double(goal))) : 0
                let col: NSColor = !connected ? .systemRed : p >= 0.8 ? .systemGreen : p >= 0.5 ? .systemYellow : .systemRed
                item?.button?.image = Self.ringIcon(progress: p, color: col)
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

    // Ring icon: progress arc without grey track (Ring Stats principle),
    // color = status (green on track / yellow behind / red critical).
    private static func ringIcon(progress: Double, color: NSColor) -> NSImage {
        let size = 16.0
        let img = NSImage(size: NSSize(width: size, height: size))
        img.lockFocus()
        let rect = NSRect(x: 1, y: 1, width: size - 2, height: size - 2)
        let path = NSBezierPath(ovalIn: rect)
        path.lineWidth = 2.2
        color.withAlphaComponent(0.25).setStroke()
        path.stroke()
        if progress > 0 {
            let arc = NSBezierPath()
            arc.appendArc(withCenter: NSPoint(x: size / 2, y: size / 2), radius: (size - 4) / 2, startAngle: 90, endAngle: 90 - progress * 360, clockwise: true)
            arc.lineWidth = 2.2
            arc.lineCapStyle = .round
            color.setStroke()
            arc.stroke()
        }
        img.unlockFocus()
        return img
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
