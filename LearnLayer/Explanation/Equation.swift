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

extension Equation {
    /// Where `target` sits inside the equation when it is drawn at `size`
    /// (origin top-left), or nil if the equation has no such piece.
    func rect(of target: String, in size: CGSize) -> CGRect? {
        guard let onPage = TestEquationZones.targets[target], boundsOnPage.contains(onPage) else { return nil }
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

/// Fixed test zones until real equation detection arrives (roadmap step 6).
/// They match the equation in Resources/Sample.pdf.
enum TestEquationZones {
    static let zones: [(pageIndex: Int, bounds: CGRect)] = [
        (0, CGRect(x: 190, y: 540, width: 215, height: 42)),
    ]

    /// Where each markable piece of the test equation sits on the page (PDF points).
    static let targets: [String: CGRect] = [
        "a": CGRect(x: 368.5, y: 549, width: 12.5, height: 16.5),
        "½at²": CGRect(x: 353.5, y: 549, width: 40.2, height: 24),
    ]

    static func zone(onPage pageIndex: Int, containing point: CGPoint) -> CGRect? {
        zones.first { $0.pageIndex == pageIndex && $0.bounds.contains(point) }?.bounds
    }
}
