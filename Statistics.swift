import AppKit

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

final class StatisticsPane: NSStackView {
    private let history: KeyHistory
    let keyboard = KeyboardView(width: SettingsController.contentWidth)
    private let mode = NSSegmentedControl(labels: ["实时按键", "热力图"], trackingMode: .selectOne, target: nil, action: nil)
    private let heatOptions = NSStackView()
    private let legend = NSStackView()
    var modeChanged: () -> Void = {}
    private let datePicker = NSDatePicker()
    private let dates = NSStackView()
    private let periods = NSSegmentedControl(labels: HeatmapPeriod.allCases.map(\.rawValue), trackingMode: .selectOne, target: nil, action: nil)
    private let previous = NSButton()
    private let next = NSButton()
    private let periodLabel = NSTextField(labelWithString: "")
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
    private let summary = NSTextField(labelWithString: "共 0 次")
    private let reset = NSButton(title: "清零…", target: nil, action: nil)

    init(history: KeyHistory) {
        self.history = history
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .centerX
        spacing = 14

        mode.selectedSegment = 1
        mode.target = self
        mode.action = #selector(selectKeyDisplay)
        mode.setAccessibilityLabel("按键显示")
        mode.segmentDistribution = .fillEqually
        summary.alignment = .right
        summary.lineBreakMode = .byTruncatingTail
        summary.widthAnchor.constraint(equalToConstant: 142).isActive = true
        addRow([glassTabs(mode), NSView(), legend, summary, reset])
        addArrangedSubview(keyboard)

        periods.selectedSegment = 0
        periods.segmentDistribution = .fillEqually
        periods.target = self
        periods.action = #selector(selectPeriod)
        periods.setAccessibilityLabel("统计时段")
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
        for item in [glassTabs(periods), NSView(), dates] { heatOptions.addArrangedSubview(item) }
        heatOptions.widthAnchor.constraint(equalToConstant: SettingsController.contentWidth).isActive = true
        addArrangedSubview(heatOptions)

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
        keyboard.summaryChanged = { [weak self] title in self?.summary.stringValue = title }
        selectKeyDisplay()

        let background = NSSwitch()
        background.state = history.background ? .on : .off
        background.target = self
        background.action = #selector(toggleBackground)
        addGroup([switchRow("后台统计", background)])
    }

    required init?(coder: NSCoder) { nil }

    private func glassTabs(_ control: NSSegmentedControl) -> NSView {
        control.widthAnchor.constraint(equalToConstant: 184).isActive = true
        guard #available(macOS 26, *) else { return control }
        control.controlSize = .large
        control.borderShape = .capsule
        let glass = NSGlassEffectView()
        #if compiler(>=6.4)
        if #available(macOS 27, *) {
            glass.effectIsInteractive = true
            control.role = .tabs
        }
        #endif
        glass.cornerRadius = control.intrinsicContentSize.height / 2
        glass.contentView = control
        return glass
    }

    @objc private func selectKeyDisplay() {
        let heat = mode.selectedSegment == 1
        if !heat && window?.firstResponder === keyboard { window?.makeFirstResponder(nil) }
        heatOptions.isHidden = !heat
        legend.isHidden = !heat
        keyboard.heatmap = heat
        selectPeriod()
        modeChanged()
    }

    @objc private func toggleBackground(_ sender: NSSwitch) {
        history.background = sender.state == .on
        backgroundChanged()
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
        reset.isHidden = !keyboard.heatmap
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
            reset.isEnabled = period == .day && !counts.isEmpty
            keyboard.displayKeys(pressed: includesToday ? history.pressed : [], counts: counts)
        } else {
            keyboard.displayKeys(pressed: history.pressed, counts: history.counts)
            summary.stringValue = "今日 \(history.counts.values.reduce(0, +)) 次"
        }
        if history.saveFailed { summary.stringValue = "统计保存失败" }
    }

    @objc private func clearStatistics() {
        guard period == .day, let window else { return }
        let day = selectedDay ?? history.today
        let alert = NSAlert()
        let date = DateFormatter.localizedString(from: day, dateStyle: .long, timeStyle: .none)
        alert.messageText = "要清零 \(date) 的按键统计吗？"
        alert.informativeText = "此操作无法撤销。"
        alert.addButton(withTitle: "清零").keyEquivalent = ""
        alert.addButton(withTitle: "取消").keyEquivalent = "\u{1b}"
        alert.beginSheetModal(for: window) { [self] response in
            guard response == .alertFirstButtonReturn else { return }
            guard history.clear(day) else {
                let error = NSAlert()
                error.messageText = "无法清零 \(date) 的按键统计"
                error.beginSheetModal(for: window)
                return
            }
            selectPeriod()
        }
    }
}
