import AppKit
import Sparkle
import IOKit.hidsystem

final class SettingsController: NSTabViewController {
    static let contentWidth: CGFloat = 492
    private static let inset: CGFloat = 24
    static let paneWidth = contentWidth + 2 * inset
    private let history: KeyHistory
    var monitoringChanged: () -> Void = {}
    private var device: DevicePane!

    private let automaticChecks = NSSwitch()

    init(history: KeyHistory, updater: SPUUpdater) {
        self.history = history
        super.init(nibName: nil, bundle: nil)
        automaticChecks.bind(.value, to: updater, withKeyPath: #keyPath(SPUUpdater.automaticallyChecksForUpdates))
    }

    required init?(coder: NSCoder) { nil }

    private let caption = NSTextField(labelWithString: "")
    private let lamp = KeyboardView(width: 276)
    private let hardwareStatus = NSTextField(labelWithString: "")
    private let permission = NSButton(title: "开启输入监控…", target: nil, action: nil)
    private let accessLink = NSButton(title: "打开系统设置…", target: nil, action: nil)
    private var buttons = [NSButton]()

    override func viewDidLoad() {
        super.viewDidLoad()
        tabStyle = .toolbar
        transitionOptions = []
        let reveal = NSButton(title: "", target: self, action: #selector(revealApp))
        device = DevicePane(history: history, privacy: accessLink, reveal: reveal, automaticChecks: automaticChecks)
        device.backgroundChanged = { [weak self] in self?.monitoringChanged() }
        device.finishChanged = { [weak self] in self?.lamp.finish = $0 }
        lamp.finish = device.finish
        lamp.setAccessibilityElement(false)
        addPane(device, title: "设备", symbol: "keyboard")
        let effects = NSStackView()
        effects.orientation = .vertical
        effects.alignment = .leading
        effects.spacing = 14
        for button in [permission, accessLink] {
            button.target = self
            button.action = #selector(openPrivacy)
        }

        let preview = NSStackView(views: [lamp, caption])
        preview.orientation = .vertical
        preview.alignment = .centerX
        preview.spacing = 7
        preview.widthAnchor.constraint(equalToConstant: Self.contentWidth).isActive = true
        caption.font = .systemFont(ofSize: 12, weight: .medium)
        caption.textColor = .secondaryLabelColor
        effects.addArrangedSubview(preview)
        separate(effects)
        for (index, phase) in Phase.allCases.enumerated() {
            let selector = NSPopUpButton()
            selector.addItems(withTitles: phase.effects.map(\.rawValue))
            selector.target = self
            selector.action = #selector(selectEffect)
            selector.tag = index
            selector.setAccessibilityLabel(phase.title)
            selector.selectItem(withTitle: phase.effect.rawValue)
            selector.widthAnchor.constraint(equalToConstant: 180).isActive = true
            let button = NSButton(image: NSImage(systemSymbolName: "play.fill", accessibilityDescription: "预览" + phase.title)!,
                                  target: self, action: #selector(playEffect))
            button.tag = index
            let effectRow = row(phase.title, selector, button)
            button.bezelStyle = .circular
            button.controlSize = .large
            button.symbolConfiguration = .init(pointSize: 11, weight: .medium)
            button.toolTip = "预览" + phase.title
            button.isHidden = phase.effect == .none
            buttons.append(button)
            effectRow.detachesHiddenViews = false
            effects.addArrangedSubview(effectRow)
        }
        separate(effects)
        hardwareStatus.textColor = .secondaryLabelColor
        hardwareStatus.isHidden = true
        effects.addArrangedSubview(row("实机灯效", hardwareStatus, permission))
        addPane(effects, title: "灯效", symbol: "lightbulb")
    }

    func restorePane() {
        if UserDefaults.standard.bool(forKey: "showEffectsPane") {
            selectedTabViewItemIndex = 1
        } else {
            showPane(tabViewItems[0])
        }
    }

    private func addPane(_ stack: NSStackView, title: String, symbol: String) {
        let controller = NSViewController()
        controller.title = title
        // A toolbar tab resizes its root view during selection. Keep the form's fixed width on a child.
        stack.edgeInsets = NSEdgeInsets(top: 14, left: Self.inset, bottom: Self.inset, right: Self.inset)
        stack.widthAnchor.constraint(equalToConstant: Self.paneWidth).isActive = true
        let size = stack.fittingSize
        controller.preferredContentSize = size
        controller.view = NSView(frame: NSRect(origin: .zero, size: size))
        stack.translatesAutoresizingMaskIntoConstraints = false
        controller.view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: controller.view.topAnchor),
            stack.centerXAnchor.constraint(equalTo: controller.view.centerXAnchor)
        ])
        let tab = NSTabViewItem(viewController: controller)
        tab.label = title
        tab.toolTip = title
        tab.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        addTabViewItem(tab)
    }

    private func row(_ title: String, _ controls: NSView...) -> NSStackView {
        let label = NSTextField(labelWithString: title)
        let stack = NSStackView(views: [label, NSView()] + controls)
        stack.widthAnchor.constraint(equalToConstant: Self.contentWidth).isActive = true
        stack.spacing = 10
        return stack
    }

    private func separate(_ stack: NSStackView) {
        let divider = NSBox()
        divider.boxType = .separator
        stack.addArrangedSubview(divider)
        divider.widthAnchor.constraint(equalToConstant: Self.contentWidth).isActive = true
    }

    override func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        let tabs = super.toolbarDefaultItemIdentifiers(toolbar)
        return [.flexibleSpace] + tabs + [.flexibleSpace]
    }

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        guard let tabViewItem, view.window != nil else { return }
        showPane(tabViewItem)
        if view.window?.isVisible == true {
            UserDefaults.standard.set(tabViewItem == tabViewItems[1], forKey: "showEffectsPane")
        }
        monitoringChanged()
        refreshKeys()
    }

    private func showPane(_ pane: NSTabViewItem) {
        guard let window = view.window, let size = pane.viewController?.preferredContentSize else { return }
        window.title = pane.label
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        window.setFrame(frame, display: true)
    }

    func refreshLogin() { device.refreshLogin() }

    var showingKeys: Bool { selectedTabViewItemIndex == 0 && device.showingKeys }

    func refreshKeys() {
        if showingKeys { device.refreshHistory() }
    }

    func refresh(product: String?, allowed: Bool, hasSessions: Bool) {
        refreshKeys()
        device.update(product: product, allowed: allowed)
        permission.isHidden = allowed
        hardwareStatus.isHidden = !allowed
        hardwareStatus.stringValue = product == nil ? "键盘未连接" :
            player.writeFailed ? "无法写入，请重新打开应用" : light.caps ? "大写锁定中" : "已连接"
        showLight()
        if !hasSessions && player.preview == nil { caption.stringValue = "无法读取会话" }
    }

    func lightChanged() {
        device.updateLight()
        showLight()
    }

    func showLight() {
        lamp.lit = player.lit
        if let phase = player.preview ?? player.phase {
            caption.stringValue = phase.title + " · " + phase.effect.rawValue
        } else {
            caption.stringValue = "空闲"
        }
        for (phase, button) in zip(Phase.allCases, buttons) {
            button.contentTintColor = player.preview == phase ? .controlAccentColor : nil
        }
    }

    @objc private func selectEffect(_ sender: NSPopUpButton) {
        let phase = Phase.allCases[sender.tag]
        phase.effect = phase.effects[sender.indexOfSelectedItem]
        buttons[sender.tag].isHidden = phase.effect == .none
        player.play(phase.effect, for: phase)
    }

    @objc private func playEffect(_ sender: NSButton) {
        let phase = Phase.allCases[sender.tag]
        player.play(phase.effect, for: phase)
    }

    @objc private func openPrivacy() {
        if IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeUnknown {
            IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        }
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
    }

    @objc private func revealApp() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }
}
