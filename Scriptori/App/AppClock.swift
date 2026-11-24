import Foundation

/// The app's idea of "now" for anything decided by calendar day: which chapter is today's,
/// whether it's done, streaks and streak reminders.
///
/// In Debug builds the `-day-offset N` launch argument moves it N days ahead (or back, with a
/// negative N), so day changes can be tested without touching the Mac's clock. The offset is
/// remembered: opening the app from the home screen, where there are no launch arguments,
/// stays on the same day as the last run from Xcode. `-day-offset 0` goes back to the real
/// date. Sync timestamps (`updatedAt`, `createdAt`) and subscription expiry keep using the
/// real clock.
enum AppClock {
    static var now: Date {
        #if DEBUG
        if dayOffset != 0, let shifted = Calendar.current.date(byAdding: .day, value: dayOffset, to: Date()) {
            return shifted
        }
        #endif
        return Date()
    }

    #if DEBUG
    static let dayOffsetArgument = "-day-offset"

    private static let dayOffsetKey = "scriptori.debugDayOffset"

    /// Whole days added to the real date: from `-day-offset N`. Without the argument, a run
    /// from Xcode (debugger attached) is the real date, and clears any remembered offset; a
    /// launch from the home screen keeps the last one given.
    static let dayOffset: Int = {
        let defaults = UserDefaults.standard
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: dayOffsetArgument), arguments.indices.contains(index + 1) else {
            if isDebuggerAttached {
                defaults.removeObject(forKey: dayOffsetKey)
                return 0
            }
            return defaults.integer(forKey: dayOffsetKey)
        }
        let offset = Int(arguments[index + 1]) ?? 0
        defaults.set(offset, forKey: dayOffsetKey)
        return offset
    }()

    private static var isDebuggerAttached: Bool {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0) == 0 else { return false }
        return info.kp_proc.p_flag & P_TRACED != 0
    }
    #endif
}
