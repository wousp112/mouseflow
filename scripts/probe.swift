// Helper for verify.sh.
//   refresh      ask the running app to rewrite status.json
//   taps <pid>   list the event taps owned by a process (JSON)
//   scroll       send one wheel line up and one down through the HID tap and report what apps receive (JSON).
//                Needs Accessibility permission for the terminal that runs it.
import CoreGraphics
import Foundation

func printJSON(_ value: Any) {
    print(String(decoding: try! JSONSerialization.data(withJSONObject: value, options: .sortedKeys), as: UTF8.self))
}

let args = CommandLine.arguments
switch args.count > 1 ? args[1] : "" {
case "refresh":
    DistributedNotificationCenter.default().postNotificationName(
        Notification.Name("com.qiyao.mouseflow.refreshStatus"), object: nil, userInfo: nil, deliverImmediately: true)

case "taps":
    var count: UInt32 = 0
    CGGetEventTapList(0, nil, &count)
    var list = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(count))
    CGGetEventTapList(count, &list, &count)
    printJSON(list.prefix(Int(count)).filter { $0.tappingProcess == pid_t(args[2]) }.map { t -> [String: Any] in
        ["enabled": t.enabled,
         "active": t.options == .defaultTap,
         "wheel": t.eventsOfInterest & (1 << CGEventType.scrollWheel.rawValue) != 0,
         "motion": t.eventsOfInterest & (1 << CGEventType.mouseMoved.rawValue) != 0,
         "avgLatencyUs": Double(t.avgUsecLatency)]
    })

case "scroll":
    final class Seen { var raw = 0, smooth = 0, pixels = 0.0, phases: [Int64] = [] }
    let seen = Seen()
    guard let tap = CGEvent.tapCreate(
        tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
        eventsOfInterest: 1 << CGEventType.scrollWheel.rawValue,
        callback: { _, type, e, ref in
            let seen = Unmanaged<Seen>.fromOpaque(ref!).takeUnretainedValue()
            if type == .scrollWheel {
                if e.getIntegerValueField(.eventSourceUserData) == 0x4D46_4C4F {
                    seen.smooth += 1
                    seen.pixels += abs(e.getDoubleValueField(.scrollWheelEventPointDeltaAxis1))
                    seen.phases.append(e.getIntegerValueField(.scrollWheelEventScrollPhase))
                } else if e.getIntegerValueField(.scrollWheelEventIsContinuous) == 0 {
                    seen.raw += 1
                }
            }
            return Unmanaged.passUnretained(e)
        }, userInfo: Unmanaged.passUnretained(seen).toOpaque())
    else { printJSON(["error": "no permission"]); exit(3) }
    CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
    for line in [Int32(1), -1] {
        CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: line, wheel2: 0, wheel3: 0)?
            .post(tap: .cghidEventTap)
        RunLoop.main.run(until: Date().addingTimeInterval(1))
    }
    printJSON(["rawReachedApps": seen.raw, "smoothEvents": seen.smooth, "absPixels": seen.pixels, "phases": seen.phases])

default:
    fputs("usage: probe.swift refresh | taps <pid> | scroll\n", stderr)
    exit(64)
}
