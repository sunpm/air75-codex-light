import AppKit

final class InputMonitoringPanel: NSPanel {
    private var tracking: Timer?
    private static let prompt = "将 Air75 Signal 拖到上方列表，开启输入监控"
    private let instruction = NSTextField(labelWithString: InputMonitoringPanel.prompt)

    init() {
        let arrow = NSImageView(image: NSImage(systemSymbolName: "arrowshape.up.fill", accessibilityDescription: nil)!)
        arrow.symbolConfiguration = .init(pointSize: 26, weight: .semibold)
        arrow.contentTintColor = .systemBlue
        arrow.setAccessibilityElement(false)
        let close = NSButton(image: NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "关闭")!,
                             target: nil, action: #selector(NSWindow.close))
        close.isBordered = false
        close.contentTintColor = .secondaryLabelColor
        close.symbolConfiguration = .init(pointSize: 16, weight: .regular)
        close.toolTip = "关闭"
        let header = NSStackView(views: [arrow, instruction, NSView(), close])
        header.heightAnchor.constraint(equalToConstant: 32).isActive = true
        header.spacing = 10

        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.setAccessibilityElement(false)
        let file = AppFile(views: [icon, NSTextField(labelWithString: "Air75 Signal"), NSView()])
        file.spacing = header.spacing
        file.toolTip = "拖动 Air75 Signal.app"
        let stack = NSStackView(views: [header, file])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 12, left: 16, bottom: 14, right: 16)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 32),
            icon.heightAnchor.constraint(equalTo: icon.widthAnchor),
            arrow.widthAnchor.constraint(equalTo: icon.widthAnchor),
            header.widthAnchor.constraint(equalToConstant: 436),
            file.widthAnchor.constraint(equalTo: header.widthAnchor)
        ])

        super.init(contentRect: NSRect(origin: .zero, size: stack.fittingSize),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        close.target = self
        title = "Air75 Signal"
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = true
        level = .floating
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        let surface = NSVisualEffectView(frame: NSRect(origin: .zero, size: stack.fittingSize))
        surface.material = .popover
        surface.state = .active
        surface.wantsLayer = true
        surface.layer?.cornerRadius = 16
        surface.layer?.masksToBounds = true
        contentView = surface
        stack.frame = surface.bounds
        surface.addSubview(stack)
    }

    func showAlternative() {
        instruction.stringValue = "未添加？点上方「+」，选择 Air75 Signal"
    }

    func follow(_ settings: NSRunningApplication) {
        instruction.stringValue = Self.prompt
        tracking?.invalidate()
        var previous: CGRect?
        tracking = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
            guard let self else { return }
            guard settings.isActive, let bounds = self.windowBounds(for: settings.processIdentifier) else {
                if self.isVisible || settings.isTerminated { self.close() }
                return
            }
            guard bounds != previous else { return }
            previous = bounds
            // Core Graphics uses the primary display's top left. AppKit uses its bottom left.
            let top = NSScreen.screens[0].frame.maxY - bounds.minY
            // Center on the detail pane, excluding the 232 pt Settings sidebar.
            let center = bounds.midX + 232 / 2
            let origin = NSPoint(x: (center - self.frame.width / 2).rounded(),
                                 y: (top - 180 - self.frame.height).rounded())
            self.setFrameOrigin(origin)
            if !self.isVisible { self.orderFrontRegardless() }
        }
    }

    private func windowBounds(for pid: pid_t) -> CGRect? {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        // System Settings also owns a small sharing indicator on the same window layer.
        return windows?.compactMap { window -> CGRect? in
            guard window[kCGWindowOwnerPID as String] as? pid_t == pid,
                  window[kCGWindowLayer as String] as? Int == 0,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary else { return nil }
            return CGRect(dictionaryRepresentation: bounds)
        }.max { $0.width * $0.height < $1.width * $1.height }
    }

    override func close() {
        tracking?.invalidate()
        tracking = nil
        super.close()
    }
}

private final class AppFile: NSStackView, NSDraggingSource {
    override var mouseDownCanMoveWindow: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        let item = NSDraggingItem(pasteboardWriter: Bundle.main.bundleURL as NSURL)
        let preview = bitmapImageRepForCachingDisplay(in: bounds)!
        cacheDisplay(in: bounds, to: preview)
        let image = NSImage(size: bounds.size)
        image.addRepresentation(preview)
        item.setDraggingFrame(bounds, contents: image)
        beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        [.copy, .link, .generic]
    }

    func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
        alphaValue = 0
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        alphaValue = 1
        if operation.isEmpty, let panel = window as? InputMonitoringPanel, screenPoint.y > panel.frame.maxY {
            panel.showAlternative()
        }
    }
}
