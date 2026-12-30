import Foundation
import IOKit.hid
import CoreGraphics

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
