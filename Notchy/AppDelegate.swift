import AppKit
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var lotPanel: LotPanel!
    private var notchWindow: NotchWindow?
    private let monitor = MemoryMonitor.shared
    private var hoverHideTimer: Timer?
    private var hoverGlobalMonitor: Any?
    private var hoverLocalMonitor: Any?
    private var hotkeyGlobalMonitor: Any?
    private var hotkeyLocalMonitor: Any?
    private var panelOpenedViaHover = false
    private let hoverMargin: CGFloat = 15
    private let hoverHideDelay: TimeInterval = 0.06

    private var replaceNotch: Bool {
        get {
            if UserDefaults.standard.object(forKey: "replaceNotch") == nil { return true }
            return UserDefaults.standard.bool(forKey: "replaceNotch")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "replaceNotch")
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        monitor.startPolling()
        setupStatusItem()
        setupLotPanel()
        if replaceNotch {
            setupNotchWindow()
        }
        setupHotkey()
    }

    // MARK: - Status Item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "parkingsign.circle.fill", accessibilityDescription: "ParkIt")
            button.image?.isTemplate = true
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp {
            showContextMenu()
        } else {
            toggleLotPanel()
        }
    }

    // MARK: - Lot Panel

    private func setupLotPanel() {
        lotPanel = LotPanel(monitor: monitor)

        NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: lotPanel,
            queue: .main
        ) { [weak self] _ in
            guard let self, !self.lotPanel.isVisible else { return }
            self.notchWindow?.endHover()
            self.panelOpenedViaHover = false
            self.stopHoverTracking()
        }

        NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: lotPanel,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            if self.panelOpenedViaHover {
                self.panelOpenedViaHover = false
                self.stopHoverTracking()
            }
        }
    }

    // MARK: - Notch Window

    private func setupNotchWindow() {
        notchWindow = NotchWindow(monitor: monitor) { [weak self] in
            self?.notchHovered()
        }
        notchWindow?.isPanelVisible = { [weak self] in
            self?.lotPanel.isVisible ?? false
        }
    }

    // MARK: - Hotkey (backtick toggles panel)

    private func setupHotkey() {
        hotkeyGlobalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 50,
                  event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.function).isEmpty
            else { return }
            DispatchQueue.main.async { self?.toggleLotPanel() }
        }

        hotkeyLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 50,
                  event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.function).isEmpty
            else { return event }
            DispatchQueue.main.async { self?.toggleLotPanel() }
            return nil
        }
    }

    // MARK: - Toggle

    private func toggleLotPanel() {
        if lotPanel.isVisible {
            lotPanel.hidePanel()
            notchWindow?.endHover()
            panelOpenedViaHover = false
            stopHoverTracking()
        } else {
            panelOpenedViaHover = false
            showLotPanelBelowStatusItem()
        }
    }

    // MARK: - Hover

    private func notchHovered() {
        guard !lotPanel.isVisible else { return }
        showLotPanelBelowNotch()
        panelOpenedViaHover = true
        startHoverTracking()
    }

    private func showLotPanelBelowNotch() {
        guard let screen = NSScreen.builtIn else { return }
        lotPanel.showPanelCentered(on: screen)
    }

    private func showLotPanelBelowStatusItem() {
        if let button = statusItem.button,
           let window = button.window {
            let buttonRect = button.convert(button.bounds, to: nil)
            let screenRect = window.convertToScreen(buttonRect)
            lotPanel.showPanel(below: screenRect)
        }
    }

    // MARK: - Hover Tracking

    private func startHoverTracking() {
        stopHoverTracking()
        hoverGlobalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            self?.checkHoverBounds()
        }
        hoverLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] event in
            self?.checkHoverBounds()
            return event
        }
    }

    private func stopHoverTracking() {
        hoverHideTimer?.invalidate()
        hoverHideTimer = nil
        if let monitor = hoverGlobalMonitor {
            NSEvent.removeMonitor(monitor)
            hoverGlobalMonitor = nil
        }
        if let monitor = hoverLocalMonitor {
            NSEvent.removeMonitor(monitor)
            hoverLocalMonitor = nil
        }
    }

    private func checkHoverBounds() {
        guard lotPanel.isVisible, panelOpenedViaHover else {
            cancelHoverHide()
            return
        }
        let mouse = NSEvent.mouseLocation
        let inNotch = notchWindow?.frame.insetBy(dx: -hoverMargin, dy: -hoverMargin).contains(mouse) ?? false
        let inPanel = lotPanel.frame.insetBy(dx: -hoverMargin, dy: -hoverMargin).contains(mouse)
        if inNotch || inPanel {
            cancelHoverHide()
        } else {
            scheduleHoverHide()
        }
    }

    private func scheduleHoverHide() {
        guard hoverHideTimer == nil else { return }
        hoverHideTimer = Timer.scheduledTimer(withTimeInterval: hoverHideDelay, repeats: false) { [weak self] _ in
            guard let self else { return }
            let mouse = NSEvent.mouseLocation
            let inNotch = self.notchWindow?.frame.insetBy(dx: -self.hoverMargin, dy: -self.hoverMargin).contains(mouse) ?? false
            let inPanel = self.lotPanel.frame.insetBy(dx: -self.hoverMargin, dy: -self.hoverMargin).contains(mouse)
            if !inNotch && !inPanel {
                self.lotPanel.hidePanel()
                self.notchWindow?.endHover()
                self.panelOpenedViaHover = false
                self.stopHoverTracking()
            }
        }
    }

    private func cancelHoverHide() {
        hoverHideTimer?.invalidate()
        hoverHideTimer = nil
    }

    // MARK: - Context Menu

    private func showContextMenu() {
        let menu = NSMenu()

        let notchItem = NSMenuItem(
            title: "Show in notch",
            action: #selector(toggleReplaceNotch),
            keyEquivalent: ""
        )
        notchItem.target = self
        notchItem.state = replaceNotch ? .on : .off
        menu.addItem(notchItem)

        menu.addItem(.separator())

        let memItem = NSMenuItem(
            title: "RAM: \(monitor.lotState.totalUsed.memoryString) / \(monitor.lotState.totalRAM.memoryString)",
            action: nil,
            keyEquivalent: ""
        )
        memItem.isEnabled = false
        menu.addItem(memItem)

        let spotsItem = NSMenuItem(
            title: "Spots: \(monitor.lotState.usedSpots)/32",
            action: nil,
            keyEquivalent: ""
        )
        spotsItem.isEnabled = false
        menu.addItem(spotsItem)

        let screenshotItem = NSMenuItem(
            title: "Screenshot Mode",
            action: #selector(toggleScreenshotMode),
            keyEquivalent: ""
        )
        screenshotItem.target = self
        screenshotItem.state = monitor.screenshotMode ? .on : .off
        menu.addItem(screenshotItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit ParkIt",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        menu.addItem(quitItem)

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func toggleReplaceNotch() {
        replaceNotch = !replaceNotch
        if replaceNotch {
            setupNotchWindow()
        } else {
            notchWindow?.orderOut(nil)
            notchWindow = nil
        }
    }

    @objc private func toggleScreenshotMode() {
        monitor.screenshotMode.toggle()
        // Reset persistent spot assignments so screenshot layout is clean
        monitor.refresh()
    }
}
