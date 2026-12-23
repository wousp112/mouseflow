import AppKit

enum Displays {
    /// Refresh rate of the screen the pointer is on; 60 when macOS does not report one.
    static func refreshRateUnderPointer() -> Int {
        let p = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) } ?? NSScreen.main
        let fps = screen?.maximumFramesPerSecond ?? 0
        return fps > 0 ? fps : 60
    }
}
