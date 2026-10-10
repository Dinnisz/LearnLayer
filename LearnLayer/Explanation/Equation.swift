//
//  Equation.swift
//  LearnLayer
//

import CoreImage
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
    /// The equation's ink only, in white on a transparent background, so it
    /// can sit straight on the darkened page.
    let image: NSImage
    /// The largest empty area at the bottom left of the block (beside a figure
    /// drawn at the right, under the text), in unit coordinates with the
    /// origin top-left; nil when there is none.
    let openArea: CGRect?

    init(page: PDFPage, pageIndex: Int, bounds: CGRect, text: String, context: String) {
        self.page = page
        self.pageIndex = pageIndex
        self.boundsOnPage = bounds
        self.text = text
        self.context = context
        self.image = Self.whiteInk(of: page, in: bounds)
        self.openArea = Self.openArea(in: image)
    }

    /// Scans a small copy of the ink: for each row, where the first ink is
    /// from the left; keeps the tallest-times-widest empty corner at the bottom.
    private static func openArea(in image: NSImage) -> CGRect? {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let width = max(1, cgImage.width / 4), height = max(1, cgImage.height / 4)
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue
        ), let data = context.data else { return nil }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = data.bindMemory(to: UInt8.self, capacity: width * height)
        // Memory row 0 is the top of the image.
        var bestArea = 0, best: (top: Int, width: Int)?
        var emptyWidth = width
        for row in stride(from: height - 1, through: 0, by: -1) {
            var first = 0
            while first < emptyWidth, pixels[row * width + first] < 64 { first += 1 }
            emptyWidth = first
            let area = emptyWidth * (height - row)
            if row > 0, area > bestArea { bestArea = area; best = (row, emptyWidth) }
        }
        guard let best, best.width > width / 4 else { return nil }
        return CGRect(x: 0, y: CGFloat(best.top) / CGFloat(height),
                      width: CGFloat(best.width) / CGFloat(width),
                      height: CGFloat(height - best.top) / CGFloat(height))
    }

    /// Renders the page area at high resolution, then turns dark ink into
    /// opaque white and the paper into transparency.
    private static func whiteInk(of page: PDFPage, in bounds: CGRect) -> NSImage {
        let scale: CGFloat = 4
        let width = Int((bounds.width * scale).rounded(.up))
        let height = Int((bounds.height * scale).rounded(.up))
        guard let bitmap = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return NSImage(size: bounds.size) }
        bitmap.setFillColor(.white)
        bitmap.fill(CGRect(x: 0, y: 0, width: width, height: height))
        bitmap.scaleBy(x: scale, y: scale)
        bitmap.translateBy(x: -bounds.minX, y: -bounds.minY)
        page.draw(with: .mediaBox, to: bitmap)

        guard let rendered = bitmap.makeImage() else { return NSImage(size: bounds.size) }
        let ink = CIImage(cgImage: rendered)
            .applyingFilter("CIColorInvert")
            .applyingFilter("CIMaskToAlpha")
        guard let output = CIContext().createCGImage(ink, from: ink.extent) else { return NSImage(size: bounds.size) }
        return NSImage(cgImage: output, size: bounds.size)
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
