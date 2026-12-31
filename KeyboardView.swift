import AppKit

enum Finish: String, CaseIterable {
    case gray = "月岩灰", black = "玄武黑", white = "离子白"

    var shell: NSColor {
        switch self {
        case .gray: return NSColor(rgb: 0x858890)
        case .black: return NSColor(rgb: 0x35353A)
        case .white: return NSColor(rgb: 0xF2F1F0)
        }
    }

    var modifier: NSColor {
        switch self {
        case .gray: return NSColor(rgb: 0x82858D)
        case .black: return NSColor(rgb: 0x434247)
        case .white: return NSColor(rgb: 0xB2B6BD)
        }
    }
}

private extension NSColor {
    convenience init(rgb: Int) {
        self.init(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                  blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }

    // Choose the ink with the higher WCAG contrast against the sRGB key face.
    var contrastingInk: NSColor {
        func linear(_ value: CGFloat) -> CGFloat {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(redComponent) + 0.7152 * linear(greenComponent) + 0.0722 * linear(blueComponent)
        return (luminance + 0.05) / 0.05 > 1.05 / (luminance + 0.05) ? .black : .white
    }

    func shade(_ amount: CGFloat) -> NSColor {
        blended(withFraction: abs(amount), of: amount < 0 ? .black : .white)!
    }
}

final class KeyboardView: NSView {
    var lit = false { didSet { if lit != oldValue { needsDisplay = true } } }
    var finish = Finish.gray { didSet { artwork = nil; needsDisplay = true } }
    private var artwork: NSImage?
    private let width: CGFloat

    init(width: CGFloat) {
        self.width = width
        super.init(frame: .zero)
        focusRingType = .exterior
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("实时按键")
    }

    required init?(coder: NSCoder) { nil }
    // The 848-point artwork includes transparent gutters for the chassis shadow.
    private var scale: CGFloat { width / 812 }
    override var alignmentRectInsets: NSEdgeInsets {
        NSEdgeInsets(top: 0, left: 18 * scale, bottom: 0, right: 18 * scale)
    }
    override var intrinsicContentSize: NSSize { NSSize(width: width, height: (376 * scale).rounded()) }
    override var isFlipped: Bool { true }

    // Device view and LED preview share the same geometry and printed legends.
    private static let rowPitch: CGFloat = 49.5
    private static let layout: [(cap: Cap, rect: NSRect)] = rows.enumerated().flatMap { row, keys in
        var x: CGFloat = 32
        return keys.map { cap in
            let width = cap.units * 49
            defer { x += width }
            return (cap, NSRect(x: x + 1.1, y: 40 + CGFloat(row) * rowPitch, width: width - 2.2, height: 47.8))
        }
    }

    static let usages = Set(layout.map { $0.cap.usage }.filter { $0 != 0 })
    static let heatScale = [0xFFEDBF, 0xFFD177, 0xFFA144, 0xFA6A43, 0xE5374A, 0xB71849].map { NSColor(rgb: $0) }

    var heatmap = false {
        didSet {
            artwork = nil
            needsDisplay = true
            focused = nil
            setAccessibilityRole(heatmap ? .group : .image)
            setAccessibilityLabel(heatmap ? "按键热力图" : "实时按键")
            setAccessibilityChildren(heatmap ? keyElements : [])
            setAccessibilityValue(nil)
            if heatmap { updateKeyElements() }
        }
    }
    var summaryChanged: ((String) -> Void)?
    private var hovered: Int?
    private var showsKeyboardFocus = false
    private var focused: Int? {
        didSet {
            hovered = nil
            noteFocusRingMaskChanged()
            updateSummary()
        }
    }
    private lazy var keyElements = Self.layout.map { key in
        let element = NSAccessibilityElement()
        element.setAccessibilityRole(.staticText)
        element.setAccessibilityParent(self)
        element.setAccessibilityLabel(key.cap.title)
        return element
    }

    override func layout() {
        super.layout()
        guard heatmap else { return }
        // The artwork is flipped, but accessibility uses the parent's lower-left origin.
        for (key, element) in zip(Self.layout, keyElements) {
            var frame = key.rect.applying(artworkTransform)
            frame.origin.y = bounds.height - frame.maxY
            element.setAccessibilityFrameInParentSpace(frame)
        }
    }

    private var pressed = Set<Int>()
    private var counts = [Int: Int]()
    private var tracking: NSTrackingArea?

    func displayKeys(pressed: Set<Int>, counts: [Int: Int]) {
        if self.pressed != pressed {
            self.pressed = pressed
            needsDisplay = true
            if !heatmap {
                let names = Self.layout.filter { pressed.contains($0.cap.usage) }.map { $0.cap.title }
                setAccessibilityValue(names.joined(separator: " + "))
            }
        }
        guard self.counts != counts else { return }
        let previous = self.counts
        self.counts = counts
        if heatmap {
            updateKeyElements(previous: previous)
            artwork = nil
            needsDisplay = true
        }
        updateSummary()
    }

    private var artworkTransform: CGAffineTransform {
        CGAffineTransform(scaleX: bounds.width / 848, y: bounds.height / 376)
    }

    private func updateKeyElements(previous: [Int: Int]? = nil) {
        for (key, element) in zip(Self.layout, keyElements) {
            let usage = key.cap.usage
            if let previous, previous[usage] == counts[usage] { continue }
            element.setAccessibilityValue(usage == 0 ? "不单独上报" : "\(counts[usage, default: 0]) 次")
        }
    }

    override var acceptsFirstResponder: Bool { heatmap }

    override func becomeFirstResponder() -> Bool {
        guard heatmap else { return false }
        showsKeyboardFocus = NSApp.currentEvent?.type == .keyDown
        focused = 0
        return true
    }

    override func resignFirstResponder() -> Bool {
        focused = nil
        return true
    }

    override var focusRingMaskBounds: NSRect {
        guard showsKeyboardFocus, let focused else { return .zero }
        return Self.layout[focused].rect.applying(artworkTransform)
    }

    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: focusRingMaskBounds, xRadius: 4, yRadius: 4).fill()
    }

    override func keyDown(with event: NSEvent) {
        guard let focused else { super.keyDown(with: event); return }
        if event.charactersIgnoringModifiers == "\u{1b}" {
            window?.makeFirstResponder(nil)
            return
        }
        showsKeyboardFocus = true
        let keys = Self.layout
        let current = keys[focused].rect
        switch event.specialKey {
        case .leftArrow: self.focused = max(0, focused - 1)
        case .rightArrow: self.focused = min(keys.count - 1, focused + 1)
        case .upArrow, .downArrow:
            let y = current.midY + (event.specialKey == .upArrow ? -Self.rowPitch : Self.rowPitch)
            // Staggered rows and wide keycaps need the nearest horizontal center.
            let row = keys.indices.filter { abs(keys[$0].rect.midY - y) < 1 }
            self.focused = row.min {
                abs(keys[$0].rect.midX - current.midX) < abs(keys[$1].rect.midX - current.midX)
            } ?? focused
        default: super.keyDown(with: event); return
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .mouseMoved, .mouseEnteredAndExited, .activeAlways],
                                  owner: self)
        addTrackingArea(area)
        tracking = area
    }

    private func keyIndex(at event: NSEvent) -> Int? {
        let point = convert(event.locationInWindow, from: nil).applying(artworkTransform.inverted())
        return Self.layout.firstIndex { $0.rect.contains(point) }
    }

    override func mouseDown(with event: NSEvent) {
        guard heatmap, let index = keyIndex(at: event) else { super.mouseDown(with: event); return }
        window?.makeFirstResponder(self)
        showsKeyboardFocus = false
        focused = index
    }

    override func mouseMoved(with event: NSEvent) {
        guard heatmap else { return }
        let key = keyIndex(at: event)
        guard hovered != key else { return }
        hovered = key
        updateSummary()
    }

    override func mouseExited(with event: NSEvent) {
        guard heatmap else { return }
        hovered = nil
        updateSummary()
    }

    private func updateSummary() {
        guard heatmap else { return }
        if let index = hovered ?? focused {
            let key = Self.layout[index].cap
            let usage = key.usage
            let text = usage == 0 ? "Fn · 不单独上报" : "\(key.title) · \(counts[usage, default: 0]) 次"
            summaryChanged?(text)
        } else {
            summaryChanged?("共 \(counts.values.reduce(0, +)) 次")
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        // The keycaps stay cached while the narrow LED changes.
        if artwork == nil {
            let color = finish
            let frequencies = heatmap ? counts : nil
            artwork = NSImage(size: NSSize(width: 848, height: 376), flipped: true) { _ in
                Self.drawKeyboard(color, frequencies: frequencies)
                return true
            }
        }
        NSGraphicsContext.current?.imageInterpolation = .high
        artwork?.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        if !pressed.isEmpty {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.cgContext.concatenate(artworkTransform)
            for (cap, rect) in Self.layout where pressed.contains(cap.usage) {
                Self.drawKey(rect, cap: cap, finish: finish, highlight: NSColor(rgb: 0x26E5D3))
                let edge = NSBezierPath(roundedRect: rect.insetBy(dx: 3, dy: 3), xRadius: 6, yRadius: 6)
                NSColor.black.setStroke()
                edge.lineWidth = 3
                edge.stroke()
            }
            NSGraphicsContext.restoreGraphicsState()
        }
        guard lit, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let lens = Self.leftLens.applying(artworkTransform)
        let led = Self.indicatorPath(lens)
        NSGraphicsContext.saveGraphicsState()
        let glow = NSShadow()
        glow.shadowOffset = .zero
        glow.shadowColor = NSColor(rgb: 0x00CBCF).withAlphaComponent(0.85)
        glow.shadowBlurRadius = 2.6 * lens.width
        glow.set()
        NSColor(rgb: 0x00FBF4).setFill()
        led.fill()
        glow.shadowBlurRadius = lens.width
        glow.set()
        let core = lens.insetBy(dx: lens.width * 0.2, dy: lens.width * 0.24)
        NSColor(rgb: 0xC6FFFF).setFill()
        Self.indicatorPath(core).fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    private static let leftLens = NSRect(x: 21.3, y: 40.8, width: 5.9, height: 46.4)

    private static func indicatorPath(_ rect: NSRect) -> NSBezierPath {
        NSBezierPath(roundedRect: rect, xRadius: rect.width / 2, yRadius: rect.width / 2)
    }

    private static func drawKeyboard(_ finish: Finish, frequencies: [Int: Int]?) {
        let chassis = NSRect(x: 18, y: 10, width: 812, height: 342)
        let shell = finish.shell
        let base = NSBezierPath(roundedRect: chassis.offsetBy(dx: 0, dy: 5), xRadius: 21, yRadius: 21)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowOffset = NSSize(width: 0, height: -5)
        shadow.shadowBlurRadius = 7
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.26)
        shadow.set()
        shell.shade(-0.45).setFill()
        base.fill()
        NSGraphicsContext.restoreGraphicsState()
        let lid = NSBezierPath(roundedRect: chassis, xRadius: 21, yRadius: 21)
        NSGradient(colors: [shell.shade(0.15), shell, shell.shade(-0.12)])!.draw(in: lid, angle: 82)
        shell.shade(0.42).setStroke()
        lid.lineWidth = 1.3
        lid.stroke()
        NSColor(rgb: 0x1A1B20).setFill()
        NSBezierPath(roundedRect: NSRect(x: 30, y: 38, width: 788, height: 302), xRadius: 8, yRadius: 8).fill()
        let rightLens = leftLens.offsetBy(dx: 2 * (chassis.midX - leftLens.midX), dy: 0)
        let glass = NSGradient(colors: [NSColor(rgb: 0x32393E), NSColor(rgb: 0x697176), NSColor(rgb: 0x30363A)])!
        for lens in [leftLens, rightLens] {
            let slot = indicatorPath(lens.insetBy(dx: -0.8, dy: -0.8))
            shell.shade(0.38).setStroke()
            slot.lineWidth = 1
            slot.stroke()
            NSColor(rgb: 0x15191C).setFill()
            slot.fill()
            glass.draw(in: indicatorPath(lens), angle: 0)
        }

        let peak = Double(frequencies?.values.max() ?? 1)
        for (cap, rect) in layout {
            var highlight: NSColor?
            if let frequencies {
                if let count = frequencies[cap.usage] {
                    let level = sqrt(Double(count) / peak)
                    highlight = heatScale[Int((level * Double(heatScale.count - 1)).rounded())]
                } else {
                    highlight = NSColor(rgb: finish == .black ? 0x494951 : 0xDEE0E4)
                }
            }
            drawKey(rect, cap: cap, finish: finish, highlight: highlight)
        }
    }

    private enum Legend {
        case text(String), pair(String, String), function(Int), screenshot, arrow(Int), blank
    }

    private struct Cap {
        enum Color { case base, modifier, mint, coral, yellow }
        let usage: Int
        let legend: Legend
        let units: CGFloat
        let color: Color

        init(_ usage: Int, _ legend: Legend, _ width: CGFloat = 1, _ color: Color = .base) {
            self.usage = usage
            self.legend = legend
            self.units = width
            self.color = color
        }

        static func modifier(_ usage: Int, _ label: String, _ width: CGFloat = 1) -> Cap {
            Cap(usage, .text(label), width, .modifier)
        }

        var title: String {
            switch legend {
            case .text(let name):
                if [224, 225, 227].contains(usage) { return "左 " + name }
                if [228, 229, 231].contains(usage) { return "右 " + name }
                return name
            case .pair(_, let name): return name
            case .function(let number): return "F\(number)"
            case .screenshot: return "截图"
            case .arrow(let turns): return ["↑", "→", "↓", "←"][turns]
            case .blank: return "空格"
            }
        }
    }

    // USB HID keyboard usages. Fn changes the firmware layer and has no host usage.
    private static let rows: [[Cap]] = [
        [Cap(41, .text("ESC"), 1, .mint)] +
            (1...12).map { Cap(57 + $0, .function($0), 1, (5...8).contains($0) ? .modifier : .base) } +
            [Cap(70, .screenshot, 1, .modifier), .modifier(73, "INS"), .modifier(76, "DEL")],
        [Cap(53, .pair("~", "`"), 1, .modifier), Cap(30, .pair("!", "1")), Cap(31, .pair("@", "2")),
         Cap(32, .pair("#", "3")), Cap(33, .pair("$", "4")), Cap(34, .pair("%", "5")), Cap(35, .pair("^", "6")),
         Cap(36, .pair("&", "7")), Cap(37, .pair("*", "8")), Cap(38, .pair("(", "9")), Cap(39, .pair(")", "0")),
         Cap(45, .pair("_", "-")), Cap(46, .pair("+", "=")), .modifier(42, "BACKSPACE", 2), .modifier(75, "PGUP")],
        [.modifier(43, "TAB", 1.5)] + letters("QWERTYUIOP") +
            [Cap(47, .pair("{", "[")), Cap(48, .pair("}", "]")), Cap(49, .pair("|", "\\"), 1.5), .modifier(78, "PGDN")],
        [.modifier(57, "CAPS", 1.75)] + letters("ASDFGHJKL") +
            [Cap(51, .pair(":", ";")), Cap(52, .pair("\"", "'")), Cap(40, .text("ENTER"), 2.25, .coral), .modifier(74, "HOME")],
        [.modifier(225, "SHIFT", 2.25)] + letters("ZXCVBNM") +
            [Cap(54, .pair("<", ",")), Cap(55, .pair(">", ".")), Cap(56, .pair("?", "/")), .modifier(229, "SHIFT", 1.75),
             Cap(82, .arrow(0), 1, .modifier), .modifier(77, "END")],
        [.modifier(224, "CTRL", 1.25), .modifier(226, "OPT", 1.25), .modifier(227, "CMD", 1.25), Cap(44, .blank, 6.25, .yellow),
         .modifier(231, "CMD"), .modifier(0, "FN"), .modifier(228, "CTRL"),
         Cap(80, .arrow(3), 1, .modifier), Cap(81, .arrow(2), 1, .modifier), Cap(79, .arrow(1), 1, .modifier)]
    ]

    private static func letters(_ row: String) -> [Cap] {
        row.map { Cap(Int($0.asciiValue!) - 65 + 4, .text(String($0))) }
    }

    private static func drawKey(_ rect: NSRect, cap: Cap, finish: Finish, highlight: NSColor?) {
        let base: NSColor
        switch cap.color {
        case .base: base = NSColor(rgb: finish == .black ? 0x343338 : 0xF8F7F6)
        case .modifier: base = finish.modifier
        case .mint: base = NSColor(rgb: 0x61CDB2)
        case .coral: base = NSColor(rgb: 0xF56A4E)
        case .yellow: base = NSColor(rgb: 0xF8C652)
        }
        let color = highlight ?? base
        let ink = color.contrastingInk
        let wall = NSBezierPath(roundedRect: rect, xRadius: 6.8, yRadius: 6.8)
        NSGradient(colors: [color.shade(-0.18), color.shade(-0.32), color.shade(-0.54)])!.draw(in: wall, angle: 87)
        NSGraphicsContext.saveGraphicsState()
        wall.addClip()
        let edge = NSGradient(starting: NSColor.black.withAlphaComponent(0.32), ending: .clear)!
        edge.draw(from: NSPoint(x: rect.minX, y: rect.midY), to: NSPoint(x: rect.minX + 6, y: rect.midY), options: [])
        edge.draw(from: NSPoint(x: rect.maxX, y: rect.midY), to: NSPoint(x: rect.maxX - 6, y: rect.midY), options: [])
        NSGraphicsContext.restoreGraphicsState()
        let top = rect.insetBy(dx: 3.35, dy: 3.8).offsetBy(dx: 0, dy: -0.8)
        let face = NSBezierPath(roundedRect: top, xRadius: 10, yRadius: 10)
        let surface = cap.color == .yellow
            ? [color.shade(0.20), color, color.shade(-0.12)]
            : [color.shade(0.075), color.shade(-0.068), color, color.shade(0.16)]
        NSGradient(colors: surface)!.draw(in: face, angle: 87)
        color.shade(0.18).setStroke()
        face.lineWidth = 0.60
        face.stroke()

        let cx = top.midX, cy = top.midY
        switch cap.legend {
        case .blank: return
        case .text(let label):
            let size: CGFloat = label.count == 1 ? 14.6 : 8.8
            lettering(label, size: size, ink: ink, x: cx, y: cy)
            if label == "F" || label == "J" { ridge(at: top, color: color) }
        case .pair(let upper, let lower):
            let x = top.minX + 11
            lettering(upper, size: 10.6, ink: ink, x: x, y: cy - 7.6)
            lettering(lower, size: 11.4, ink: ink, x: x, y: cy + 7.6)
        case .function(let number):
            let label = "F\(number)"
            let x = top.minX + 7.2
            lettering(label, size: 9.3, ink: ink, x: x, y: cy + 8.2, centered: false)
            icon(number, x: x + 5.5, y: cy - 7.4, ink: ink)
        case .screenshot:
            icon(13, x: cx, y: cy, ink: ink)
        case .arrow(let turns):
            let chevron = NSBezierPath()
            chevron.move(to: NSPoint(x: -4, y: 2))
            chevron.line(to: NSPoint(x: 0, y: -2))
            chevron.line(to: NSPoint(x: 4, y: 2))
            var transform = AffineTransform(translationByX: cx, byY: cy)
            transform.rotate(byDegrees: CGFloat(turns * 90))
            chevron.transform(using: transform)
            chevron.lineWidth = 1.85
            chevron.lineCapStyle = .round
            chevron.lineJoinStyle = .round
            ink.setStroke()
            chevron.stroke()
            if turns == 0 { ridge(at: top, color: color) }
        }
    }

    private static func lettering(_ label: String, size: CGFloat, ink: NSColor, x: CGFloat, y: CGFloat, centered: Bool = true) {
        let font = NSFont.systemFont(ofSize: size, weight: size < 10 ? .medium : .regular)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: ink, .kern: 0.55
        ]
        let string = label as NSString
        let left = centered ? x - string.size(withAttributes: attributes).width / 2 : x
        string.draw(at: NSPoint(x: left, y: y - font.ascender + font.capHeight / 2), withAttributes: attributes)
    }

    private static func ridge(at face: NSRect, color: NSColor) {
        let bump = NSRect(x: face.midX - 5.5, y: face.maxY - 7.2, width: 11, height: 1.85)
        color.shade(-0.58).setFill()
        NSBezierPath(roundedRect: bump, xRadius: 0.9, yRadius: 0.9).fill()
        color.shade(0.33).setFill()
        NSBezierPath(roundedRect: bump.offsetBy(dx: 0, dy: -1.1), xRadius: 0.9, yRadius: 0.9).fill()
    }

    private static func icon(_ number: Int, x: CGFloat, y: CGFloat, ink: NSColor) {
        let path = NSBezierPath()
        path.lineJoinStyle = .round
        path.lineCapStyle = .round
        path.lineWidth = 1.16
        func stroke(_ points: (CGFloat, CGFloat)...) {
            for (index, p) in points.enumerated() {
                let point = NSPoint(x: p.0, y: p.1)
                if index == 0 { path.move(to: point) } else { path.line(to: point) }
            }
        }
        func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
            path.appendOval(in: NSRect(x: x-r, y: y-r, width: 2*r, height: 2*r))
        }
        switch number {
        case 1, 2:
            circle(0, 0, number == 1 ? 2.2 : 2.7)
            let radius: CGFloat = number == 1 ? 4.5 : 5.5
            for i in 0..<8 {
                let angle = CGFloat(i) * .pi / 4
                let inner = radius - (number == 1 ? 0.35 : 1.15)
                stroke((cos(angle)*inner, sin(angle)*inner), (cos(angle)*radius, sin(angle)*radius))
            }
        case 3:
            for rect in [NSRect(x: -5, y: -4, width: 6, height: 3), NSRect(x: -4, y: 1.5, width: 4, height: 3),
                         NSRect(x: 3, y: -3, width: 2.6, height: 6.5)] {
                path.appendRoundedRect(rect, xRadius: 1.1, yRadius: 1.1)
            }
        case 4:
            circle(-1, -1, 3.8)
            stroke((1.8, 1.8), (5, 5))
        case 5:
            path.appendRoundedRect(NSRect(x: -2.2, y: -5.5, width: 4.4, height: 7), xRadius: 2.2, yRadius: 2.2)
            path.move(to: NSPoint(x: -4.2, y: -0.5))
            path.curve(to: NSPoint(x: 4.2, y: -0.5), controlPoint1: NSPoint(x: -4.2, y: 5.1), controlPoint2: NSPoint(x: 4.2, y: 5.1))
            stroke((0, 3.7), (0, 5.4))
        case 6:
            stroke((-4.6, 3.1), (-3.3, 0.5), (-3.3, -1.8))
            path.curve(to: NSPoint(x: 3.3, y: -1.8), controlPoint1: NSPoint(x: -3.3, y: -6.2), controlPoint2: NSPoint(x: 3.3, y: -6.2))
            path.line(to: NSPoint(x: 3.3, y: 0.5))
            path.line(to: NSPoint(x: 4.6, y: 3.1))
            path.close()
            stroke((-0.9, 5.1), (0.9, 5.1))
        case 7, 9:
            let d: CGFloat = number == 7 ? -1 : 1
            for start: CGFloat in [-5.2, 1.2] {
                stroke((start*d, -3.6), ((start+4.6)*d, 0), (start*d, 3.6))
                path.close()
            }
        case 8:
            stroke((-5, -3.8), (0, 0), (-5, 3.8))
            path.close()
            stroke((2, -3.8), (2, 3.8))
            stroke((4.8, -3.8), (4.8, 3.8))
        case 10...12:
            stroke((-5.5, -1.8), (-3.6, -1.8), (0, -4.5), (0, 4.5), (-3.6, 1.8), (-5.5, 1.8))
            path.close()
            if number == 10 { stroke((-4.5, 5), (4.5, -5)) }
            if number > 10 {
                for radius: CGFloat in number == 11 ? [3] : [3, 5.45] {
                    let wave = NSBezierPath()
                    wave.appendArc(withCenter: .zero, radius: radius, startAngle: -36, endAngle: 36)
                    path.append(wave)
                }
            }
        default:
            stroke((-6, 0), (-6, -6), (0, -6))
            stroke((6, 0), (6, 6), (0, 6))
            circle(-6, 6, 2.5)
            stroke((3, -6), (9, -6))
            stroke((6, -9), (6, -3))
        }
        path.transform(using: AffineTransform(translationByX: x, byY: y))
        ink.setStroke()
        path.stroke()
    }
}
