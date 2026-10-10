// Reads a question from a running app the way ⌥-click does, without clicking.
// Build: swiftc -O main.swift ../../LearnLayer/Anywhere/AccessibilityReader.swift -o /tmp/axprobe
// Use:   axprobe <bundle id> <text in the question>   or   axprobe <bundle id> --at <x> <y>
import AppKit
import ApplicationServices

func attr(_ e: AXUIElement, _ a: String) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil }
func str(_ e: AXUIElement, _ a: String) -> String? { attr(e, a) as? String }
func kids(_ e: AXUIElement) -> [AXUIElement] { (attr(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] }

func find(_ root: AXUIElement, _ needle: String, depth: Int = 0, budget: inout Int) -> AXUIElement? {
    guard depth < 40, budget > 0 else { return nil }
    budget -= 1
    for a in [kAXValueAttribute, kAXTitleAttribute, kAXDescriptionAttribute] {
        if let s = str(root, a), s.contains(needle) {
            for c in kids(root) { if let d = find(c, needle, depth: depth + 1, budget: &budget) { return d } }
            return root
        }
    }
    for c in kids(root) { if let d = find(c, needle, depth: depth + 1, budget: &budget) { return d } }
    return nil
}

let args = CommandLine.arguments
guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: args[1]).first else { print("app not running"); exit(1) }
let appElement = AXUIElementCreateApplication(app.processIdentifier)
AccessibilityReader.enable(app.processIdentifier)
Thread.sleep(forTimeInterval: 0.8)
if args[2] == "--selection" {
    if let s = AccessibilityReader.selection() { print("SELECTED: \(s.text) at \(s.frame)\nCONTEXT: \(s.context.prefix(200))") } else { print("NO SELECTION") }
    exit(0)
}
var point: CGPoint
if args[2] == "--at", let x = Double(args[3]), let y = Double(args[4]) {
    point = CGPoint(x: x, y: y)
} else {
    var budget = 20000
    guard let element = find(appElement, args[2], budget: &budget), let frame = AccessibilityReader.frame(of: element) else { print("text not found"); exit(2) }
    point = CGPoint(x: frame.minX + min(30, frame.width / 2), y: frame.minY + min(10, frame.height / 2))
}
print("point \(point)")
let start = Date()
if let q = AccessibilityReader.question(at: point) {
    print(String(format: "READ in %.0f ms via %@ hasImage=%@ frame=%@", Date().timeIntervalSince(start) * 1000, q.method, String(q.hasImage), "\(q.frame)"))
    print("TEXT: \(q.text.prefix(600))")
    print("FOCUS: \(q.focus)")
} else {
    print("NOT READ")
}
