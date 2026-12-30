import Foundation

enum Phase: String, CaseIterable {
    case working, waiting, completed, stopped

    var title: String {
        switch self {
        case .working: return "工作中"
        case .waiting: return "等待回复"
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
            case .working: return .slow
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
    private var lit = false
    private var previewing = false
    private(set) var phase: Phase?
    var didChange: () -> Void = {}

    func update(_ next: Phase?) {
        // A one-shot effect finishes on its own, even when the next poll is idle.
        if next == nil && (phase == .completed || phase == .stopped) { return }
        guard phase != next else { return }
        phase = next
        if !previewing { play(next?.effect ?? .none) }
        didChange()
    }

    func applySettings() {
        play(phase?.effect ?? .none)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if lit { light.set(false) }
        lit = false
    }

    func play(_ effect: Effect, preview: Bool = false) {
        stop()
        previewing = preview
        let interval: Double
        let count: Int?
        switch effect {
        case .none:
            finish()
            return
        case .steady: interval = 2; count = preview ? 1 : nil
        case .slow: interval = 1.4; count = preview ? 2 : nil
        case .fast: interval = 0.35; count = preview ? 4 : nil
        case .once: interval = 0.35; count = 1
        case .three: interval = 0.35; count = 3
        case .five: interval = 0.35; count = 5
        }
        lit = true
        light.set(true)
        if effect == .steady && !preview { return }
        var flashes = 1
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.lit && count == flashes {
                self.finish()
                return
            }
            self.lit.toggle()
            self.light.set(self.lit)
            if self.lit { flashes += 1 }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func finish() {
        stop()
        if previewing {
            previewing = false
            applySettings()
        } else if phase == .completed || phase == .stopped {
            phase = nil
            didChange()
        }
    }
}
