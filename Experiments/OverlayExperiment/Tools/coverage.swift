// Test tool: checks from outside the app that an overlay window exactly covers every active display.
// usage: coverage <seconds>. Reads only window bounds, level and owner; needs no permission.
import CoreGraphics
import Foundation

let end = Date().addingTimeInterval(Double(CommandLine.arguments.dropFirst().first ?? "10") ?? 10)
var last = "", since = Date()
let start = Date()
func at() -> String { String(format: "%6.2fs", Date().timeIntervalSince(start)) }
while Date() < end {
    var ids = [CGDirectDisplayID](repeating: 0, count: 16), n: UInt32 = 0
    CGGetActiveDisplayList(16, &ids, &n)
    let windows = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? [])
        .filter { $0[kCGWindowOwnerName as String] as? String == "OverlayExperiment" && $0[kCGWindowLayer as String] as? Int == 1000 }
        .compactMap { CGRect(dictionaryRepresentation: $0[kCGWindowBounds as String] as! CFDictionary) }
    let state = ids.prefix(Int(n)).map { id in
        "\(id):\(Int(CGDisplayBounds(id).width))x\(Int(CGDisplayBounds(id).height)) \(windows.contains(CGDisplayBounds(id)) ? "COVERED" : "open")"
    }.joined(separator: " | ")
    if state != last {
        if !last.isEmpty { print(String(format: "         (previous state lasted %.2fs)", Date().timeIntervalSince(since))) }
        print(at(), state); last = state; since = Date()
    }
    usleep(20_000)
}
