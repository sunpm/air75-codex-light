import Foundation
import IOKit.hid
import CoreGraphics
import SQLite3

// HID output adapted from insolowetrust/capslight (MIT).
struct AirLight {
    let manager = IOHIDManagerCreate(kCFAllocatorDefault, 0)

    init() {
        let match = [kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop, kIOHIDDeviceUsageKey: kHIDUsage_GD_Keyboard]
        IOHIDManagerSetDeviceMatching(manager, match as CFDictionary)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
    }

    var caps: Bool {
        CGEventSource.flagsState(.combinedSessionState).contains(.maskAlphaShift)
    }

    var device: IOHIDDevice? {
        let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>
        return devices?.first { candidate in
            let name = IOHIDDeviceGetProperty(candidate, kIOHIDProductKey as CFString) as? String
            return ["NuPhy Air75 V2-1", "NuPhy Air75 V2-2", "NuPhy Air75 V2-3"].contains(name)
        }
    }

    func withLED(_ action: (IOHIDDevice, IOHIDElement) -> Bool) -> Bool {
        guard let device else { return false }
        let match = [kIOHIDElementUsagePageKey: kHIDPage_LEDs, kIOHIDElementUsageKey: kHIDUsage_LED_CapsLock]
        let elements = IOHIDDeviceCopyMatchingElements(device, match as CFDictionary, 0) as? [IOHIDElement]
        guard let led = elements?.first else { return false }
        let opened = IOHIDDeviceOpen(device, 0)
        guard opened == kIOReturnSuccess else {
            fputs(String(format: "无法打开 Air75 V2 0x%08x\n", opened), stderr)
            return false
        }
        defer { IOHIDDeviceClose(device, 0) }
        return action(device, led)
    }

    func status() -> Bool {
        withLED { device, led in
            withUnsafeTemporaryAllocation(of: Unmanaged<IOHIDValue>.self, capacity: 1) { buffer in
                let result = IOHIDDeviceGetValue(device, led, buffer.baseAddress!)
                guard result == kIOReturnSuccess else {
                    fputs(String(format: "读取指示灯失败 0x%08x\n", result), stderr)
                    return false
                }
                print("Caps Lock = \(caps), LED = \(IOHIDValueGetIntegerValue(buffer[0].takeUnretainedValue()))")
                return true
            }
        }
    }

    @discardableResult
    func set(_ active: Bool) -> Bool {
        withLED { device, led in
            let value = IOHIDValueCreateWithIntegerValue(kCFAllocatorDefault, led, mach_absolute_time(), active || caps ? 1 : 0)
            let result = IOHIDDeviceSetValue(device, led, value)
            if result != kIOReturnSuccess { fputs(String(format: "写入指示灯失败 0x%08x\n", result), stderr) }
            return result == kIOReturnSuccess
        }
    }
}

let light = AirLight()
var active = Set<String>()
var offsets = [String: Int]()
var lit = false

// Only the lifecycle markers in local Codex rollouts are needed. Skip message bodies.
let markers = ["task_started", "task_complete", "turn_aborted"].map {
    Data("\"type\":\"event_msg\",\"payload\":{\"type\":\"\($0)\"".utf8)
}

func sessionChanged(_ path: String) {
    let url = URL(fileURLWithPath: path)
    guard url.lastPathComponent.hasPrefix("rollout-"), url.pathExtension == "jsonl" else { return }
    guard let data = try? Data(contentsOf: url, options: .alwaysMapped) else {
        offsets[path] = nil
        active.remove(path)
        return
    }
    let offset = offsets[path] ?? 0
    let range = (offset <= data.count ? offset : 0)..<data.count
    guard let end = data[range].lastIndex(of: 10) else { return }
    offsets[path] = end + 1
    let latest = markers.enumerated().compactMap { index, marker -> (Int, Int)? in
        guard let position = data.range(of: marker, options: .backwards, in: range.lowerBound..<end) else { return nil }
        return (index, position.lowerBound)
    }.max { $0.1 < $1.1 }
    guard let latest else { return }
    let running = latest.0 == 0
    if running { active.insert(path) } else { active.remove(path) }
}

func watch() -> Never {
    let home = ProcessInfo.processInfo.environment["CODEX_HOME"] ?? NSHomeDirectory() + "/.codex"
    var db: OpaquePointer?
    guard sqlite3_open_v2(home + "/state_5.sqlite", &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
        fputs("无法打开 Codex 会话索引\n", stderr)
        exit(1)
    }
    let sql = "SELECT rollout_path, updated_at_ms FROM threads WHERE updated_at_ms >= ? AND archived = 0"
    var query: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &query, nil) == SQLITE_OK else {
        fputs("无法读取 Codex 会话索引\n", stderr)
        exit(1)
    }
    var since = Int64(Date().timeIntervalSince1970 * 1000) - 60000
    let timer = Timer.scheduledTimer(withTimeInterval: 1.4, repeats: true) { _ in
        var paths = active
        sqlite3_bind_int64(query, 1, since)
        while sqlite3_step(query) == SQLITE_ROW {
            paths.insert(String(cString: sqlite3_column_text(query, 0)))
            since = max(since, sqlite3_column_int64(query, 1))
        }
        sqlite3_reset(query)
        let previous = active.count
        for path in paths { sessionChanged(path) }
        if previous != active.count { print("Codex 运行中 \(active.count)") }
        if !active.isEmpty {
            lit.toggle()
            light.set(lit)
        } else if previous > 0 {
            lit = false
            light.set(false)
        }
    }
    let signals = [SIGINT, SIGTERM, SIGHUP].map { number in
        signal(number, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
        source.setEventHandler {
            if !active.isEmpty { light.set(false) }
            exit(0)
        }
        source.resume()
        return source
    }
    print("正在监听 Codex，按 Ctrl+C 停止")
    if light.device == nil { print("等待 Air75 V2 蓝牙连接") }
    withExtendedLifetime((signals, timer)) { CFRunLoopRun() }
    exit(0)
}

setbuf(stdout, nil)
switch CommandLine.arguments.dropFirst().first ?? "watch" {
case "watch": watch()
case "status": exit(light.status() ? 0 : 1)
case "demo":
    if light.caps { print("请先关闭大写锁定再预览"); exit(1) }
    for _ in 0..<3 {
        guard light.set(true) else { print("无法点亮 Air75 V2"); exit(1) }
        Thread.sleep(forTimeInterval: 1.2)
        guard light.set(false) else { exit(1) }
        Thread.sleep(forTimeInterval: 0.8)
    }
case "on": exit(light.set(true) ? 0 : 1)
case "off": exit(light.set(false) ? 0 : 1)
default: print("air75 [watch | status | demo | on | off]"); exit(1)
}
