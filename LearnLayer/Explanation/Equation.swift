//
//  Equation.swift
//  LearnLayer
//

import PDFKit

/// An equation the student clicked, cut out of the page.
struct Equation {
    let pageIndex: Int
    /// Bounds on the page, in PDF points (origin bottom-left).
    let boundsOnPage: CGRect
    let image: NSImage

    init(page: PDFPage, pageIndex: Int, bounds: CGRect) {
        self.pageIndex = pageIndex
        self.boundsOnPage = bounds
        self.image = NSImage(size: bounds.size, flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.setFillColor(.white)
            context.fill(CGRect(origin: .zero, size: bounds.size))
            context.translateBy(x: -bounds.minX, y: -bounds.minY)
            page.draw(with: .mediaBox, to: context)
            return true
        }
    }
}

/// Fixed test zones until real equation detection arrives (roadmap step 6).
/// They match the equation in Resources/Sample.pdf.
enum TestEquationZones {
    static let zones: [(pageIndex: Int, bounds: CGRect)] = [
        (0, CGRect(x: 190, y: 540, width: 215, height: 42)),
    ]

    static func zone(onPage pageIndex: Int, containing point: CGPoint) -> CGRect? {
        zones.first { $0.pageIndex == pageIndex && $0.bounds.contains(point) }?.bounds
    }
}
