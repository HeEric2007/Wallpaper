import Foundation
import IOKit.ps

/// Reports changes to Low Power Mode and to the power source.
final class PowerMonitor {
    private let onChange: () -> Void

    static var isLowPowerMode: Bool { ProcessInfo.processInfo.isLowPowerModeEnabled }
    static var isOnBattery: Bool {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        return IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? == kIOPSBatteryPowerValue
    }

    /// Lives as long as the app, so nothing is ever unregistered.
    init(onChange: @escaping () -> Void) {
        self.onChange = onChange
        NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { _ in onChange() }
        let context = Unmanaged.passUnretained(self).toOpaque()
        // The "limited" notification fires only when switching between battery and power.
        if let source = IOPSCreateLimitedPowerNotification({ context in
            Unmanaged<PowerMonitor>.fromOpaque(context!).takeUnretainedValue().onChange()
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
    }
}
