import UIKit

/// Keeps the screen on while a session is open (seats, table, recording, settle up).
enum KeepAwake {
    /// The idle timer is off only while a session is open and the app is not in the background.
    static func shouldStayAwake(sessionOpen: Bool, inBackground: Bool) -> Bool {
        sessionOpen && !inBackground
    }

    static func update(sessionOpen: Bool, inBackground: Bool) {
        UIApplication.shared.isIdleTimerDisabled = shouldStayAwake(sessionOpen: sessionOpen, inBackground: inBackground)
    }
}
