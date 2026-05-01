import AppKit

// Cross-platform-friendly clipboard helper. iOS used UIPasteboard.general;
// macOS uses NSPasteboard.general with an explicit `clearContents()` before
// writing (otherwise old contents remain). All copy-to-clipboard call sites
// in the ported views go through this enum.
public nonisolated enum Pasteboard {
    public static func copy(_ string: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(string, forType: .string)
    }
}
