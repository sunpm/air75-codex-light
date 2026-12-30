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

private enum HeatmapPeriod: String, CaseIterable {
    case day = "日", week = "周", month = "月", all = "全部"

    var component: Calendar.Component? {
        switch self {
        case .day: return .day
        case .week: return .weekOfYear
        case .month: return .month
        case .all: return nil
        }
    }
}

final class DevicePane: NSStackView {
    private let history: KeyHistory
    private let keyboard = KeyboardView(width: SettingsController.contentWidth)
    private let datePicker = NSDatePicker()
    private let dates = NSStackView()
    private let heatOptions = NSStackView()
    private let periods = NSSegmentedControl(labels: HeatmapPeriod.allCases.map(\.rawValue), trackingMode: .selectOne, target: nil, action: nil)
    private let previous = NSButton()
    private let next = NSButton()
    private let periodLabel = NSTextField(labelWithString: "")
    private let legend = NSStackView()
    private let login = NSButton(checkboxWithTitle: "登录时启动", target: nil, action: nil)
    private var period: HeatmapPeriod { HeatmapPeriod.allCases[periods.selectedSegment] }
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        return calendar
    }
    private let todayButton = NSButton(title: "今天", target: nil, action: nil)
    private var interval: DateInterval?
    private var includesToday: Bool { interval.map { $0.end > history.today } ?? true }
    private var selectedDay: Date?
    private var pastCounts = [Int: Int]()
    var backgroundChanged: () -> Void = {}
    private let connection = NSTextField(labelWithString: "")
    private let charge = NSTextField(labelWithString: "")
    private let battery = NSImageView()
    private let indicator = NSTextField(labelWithString: "")
    private let authorization = NSTextField(labelWithString: "")
    private let swatches = NSSegmentedControl()
    private let summary = NSTextField(labelWithString: "今日 0 次")
    private let reset = NSButton(title: "清零", target: nil, action: nil)
    private let mode = NSSegmentedControl(labels: ["实时按键", "热力图"], trackingMode: .selectOne, target: nil, action: nil)
    private var product: String?
    private var nextRefresh = Date.distantPast
    private var canRead = false
    var finishChanged: (Finish) -> Void = { _ in }
    var finish: Finish { keyboard.finish }

    init(history: KeyHistory, privacy: NSButton, reveal: NSButton) {
        self.history = history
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
        mode.selectedSegment = 0
        mode.target = self
        mode.action = #selector(selectKeyDisplay)
        mode.setAccessibilityLabel("按键显示")
        mode.segmentDistribution = .fillEqually

        periods.selectedSegment = 0
        periods.segmentDistribution = .fillEqually
        periods.target = self
        periods.action = #selector(selectPeriod)
        periods.setAccessibilityLabel("统计时段")
        heatOptions.isHidden = true
        for (button, title, icon, step) in [(previous, "上一时段", "chevron.left", -1), (next, "下一时段", "chevron.right", 1)] {
            button.image = NSImage(systemSymbolName: icon, accessibilityDescription: title)
            button.imagePosition = .imageOnly
            button.toolTip = title
            button.target = self
            button.tag = step
            button.action = #selector(movePeriod)
        }
        datePicker.datePickerStyle = .textField
        datePicker.datePickerElements = .yearMonthDay
        datePicker.presentsCalendarOverlay = true
        datePicker.dateValue = history.today
        datePicker.maxDate = history.today
        datePicker.target = self
        datePicker.action = #selector(selectDate)
        datePicker.setAccessibilityLabel("热力图日期")
        todayButton.target = self
        todayButton.action = #selector(goToToday)
        periodLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        periodLabel.alignment = .center
        let selection = NSView()
        for field in [datePicker, periodLabel] {
            field.translatesAutoresizingMaskIntoConstraints = false
            selection.addSubview(field)
            field.centerXAnchor.constraint(equalTo: selection.centerXAnchor).isActive = true
            field.centerYAnchor.constraint(equalTo: selection.centerYAnchor).isActive = true
        }
        selection.widthAnchor.constraint(equalToConstant: 154).isActive = true
        selection.heightAnchor.constraint(equalTo: datePicker.heightAnchor).isActive = true
        periodLabel.isHidden = true
        dates.spacing = 5
        for item in [previous, selection, next, todayButton] { dates.addArrangedSubview(item) }
        login.target = self
        login.action = #selector(toggleLogin)
        refreshLogin()

        let background = NSButton(checkboxWithTitle: "后台统计", target: self, action: #selector(toggleBackground))
        background.state = history.background ? .on : .off
        let scale = NSImage(size: NSSize(width: 65, height: 12), flipped: false) { _ in
            for (i, color) in KeyboardView.heatScale.enumerated() {
                color.setFill()
                let rect = NSRect(x: i * 11, y: 1, width: 9, height: 10)
                NSBezierPath(roundedRect: rect, xRadius: 2, yRadius: 2).fill()
            }
            return true
        }
        reset.hasDestructiveAction = true
        reset.target = self
        reset.action = #selector(clearStatistics)
        reset.isEnabled = false
        summary.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        let low = NSTextField(labelWithString: "少")
        let high = NSTextField(labelWithString: "多")
        for label in [low, high] {
            label.font = .systemFont(ofSize: 11)
            label.textColor = .secondaryLabelColor
        }
        legend.spacing = 5
        for item in [low, NSImageView(image: scale), high] { legend.addArrangedSubview(item) }
        legend.isHidden = true
        reset.isHidden = true
        addRow([mode, NSView(), legend, summary, reset])

        for item in [periods, NSView(), dates] { heatOptions.addArrangedSubview(item) }
        periods.widthAnchor.constraint(equalToConstant: 174).isActive = true
        for option in [swatches, heatOptions] {
            option.widthAnchor.constraint(equalToConstant: SettingsController.contentWidth).isActive = true
            addArrangedSubview(option)
        }
        keyboard.summaryChanged = { [weak self] title, hasValues in
            self?.summary.stringValue = title
            self?.reset.isEnabled = hasValues
        }
        refreshHistory()

        let divider = NSBox()
        divider.boxType = .separator
        divider.widthAnchor.constraint(equalToConstant: SettingsController.contentWidth).isActive = true
        addArrangedSubview(divider)
        addRow([background, NSView(), login])
        indicator.textColor = .secondaryLabelColor
        authorization.textColor = .secondaryLabelColor
        let lamp = NSImageView(image: NSImage(systemSymbolName: "lightbulb", accessibilityDescription: nil)!)
        let hand = NSImageView(image: NSImage(systemSymbolName: "hand.raised", accessibilityDescription: nil)!)
        for icon in [lamp, hand] {
            icon.contentTintColor = .secondaryLabelColor
            icon.widthAnchor.constraint(equalToConstant: 19).isActive = true
        }
        addRow([lamp, NSTextField(labelWithString: "左侧指示灯"), NSView(), indicator])
        reveal.title = ""
        reveal.image = NSImage(systemSymbolName: "folder", accessibilityDescription: "在访达中显示应用")
        reveal.toolTip = "在访达中显示应用"
        reveal.imagePosition = .imageOnly
        addRow([hand, NSTextField(labelWithString: "输入监控"), NSView(), authorization, privacy, reveal])
    }

    required init?(coder: NSCoder) { nil }

    private func addRow(_ views: [NSView]) {
        let row = NSStackView(views: views)
        row.spacing = 8
        row.widthAnchor.constraint(equalToConstant: SettingsController.contentWidth).isActive = true
        addArrangedSubview(row)
    }

    @objc private func selectKeyDisplay() {
        let heat = mode.selectedSegment == 1
        swatches.isHidden = heat
        heatOptions.isHidden = !heat
        legend.isHidden = !heat
        keyboard.heatmap = heat
        selectPeriod()
    }

    @objc private func toggleBackground(_ sender: NSButton) {
        history.background = sender.state == .on
        backgroundChanged()
    }

    func refreshLogin() {
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        if service.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        } else {
            do {
                if login.state == .on { try service.register() }
                else { try service.unregister() }
            } catch {
                NSApp.presentError(error)
            }
        }
        refreshLogin()
    }

    @objc private func movePeriod(_ sender: NSButton) {
        guard let interval, let component = period.component else { return }
        let start = calendar.date(byAdding: component, value: sender.tag, to: interval.start)!
        let currentStart = calendar.dateInterval(of: component, for: history.today)!.start
        showDay(start == currentStart ? history.today : start)
    }

    @objc private func goToToday() { showDay(history.today) }

    @objc private func selectDate() {
        showDay(calendar.startOfDay(for: datePicker.dateValue))
    }

    private func showDay(_ day: Date) {
        selectedDay = day < history.today ? day : nil
        selectPeriod()
    }

    @objc private func selectPeriod() {
        updatePeriod()
        refreshHistory()
    }

    private func updatePeriod() {
        datePicker.maxDate = history.today
        reset.isHidden = !keyboard.heatmap || period != .day
        guard keyboard.heatmap else { return }
        dates.isHidden = period == .all
        let day = selectedDay ?? history.today
        interval = period.component.map { calendar.dateInterval(of: $0, for: day)! }
        datePicker.isHidden = period != .day
        datePicker.dateValue = day
        periodLabel.isHidden = period == .day
        pastCounts = history.pastCounts(in: interval)
        if let interval {
            next.isEnabled = !includesToday
            todayButton.isEnabled = !includesToday
            switch period {
            case .day: todayButton.title = "今天"
            case .week:
                todayButton.title = "本周"
                let last = calendar.date(byAdding: .day, value: -1, to: interval.end)!
                let formatter = DateIntervalFormatter()
                formatter.locale = Locale(identifier: "zh_CN")
                formatter.dateTemplate = "yMd"
                periodLabel.stringValue = formatter.string(from: interval.start, to: last)
            case .month:
                todayButton.title = "本月"
                periodLabel.stringValue = "\(calendar.component(.year, from: day)) 年 \(calendar.component(.month, from: day)) 月"
            case .all: break
            }
        }
    }

    func refreshHistory() {
        if datePicker.maxDate != history.today { updatePeriod() }
        if keyboard.heatmap {
            let counts = includesToday ? pastCounts.merging(history.counts, uniquingKeysWith: +) : pastCounts
            keyboard.displayKeys(pressed: includesToday ? history.pressed : [], counts: counts)
        } else {
            keyboard.displayKeys(pressed: history.pressed, counts: history.counts)
            summary.stringValue = "今日 \(history.counts.values.reduce(0, +)) 次"
        }
        if history.saveFailed { summary.stringValue = "统计保存失败" }
    }

    @objc private func clearStatistics() {
        guard period == .day else { return }
        guard history.clear(selectedDay ?? history.today) else {
            summary.stringValue = "清零失败"
            return
        }
        selectPeriod()
    }

    var showingKeys: Bool {
        window?.occlusionState.contains(.visible) == true && !isHiddenOrHasHiddenAncestor
    }

    @objc private func changeFinish() {
        keyboard.finish = Finish.allCases[swatches.selectedSegment]
        UserDefaults.standard.set(finish.rawValue, forKey: "keyboardFinish")
        finishChanged(finish)
    }

    func update(product name: String?, allowed: Bool) {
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
