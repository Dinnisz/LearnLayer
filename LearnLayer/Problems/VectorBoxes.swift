//
//  VectorBoxes.swift
//  LearnLayer
//

import CoreGraphics

extension VectorPage {
    /// Where the page draws something that is not text inside `region` (page points, y up): the drawn paths
    /// that touch one another, and the pictures. Rules and underlines (flat), a frame around the whole region
    /// and specks are not figures. Top to bottom, then left to right.
    func drawnBoxes(in region: CGRect) -> [CGRect] {
        guard !isRotated, !region.isNull, region.width > 4, region.height > 4 else { return [] }
        var boxes: [CGRect] = []
        for shape in shapes where shape.run == nil && !shape.isInvisible {
            let box = shape.bounds
            guard region.contains(CGPoint(x: box.midX, y: box.midY)) else { continue }
            // The region's own border, or the paper.
            if box.width > 0.95 * region.width && box.height > 0.5 * region.height { continue }
            boxes.append(box)
        }
        for image in images where image.intersects(region) { boxes.append(image.intersection(region)) }
        // Touching paths are one drawing (a wire, a resistor, its terminal).
        var clusters: [CGRect] = []
        for box in boxes {
            var merged = box
            var rest: [CGRect] = []
            for other in clusters {
                if other.insetBy(dx: -6, dy: -6).intersects(merged.insetBy(dx: -6, dy: -6)) { merged = merged.union(other) } else { rest.append(other) }
            }
            clusters = rest + [merged]
        }
        // Merging can make two clusters touch after the fact.
        var changed = true
        while changed {
            changed = false
            outer: for i in clusters.indices {
                for j in clusters.indices where j > i && clusters[i].insetBy(dx: -6, dy: -6).intersects(clusters[j].insetBy(dx: -6, dy: -6)) {
                    clusters[i] = clusters[i].union(clusters[j])
                    clusters.remove(at: j)
                    changed = true
                    break outer
                }
            }
        }
        return clusters
            .filter { $0.width >= 24 && $0.height >= 16 }
            .sorted { a, b in abs(a.maxY - b.maxY) > 12 ? a.maxY > b.maxY : a.minX < b.minX }
    }
}
