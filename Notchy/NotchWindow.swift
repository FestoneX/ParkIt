import AppKit
import SwiftUI

/// An invisible window that sits behind the notch area.
/// Shows a 32-block color strip for live memory and fires a callback on hover.
class NotchWindow: NSPanel {
    private var mouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var screenObserver: Any?
    var onHover: (() -> Void)?
    var isPanelVisible: (() -> Bool)?
    private let memMonitor: MemoryMonitor

    private var notchWidth: CGFloat = 180
    private var notchHeight: CGFloat = 37
    private var isHovered = false
    private let pillView = NotchPillView()
    private var pillContentHost: NSHostingView<NotchPillContent>?

    init(monitor: MemoryMonitor, onHover: @escaping () -> Void) {
        self.memMonitor = monitor
        self.onHover = onHover

        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )

        isFloatingPanel = true
        level = .statusBar
        backgroundColor = .clear
        hasShadow = false
        isOpaque = false
        animationBehavior = .none
        hidesOnDeactivate = false
        isMovableByWindowBackground = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        ignoresMouseEvents = false
        alphaValue = 1

        if let cv = contentView {
            pillView.frame = cv.bounds
            pillView.autoresizingMask = [.width, .height]
            pillView.alphaValue = 1
            cv.addSubview(pillView)
            cv.wantsLayer = true
            cv.layer?.masksToBounds = false

            let hostView = NSHostingView(rootView: NotchPillContent(monitor: monitor))
            hostView.frame = cv.bounds
            hostView.autoresizingMask = [.width, .height]
            hostView.alphaValue = 1
            hostView.wantsLayer = true
            hostView.layer?.backgroundColor = .clear
            cv.addSubview(hostView)
            pillContentHost = hostView
        }

        detectNotchSize()
        positionAtNotch()
        orderFrontRegardless()
        setupTracking()
        observeScreenChanges()
    }

    deinit {
        if let monitor = mouseMonitor { NSEvent.removeMonitor(monitor) }
        if let monitor = localMouseMonitor { NSEvent.removeMonitor(monitor) }
        if let observer = screenObserver { NotificationCenter.default.removeObserver(observer) }
    }

    private func detectNotchSize() {
        guard let screen = NSScreen.builtIn else { return }
        if #available(macOS 12.0, *),
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea {
            notchWidth = right.minX - left.maxX
            notchHeight = screen.frame.maxY - min(left.minY, right.minY)
        } else {
            let menuBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
            notchWidth = 180
            notchHeight = max(menuBarHeight, 25)
        }
    }

    private func positionAtNotch() {
        guard let screen = NSScreen.builtIn else { return }
        let screenFrame = screen.frame
        let x = screenFrame.midX - notchWidth / 2
        let y = screenFrame.maxY - notchHeight
        setFrame(NSRect(x: x, y: y, width: notchWidth, height: notchHeight), display: true)
    }

    private func setupTracking() {
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            self?.checkMouse()
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] event in
            self?.checkMouse()
            return event
        }
    }

    private func checkMouse() {
        let mouseLocation = NSEvent.mouseLocation
        guard let screen = NSScreen.builtIn else { return }
        let screenFrame = screen.frame
        let notchRect = NSRect(
            x: screenFrame.midX - notchWidth / 2,
            y: screenFrame.maxY - notchHeight,
            width: notchWidth,
            height: notchHeight + 1
        )

        if notchRect.contains(mouseLocation) {
            if !isHovered {
                isHovered = true
                hoverGrow()
            }
            onHover?()
            return
        }

        if isHovered {
            let panelShowing = isPanelVisible?() ?? false
            if !panelShowing {
                isHovered = false
                hoverShrink()
            }
        }
    }

    func endHover() {
        guard isHovered else { return }
        isHovered = false
        hoverShrink()
    }

    private static let hoverGrowX: CGFloat = NotchPillView.earRadius * 2
    private static let hoverGrowY: CGFloat = 2

    private func hoverGrow() {
        pillView.isHovered = true
        pillContentHost?.rootView = NotchPillContent(monitor: memMonitor, isHovering: true)
        let grown = NSRect(
            x: frame.origin.x - Self.hoverGrowX / 2,
            y: frame.origin.y - Self.hoverGrowY,
            width: frame.width + Self.hoverGrowX,
            height: frame.height + Self.hoverGrowY
        )
        setFrame(grown, display: true)
    }

    private func hoverShrink() {
        pillView.isHovered = false
        pillContentHost?.rootView = NotchPillContent(monitor: memMonitor, isHovering: false)
        guard let screen = NSScreen.builtIn else { return }
        let screenFrame = screen.frame
        let targetFrame = NSRect(
            x: screenFrame.midX - notchWidth / 2,
            y: screenFrame.maxY - notchHeight,
            width: notchWidth,
            height: notchHeight
        )
        setFrame(targetFrame, display: true)
    }

    private func observeScreenChanges() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.detectNotchSize()
            self?.positionAtNotch()
        }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

// MARK: - NSScreen helper

extension NSScreen {
    static var builtIn: NSScreen? {
        screens.first { screen in
            let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0
            return CGDisplayIsBuiltin(id) != 0
        } ?? main
    }
}

// MARK: - Notch pill background

class NotchPillView: NSView {
    var isHovered: Bool = false {
        didSet {
            guard isHovered != oldValue else { return }
            needsDisplay = true
            needsLayout = true
        }
    }

    private let shapeLayer = CAShapeLayer()
    static let earRadius: CGFloat = 10

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        layer?.backgroundColor = .clear
        shapeLayer.fillColor = NSColor.black.cgColor
        layer?.addSublayer(shapeLayer)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        updateShape()
    }

    private func updateShape() {
        let w = bounds.width
        let h = bounds.height
        guard w > 0, h > 0 else { return }
        let ear = Self.earRadius
        shapeLayer.frame = CGRect(x: 0, y: 0, width: w, height: h)
        let path = CGMutablePath()
        if isHovered {
            let bodyLeft = ear; let bodyRight = w - ear
            path.move(to: CGPoint(x: 0, y: 0))
            path.addQuadCurve(to: CGPoint(x: bodyLeft, y: ear), control: CGPoint(x: bodyLeft, y: 0))
            path.addLine(to: CGPoint(x: bodyLeft, y: h))
            path.addLine(to: CGPoint(x: bodyRight, y: h))
            path.addLine(to: CGPoint(x: bodyRight, y: ear))
            path.addQuadCurve(to: CGPoint(x: w, y: 0), control: CGPoint(x: bodyRight, y: 0))
        } else {
            let cr: CGFloat = 9.5
            path.move(to: CGPoint(x: 0, y: h))
            path.addLine(to: CGPoint(x: w, y: h))
            path.addLine(to: CGPoint(x: w, y: cr))
            path.addQuadCurve(to: CGPoint(x: w - cr, y: 0), control: CGPoint(x: w, y: 0))
            path.addLine(to: CGPoint(x: cr, y: 0))
            path.addQuadCurve(to: CGPoint(x: 0, y: cr), control: CGPoint(x: 0, y: 0))
            path.closeSubpath()
        }
        shapeLayer.path = path
    }
}

// MARK: - Notch pill SwiftUI content (32-block mini view)

struct NotchPillContent: View {
    var monitor: MemoryMonitor
    var isHovering: Bool = false

    var body: some View {
        HStack {
            NotchMiniView(placedCars: monitor.placedCars)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.clear)
        .padding(.horizontal, 4 + (isHovering ? NotchPillView.earRadius : 0))
        .offset(y: isHovering ? -3 : -2)
    }
}
