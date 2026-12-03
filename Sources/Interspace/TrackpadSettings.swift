import Foundation

/// Reads the macOS trackpad settings for "Swipe between full-screen applications" and "Three-finger drag".
///
/// macOS stores these separately for the built-in trackpad and for an external Magic Trackpad.
/// Call `refresh()` whenever System Settings may have changed them.
enum TrackpadSettings {
    private static let builtInDomain = "com.apple.AppleMultitouchTrackpad"
    private static let bluetoothDomain = "com.apple.driver.AppleBluetoothMultitouch.trackpad"

    private static let threeFingerSwipeKey = "TrackpadThreeFingerHorizSwipeGesture"
    private static let fourFingerSwipeKey = "TrackpadFourFingerHorizSwipeGesture"
    private static let threeFingerDragKey = "TrackpadThreeFingerDrag"

    /// macOS value for a horizontal swipe that switches between full-screen apps / spaces
    /// (0 = off, 1 = swipe between pages, 2 = swipe between full-screen applications).
    private static let spaceSwipeValue = 2

    /// Allowed finger counts for the built-in trackpad and for external trackpads.
    /// `nil` means horizontal space-switching swipes are turned off in System Settings.
    private(set) static var builtInFingers: ClosedRange<Int>? = 3...4
    private(set) static var externalFingers: ClosedRange<Int>? = 3...4

    /// Re-reads the system preferences. Call on the main thread.
    static func refresh() {
        builtInFingers = readRange(primary: builtInDomain, fallback: bluetoothDomain)
        externalFingers = readRange(primary: bluetoothDomain, fallback: builtInDomain)
    }

    /// The allowed finger range for a touch frame's device.
    static func fingerRange(isBuiltIn: Bool?) -> ClosedRange<Int>? {
        switch isBuiltIn {
        case .some(true): return builtInFingers
        case .some(false): return externalFingers
        case .none: return builtInFingers ?? externalFingers
        }
    }

    /// The smallest finger count needed by any device, or `Int.max` when swipes are off on all devices.
    static var minimumFingerCount: Int {
        let mins = [builtInFingers?.lowerBound, externalFingers?.lowerBound].compactMap { $0 }
        return mins.min() ?? .max
    }

    static func describe(_ range: ClosedRange<Int>?) -> String {
        guard let range else { return "off" }
        return range.lowerBound == range.upperBound ? "\(range.lowerBound)" : "\(range.lowerBound)-\(range.upperBound)"
    }

    private static func readRange(primary: String, fallback: String) -> ClosedRange<Int>? {
        if let configured = readDomain(primary) {
            return configured
        }
        if let configured = readDomain(fallback) {
            return configured
        }
        return 3...4
    }

    /// Returns `.some(range)` when the domain has trackpad swipe or drag settings (where `range` may be `nil`
    /// if space switching by swipe is disabled), or `.none` when none of the keys are present.
    private static func readDomain(_ domain: String) -> ClosedRange<Int>?? {
        let appID = domain as CFString
        _ = CFPreferencesAppSynchronize(appID)
        let threeRaw = CFPreferencesCopyAppValue(threeFingerSwipeKey as CFString, appID) as? NSNumber
        let fourRaw = CFPreferencesCopyAppValue(fourFingerSwipeKey as CFString, appID) as? NSNumber
        let dragRaw = CFPreferencesCopyAppValue(threeFingerDragKey as CFString, appID) as? NSNumber

        guard threeRaw != nil || fourRaw != nil || dragRaw != nil else {
            return .none
        }

        let threeFingerDrag = dragRaw?.boolValue ?? false

        // Only TrackpadThreeFingerDrag is set, without explicit horizontal swipe keys.
        if threeRaw == nil, fourRaw == nil {
            return .some(threeFingerDrag ? 4...4 : 3...4)
        }

        let threeAllowed = !threeFingerDrag && (threeRaw?.intValue == spaceSwipeValue)
        let fourAllowed = fourRaw?.intValue == spaceSwipeValue

        switch (threeAllowed, fourAllowed) {
        case (true, true): return .some(3...4)
        case (true, false): return .some(3...3)
        case (false, true): return .some(4...4)
        case (false, false): return .some(nil)
        }
    }
}
