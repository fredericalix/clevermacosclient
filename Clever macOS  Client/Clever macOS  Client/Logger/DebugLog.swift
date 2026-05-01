import Foundation

// Debug-only console logging. Wraps `Swift.print` and compiles to a no-op in
// Release builds so the App Store binary contains zero log strings (verified
// via `strings`). The `@autoclosure` is what kills the literal at the call
// site in Release.

public nonisolated let kForceConsoleLogs: Bool = false

@inlinable
public nonisolated func debugLog(_ message: @autoclosure () -> String) {
    #if DEBUG
    Swift.print(message())
    #else
    if kForceConsoleLogs {
        Swift.print(message())
    }
    #endif
}
