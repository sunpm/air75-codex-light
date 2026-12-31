import AppKit
import Sparkle
import IOKit.hidsystem

final class SettingsController: NSTabViewController {
    static let contentWidth: CGFloat = 532
    private static let panesID = NSToolbarItem.Identifier("SettingsPanes")
    private let navigation = NSSegmentedControl()
    private static let inset: CGFloat = 24
    static let paneWidth = contentWidth + 2 * inset
    var monitoringChanged: () -> Void = {}
    private var device: DevicePane!
    private let statistics: StatisticsPane

    private let automaticChecks = NSSwitch()

    init(history: KeyHistory, updater: SPUUpdater) {
        statistics = StatisticsPane(history: history)
        super.init(nibName: nil, bundle: nil)
        automaticChecks.bind(.value, to: updater, withKeyPath: #keyPath(SPUUpdater.automaticallyChecksForUpdates))
    }

    required init?(coder: NSCoder) { nil }

    private let caption = NSTextField(labelWithString: "")
    private let lamp = KeyboardView(width: 1137)
    private let hardwareStatus = NSTextField(labelWithString: "")
    private let permission = NSButton(title: "开启输入监控…", target: nil, action: nil)
    private let accessLink = NSButton(title: "打开系统设置…", target: nil, action: nil)
    private let inputPanel = InputMonitoringPanel()
    private var buttons = [NSButton]()

    override func viewDidLoad() {
        super.viewDidLoad()
        tabStyle = .toolbar
        transitionOptions = []
        let reveal = NSButton(title: "", target: self, action: #selector(revealApp))
        device = DevicePane(privacy: accessLink, reveal: reveal, automaticChecks: automaticChecks)
        statistics.backgroundChanged = { [weak self] in self?.monitoringChanged() }
        device.finishChanged = { [weak self] finish in
            self?.lamp.finish = finish
            self?.statistics.keyboard.finish = finish
        }
        device.finishChanged(device.finish)
        lamp.setAccessibilityElement(false)
        addPane(device, title: "设备", symbol: "keyboard")
        let effects = NSStackView()
        effects.orientation = .vertical
        effects.alignment = .leading
        effects.spacing = 16
        for button in [permission, accessLink] {
            button.target = self
            button.action = #selector(openPrivacy)
        }

        let preview = NSStackView(views: [indicatorDetail(), caption])
        preview.orientation = .vertical
        preview.alignment = .centerX
        preview.spacing = 7
        preview.widthAnchor.constraint(equalToConstant: Self.contentWidth).isActive = true
        caption.font = .systemFont(ofSize: 12, weight: .medium)
        caption.textColor = .secondaryLabelColor
        effects.addArrangedSubview(preview)
        var effectRows = [NSStackView]()
        for (index, phase) in Phase.allCases.enumerated() {
            let selector = NSPopUpButton()
            selector.addItems(withTitles: phase.effects.map(\.rawValue))
            selector.target = self
            selector.action = #selector(selectEffect)
            selector.tag = index
            selector.setAccessibilityLabel(phase.title)
            selector.selectItem(withTitle: phase.effect.rawValue)
            selector.widthAnchor.constraint(equalToConstant: 142).isActive = true
            let button = NSButton(image: NSImage(systemSymbolName: "play.fill", accessibilityDescription: "预览" + phase.title)!,
                                  target: self, action: #selector(playEffect))
            button.tag = index
            button.bezelStyle = .circular
            button.controlSize = .large
            button.symbolConfiguration = .init(pointSize: 11, weight: .medium)
            button.toolTip = "预览" + phase.title
            button.isEnabled = phase.effect != .none
            buttons.append(button)
            effectRows.append(row(phase.title, selector, button))
        }
        effects.addGroup(effectRows)
        hardwareStatus.textColor = .secondaryLabelColor
        hardwareStatus.isHidden = true
        effects.addGroup([row("实机灯效", hardwareStatus, permission)])
        addPane(effects, title: "灯效", symbol: "lightbulb")
        addPane(statistics, title: "按键统计", symbol: "chart.bar")
        statistics.modeChanged = { [weak self] in
            guard let self, let pane = self.tabView.selectedTabViewItem else { return }
            pane.viewController?.preferredContentSize = self.statistics.fittingSize
            self.showPane(pane)
        }

        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.widthAnchor.constraint(equalToConstant: 96).isActive = true
        icon.heightAnchor.constraint(equalTo: icon.widthAnchor).isActive = true
        let name = NSTextField(labelWithString: "Air75 Signal")
        name.font = .systemFont(ofSize: 20, weight: .semibold)
        let number = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as! String
        let version = NSTextField(labelWithString: "版本 \(number)")
        version.textColor = .secondaryLabelColor
        let link = NSTextField(labelWithAttributedString: NSAttributedString(string: "GitHub", attributes: [
            .link: URL(string: "https://github.com/sunpm/air75-signal")!,
            .font: NSFont.systemFont(ofSize: NSFont.systemFontSize)
        ]))
        link.isSelectable = true
        link.allowsEditingTextAttributes = true
        let about = NSStackView(views: [icon, name, version, link])
        about.orientation = .vertical
        about.alignment = .centerX
        about.spacing = 6
        about.setCustomSpacing(16, after: version)
        addPane(about, title: "关于", symbol: "info.circle")
        navigation.segmentCount = tabViewItems.count
        navigation.trackingMode = .selectOne
        #if compiler(>=6.4)
        if #available(macOS 27, *) { navigation.role = .tabs }
        #endif
        for (index, pane) in tabViewItems.enumerated() {
            navigation.setLabel(pane.label, forSegment: index)
            navigation.setImage(pane.image, forSegment: index)
        }
        navigation.target = self
        navigation.action = #selector(selectPane)
    }

    func restorePane() {
        let defaults = UserDefaults.standard
        let index = defaults.object(forKey: "settingsPane") as? Int ?? (defaults.bool(forKey: "showEffectsPane") ? 1 : 0)
        if index == 0 {
            showPane(tabViewItems[0])
        } else {
            selectedTabViewItemIndex = index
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

    private func indicatorDetail() -> NSView {
        let detail = NSView(frame: NSRect(x: 0, y: 0, width: Self.contentWidth, height: 176))
        detail.widthAnchor.constraint(equalToConstant: Self.contentWidth).isActive = true
        detail.heightAnchor.constraint(equalToConstant: detail.bounds.height).isActive = true
        detail.wantsLayer = true
        detail.layer?.masksToBounds = true
        lamp.translatesAutoresizingMaskIntoConstraints = false
        detail.addSubview(lamp)
        lamp.leadingAnchor.constraint(equalTo: detail.leadingAnchor, constant: 28).isActive = true
        lamp.topAnchor.constraint(equalTo: detail.topAnchor).isActive = true

        let horizontal = CAGradientLayer()
        horizontal.frame = detail.bounds
        horizontal.colors = [NSColor.black.cgColor, NSColor.clear.cgColor]
        horizontal.startPoint = CGPoint(x: 0.56, y: 0.5)
        horizontal.endPoint = CGPoint(x: 0.96, y: 0.5)
        let vertical = CAGradientLayer()
        vertical.frame = detail.bounds
        vertical.colors = horizontal.colors
        vertical.startPoint = CGPoint(x: 0.5, y: 0.32)
        vertical.endPoint = CGPoint(x: 0.5, y: 0)
        horizontal.mask = vertical
        detail.layer?.mask = horizontal
        return detail
    }

    private func row(_ title: String, _ controls: NSView...) -> NSStackView {
        NSStackView(views: [NSTextField(labelWithString: title), NSView()] + controls)
    }

    @objc private func selectPane() {
        selectedTabViewItemIndex = navigation.selectedSegment
    }

    override func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        _ = super.toolbarDefaultItemIdentifiers(toolbar)
        toolbar.displayMode = .iconOnly
        toolbar.centeredItemIdentifiers = [Self.panesID]
        return [Self.panesID]
    }

    override func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        super.toolbarAllowedItemIdentifiers(toolbar) + [Self.panesID]
    }

    override func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                          willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard id == Self.panesID else {
            return super.toolbar(toolbar, itemForItemIdentifier: id, willBeInsertedIntoToolbar: flag)
        }
        let item = NSToolbarItem(itemIdentifier: id)
        item.view = navigation
        return item
    }

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        guard let tabViewItem, view.window != nil else { return }
        showPane(tabViewItem)
        if view.window?.isVisible == true {
            UserDefaults.standard.set(tabView.indexOfTabViewItem(tabViewItem), forKey: "settingsPane")
        }
        monitoringChanged()
        refreshKeys()
    }

    private func showPane(_ pane: NSTabViewItem) {
        guard let window = view.window, let size = pane.viewController?.preferredContentSize else { return }
        window.title = pane.label
        navigation.selectedSegment = tabView.indexOfTabViewItem(pane)
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        window.setFrame(frame, display: true)
    }

    func refreshLogin() { device.refreshLogin() }

    var showingKeys: Bool {
        selectedTabViewItemIndex == 2 && view.window?.occlusionState.contains(.visible) == true
    }

    func refreshKeys() {
        if showingKeys { statistics.refreshHistory() }
    }

    func refresh(product: String?, allowed: Bool, hasSessions: Bool) {
        refreshKeys()
        device.update(product: product, allowed: allowed)
        if allowed && inputPanel.isVisible { inputPanel.close() }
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
        buttons[sender.tag].isEnabled = phase.effect != .none
        player.play(phase.effect, for: phase)
    }

    @objc private func playEffect(_ sender: NSButton) {
        let phase = Phase.allCases[sender.tag]
        player.play(phase.effect, for: phase)
    }

    @objc private func openPrivacy() {
        let access = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)
        if access == kIOHIDAccessTypeUnknown {
            IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        }
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!
        NSWorkspace.shared.open(url, configuration: .init()) { [weak self] settings, _ in
            guard access != kIOHIDAccessTypeGranted, let settings else { return }
            DispatchQueue.main.async { self?.inputPanel.follow(settings) }
        }
    }

    @objc private func revealApp() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }
}

extension NSStackView {
    func switchRow(_ title: String, _ control: NSSwitch) -> NSStackView {
        let label = NSTextField(labelWithString: title)
        control.controlSize = .mini
        control.setAccessibilityLabel(title)
        control.setAccessibilityTitleUIElement(label)
        let row = NSStackView(views: [label, NSView(), control])
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: 38).isActive = true
        return row
    }

    func addGroup(_ rows: [NSStackView]) {
        let group = NSBox()
        group.titlePosition = .noTitle
        group.contentViewMargins = NSSize(width: 12, height: 0)
        let list = NSStackView()
        list.orientation = .vertical
        list.alignment = .leading
        list.spacing = 0
        for row in rows {
            if !list.arrangedSubviews.isEmpty {
                let line = NSBox()
                line.boxType = .separator
                list.addArrangedSubview(line)
                line.widthAnchor.constraint(equalTo: list.widthAnchor).isActive = true
            }
            row.spacing = 8
            row.edgeInsets = NSEdgeInsets(top: 9, left: 0, bottom: 9, right: 0)
            list.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: list.widthAnchor).isActive = true
        }
        group.contentView = list
        group.widthAnchor.constraint(equalToConstant: SettingsController.contentWidth).isActive = true
        addArrangedSubview(group)
    }

    func addRow(_ views: [NSView]) {
        let row = NSStackView(views: views)
        row.spacing = 8
        row.widthAnchor.constraint(equalToConstant: SettingsController.contentWidth).isActive = true
        addArrangedSubview(row)
    }
}
