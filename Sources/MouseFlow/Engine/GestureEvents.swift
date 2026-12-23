import CoreGraphics

/// Synthetic trackpad gestures. The field numbers are undocumented; the unit tests
/// check that AppKit decodes the results as `.magnify` and `.smartMagnify`.
enum GestureEvents {
    private static let gestureType: UInt32 = 29 // NSEvent.EventType.gesture
    private static let hidTypeField: UInt32 = 110
    private static let magnificationField: UInt32 = 113
    private static let phaseField: UInt32 = 132

    static func magnify(_ amount: Double, phase: Int64) -> CGEvent? {
        guard let e = gesture(hidType: 8) else { return nil } // kIOHIDEventTypeZoom
        e.setIntegerValueField(CGEventField(rawValue: phaseField)!, value: phase)
        e.setDoubleValueField(CGEventField(rawValue: magnificationField)!, value: amount)
        return e
    }

    static func smartMagnify() -> CGEvent? {
        gesture(hidType: 22) // kIOHIDEventTypeZoomToggle
    }

    private static func gesture(hidType: Int64) -> CGEvent? {
        guard let e = CGEvent(source: nil), let type = CGEventType(rawValue: gestureType) else { return nil }
        e.type = type
        e.flags = []
        e.setIntegerValueField(CGEventField(rawValue: hidTypeField)!, value: hidType)
        return e
    }
}
