//
//  AccessibilityReader.swift
//  LearnLayer
//

import AppKit
import ApplicationServices

/// A question read from another app at the point the student ⌥-clicked.
nonisolated struct ScreenQuestion: Sendable {
    /// The question's text, as the app exposes it.
    let text: String
    /// Where it is on screen: global coordinates, origin at the top left of
    /// the main display (as the Accessibility API gives them).
    let frame: CGRect
    let appName: String
    let bundleID: String?
    /// It contains a picture (a circuit, a graph): its text alone isn't enough.
    let hasImage: Bool
    /// How it was read, for the hit-rate log.
    let method: String
    /// The text right under the pointer, to tell which part ("b)") was clicked.
    var focus: String = ""
}

/// Reads the text and position of what is under a point in any app, through
/// the Accessibility API (as VoiceOver does): exact, local and free. Needs
/// the Accessibility permission, and the app must not be sandboxed.
nonisolated enum AccessibilityReader {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt that leads to Privacy & Security › Accessibility.
    static func requestTrust() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    /// Chrome and Electron apps build their accessibility tree only when
    /// asked; ask once per app.
    nonisolated(unsafe) private static var enabledApps: Set<pid_t> = []

    /// Asks a browser or Electron app to build its accessibility tree (as
    /// screen readers do), so its pages can be read.
    static func enable(_ pid: pid_t) {
        enabledApps.insert(pid)
        let appElement = AXUIElementCreateApplication(pid)
        AXUIElementSetAttributeValue(appElement, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        AXUIElementSetAttributeValue(appElement, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
    }

    /// Browsers already open when ⌥-click is turned on: ready before the first click.
    static func enableRunningBrowsers() {
        let browsers = ["com.google.Chrome", "com.microsoft.edgemac", "com.brave.Browser", "company.thebrowser.Browser", "org.mozilla.firefox"]
        for app in NSWorkspace.shared.runningApplications where browsers.contains(app.bundleIdentifier ?? "") {
            enable(app.processIdentifier)
        }
    }

    /// The question under `point` (global, top-left origin), or nil when the
    /// app exposes nothing readable there.
    static func question(at point: CGPoint) -> ScreenQuestion? {
        let systemWide = AXUIElementCreateSystemWide()
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &hit) == .success, var element = hit else {
            return nil
        }
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        guard pid != ProcessInfo.processInfo.processIdentifier else { return nil }
        let app = NSRunningApplication(processIdentifier: pid)
        let name = app?.localizedName ?? ""
        let bundle = app?.bundleIdentifier
        let isNew = !enabledApps.contains(pid)
        if isNew { enable(pid) }
        if let found = read(element, at: point, app: name, bundle: bundle) { return found }
        // Between two lines: the nearest text under the container.
        if let near = nearestText(in: element, to: point), let found = read(near, at: point, app: name, bundle: bundle) { return found }
        // Chrome builds its tree a moment after it is asked: look again then.
        if isNew {
            Thread.sleep(forTimeInterval: 0.8)
            var again: AXUIElement?
            if AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &again) == .success, let again {
                return read(again, at: point, app: name, bundle: bundle)
            }
        }
        return nil
    }

    private static func read(_ element: AXUIElement, at point: CGPoint, app name: String, bundle: String?) -> ScreenQuestion? {
        // A long text (a document, a PDF in Preview): the paragraphs around the point.
        if let found = questionInLongText(element, at: point) {
            return ScreenQuestion(
                text: found.text, frame: found.frame, appName: name, bundleID: bundle, hasImage: false, method: "text-range", focus: found.focus
            )
        }
        // A web page or a window of controls: the smallest block around the
        // point that reads like a whole question.
        if let found = questionBlock(around: element) {
            return ScreenQuestion(
                text: found.text, frame: found.frame, appName: name, bundleID: bundle, hasImage: found.hasImage, method: "block",
                focus: string(element, kAXValueAttribute) ?? ""
            )
        }
        return nil
    }

    /// The text element under `container` closest to `point`, within ~80 points.
    private static func nearestText(in container: AXUIElement, to point: CGPoint) -> AXUIElement? {
        var best: (element: AXUIElement, distance: CGFloat)?
        var visited = 0
        func walk(_ node: AXUIElement, depth: Int) {
            guard visited < 800, depth < 10 else { return }
            visited += 1
            if string(node, kAXRoleAttribute) == "AXStaticText", let frame = frame(of: node) {
                let dx = max(frame.minX - point.x, 0, point.x - frame.maxX)
                let dy = max(frame.minY - point.y, 0, point.y - frame.maxY)
                let distance = hypot(dx, dy)
                if distance < 80, distance < (best?.distance ?? .infinity) { best = (node, distance) }
                return
            }
            for child in children(of: node) { walk(child, depth: depth + 1) }
        }
        walk(container, depth: 0)
        return best?.element
    }

    // MARK: Selected text

    /// Whether a ⌥-click at `point` is on the selection: only on its own box, never on a whole element standing in for it.
    static func isClick(at point: CGPoint, onSelection frame: CGRect, exact: Bool) -> Bool {
        exact && frame.insetBy(dx: -6, dy: -6).contains(point)
    }

    /// The text selected in the app in front, where it is on screen, and the
    /// paragraph around it; nil when nothing is selected.
    /// `exact`: `frame` is the selected text's own box; false when the app gave none and `frame` is the whole element
    /// (Preview's page view keeps no selected range, so its frame is the page: a stale selection there is not under a click).
    static func selection() -> (text: String, frame: CGRect, context: String, appName: String, exact: Bool)? {
        // The app in front, and the element with the keyboard focus in it.
        guard let front = NSWorkspace.shared.frontmostApplication else { return nil }
        let appElement = AXUIElementCreateApplication(front.processIdentifier)
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
              let focusedRef
        else { return nil }
        let focused = focusedRef as! AXUIElement
        var pid: pid_t = 0
        AXUIElementGetPid(focused, &pid)
        guard pid != ProcessInfo.processInfo.processIdentifier else { return nil }
        // The focused element, or (in a web page) the area holding the selection.
        for element in [focused] + ancestors(of: focused, upTo: 6) {
            // Web pages (Safari, Chrome) keep their selection as "text markers".
            if let marked = markedSelection(in: element) {
                let context = question(at: CGPoint(x: marked.frame.midX, y: marked.frame.midY))?.text ?? ""
                return (marked.text, marked.frame, context, front.localizedName ?? "", true)
            }
            guard let text = string(element, kAXSelectedTextAttribute)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  text.count >= 2
            else { continue }
            var frame = CGRect.null
            var rangeRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeRef) == .success, let rangeRef,
               CFGetTypeID(rangeRef) == AXValueGetTypeID() {
                var boundsRef: CFTypeRef?
                if AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString, rangeRef, &boundsRef) == .success,
                   let boundsRef, CFGetTypeID(boundsRef) == AXValueGetTypeID() {
                    AXValueGetValue(boundsRef as! AXValue, .cgRect, &frame)
                }
            }
            let exact = !(frame.isNull || frame.isEmpty)
            if !exact { frame = Self.frame(of: element) ?? .null }
            // The paragraph around it gives the model its context.
            let context = frame.isNull ? "" : (question(at: CGPoint(x: frame.midX, y: frame.midY))?.text ?? "")
            let name = NSRunningApplication(processIdentifier: pid)?.localizedName ?? ""
            return (text, frame, context, name, exact)
        }
        return nil
    }

    private static func markedSelection(in element: AXUIElement) -> (text: String, frame: CGRect)? {
        var markers: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, "AXSelectedTextMarkerRange" as CFString, &markers) == .success, let markers else { return nil }
        var textRef: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, "AXStringForTextMarkerRange" as CFString, markers, &textRef) == .success,
              let text = (textRef as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), text.count >= 2
        else { return nil }
        var frame = CGRect.null
        var boundsRef: CFTypeRef?
        if AXUIElementCopyParameterizedAttributeValue(element, "AXBoundsForTextMarkerRange" as CFString, markers, &boundsRef) == .success,
           let boundsRef, CFGetTypeID(boundsRef) == AXValueGetTypeID() {
            AXValueGetValue(boundsRef as! AXValue, .cgRect, &frame)
        }
        return frame.isNull ? nil : (text, frame)
    }

    private static func ancestors(of element: AXUIElement, upTo count: Int) -> [AXUIElement] {
        var result: [AXUIElement] = []
        var current = parent(of: element)
        while let node = current, result.count < count {
            result.append(node)
            current = parent(of: node)
        }
        return result
    }

    // MARK: Long texts

    private static func questionInLongText(_ element: AXUIElement, at point: CGPoint) -> (text: String, frame: CGRect, focus: String)? {
        guard let full = string(element, kAXValueAttribute), full.count > 200 else { return nil }
        var axPoint = point
        guard let pointValue = AXValueCreate(.cgPoint, &axPoint) else { return nil }
        var rangeRef: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, kAXRangeForPositionParameterizedAttribute as CFString, pointValue, &rangeRef) == .success,
              let rangeValue = rangeRef, CFGetTypeID(rangeValue) == AXValueGetTypeID()
        else { return nil }
        var hitRange = CFRange()
        AXValueGetValue(rangeValue as! AXValue, .cfRange, &hitRange)
        let text = full as NSString
        let index = min(max(0, hitRange.location), text.length - 1)
        let range = questionRange(in: text, around: index)
        var cfRange = CFRange(location: range.location, length: range.length)
        guard let wanted = AXValueCreate(.cfRange, &cfRange) else { return nil }
        var boundsRef: CFTypeRef?
        var frame = CGRect.null
        if AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString, wanted, &boundsRef) == .success,
           let boundsValue = boundsRef, CFGetTypeID(boundsValue) == AXValueGetTypeID() {
            AXValueGetValue(boundsValue as! AXValue, .cgRect, &frame)
        }
        if frame.isNull || frame.isEmpty { frame = Self.frame(of: element) ?? .null }
        let question = text.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
        let focus = text.substring(with: text.paragraphRange(for: NSRange(location: index, length: 0)))
        return question.count >= 12 ? (question, frame, focus) : nil
    }

    /// From the question label before `index` ("3.", "(a)", "Questão 2",
    /// "I.2)") to the next one, or the paragraphs around it when there is none;
    /// at most ~2500 characters.
    static func questionRange(in text: NSString, around index: Int) -> NSRange {
        // Only whole questions start a new one: a sub-part ("b)") stays with
        // its statement, which it needs.
        let starts = topLabel.matches(in: text as String, range: NSRange(location: 0, length: text.length)).map(\.range.location)
        if let start = starts.last(where: { $0 <= index }), index - start < 2500 {
            let end = starts.first(where: { $0 > start }) ?? min(text.length, start + 2500)
            return NSRange(location: start, length: min(end, start + 2500) - start)
        }
        // No label: the paragraph at the point, with the one before it.
        let paragraph = text.paragraphRange(for: NSRange(location: index, length: 0))
        let before = paragraph.location > 0 ? text.paragraphRange(for: NSRange(location: paragraph.location - 1, length: 0)) : paragraph
        let start = before.location
        return NSRange(location: start, length: min(NSMaxRange(paragraph) - start, 2500))
    }

    /// The start of a whole question: "Pergunta 3", "Questão 2", "3.", "(2)", "I.2)".
    static let topLabel = try! NSRegularExpression(
        pattern: #"(?m)^[ \t]*(?:(?:Questão|Questao|Pergunta|Exercício|Exercicio|Problema|Question|Exercise|Problem)\s+\d{1,2}\b|[IVX]+\.\d+\)|\(?\d{1,2}[\.\)])"#
    )

    private static func startsQuestion(_ text: String) -> Bool {
        topLabel.firstMatch(in: text, range: NSRange(location: 0, length: min((text as NSString).length, 40))) != nil
    }

    // MARK: Blocks (web pages)

    private static func questionBlock(around element: AXUIElement) -> (text: String, frame: CGRect, hasImage: Bool)? {
        let screen = NSScreen.main?.frame.size ?? CGSize(width: 1440, height: 900)
        var current: AXUIElement? = element
        var best: (text: String, frame: CGRect, hasImage: Bool)?
        var bestNode: AXUIElement?
        // Climb while the text is too short to be a question, stopping before
        // a container that is most of the window.
        for _ in 0..<12 {
            guard let node = current else { break }
            let role = string(node, kAXRoleAttribute) ?? ""
            if ["AXWindow", "AXApplication", "AXScrollArea"].contains(role) { break }
            let (text, hasImage) = collectText(node)
            if let frame = frame(of: node), frame.height > screen.height * 0.85 || text.count > 3000 { break }
            if role != "AXWebArea", let frame = frame(of: node), text.count >= 12 {
                best = (text, frame, hasImage)
                bestNode = node
                if text.count >= 80, role == "AXGroup" || role == "AXSection" || role == "AXList" || role == "AXForm" { break }
            }
            if role == "AXWebArea" { break }
            current = parent(of: node)
        }
        guard var found = best else { return nil }
        // Web pages often lay a question out as siblings (its number, its
        // paragraphs, its figure, its options): widen to the siblings from the
        // question's number to the next one; with no number, only to the short
        // lines right after it (the options), never the whole page.
        if let node = bestNode, let parentNode = parent(of: node) {
            let siblings = children(of: parentNode)
            if siblings.count > 1, siblings.count < 3000, let index = siblings.firstIndex(where: { CFEqual($0, node) }) {
                let nodeFrame = Self.frame(of: node) ?? found.frame
                func nearby(_ element: AXUIElement) -> Bool {
                    guard let frame = Self.frame(of: element), frame.width > 0, frame.height > 0 else { return false }
                    return abs(frame.midY - nodeFrame.midY) < 700
                }
                var first = index, last = index
                if let label = stride(from: index, through: max(0, index - 15), by: -1).first(where: { startsQuestion(collectText(siblings[$0]).0) }) {
                    first = label
                    while last + 1 < siblings.count, last - index < 15, nearby(siblings[last + 1]), !startsQuestion(collectText(siblings[last + 1]).0) { last += 1 }
                } else {
                    while last + 1 < siblings.count, last - index < 6, nearby(siblings[last + 1]) {
                        let next = collectText(siblings[last + 1]).0
                        if next.count > 140 || next.hasSuffix("?") { break }
                        last += 1
                    }
                }
                if first != index || last != index {
                    var texts: [String] = [], frame = CGRect.null, hasImage = false
                    for sibling in siblings[first...last] where nearby(sibling) || CFEqual(sibling, node) {
                        // A lone link or button next to the question ("Ver Resposta") isn't part of it.
                        if ["AXLink", "AXButton"].contains(string(sibling, kAXRoleAttribute) ?? "") { continue }
                        let (text, image) = collectText(sibling)
                        if !text.isEmpty { texts.append(text) }
                        if image || (string(sibling, kAXRoleAttribute) == "AXImage" && text.isEmpty) { hasImage = true }
                        if let siblingFrame = Self.frame(of: sibling), siblingFrame.width > 0 { frame = frame.union(siblingFrame) }
                    }
                    let text = texts.joined(separator: "\n")
                    if text.count >= found.text.count, text.count <= 4000, !frame.isNull {
                        found = (text, frame, hasImage || found.hasImage)
                    }
                }
            }
        }
        return found
    }

    /// The text of an element and what's inside it, in reading order; the
    /// spoken or written form of maths (MathJax), and whether it has pictures.
    private static func collectText(_ root: AXUIElement) -> (String, Bool) {
        var pieces: [String] = []
        var hasImage = false
        var visited = 0
        func walk(_ node: AXUIElement, depth: Int) {
            guard visited < 600, depth < 14 else { return }
            visited += 1
            let role = string(node, kAXRoleAttribute) ?? ""
            switch role {
            case "AXButton", "AXPopUpButton", "AXCheckBox", "AXRadioButton":
                // "Ver Resposta", "Check": controls, not the question.
                return
            case "AXStaticText", "AXTextArea", "AXTextField", "AXHeading":
                if let value = string(node, kAXValueAttribute), !value.isEmpty { pieces.append(value) }
                if role != "AXHeading" { return }
            case "AXImage":
                var description = string(node, kAXDescriptionAttribute) ?? string(node, kAXTitleAttribute) ?? ""
                // Chrome's placeholder for an image with no description.
                if description.localizedCaseInsensitiveContains("image description") { description = "" }
                // An image of an equation usually has its formula as text; a figure doesn't.
                if description.isEmpty || description.count > 120 { hasImage = true } else { pieces.append(description) }
                return
            case "AXMath", "AXMathRoot":
                if let description = string(node, kAXDescriptionAttribute) ?? string(node, kAXValueAttribute) {
                    pieces.append(description)
                    return
                }
            default:
                break
            }
            for child in children(of: node) { walk(child, depth: depth + 1) }
        }
        walk(root, depth: 0)
        let text = pieces.joined(separator: " ")
            .replacingOccurrences(of: "[ \t]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (text, hasImage)
    }

    // MARK: Small helpers

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        if let text = value as? String { return text }
        if let attributed = value as? NSAttributedString { return attributed.string }
        return nil
    }

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success else { return [] }
        return (value as? [AXUIElement]) ?? []
    }

    private static func parent(of element: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXParentAttribute as CFString, &value) == .success, let value else { return nil }
        return (value as! AXUIElement)
    }

    static func frame(of element: AXUIElement) -> CGRect? {
        var positionRef: CFTypeRef?, sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &positionRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let positionRef, let sizeRef
        else { return nil }
        var position = CGPoint.zero, size = CGSize.zero
        AXValueGetValue(positionRef as! AXValue, .cgPoint, &position)
        AXValueGetValue(sizeRef as! AXValue, .cgSize, &size)
        return CGRect(origin: position, size: size)
    }
}
