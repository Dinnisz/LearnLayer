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
    /// figure beside the text is included, and by `margin` above and below. At most `maxPixels` on a side.
    /// `acrossPage`: the strip of the page at `rect`'s height (context for the model); false, `rect` alone (a part
    /// of a grid, whose neighbour in the other column must not be read as its own).
    static func jpeg(of rect: CGRect, on page: PDFPage, maxPixels: CGFloat = 1600, margin: CGFloat = 12, acrossPage: Bool = true) -> Data? {
        let media = page.bounds(for: .mediaBox)
        let region = (acrossPage
            ? CGRect(x: media.minX, y: rect.minY - margin, width: media.width, height: rect.height + 2 * margin)
            : rect.insetBy(dx: -margin, dy: -margin)).intersection(media)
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

    /// A small JPEG for the question classifier. The solve call still gets the full crop.
    static func thumbnail(_ data: Data, maxPixels: CGFloat = 512) -> Data? {
        guard let source = NSBitmapImageRep(data: data), source.pixelsWide > 0, source.pixelsHigh > 0,
              let cgImage = source.cgImage else { return nil }
        let scale = min(1, maxPixels / CGFloat(max(source.pixelsWide, source.pixelsHigh)))
        let width = max(1, Int((CGFloat(source.pixelsWide) * scale).rounded()))
        let height = max(1, Int((CGFloat(source.pixelsHigh) * scale).rounded()))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .low
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let image = context.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.45])
    }

    /// `data` at most `maxPixels` on its long side, as a JPEG at `quality`; the same bytes when it already fits
    /// (or is not a picture), so nothing is encoded twice.
    static func fitted(_ data: Data, maxPixels: CGFloat, quality: CGFloat) -> Data {
        guard let source = NSBitmapImageRep(data: data), source.pixelsWide > 0, source.pixelsHigh > 0,
              CGFloat(max(source.pixelsWide, source.pixelsHigh)) > maxPixels, let cgImage = source.cgImage else { return data }
        let scale = maxPixels / CGFloat(max(source.pixelsWide, source.pixelsHigh))
        let width = max(1, Int((CGFloat(source.pixelsWide) * scale).rounded()))
        let height = max(1, Int((CGFloat(source.pixelsHigh) * scale).rounded()))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return data }
        // Small print must stay legible to the model.
        context.interpolationQuality = .high
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let image = context.makeImage(),
              let jpeg = NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: quality])
        else { return data }
        return jpeg
    }
}
