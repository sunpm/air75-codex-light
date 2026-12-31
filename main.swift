import AppKit
import Carbon.HIToolbox
#if !CLI
import Sparkle
#endif
import Foundation
import IOKit.hidsystem

let player = LightPlayer()
let light = player.light

func observeLightEvents() {
    IOHIDManagerRegisterDeviceMatchingCallback(light.manager, { _, _, _, device in
        if device == light.device { player.restoreSteadyLight() }
    }, nil)
    NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification,
                                                       object: nil, queue: .main) { _ in
        player.restoreSteadyLight()
    }
    guard CGPreflightListenEventAccess(), let tap = CGEvent.tapCreate(
        tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
        eventsOfInterest: 1 << CGEventType.flagsChanged.rawValue,
        callback: { _, type, event, _ in
            if type == .flagsChanged, event.getIntegerValueField(.keyboardEventKeycode) == kVK_CapsLock,
               !event.flags.contains(.maskAlphaShift) {
                // macOS can spend another 0.5 s distinguishing input switching from Caps Lock.
                DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(650)) {
                    player.restoreSteadyLight()
                }
            }
            return nil
        }, userInfo: nil
    ) else { return }
    CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
}

#if !CLI
class MenuApp: NSObject, NSApplicationDelegate, SPUStandardUserDriverDelegate {
    private lazy var updates = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
    private let checkUpdates = NSMenuItem(title: "检查更新…", action: #selector(SPUStandardUpdaterController.checkForUpdates(_:)), keyEquivalent: "")

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: SettingsController.paneWidth, height: 500),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
    private let history = KeyHistory()
    private lazy var settings = SettingsController(history: history, updater: updates.updater)
    private let sessions = Sessions()

    func applicationDidFinishLaunching(_ notification: Notification) {
        configureMenus()
        window.toolbarStyle = .unified
        window.titleVisibility = .hidden
        window.contentViewController = settings
        window.toolbar?.allowsUserCustomization = false
        window.collectionBehavior = [.fullScreenNone, .fullScreenDisallowsTiling]
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        settings.restorePane()
        window.center()
        history.changed = { [weak self] in self?.settings.refreshKeys() }
        settings.monitoringChanged = { [weak self] in self?.updateMonitoring() }
        player.display = { [weak self] in self?.settings.lightChanged() }
        observeLightEvents()
        poll()
        NotificationCenter.default.addObserver(self, selector: #selector(visibilityChanged),
                                               name: NSWindow.didChangeOcclusionStateNotification, object: window)
        Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in self?.history.flush() }
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.poll() }
    }

    private func configureMenus() {
        let button = item.button!
        button.image = menuIcon()
        let menu = NSMenu()
        menu.addItem(withTitle: "设置…", action: #selector(showSettings), keyEquivalent: ",").target = self
        checkUpdates.target = updates
        menu.addItem(checkUpdates)
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出 Air75 Signal", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
        item.menu = menu
        let mainMenu = NSMenu()
        let application = NSMenuItem()
        mainMenu.addItem(application)
        application.submenu = menu.copy() as? NSMenu
        let file = NSMenuItem()
        mainMenu.addItem(file)
        let fileMenu = NSMenu(title: "文件")
        fileMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        file.submenu = fileMenu
        NSApp.mainMenu = mainMenu
    }

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !state.userInitiated {
            checkUpdates.title = "查看更新 " + update.displayVersionString + "…"
        }
    }

    func standardUserDriverWillFinishUpdateSession() {
        checkUpdates.title = "检查更新…"
    }

    private func menuIcon() -> NSImage {
        let icon = NSImage(size: NSSize(width: 20, height: 18), flipped: true) { _ in
            NSColor.black.setStroke()
            let frame = NSBezierPath()
            frame.lineWidth = 1.5
            frame.lineCapStyle = .round
            frame.move(to: NSPoint(x: 1.75, y: 15.25))
            frame.line(to: NSPoint(x: 1.75, y: 6.5))
            frame.curve(to: NSPoint(x: 5.5, y: 2.75), controlPoint1: NSPoint(x: 1.75, y: 4.05),
                        controlPoint2: NSPoint(x: 3.05, y: 2.75))
            frame.line(to: NSPoint(x: 18.25, y: 2.75))
            frame.stroke()

            NSColor.black.setFill()
            NSBezierPath(roundedRect: NSRect(x: 4, y: 5, width: 2, height: 5.5), xRadius: 1, yRadius: 1).fill()
            for x: CGFloat in [7.5, 14] {
                NSBezierPath(roundedRect: NSRect(x: x, y: 5, width: 5, height: 5.5), xRadius: 1.2, yRadius: 1.2).fill()
                NSBezierPath(roundedRect: NSRect(x: x, y: 12, width: 5, height: 4), xRadius: 1.1, yRadius: 1.1).fill()
            }
            return true
        }
        icon.isTemplate = true
        icon.accessibilityDescription = "Air75 Signal"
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
        // A menu bar app can still be inactive when the menu action runs.
        window.orderFrontRegardless()
        window.makeKey()
        if #available(macOS 14, *) { NSApp.activate() } else { NSApp.activate(ignoringOtherApps: true) }
    }

    func applicationWillTerminate(_ notification: Notification) {
        _ = light.monitorKeys(nil)
        history.flush()
        player.stop()
    }
}

let app = NSApplication.shared
let menu = MenuApp()
app.delegate = menu
withExtendedLifetime(menu) { app.run() }
#else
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
    observeLightEvents()
    print("正在监听 Codex，按 Ctrl+C 停止")
    if light.device == nil { print("等待 Air75 V2 蓝牙连接") }
    player.didChange = { print(player.phase?.title ?? "空闲") }
    let timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
        player.update(sessions.poll())
    }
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
#endif
