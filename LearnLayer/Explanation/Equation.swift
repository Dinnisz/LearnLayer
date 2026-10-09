//
//  Equation.swift
//  LearnLayer
//

import PDFKit

/// An equation the student clicked, cut out of the page.
struct Equation {
    let page: PDFPage
    let pageIndex: Int
    /// Bounds on the page, in PDF points (origin bottom-left).
    let boundsOnPage: CGRect
    /// The equation as PDFKit reads it from the page's text.
    let text: String
    /// Text around the equation on the page, to give the tutor context.
    let context: String
    let image: NSImage

    init(page: PDFPage, pageIndex: Int, bounds: CGRect, text: String, context: String) {
        self.page = page
        self.pageIndex = pageIndex
        self.boundsOnPage = bounds
        self.text = text
        self.context = context
        self.image = NSImage(size: bounds.size, flipped: false) { _ in
            guard let cgContext = NSGraphicsContext.current?.cgContext else { return false }
            cgContext.setFillColor(.white)
            cgContext.fill(CGRect(origin: .zero, size: bounds.size))
            cgContext.translateBy(x: -bounds.minX, y: -bounds.minY)
            page.draw(with: .mediaBox, to: cgContext)
            return true
        }
    }

    /// Where `target` sits on the page: the first occurrence of the exact text
    /// inside the equation's bounds, trimmed to roughly the glyphs' height.
    func rectOnPage(of target: String) -> CGRect? {
        guard !target.isEmpty, let pageText = page.string.map({ $0 as NSString }) else { return nil }
        var searchRange = NSRange(location: 0, length: pageText.length)
        while true {
            let found = pageText.range(of: target, options: [.literal], range: searchRange)
            guard found.location != NSNotFound else { return nil }
            if let selection = page.selection(for: found) {
                let line = selection.bounds(for: page)
                if boundsOnPage.intersects(line) {
                    // Selection boxes span the whole line height; keep the part
                    // between the baseline and the top of the letters.
                    return CGRect(x: line.minX, y: line.minY + line.height * 0.2, width: line.width, height: line.height * 0.62)
                        .intersection(boundsOnPage)
                }
            }
            let next = found.location + max(found.length, 1)
            guard next < pageText.length else { return nil }
            searchRange = NSRange(location: next, length: pageText.length - next)
        }
    }

    /// Where `target` sits inside the equation when it is drawn at `size`
    /// (origin top-left), or nil if the equation has no such piece.
    func rect(of target: String, in size: CGSize) -> CGRect? {
        guard let onPage = rectOnPage(of: target) else { return nil }
        let scaleX = size.width / boundsOnPage.width
        let scaleY = size.height / boundsOnPage.height
        return CGRect(
            x: (onPage.minX - boundsOnPage.minX) * scaleX,
            y: (boundsOnPage.maxY - onPage.maxY) * scaleY,
            width: onPage.width * scaleX,
            height: onPage.height * scaleY
        )
    }
}
