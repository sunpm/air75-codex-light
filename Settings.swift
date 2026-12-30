import AppKit
import IOKit.hidsystem

final class SettingsController: NSTabViewController {
    let history: KeyHistory
    var monitoringChanged: () -> Void = {}
    private var device: DevicePane!

    init(history: KeyHistory) {
        self.history = history
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { nil }

    private let caption = NSTextField(labelWithString: "")
    private let lamp = KeyboardView(width: 218)
    private let permission = NSButton(title: "开启输入监控…", target: nil, action: nil)
    private let accessLink = NSButton(title: "打开系统设置…", target: nil, action: nil)
    private var buttons = [NSButton]()

    override func viewDidLoad() {
        super.viewDidLoad()
        tabStyle = .toolbar
        transitionOptions = []
        let reveal = NSButton(title: "", target: self, action: #selector(revealApp))
        reveal.bezelStyle = .rounded
        device = DevicePane(history: history, privacy: accessLink, reveal: reveal)
        device.backgroundChanged = { [weak self] in self?.monitoringChanged() }
        device.finishChanged = { [weak self] in self?.lamp.finish = $0 }
        lamp.finish = device.finish
        addPane(device, title: "设备", symbol: "keyboard")
        device.sizeChanged = { [weak self] in
            guard let self else { return }
            let size = self.device.fittingSize
            guard size != self.tabViewItems[0].viewController?.preferredContentSize else { return }
            self.tabViewItems[0].viewController?.preferredContentSize = size
            self.resizeWindow(to: size)
        }
        let effects = pane()
        let about = pane()
        for button in [permission, accessLink] {
            button.bezelStyle = .rounded
            button.target = self
            button.action = #selector(openPrivacy)
        }

        let preview = NSStackView(views: [lamp, caption])
        preview.orientation = .vertical
        preview.alignment = .centerX
        preview.spacing = 7
        preview.widthAnchor.constraint(equalToConstant: 410).isActive = true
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
            selector.widthAnchor.constraint(equalToConstant: 154).isActive = true
            let button = NSButton(image: NSImage(systemSymbolName: "play.circle.fill", accessibilityDescription: "预览" + phase.title)!,
                                  target: self, action: #selector(playEffect))
            button.tag = index
            button.isBordered = false
            button.symbolConfiguration = .init(pointSize: 15, weight: .regular)
            button.isEnabled = phase.effect != .none
            buttons.append(button)
            effects.addArrangedSubview(row(phase.title, selector, button))
        }
        separate(effects)
        effects.addArrangedSubview(row("实机灯效", permission))

        about.alignment = .centerX
        let logo = NSImageView(image: NSApp.applicationIconImage)
        logo.imageScaling = .scaleProportionallyUpOrDown
        logo.widthAnchor.constraint(equalToConstant: 80).isActive = true
        logo.heightAnchor.constraint(equalToConstant: 80).isActive = true
        about.addArrangedSubview(logo)
        let name = NSTextField(labelWithString: "Air75 Codex Light")
        name.font = .boldSystemFont(ofSize: 17)
        about.addArrangedSubview(name)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        about.addArrangedSubview(NSTextField(labelWithString: version))
        let repo = NSButton(title: "GitHub", target: self, action: #selector(openRepository))
        repo.bezelStyle = .rounded
        about.addArrangedSubview(repo)
        addPane(effects, title: "灯效", symbol: "lightbulb")
        addPane(about, title: "关于", symbol: "person.crop.circle")
        selectedTabViewItemIndex = 0
    }

    private func pane() -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.edgeInsets = NSEdgeInsets(top: 22, left: 20, bottom: 24, right: 20)
        stack.widthAnchor.constraint(equalToConstant: 450).isActive = true
        return stack
    }

    private func addPane(_ stack: NSStackView, title: String, symbol: String) {
        let controller = NSViewController()
        controller.title = title
        // A toolbar tab resizes its root view during selection. Keep the form's fixed width on a child.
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
        tab.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        addTabViewItem(tab)
    }

    private func row(_ title: String, _ controls: NSView...) -> NSStackView {
        let label = NSTextField(labelWithString: title)
        label.alignment = .right
        label.textColor = .secondaryLabelColor
        label.font = .systemFont(ofSize: 12)
        label.widthAnchor.constraint(equalToConstant: 135).isActive = true
        let stack = NSStackView(views: [label] + controls)
        stack.spacing = 11
        return stack
    }

    private func separate(_ stack: NSStackView) {
        let divider = NSBox()
        divider.boxType = .separator
        stack.addArrangedSubview(divider)
        divider.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40).isActive = true
    }

    override func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        let tabs = super.toolbarDefaultItemIdentifiers(toolbar)
        return tabs.flatMap { [.flexibleSpace, $0] } + [.flexibleSpace]
    }

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        guard let size = tabViewItem?.viewController?.preferredContentSize else { return }
        resizeWindow(to: size)
        monitoringChanged()
        refreshKeys()
    }

    private func resizeWindow(to size: NSSize) {
        guard let window = view.window else { return }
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
        permission.title = !allowed ? "开启输入监控…" : product == nil ? "键盘未连接" :
            player.writeFailed ? "无法写入，请重新打开应用" : light.caps ? "大写锁定中" : "已连接"
        permission.isEnabled = !allowed
        permission.isBordered = !allowed
        showLight()
        if !hasSessions && player.preview == nil { caption.stringValue = "无法读取会话" }
    }

    func lightChanged() {
        device.updateLight()
        showLight()
    }

    func showLight() {
        lamp.lit = player.lit
        caption.stringValue = player.preview?.title ?? player.phase?.title ?? "空闲"
        for (phase, button) in zip(Phase.allCases, buttons) {
            button.contentTintColor = player.preview == phase ? .controlAccentColor : .secondaryLabelColor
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
        if IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeUnknown {
            IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        }
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
    }

    @objc private func revealApp() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    @objc private func openRepository() {
        NSWorkspace.shared.open(URL(string: "https://github.com/sunpm/air75-codex-light")!)
    }
}
