import AppKit
import SwiftUI

/// Transparent layer that starts a standard file drag of the app bundle, as Finder would.
struct AppDragSource: NSViewRepresentable {
    let url: URL
    @Binding var isDragging: Bool

    func makeNSView(context: Context) -> DragView { DragView() }

    func updateNSView(_ view: DragView, context: Context) {
        view.url = url
        view.onDragChange = { isDragging = $0 }
    }

    final class DragView: NSView, NSDraggingSource {
        var url: URL?
        var onDragChange: ((Bool) -> Void)?
        private var active = false

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
        override func mouseDown(with event: NSEvent) {}

        override func mouseDragged(with event: NSEvent) {
            guard !active, let url else { return }
            active = true
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            let p = convert(event.locationInWindow, from: nil)
            item.setDraggingFrame(CGRect(x: p.x - 32, y: p.y - 32, width: 64, height: 64),
                                  contents: NSWorkspace.shared.icon(forFile: url.path))
            beginDraggingSession(with: [item], event: event, source: self)
            onDragChange?(true)
        }

        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
            context == .outsideApplication ? [.copy, .link, .generic] : []
        }

        func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
            active = false
            onDragChange?(false)
        }
    }
}
