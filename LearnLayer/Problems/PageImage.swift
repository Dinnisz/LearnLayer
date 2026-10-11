//
//  PageImage.swift
//  LearnLayer
//

import AppKit
import PDFKit

/// A picture of part of a page, sent with a question so the model sees its
/// figure (a circuit, a graph, a table) and not only the text.
enum PageImage {
    /// JPEG of `rect` on `page` (PDF points), widened to the page's width so a
    /// figure beside the text is included. At most `maxPixels` on a side.
    static func jpeg(of rect: CGRect, on page: PDFPage, maxPixels: CGFloat = 1600) -> Data? {
        let media = page.bounds(for: .mediaBox)
        let region = CGRect(x: media.minX, y: rect.minY - 12, width: media.width, height: rect.height + 24).intersection(media)
        guard region.width > 0, region.height > 0 else { return nil }
        let scale = min(2, maxPixels / max(region.width, region.height))
        let width = Int(region.width * scale), height = Int(region.height * scale)
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.setFillColor(.white)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -region.minX, y: -region.minY)
        page.draw(with: .mediaBox, to: context)
        guard let image = context.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.7])
    }
}
