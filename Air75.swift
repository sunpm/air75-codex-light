import Foundation
import IOKit.hid
import CoreGraphics
import Carbon.HIToolbox

// HID output adapted from insolowetrust/capslight (MIT).
final class AirLight {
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

    var product: String? {
        guard let device else { return nil }
        return IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String
    }

    private var inputDevice: IOHIDDevice?
    private var onKey: ((Int, Bool) -> Void)?

    func monitorKeys(_ handle: ((Int, Bool) -> Void)?) -> Bool {
        let target = handle == nil ? nil : device
        if inputDevice == target { return target != nil }
        if let previous = inputDevice {
            IOHIDDeviceRegisterInputValueCallback(previous, nil, nil)
            IOHIDDeviceClose(previous, 0)
            inputDevice = nil
            onKey = nil
        }
        guard let target, IOHIDDeviceOpen(target, 0) == kIOReturnSuccess else { return false }
        inputDevice = target
        onKey = handle
        IOHIDDeviceRegisterInputValueCallback(target, { context, result, _, value in
            guard result == kIOReturnSuccess, let context else { return }
            let element = IOHIDValueGetElement(value)
            // The Air75 reports both array slots and individual one-bit keys.
            guard IOHIDElementGetType(element) == kIOHIDElementTypeInput_Button,
                  IOHIDElementGetReportSize(element) == 1,
                  let key = AirLight.keyboardUsage(element) else { return }
            let down = IOHIDValueGetIntegerValue(value) != 0
            if down && IsSecureEventInputEnabled() { return }
            let source = Unmanaged<AirLight>.fromOpaque(context).takeUnretainedValue()
            source.onKey?(key, down)
        }, Unmanaged.passUnretained(self).toOpaque())
        return true
    }

    // macOS mode emits consumer/system usages for most of the top row.
    private static func keyboardUsage(_ element: IOHIDElement) -> Int? {
        let usage = Int(IOHIDElementGetUsage(element))
        switch IOHIDElementGetUsagePage(element) {
        case 0x07: return usage
        case 0x0C:
            let media = [0x70: 1, 0x6F: 2, 0x29F: 3, 0xCF: 5, 0xB6: 7, 0xCD: 8,
                         0xB5: 9, 0xE2: 10, 0xEA: 11, 0xE9: 12]
            return media[usage].map { 0x39 + $0 }
        case 0x01 where usage == 0x9B: return 0x3F
        default: return nil
        }
    }

    func withLED(_ action: (IOHIDDevice, IOHIDElement) -> Bool) -> Bool {
        guard let device else { return false }
        let match = [kIOHIDElementUsagePageKey: kHIDPage_LEDs, kIOHIDElementUsageKey: kHIDUsage_LED_CapsLock]
        let elements = IOHIDDeviceCopyMatchingElements(device, match as CFDictionary, 0) as? [IOHIDElement]
        guard let led = elements?.first else { return false }
        let temporary = inputDevice != device
        if temporary {
            let opened = IOHIDDeviceOpen(device, 0)
            guard opened == kIOReturnSuccess else {
                fputs(String(format: "无法打开 Air75 V2 0x%08x\n", opened), stderr)
                return false
            }
        }
        defer { if temporary { IOHIDDeviceClose(device, 0) } }
        return action(device, led)
    }

    func readLED() -> Bool? {
        var state: Bool?
        _ = withLED { device, led in
            withUnsafeTemporaryAllocation(of: Unmanaged<IOHIDValue>.self, capacity: 1) { buffer in
                guard IOHIDDeviceGetValue(device, led, buffer.baseAddress!) == kIOReturnSuccess else { return false }
                state = IOHIDValueGetIntegerValue(buffer[0].takeUnretainedValue()) != 0
                return true
            }
        }
        return state
    }

    func status() -> Bool {
        guard let state = readLED() else { return false }
        print("Caps Lock = \(caps), LED = \(state ? 1 : 0)")
        return true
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
