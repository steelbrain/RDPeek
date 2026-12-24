import Foundation

/// Keeps macOS from putting the app to nap while a session runs, from its
/// start until this is released. App Nap slows an app whose windows are all
/// covered or hidden, though the server may be copying files to or from the
/// Mac just then: each answer to it then takes a fraction of a second. The
/// Mac still goes to sleep when idle.
final class SessionActivity: @unchecked Sendable {
    // Unchecked: set once, and ProcessInfo takes it back on any thread.
    private let activity = ProcessInfo.processInfo.beginActivity(
        options: .userInitiatedAllowingIdleSystemSleep,
        reason: "Remote desktop session"
    )

    deinit {
        ProcessInfo.processInfo.endActivity(activity)
    }
}
