//
//  MathTypesetCache.swift
//  LearnLayer
//

import AppKit

#if canImport(SwiftMath)
import SwiftMath

/// Typeset formula images reused across scroll frames and solution steps.
enum MathTypesetCache {
    struct Typeset {
        let image: NSImage
        /// From the top of the image down to the formula's baseline.
        let baseline: CGFloat
    }

    private static var cache: [String: Typeset] = [:]

    #if DEBUG
    static func resetForTests() { cache.removeAll() }
    #endif

    static func cacheKey(latex: String, fontSize: CGFloat, maxWidth: CGFloat) -> String {
        let widthKey = maxWidth > 1 ? String(format: "%.1f", maxWidth) : "0"
        return "\(fontSize)|\(widthKey)|\(latex)"
    }

    static func typeset(latex: String, fontSize: CGFloat, maxWidth: CGFloat = 0) -> Typeset? {
        let key = cacheKey(latex: latex, fontSize: fontSize, maxWidth: maxWidth)
        if let cached = cache[key] { return cached }
        guard let typeset = draw(latex: latex, fontSize: fontSize, maxWidth: maxWidth) else { return nil }
        cache[key] = typeset
        return typeset
    }

    private static func draw(latex: String, fontSize: CGFloat, maxWidth: CGFloat) -> Typeset? {
        MathSymbols.register()
        let label = MTMathUILabel(frame: .zero)
        label.fontSize = fontSize
        label.textColor = .white
        label.labelMode = .display
        label.textAlignment = .center
        label.latex = latex
        guard label.error == nil, label.mathList != nil else { return nil }
        var size = label.fittingSize
        guard size.width > 0, size.height > 0 else { return nil }
        let contentHeight = max(size.height, fontSize / 2)
        let bottomPad = fontSize * 0.08
        label.frame = CGRect(origin: .zero, size: CGSize(width: size.width, height: contentHeight))
        label.layout()
        guard let display = label.displayList else { return nil }
        var imageSize = CGSize(width: size.width, height: contentHeight + bottomPad)
        if maxWidth > 1, imageSize.width > maxWidth {
            let scale = maxWidth / imageSize.width
            imageSize = CGSize(width: maxWidth, height: imageSize.height * scale)
        }
        let image = NSImage(size: imageSize, flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.saveGState()
            if maxWidth > 1, size.width > maxWidth {
                let scale = maxWidth / size.width
                context.scaleBy(x: scale, y: scale)
            }
            display.draw(context)
            context.restoreGState()
            return true
        }
        let baselineScale = maxWidth > 1 && size.width > maxWidth ? maxWidth / size.width : 1
        return Typeset(image: image, baseline: (contentHeight - display.descent) * baselineScale)
    }
}
#endif
