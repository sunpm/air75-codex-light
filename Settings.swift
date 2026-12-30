import AppKit

class SettingsController: NSViewController {
    var preview: (Effect) -> Void = { _ in }
    var changed: (Phase) -> Void = { _ in }
    var canPreview = true {
        didSet {
            guard oldValue != canPreview else { return }
            for (phase, button) in zip(Phase.allCases, playButtons) {
                button.isEnabled = canPreview && phase.effect != .none
            }
        }
    }
    let status = NSTextField(labelWithString: "空闲")
    let device = NSTextField(labelWithString: "Air75 V2")
    private var playButtons = [NSButton]()

    override func loadView() {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 18, left: 18, bottom: 14, right: 18)
        let title = NSTextField(labelWithString: "灯效设置")
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        status.textColor = .secondaryLabelColor
        status.font = .systemFont(ofSize: 12)
        let header = NSStackView(views: [title, NSView(), status])
        stack.addArrangedSubview(header)
        header.widthAnchor.constraint(equalToConstant: 270).isActive = true

        let icons: [(String, NSColor)] = [
            ("waveform", .systemBlue), ("bubble.left", .systemOrange),
            ("checkmark.circle", .systemGreen), ("exclamationmark.circle", .systemRed)
        ]
        for (index, phase) in Phase.allCases.enumerated() {
            let (symbol, tint) = icons[index]
            let icon = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil)!)
            icon.contentTintColor = tint
            let label = NSTextField(labelWithString: phase.title)
            let picker = NSPopUpButton()
            picker.tag = index
            picker.addItems(withTitles: phase.effects.map(\.rawValue))
            picker.selectItem(withTitle: phase.effect.rawValue)
            picker.setAccessibilityLabel(phase.title)
            picker.target = self
            picker.action = #selector(selectEffect(_:))
            let play = NSButton(image: NSImage(systemSymbolName: "play.circle", accessibilityDescription: "预览" + phase.title)!, target: self, action: #selector(playEffect(_:)))
            play.tag = index
            play.isBordered = false
            play.contentTintColor = .secondaryLabelColor
            play.symbolConfiguration = .init(pointSize: 16, weight: .regular)
            play.isEnabled = phase.effect != .none
            playButtons.append(play)
            let row = NSStackView(views: [icon, label, NSView(), picker, play])
            row.spacing = 8
            stack.addArrangedSubview(row)
            NSLayoutConstraint.activate([
                row.widthAnchor.constraint(equalTo: header.widthAnchor),
                icon.widthAnchor.constraint(equalToConstant: 18),
                picker.widthAnchor.constraint(equalToConstant: 106),
                play.widthAnchor.constraint(equalToConstant: 22),
            ])
        }

        let divider = NSBox()
        divider.boxType = .separator
        stack.addArrangedSubview(divider)
        divider.widthAnchor.constraint(equalTo: header.widthAnchor).isActive = true
        device.textColor = .secondaryLabelColor
        device.font = .systemFont(ofSize: 12)
        let quit = NSButton(title: "退出", target: NSApp, action: #selector(NSApplication.terminate(_:)))
        quit.bezelStyle = .inline
        let footer = NSStackView(views: [device, NSView(), quit])
        stack.addArrangedSubview(footer)
        footer.widthAnchor.constraint(equalTo: header.widthAnchor).isActive = true
        stack.setFrameSize(stack.fittingSize)
        view = stack
    }

    @objc private func selectEffect(_ sender: NSPopUpButton) {
        let phase = Phase.allCases[sender.tag]
        phase.effect = phase.effects[sender.indexOfSelectedItem]
        playButtons[sender.tag].isEnabled = canPreview && phase.effect != .none
        changed(phase)
    }

    @objc private func playEffect(_ sender: NSButton) {
        preview(Phase.allCases[sender.tag].effect)
    }
}
