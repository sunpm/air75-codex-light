import AppKit
import IOKit.hidsystem

let player = LightPlayer()
let light = player.light

class MenuApp: NSObject, NSApplicationDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
    private let settings = SettingsController()
    private let sessions = Sessions()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let button = item.button!
        button.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "Air75 灯效设置")
        button.target = self
        button.action = #selector(showSettings)
        window.title = "Air75 Codex Light"
        window.isReleasedWhenClosed = false
        window.contentViewController = settings
        window.setContentSize(settings.view.fittingSize)
        window.center()
        settings.preview = { player.play($0, preview: true) }
        settings.changed = { if player.phase == $0 { player.applySettings() } }
        showSettings()
        if light.device != nil && IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeUnknown {
            IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        }
        poll()
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.poll() }
    }

    private func poll() {
        let connected = light.device != nil
        let allowed = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
        settings.canPreview = connected && allowed
        if !connected {
            settings.device.stringValue = "键盘未连接"
        } else if !allowed {
            settings.device.stringValue = "请在系统设置中开启输入监控"
        } else {
            settings.device.stringValue = "Air75 V2"
        }
        let next = sessions?.poll()
        player.update(settings.canPreview ? next : nil)
        let current = settings.canPreview ? player.phase : next
        settings.status.stringValue = sessions == nil ? "无法读取会话" : (current?.title ?? "空闲")
    }

    @objc private func showSettings() {
        if #available(macOS 14, *) { NSApp.activate() } else { NSApp.activate(ignoringOtherApps: true) }
        window.makeKeyAndOrderFront(nil)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        player.stop()
    }
}

func watch() -> Never {
    guard let sessions = Sessions() else {
        fputs("无法读取 Codex 会话索引\n", stderr)
        exit(1)
    }
    let signals = [SIGINT, SIGTERM, SIGHUP].map { number in
        signal(number, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
        source.setEventHandler { player.stop(); exit(0) }
        source.resume()
        return source
    }
    print("正在监听 Codex，按 Ctrl+C 停止")
    if light.device == nil { print("等待 Air75 V2 蓝牙连接") }
    player.didChange = { print(player.phase?.title ?? "空闲") }
    let timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
        player.update(sessions.poll())
    }
    withExtendedLifetime((signals, timer)) { CFRunLoopRun() }
    exit(0)
}

if Bundle.main.bundleIdentifier == "com.sunpm.air75-codex-light" {
    let app = NSApplication.shared
    let menu = MenuApp()
    app.delegate = menu
    withExtendedLifetime(menu) { app.run() }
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
