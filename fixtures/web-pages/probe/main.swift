import AppKit
let pid = pid_t(CommandLine.arguments[1])!; let out = CommandLine.arguments[2]
func attr(_ e: AXUIElement, _ k: String) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil }
let app = AXUIElementCreateApplication(pid); AccessibilityReader.enable(pid); Thread.sleep(forTimeInterval: 1)
func box(_ e: AXUIElement) -> CGRect { var r = CGRect.zero; if let v = attr(e, "AXFrame") { AXValueGetValue(v as! AXValue, .cgRect, &r) }; return r }
/// The deepest element under the point, as the system's own look-up gives for a page on screen.
func hit(_ e: AXUIElement, _ p: CGPoint, _ depth: Int = 0) -> AXUIElement? {
    guard depth < 40 else { return nil }
    for c in ((attr(e, "AXChildren") as? [AXUIElement]) ?? []).reversed() {
        let b = box(c); let wrapper = depth < 4
        if b.contains(p) || wrapper { if let d = hit(c, p, depth + 1) { return d }; if b.contains(p), !wrapper { return c } }
    }
    return nil
}
let points = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: out + "/points.json"))) as! [String: [Any]]
var all: [String: Any] = [:]
for w in (attr(app, "AXWindows") as? [AXUIElement]) ?? [] {
    let name = attr(w, "AXTitle") as? String ?? ""; var f = CGRect.zero
    if let v = attr(w, "AXFrame") { AXValueGetValue(v as! AXValue, .cgRect, &f) }
    var entry: [String: Any] = ["frame": pixelRect(f, scale: 1)]
    let places: [Any] = points[name] ?? []
    let read: [Any] = places.map { (p: Any) -> Any in
        guard let p = p as? [Double] else { return NSNull() }
        let at = CGPoint(x: f.minX + p[0], y: f.minY + p[1])
        var start = Date(); let r = hit(w, at).flatMap { e -> [String: Any]? in start = Date(); return AccessibilityReader.reading(of: e, at: at, scale: 1) }
        return ["point": ["x": at.x, "y": at.y], "found": r ?? NSNull() as Any, "ms": Date().timeIntervalSince(start) * 1000] as [String: Any]
    }
    entry["clicks"] = read
    if let image = NSImage(contentsOfFile: "\(out)/\(name).png"), let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil), let (pw, ph, bytes) = ScreenGrab.bgra(cg) {
        entry["picture"] = ["width": pw, "height": ph]; entry["lines"] = bytes.withUnsafeBufferPointer { ScreenGrab.lines(bgra: $0.baseAddress!, width: pw, height: ph) }
        try! Data(bytes).write(to: URL(fileURLWithPath: "\(out)/\(name).bgra"))
    }
    all[name] = entry
}
try! JSONSerialization.data(withJSONObject: all).write(to: URL(fileURLWithPath: out + "/readings.json")); print(all.count)
