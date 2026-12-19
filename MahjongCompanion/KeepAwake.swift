import UIKit

/// Keeps the screen on while a session is open (seats, table, recording, settle up).
enum KeepAwake {
    /// The UserDefaults key behind the Settings toggle "Keep screen on".
    static let enabledKey = "keepScreenOn"

    /// On unless the user has turned it off.
    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    /// The idle timer is off only when the setting is on, a session is open and the app is not
    /// in the background. With the setting off it is never disabled.
    static func shouldStayAwake(enabled: Bool, sessionOpen: Bool, inBackground: Bool) -> Bool {
        enabled && sessionOpen && !inBackground
    }

    static func update(enabled: Bool, sessionOpen: Bool, inBackground: Bool) {
        UIApplication.shared.isIdleTimerDisabled =
            shouldStayAwake(enabled: enabled, sessionOpen: sessionOpen, inBackground: inBackground)
    }
}
