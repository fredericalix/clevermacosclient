import SwiftUI

// Compatibility shims so that view code ported verbatim from the iOS app
// keeps compiling without `#if os(iOS)` sprinkled everywhere. None of these
// modifiers do anything on macOS — sheets size by content, toolbars don't
// have nav-bar title styles, and detents have no analogue. The point is to
// silence them at the call site without rewriting layouts.

#if os(macOS)

public enum NavigationBarItemTitleDisplayMode: Sendable {
    case automatic, inline, large
}

public enum PresentationDetent: Hashable, Sendable {
    case medium, large, fraction(Double), height(CGFloat)
}

public extension View {
    @ViewBuilder
    func navigationBarTitleDisplayMode(_ mode: NavigationBarItemTitleDisplayMode) -> some View {
        self
    }

    @ViewBuilder
    func presentationDetents(_ detents: Set<PresentationDetent>) -> some View {
        self
    }
}

#endif
