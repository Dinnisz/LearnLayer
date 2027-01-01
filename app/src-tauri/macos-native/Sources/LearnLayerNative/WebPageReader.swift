// A web page's text as its accessibility tree gives it, piece by piece: each run of text with its place, the block it
// stands in, and what it is (a heading, a list's number, an option's button, an exponent, a formula). The block reader
// of `AccessibilityReader` joins everything under one element in a single line, so a page whose questions are not in
// boxes of their own came as one question, without its exponents and fractions (live, Safari, 2027-01-01). Which pieces
// are the question is decided in TypeScript (`core/anywhere/webPage.ts`), where it is tested.

import ApplicationServices
import Foundation

enum WebPageReader {
    /// How far above and below the click the page is read, in points: a question and its neighbours, never a long page.
    private static let above: CGFloat = 1400
    private static let below: CGFloat = 1800
    private static let maxVisited = 2500

    private static let attributes = [
        kAXRoleAttribute, kAXSubroleAttribute, kAXValueAttribute, kAXDescriptionAttribute, kAXTitleAttribute, "AXFrame", kAXChildrenAttribute,
    ] as CFArray

    private struct Element {
        var role = "", subrole = "", value = "", description = "", title = ""
        var frame = CGRect.zero
        var children: [AXUIElement] = []
    }

    /// Everything needed of an element in one message to the browser.
    private static func look(_ element: AXUIElement) -> Element {
        var found = Element()
        var values: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(element, attributes, AXCopyMultipleAttributeOptions(), &values) == .success,
              let list = values as? [AnyObject], list.count == 7
        else { return found }
        found.role = list[0] as? String ?? ""
        found.subrole = list[1] as? String ?? ""
        found.value = list[2] as? String ?? ""
        found.description = list[3] as? String ?? ""
        found.title = list[4] as? String ?? ""
        if CFGetTypeID(list[5]) == AXValueGetTypeID() { AXValueGetValue(list[5] as! AXValue, .cgRect, &found.frame) }
        found.children = list[6] as? [AXUIElement] ?? []
        return found
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private static func element(_ owner: AXUIElement, _ name: String) -> AXUIElement? {
        guard let value = attribute(owner, name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    /// The page `element` is in: the outermost web area stops at a frame's own (an embedded quiz is a page by itself).
    private static func webArea(of start: AXUIElement) -> AXUIElement? {
        var current: AXUIElement? = start
        for _ in 0..<80 {
            guard let node = current else { return nil }
            let role = attribute(node, kAXRoleAttribute) as? String
            if role == "AXWebArea" { return node }
            if role == "AXWindow" || role == "AXApplication" { return nil }
            current = element(node, kAXParentAttribute)
        }
        return nil
    }

    static func page(around start: AXUIElement, at point: CGPoint, scale: Double) -> [String: Any]? {
        guard let area = webArea(of: start) else { return nil }
        var pieces: [[String: Any]] = []
        var visited = 0
        var lastBlock = 0
        var block = 0
        func newBlock() {
            lastBlock += 1
            block = lastBlock
        }
        func add(_ text: String, _ kind: String, _ frame: CGRect, _ path: [Int], _ extra: [String: Any] = [:]) {
            var piece: [String: Any] = ["text": text, "kind": kind, "frame": pixelRect(frame, scale: scale), "block": block, "path": path]
            piece.merge(extra) { _, new in new }
            pieces.append(piece)
        }
        func walk(_ node: AXUIElement, _ path: [Int], _ context: [String: Any], _ depth: Int) {
            guard visited < maxVisited, depth < 60 else { return }
            visited += 1
            let it = look(node)
            // Far from the click: neither it nor what is in it. A box with no size (`display: contents`) says nothing.
            if it.frame.height > 0, it.frame.maxY < point.y - above || it.frame.minY > point.y + below { return }
            switch it.role {
            case "AXStaticText":
                if !it.value.isEmpty { add(it.value, "text", it.frame, path, context) }
                return
            case "AXListMarker":
                add(it.value.isEmpty ? it.description : it.value, "marker", it.frame, path, context)
                return
            case "AXImage":
                add(it.description.isEmpty ? it.title : it.description, "image", it.frame, path, context)
                return
            case "AXRadioButton", "AXCheckBox":
                add(it.title.isEmpty ? it.description : it.title, "choice", it.frame, path, context)
                return
            case "AXButton", "AXPopUpButton", "AXMenuButton":
                newBlock()
                add(it.title.isEmpty ? it.description : it.title, "button", it.frame, path, context)
                newBlock()
                return
            case "AXTextField", "AXTextArea", "AXComboBox", "AXSecureTextField":
                // What the student typed is theirs, not the question's: only that there is a field here.
                add("", "field", it.frame, path, context)
                return
            case "AXTable":
                // By its rows: the children give each cell again by column.
                let rows = attribute(node, kAXRowsAttribute) as? [AXUIElement] ?? []
                guard !rows.isEmpty else { break }
                for (index, row) in rows.prefix(60).enumerated() {
                    newBlock()
                    for (column, cell) in look(row).children.prefix(20).enumerated() {
                        walk(cell, path + [lastBlock], context.merging(["row": index, "column": column]) { _, new in new }, depth + 1)
                    }
                }
                newBlock()
                return
            default:
                break
            }
            if it.subrole == "AXDocumentMath" {
                add("", "math", it.frame, path, context.merging(["math": math(node, 0, &visited)]) { _, new in new })
                return
            }
            var inner = context
            if it.role == "AXHeading" { inner["heading"] = true }
            if it.role == "AXLink" { inner["link"] = true }
            if it.subrole == "AXSuperscriptStyleGroup" { inner["script"] = "sup" }
            if it.subrole == "AXSubscriptStyleGroup" { inner["script"] = "sub" }
            // A cell's text stays in its row's block; what is inside a line (an exponent, a link, code, the box MathJax
            // puts around a formula) in its line's.
            let inline = it.role == "AXLink" || it.subrole == "AXApplicationGroup" || it.subrole.hasSuffix("StyleGroup") || context["row"] != nil
            if inline {
                for child in it.children { walk(child, path, inner, depth + 1) }
            } else {
                newBlock()
                let here = path + [lastBlock]
                for child in it.children { walk(child, here, inner, depth + 1) }
                newBlock()
            }
        }
        walk(area, [], [:], 0)
        return pieces.isEmpty ? nil : ["pieces": pieces]
    }

    /// A formula's tree: what each part is, its text when it is a symbol, and its parts by name where their order does
    /// not say which is which (a base with its exponent, a root with its index).
    private static func math(_ node: AXUIElement, _ depth: Int, _ visited: inout Int) -> [String: Any] {
        visited += 1
        let it = look(node)
        if it.role == "AXStaticText" { return ["text": it.value] }
        guard depth < 24, visited < maxVisited else { return ["text": ""] }
        var found: [String: Any] = ["kind": it.subrole.replacingOccurrences(of: "AXMath", with: "")]
        let named: [String: [(String, String)]] = [
            "AXMathFraction": [("numerator", "AXMathFractionNumerator"), ("denominator", "AXMathFractionDenominator")],
            "AXMathSubscriptSuperscript": [("base", "AXMathBase"), ("sub", "AXMathSubscript"), ("sup", "AXMathSuperscript")],
            "AXMathUnderOver": [("base", "AXMathBase"), ("under", "AXMathUnder"), ("over", "AXMathOver")],
            "AXMathRoot": [("index", "AXMathRootIndex")],
        ]
        var parts: [String: Any] = [:]
        for (name, key) in named[it.subrole] ?? [] {
            if let part = element(node, key) { parts[name] = math(part, depth + 1, &visited) }
        }
        if !parts.isEmpty { found["parts"] = parts }
        if parts.isEmpty || it.subrole == "AXMathRoot" { found["children"] = it.children.map { math($0, depth + 1, &visited) } }
        return found
    }
}
