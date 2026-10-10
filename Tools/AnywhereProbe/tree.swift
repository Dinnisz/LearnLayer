// Prints an app's accessibility tree (roles and texts), e.g. to see what LearnLayer's stage shows.
import AppKit
import ApplicationServices
func attr(_ e: AXUIElement, _ a: String) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil }
let pid = pid_t(CommandLine.arguments[1])!
func dump(_ e: AXUIElement, _ d: Int) {
    guard d < 30 else { return }
    let role = attr(e, kAXRoleAttribute) as? String ?? ""
    let v = (attr(e, kAXValueAttribute) as? String) ?? (attr(e, kAXTitleAttribute) as? String) ?? (attr(e, kAXDescriptionAttribute) as? String) ?? ""
    if !v.isEmpty || role == "AXWindow" { print(String(repeating: " ", count: d) + role + " " + v.prefix(90).replacingOccurrences(of: "\n", with: " ")) }
    for c in (attr(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] { dump(c, d + 1) }
}
dump(AXUIElementCreateApplication(pid), 0)
