import Foundation

enum Phase: String, CaseIterable {
    case working, waiting, completed, stopped

    var title: String {
        switch self {
        case .working: return "工作中"
        case .waiting: return "等待确认"
        case .completed: return "已完成"
        case .stopped: return "失败或中断"
        }
    }

    var effects: [Effect] {
        switch self {
        case .working, .waiting: return [.slow, .fast, .steady, .none]
        case .completed, .stopped: return [.once, .three, .five, .none]
        }
    }

    var effect: Effect {
        get {
            if let saved = UserDefaults.standard.string(forKey: rawValue),
               let value = effects.first(where: { $0.rawValue == saved }) { return value }
            switch self {
            case .working: return .steady
            case .waiting: return .fast
            case .completed: return .three
            case .stopped: return .five
            }
        }
        nonmutating set { UserDefaults.standard.set(newValue.rawValue, forKey: rawValue) }
    }
}

enum Effect: String {
    case slow = "慢闪", fast = "快闪", steady = "常亮", none = "不提示"
    case once = "闪 1 次", three = "闪 3 次", five = "闪 5 次"
}

final class LightPlayer {
    let light = AirLight()
    private var timer: Timer?
    var hardwareEnabled = true {
        didSet {
            guard hardwareEnabled != oldValue, lit else { return }
            if hardwareEnabled { write(true) } else { light.set(false) }
        }
    }
    private(set) var writeFailed = false
    private(set) var lit = false
    private(set) var preview: Phase?
    var display: () -> Void = {}

    private func write(_ value: Bool) {
        lit = value
        if hardwareEnabled { writeFailed = !light.set(value) }
        display()
    }
    private(set) var phase: Phase?
    var didChange: () -> Void = {}

    func update(_ next: Phase?) {
        // A one-shot effect finishes on its own, even when the next poll is idle.
        if next == nil && (phase == .completed || phase == .stopped) { return }
        guard phase != next else { return }
        phase = next
        if preview == nil { play(next?.effect ?? .none) }
        didChange()
    }

    func applySettings() {
        play(phase?.effect ?? .none)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if lit { write(false) }
    }

    func play(_ effect: Effect, for selected: Phase? = nil) {
        stop()
        preview = selected
        let temporary = selected != nil
        let interval: Double
        let count: Int?
        switch effect {
        case .none:
            finish()
            return
        case .steady: interval = 2; count = temporary ? 1 : nil
        case .slow: interval = 1.4; count = temporary ? 2 : nil
        case .fast: interval = 0.35; count = temporary ? 4 : nil
        case .once: interval = 0.35; count = 1
        case .three: interval = 0.35; count = 3
        case .five: interval = 0.35; count = 5
        }
        write(true)
        var flashes = 1
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.lit && count == flashes {
                self.finish()
                return
            }
            // Caps Lock can reset the LED while HID still reports our last write.
            if effect == .steady {
                if self.hardwareEnabled && !self.light.caps { self.writeFailed = !self.light.set(true) }
                return
            }
            self.write(!self.lit)
            if self.lit { flashes += 1 }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func finish() {
        stop()
        if preview != nil {
            preview = nil
            display()
            applySettings()
        } else if phase == .completed || phase == .stopped {
            phase = nil
            didChange()
        }
    }
}
