// Triple-clicks at x y (selects a paragraph).
import CoreGraphics
import Foundation
let p = CGPoint(x: Double(CommandLine.arguments[1])!, y: Double(CommandLine.arguments[2])!)
let src = CGEventSource(stateID: .hidSystemState)
for count in 1...3 {
    let down = CGEvent(mouseEventSource: src, mouseType: .leftMouseDown, mouseCursorPosition: p, mouseButton: .left)!
    down.setIntegerValueField(.mouseEventClickState, value: Int64(count))
    let up = CGEvent(mouseEventSource: src, mouseType: .leftMouseUp, mouseCursorPosition: p, mouseButton: .left)!
    up.setIntegerValueField(.mouseEventClickState, value: Int64(count))
    down.post(tap: .cghidEventTap); usleep(30_000); up.post(tap: .cghidEventTap); usleep(60_000)
}
