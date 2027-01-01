// Shows pages in WebKit, in windows off every screen (never on screen, never active); writes where each click falls and a picture.
import AppKit
import WebKit
final class Host: NSObject, NSApplicationDelegate, WKNavigationDelegate {
    let out = CommandLine.arguments[1]; let clicks = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))) as! [String: [[String: Any]]]
    var windows: [NSWindow] = []; var left = 0; var found: [String: Any] = [:]
    func applicationDidFinishLaunching(_ n: Notification) {
        for (i, path) in CommandLine.arguments.dropFirst(3).enumerated() {
            let url = URL(fileURLWithPath: path); let r = NSRect(x: -20000 - 1400 * i, y: 0, width: 1200, height: 850)
            let w = NSWindow(contentRect: r, styleMask: [.borderless], backing: .buffered, defer: false)
            w.title = url.deletingPathExtension().lastPathComponent; w.isReleasedWhenClosed = false
            let v = WKWebView(frame: NSRect(origin: .zero, size: r.size)); v.navigationDelegate = self
            w.contentView = v; w.orderBack(nil); windows.append(w); left += 1
            v.loadFileURL(url, allowingReadAccessTo: URL(fileURLWithPath: "/"))
        }
    }
    func webView(_ v: WKWebView, didFinish n: WKNavigation!) {
        let name = v.window!.title
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            let list = String(data: try! JSONSerialization.data(withJSONObject: self.clicks[name] ?? []), encoding: .utf8)!
            let js = "\(list).map(c=>{const e=document.querySelectorAll(c.css)[c.n];if(!e)return null;const b=e.getBoundingClientRect();if(c.at)return [b.x+c.at[0],b.y+c.at[1]];const r=document.createRange();r.selectNodeContents(e);const q=[...r.getClientRects()].find(x=>x.width>4)||b;return [q.x+Math.min(q.width/2,60),q.y+q.height/2]})"
            v.evaluateJavaScript(js) { value, error in
                v.takeSnapshot(with: nil) { image, _ in
                    if let image, let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) {
                        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(self.out)/\(name).png"))
                    }
                    self.found[name] = value ?? []; self.left -= 1
                    if self.left == 0 { try! JSONSerialization.data(withJSONObject: self.found).write(to: URL(fileURLWithPath: "\(self.out)/points.json")); print("ready"); fflush(stdout) }
                }
            }
        }
    }
}
let app = NSApplication.shared; app.setActivationPolicy(.prohibited)
let host = Host(); app.delegate = host; app.run()
