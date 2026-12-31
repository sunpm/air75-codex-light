import AppKit
import ServiceManagement

private struct AccessoryPower: Decodable {
    let name: String
    let level: Int

    enum CodingKeys: String, CodingKey {
        case name = "Name", level = "Current Capacity"
    }

    static func battery(for product: String) -> Int? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["-g", "accps", "-xml"]
        let output = Pipe()
        process.standardOutput = output
        guard (try? process.run()) != nil else { return nil }
        let result = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        // pmset returns a sequence of separate XML property lists.
        let decoder = PropertyListDecoder()
        for part in String(decoding: result, as: UTF8.self).components(separatedBy: "<?xml").dropFirst() {
            let document = Data(("<?xml" + part).utf8)
            if let source = try? decoder.decode(Self.self, from: document),
               source.name == product, (0...100).contains(source.level) {
                return source.level
            }
        }
        return nil
    }
}

final class DevicePane: NSStackView {
    private let keyboard = KeyboardView(width: SettingsController.contentWidth)
    var finish: Finish { keyboard.finish }
    private let login = NSSwitch()
    private let approval = NSButton(title: "打开登录项设置…", target: nil, action: nil)
    private let connection = NSTextField(labelWithString: "")
    private let charge = NSTextField(labelWithString: "")
    private let battery = NSImageView()
    private let indicator = NSTextField(labelWithString: "")
    private let authorization = NSTextField(labelWithString: "")
    private let purpose = NSTextField(labelWithString: "用于统计按键次数和控制指示灯。")
    private let swatches = NSSegmentedControl()
    private var product: String?
    private var nextRefresh = Date.distantPast
    private var canRead = false
    var finishChanged: (Finish) -> Void = { _ in }

    init(privacy: NSButton, reveal: NSButton, automaticChecks: NSSwitch) {
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .centerX
        spacing = 14

        let name = NSTextField(labelWithString: "NuPhy Air75 V2")
        name.font = .systemFont(ofSize: 18, weight: .semibold)
        connection.font = .systemFont(ofSize: 12)
        connection.textColor = .secondaryLabelColor
        let identity = NSStackView(views: [name, connection])
        identity.orientation = .vertical
        identity.alignment = .leading
        identity.spacing = 3
        charge.font = .monospacedDigitSystemFont(ofSize: 15, weight: .medium)
        battery.symbolConfiguration = .init(pointSize: 21, weight: .medium)
        addRow([identity, NSView(), charge, battery])

        keyboard.setAccessibilityElement(false)
        addArrangedSubview(keyboard)
        let saved = UserDefaults.standard.string(forKey: "keyboardFinish")
        keyboard.finish = Finish(rawValue: saved ?? "") ?? .gray
        swatches.segmentCount = Finish.allCases.count
        swatches.trackingMode = .selectOne
        swatches.segmentDistribution = .fillEqually
        swatches.setAccessibilityLabel("键盘配色")
        for (index, finish) in Finish.allCases.enumerated() {
            swatches.setLabel(finish.rawValue, forSegment: index)
            let chip = NSImage(size: NSSize(width: 17, height: 14), flipped: false) { _ in
                let circle = NSBezierPath(ovalIn: NSRect(x: 1.5, y: 1.5, width: 11, height: 11))
                finish.shell.setFill()
                circle.fill()
                NSColor.gray.withAlphaComponent(0.6).setStroke()
                circle.lineWidth = 0.75
                circle.stroke()
                return true
            }
            swatches.setImage(chip, forSegment: index)
            if finish == keyboard.finish { swatches.selectedSegment = index }
        }
        swatches.target = self
        swatches.action = #selector(changeFinish)
        swatches.widthAnchor.constraint(equalToConstant: SettingsController.contentWidth).isActive = true
        addArrangedSubview(swatches)

        login.target = self
        login.action = #selector(toggleLogin)
        approval.controlSize = .small
        approval.target = self
        approval.action = #selector(openLoginSettings)
        refreshLogin()
        let loginRow = switchRow("登录时启动", login)
        loginRow.addArrangedSubview(approval)

        indicator.textColor = .secondaryLabelColor
        authorization.textColor = .secondaryLabelColor
        reveal.image = NSImage(systemSymbolName: "folder", accessibilityDescription: "在访达中显示应用")
        reveal.toolTip = "在访达中显示应用"
        reveal.imagePosition = .imageOnly
        purpose.font = .preferredFont(forTextStyle: .subheadline)
        purpose.textColor = .secondaryLabelColor
        let input = NSStackView(views: [NSTextField(labelWithString: "输入监控"), purpose])
        input.orientation = .vertical
        input.alignment = .leading
        input.spacing = 3
        addGroup([
            NSStackView(views: [NSTextField(labelWithString: "左侧指示灯"), NSView(), indicator]),
            NSStackView(views: [input, NSView(), authorization, privacy, reveal])
        ])
        addGroup([loginRow, switchRow("自动检查更新", automaticChecks)])
    }

    required init?(coder: NSCoder) { nil }

    func refreshLogin() {
        let status = SMAppService.mainApp.status
        login.isHidden = status == .requiresApproval
        approval.isHidden = !login.isHidden
        login.state = status == .enabled ? .on : .off
    }

    @objc private func openLoginSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    @objc private func toggleLogin() {
        do {
            if login.state == .on { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            NSApp.presentError(error)
        }
        refreshLogin()
    }

    @objc private func changeFinish() {
        keyboard.finish = Finish.allCases[swatches.selectedSegment]
        UserDefaults.standard.set(finish.rawValue, forKey: "keyboardFinish")
        finishChanged(finish)
    }

    func update(product name: String?, allowed: Bool) {
        purpose.isHidden = allowed
        authorization.stringValue = allowed ? "已开启" : "未开启"
        canRead = name != nil && allowed
        if name != product {
            product = name
            nextRefresh = .distantPast
            charge.stringValue = ""
            battery.image = nil
        }
        guard let name else {
            connection.stringValue = "未连接"
            indicator.stringValue = "—"
            keyboard.lit = false
            return
        }
        connection.stringValue = "蓝牙 \(name.suffix(1)) · 已连接"
        guard nextRefresh == .distantPast || (window?.isVisible == true && !isHiddenOrHasHiddenAncestor) else { return }
        updateLight()
        guard Date() >= nextRefresh else { return }
        nextRefresh = Date().addingTimeInterval(15)
        DispatchQueue.global(qos: .utility).async {
            let value = AccessoryPower.battery(for: name)
            DispatchQueue.main.async { [self] in
                guard self.product == name else { return }
                self.charge.stringValue = value.map { "\($0)%" } ?? "电量未知"
                self.battery.image = value.flatMap {
                    NSImage(systemSymbolName: "battery.\(Int((Double($0) / 25).rounded()) * 25)", accessibilityDescription: "电量")
                }
                self.battery.contentTintColor = (value ?? 0) < 15 ? .systemRed : .systemGreen
            }
        }
    }

    func updateLight() {
        guard product != nil else { return }
        if canRead, let lit = light.readLED() {
            keyboard.lit = lit
            indicator.stringValue = lit ? "大写提示亮起" : "原有灯效"
        } else {
            keyboard.lit = player.lit
            let state = player.preview?.title ?? player.phase?.title ?? "空闲"
            indicator.stringValue = "灯效预览 · " + state
        }
    }
}
