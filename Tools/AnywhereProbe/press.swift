// Presses the first button of an app whose title contains the given text.
import AppKit
import ApplicationServices
func attr(_ e: AXUIElement, _ a: String) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil }
let pid = pid_t(CommandLine.arguments[1])!, needle = CommandLine.arguments[2]
func find(_ e: AXUIElement) -> AXUIElement? {
    let role = attr(e, kAXRoleAttribute) as? String ?? ""
    let title = (attr(e, kAXTitleAttribute) as? String) ?? (attr(e, kAXDescriptionAttribute) as? String) ?? ""
    if role == "AXButton", title.contains(needle) { return e }
    for c in (attr(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] { if let f = find(c) { return f } }
    return nil
}
if let button = find(AXUIElementCreateApplication(pid)) { print("press:", AXUIElementPerformAction(button, kAXPressAction as CFString).rawValue) } else { print("no button") }
