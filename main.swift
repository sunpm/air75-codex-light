import AppKit
import IOKit.hidsystem

let player = LightPlayer()
let light = player.light

class MenuApp: NSObject, NSApplicationDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: SettingsController.paneWidth, height: 500),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
    private let history = KeyHistory()
    private lazy var settings = SettingsController(history: history)
    private let sessions = Sessions()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let button = item.button!
        button.image = menuIcon()
        let menu = NSMenu()
        let preferences = menu.addItem(withTitle: "偏好设置…", action: #selector(showSettings), keyEquivalent: ",")
        preferences.image = NSImage(systemSymbolName: "gauge", accessibilityDescription: nil)
        preferences.target = self
        menu.addItem(.separator())
        let quit = menu.addItem(withTitle: "退出", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.image = NSImage(systemSymbolName: "escape", accessibilityDescription: nil)
        quit.target = NSApp
        item.menu = menu
        window.title = "偏好设置"
        window.contentViewController = settings
        if #available(macOS 26, *) {
            window.toolbar?.displayMode = .iconOnly
            window.toolbarStyle = .unified
            window.titleVisibility = .hidden
            window.titlebarSeparatorStyle = .none
        } else {
            window.toolbarStyle = .preference
        }
        window.isReleasedWhenClosed = false
        window.setContentSize(settings.tabViewItems[0].viewController!.preferredContentSize)
        window.center()
        history.changed = { [weak self] in self?.settings.refreshKeys() }
        settings.monitoringChanged = { [weak self] in self?.updateMonitoring() }
        player.display = { [weak self] in self?.settings.lightChanged() }
        let event = NSAppleEventManager.shared().currentAppleEvent
        let launchedAtLogin = event?.eventID == kAEOpenApplication &&
            event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        poll()
        if !launchedAtLogin { showSettings() }
        NotificationCenter.default.addObserver(self, selector: #selector(visibilityChanged),
                                               name: NSWindow.didChangeOcclusionStateNotification, object: window)
        Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in self?.history.flush() }
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.poll() }
    }

    private func menuIcon() -> NSImage {
        let icon = NSImage(size: NSSize(width: 20, height: 18), flipped: false) { _ in
            NSColor.black.setStroke()
            let frame = NSBezierPath(roundedRect: NSRect(x: 3.75, y: 1.75, width: 15, height: 14.5), xRadius: 3.5, yRadius: 3.5)
            frame.lineWidth = 1.5
            frame.stroke()
            let mark = NSBezierPath()
            mark.lineWidth = 1.8
            mark.lineCapStyle = .round
            mark.lineJoinStyle = .round
            mark.move(to: NSPoint(x: 1, y: 6))
            mark.line(to: NSPoint(x: 1, y: 12))
            mark.move(to: NSPoint(x: 7.5, y: 12))
            mark.line(to: NSPoint(x: 10.5, y: 9))
            mark.line(to: NSPoint(x: 7.5, y: 6))
            mark.move(to: NSPoint(x: 12, y: 6))
            mark.line(to: NSPoint(x: 15, y: 6))
            mark.stroke()
            return true
        }
        icon.isTemplate = true
        icon.accessibilityDescription = "Air75 Codex Light"
        return icon
    }

    private func poll() {
        let product = light.product
        let allowed = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
        player.hardwareEnabled = product != nil && allowed
        history.checkDate()
        updateMonitoring()
        player.update(sessions?.poll())
        settings.refresh(product: product, allowed: allowed, hasSessions: sessions != nil)
    }

    private func updateMonitoring() {
        let enabled = player.hardwareEnabled && (history.background || settings.showingKeys)
        if !light.monitorKeys(enabled ? history.receive : nil) { history.releaseKeys() }
    }

    @objc private func visibilityChanged() {
        updateMonitoring()
        settings.refreshKeys()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        settings.refreshLogin()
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
        _ = light.monitorKeys(nil)
        history.flush()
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

if Bundle.main.bundleURL.pathExtension == "app" {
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
