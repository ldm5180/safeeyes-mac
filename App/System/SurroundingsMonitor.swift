// The camera check follows Repose's MeetingDetector.swift (https://github.com/fikrikarim/repose), MIT License.
// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import CoreAudio
import CoreMediaIO
import IOKit.ps
import SafeEyesCore

/// Reads what else is going on. Needs no permission: it never asks for window titles, pictures or sound.
@MainActor enum SurroundingsMonitor {
    static func read() -> Surroundings {
        var now = Surroundings()
        let app = NSWorkspace.shared.frontmostApplication
        now.frontApp = app?.processIdentifier
        now.frontBundleID = app?.bundleIdentifier
        now.windows = windows()
        now.displays = NSScreen.screens.compactMap { screen in
            (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID).map(CGDisplayBounds)
        }
        now.isCameraInUse = isCameraInUse()
        now.recorders = recorders()
        now.isOnBattery = isOnBattery()
        return now
    }

    private static func windows() -> [Surroundings.Window] {
        let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[CFString: Any]] ?? []
        return list.compactMap { window in
            guard let app = window[kCGWindowOwnerPID] as? Int32, let layer = window[kCGWindowLayer] as? Int,
                  let bounds = window[kCGWindowBounds] as? NSDictionary, let frame = CGRect(dictionaryRepresentation: bounds)
            else { return nil }
            return .init(app: app, layer: layer, frame: frame)
        }
    }

    private static func isOnBattery() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return false }
        return IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? == kIOPSBatteryPowerValue
    }

    // MARK: - Microphone

    /// Asks which processes are recording. A headset playing music also counts as a running device, so asking the devices won't do.
    private static func recorders() -> [String] {
        var address = audioAddress(kAudioHardwarePropertyProcessObjectList)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }
        var processes = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &processes) == noErr else { return [] }
        return processes.prefix(Int(size) / MemoryLayout<AudioObjectID>.size).filter(isRecording).map(bundleID)
    }

    private static func isRecording(_ process: AudioObjectID) -> Bool {
        var address = audioAddress(kAudioProcessPropertyIsRunningInput)
        var isRunning: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(process, &address, 0, nil, &size, &isRunning) == noErr && isRunning != 0
    }

    private static func bundleID(_ process: AudioObjectID) -> String {
        var address = audioAddress(kAudioProcessPropertyBundleID)
        var id: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(process, &address, 0, nil, &size, &id) == noErr else { return "" }
        return id?.takeRetainedValue() as String? ?? ""
    }

    private static func audioAddress(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    // MARK: - Camera

    private static func isCameraInUse() -> Bool {
        var address = cameraAddress(kCMIOHardwarePropertyDevices, scope: kCMIOObjectPropertyScopeGlobal)
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return false }
        var cameras = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(system, &address, 0, nil, size, &used, &cameras) == noErr else { return false }
        return cameras.prefix(Int(used) / MemoryLayout<CMIOObjectID>.size).contains(where: isRunning)
    }

    private static func isRunning(_ camera: CMIOObjectID) -> Bool {
        var address = cameraAddress(kCMIODevicePropertyDeviceIsRunningSomewhere, scope: kCMIOObjectPropertyScopeWildcard)
        var isRunning: UInt32 = 0
        var used: UInt32 = 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        return CMIOObjectGetPropertyData(camera, &address, 0, nil, size, &used, &isRunning) == noErr && isRunning != 0
    }

    private static func cameraAddress(_ selector: Int, scope: some BinaryInteger) -> CMIOObjectPropertyAddress {
        CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(selector), mScope: CMIOObjectPropertyScope(scope),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
    }
}
