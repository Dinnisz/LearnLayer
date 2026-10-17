//
//  SpaceGeometry.swift
//  LearnLayer
//

import Foundation

struct Vector3: Equatable {
    var x, y, z: Double

    init(_ x: Double, _ y: Double, _ z: Double) { self.x = x; self.y = y; self.z = z }

    init?(_ values: [Double]) {
        guard values.count == 3, values.allSatisfy(\.isFinite) else { return nil }
        self.init(values[0], values[1], values[2])
    }

    static func + (a: Vector3, b: Vector3) -> Vector3 { Vector3(a.x + b.x, a.y + b.y, a.z + b.z) }
    static func - (a: Vector3, b: Vector3) -> Vector3 { Vector3(a.x - b.x, a.y - b.y, a.z - b.z) }
    static func * (a: Vector3, k: Double) -> Vector3 { Vector3(a.x * k, a.y * k, a.z * k) }
    func dot(_ b: Vector3) -> Double { x * b.x + y * b.y + z * b.z }
    func cross(_ b: Vector3) -> Vector3 { Vector3(y * b.z - z * b.y, z * b.x - x * b.z, x * b.y - y * b.x) }
    var length: Double { dot(self).squareRoot() }
    subscript(axis: Int) -> Double { axis == 0 ? x : axis == 1 ? y : z }
}

/// A rectangular box [ABCDEFGH] named as Portuguese exams name it: B on Oy,
/// A on Ox, and BA, BG, BC its three edges, so F = A + BG, D = A + BC,
/// H = G + BC and E = F + BC. Any corners given, and a line named through D
/// and H, are linear in the unknowns (B's y, A's x, BG and BC); the right
/// angles between the edges settle what those leave open.
enum BoxCompletion {
    /// Each corner as B + a·BA + b·BG + c·BC.
    static let corners: [(name: String, a: Double, b: Double, c: Double)] = [
        ("B", 0, 0, 0), ("A", 1, 0, 0), ("G", 0, 1, 0), ("C", 0, 0, 1),
        ("F", 1, 1, 0), ("D", 1, 0, 1), ("H", 0, 1, 1), ("E", 1, 1, 1),
    ]

    /// The edges of the box, by corner names.
    static let edges = ["BA", "AF", "FG", "GB", "CD", "DE", "EH", "HC", "BC", "AD", "FE", "GH"]

    /// All eight corners, or nil when the corners given (and `edgeDH`, the
    /// direction of a line through D and H) fit no box under this naming, or
    /// leave it free. When two boxes fit, the one with the most even edges is
    /// returned: the data cannot tell them apart, and that is the one an exam draws.
    static func complete(_ given: [String: Vector3], edgeDH: Vector3? = nil) -> [String: Vector3]? {
        let known = corners.filter { given[$0.name] != nil }
        guard !known.isEmpty else { return nil }
        let scale = max(1, given.values.map { max(abs($0.x), abs($0.y), abs($0.z)) }.max() ?? 1)

        // Unknowns: [B.y, A.x, BG.x, BG.y, BG.z, BC.x, BC.y, BC.z]. BA = (A.x, −B.y, 0).
        var rows: [[Double]] = []
        var rhs: [Double] = []
        for corner in known {
            let p = given[corner.name]!
            rows.append([0, corner.a, corner.b, 0, 0, corner.c, 0, 0]); rhs.append(p.x)
            rows.append([1 - corner.a, 0, 0, corner.b, 0, 0, corner.c, 0]); rhs.append(p.y)
            rows.append([0, 0, 0, 0, corner.b, 0, 0, corner.c]); rhs.append(p.z)
        }
        // DH = BG − BA, parallel to the line: (BG − BA) × d = 0.
        if let d = edgeDH, d.length > 1e-9 {
            let n = d * (1 / d.length)
            // DH = (BG.x − A.x, BG.y + B.y, BG.z).
            rows.append([n.z, 0, 0, n.z, -n.y, 0, 0, 0]); rhs.append(0)
            rows.append([0, n.z, -n.z, 0, n.x, 0, 0, 0]); rhs.append(0)
            rows.append([-n.x, -n.y, n.y, -n.x, 0, 0, 0, 0]); rhs.append(0)
        }
        guard let (particular, free) = solve(rows, rhs, tolerance: 1e-6 * scale), free.count <= 2 else { return nil }

        func box(_ p: [Double]) -> (b: Vector3, ba: Vector3, bg: Vector3, bc: Vector3) {
            (Vector3(0, p[0], 0), Vector3(p[1], -p[0], 0), Vector3(p[2], p[3], p[4]), Vector3(p[5], p[6], p[7]))
        }
        func at(_ t: [Double]) -> [Double] {
            var p = particular
            for (index, direction) in free.enumerated() {
                for k in p.indices { p[k] += t[index] * direction[k] }
            }
            return p
        }
        func residuals(_ t: [Double]) -> [Double] {
            let e = box(at(t))
            return [e.ba.dot(e.bg), e.ba.dot(e.bc), e.bg.dot(e.bc)]
        }

        var candidates: [[Double]] = []
        switch free.count {
        case 0:
            candidates = [[]]
        case 1:
            // Each right angle is a quadratic in the one free parameter.
            var roots: [Double] = []
            var anyEquation = false
            for index in 0..<3 {
                let c = residuals([0])[index]
                let plus = residuals([1])[index], minus = residuals([-1])[index]
                let a = (plus + minus) / 2 - c, b = (plus - minus) / 2
                let size = max(abs(a), abs(b), abs(c), 1e-300)
                if abs(a) > 1e-12 * size {
                    anyEquation = true
                    let discriminant = b * b - 4 * a * c
                    guard discriminant >= -1e-9 * max(b * b, abs(4 * a * c), 1e-300) else { continue }
                    let root = max(0, discriminant).squareRoot()
                    roots += [(-b - root) / (2 * a), (-b + root) / (2 * a)]
                } else if abs(b) > 1e-12 * size {
                    anyEquation = true
                    roots.append(-c / b)
                }
            }
            guard anyEquation else { return nil }
            candidates = roots.map { [$0] }
        default:
            // Two free parameters, three right angles: Gauss–Newton from a grid.
            let reach = 4 * scale
            for i in 0...8 {
                for j in 0...8 {
                    var t = [reach * (Double(i) / 4 - 1), reach * (Double(j) / 4 - 1)]
                    for _ in 0..<60 {
                        let r = residuals(t)
                        let h = 1e-6 * scale
                        let ds = residuals([t[0] + h, t[1]]).enumerated().map { ($0.element - r[$0.offset]) / h }
                        let dt = residuals([t[0], t[1] + h]).enumerated().map { ($0.element - r[$0.offset]) / h }
                        let a11 = zip(ds, ds).map(*).reduce(0, +), a12 = zip(ds, dt).map(*).reduce(0, +)
                        let a22 = zip(dt, dt).map(*).reduce(0, +)
                        let g1 = zip(ds, r).map(*).reduce(0, +), g2 = zip(dt, r).map(*).reduce(0, +)
                        let determinant = a11 * a22 - a12 * a12
                        guard abs(determinant) > 1e-300 else { break }
                        let step = [(a22 * g1 - a12 * g2) / determinant, (a11 * g2 - a12 * g1) / determinant]
                        t = [t[0] - step[0], t[1] - step[1]]
                        if abs(step[0]) + abs(step[1]) < 1e-13 * scale { break }
                    }
                    candidates.append(t)
                }
            }
        }

        /// The right angles pin `t` down: no direction of the free parameters
        /// keeps all three, so the box is not one of a family.
        func isolated(_ t: [Double]) -> Bool {
            guard t.count == 2 else { return true }
            let h = 1e-5 * scale
            let r0 = residuals(t)
            let ds = residuals([t[0] + h, t[1]]).enumerated().map { ($0.element - r0[$0.offset]) / h }
            let dt = residuals([t[0], t[1] + h]).enumerated().map { ($0.element - r0[$0.offset]) / h }
            let a11 = zip(ds, ds).map(*).reduce(0, +), a12 = zip(ds, dt).map(*).reduce(0, +)
            let a22 = zip(dt, dt).map(*).reduce(0, +)
            let trace = a11 + a22
            guard trace > 1e-300 else { return false }
            return (a11 * a22 - a12 * a12) / (trace * trace) > 1e-8
        }

        var boxes: [(b: Vector3, ba: Vector3, bg: Vector3, bc: Vector3)] = []
        for t in candidates where isolated(t) {
            let e = box(at(t))
            let lengths = [e.ba.length, e.bg.length, e.bc.length]
            guard lengths.allSatisfy({ $0 > 1e-3 * scale && $0.isFinite }) else { continue }
            let right = abs(e.ba.dot(e.bg)) <= 1e-6 * lengths[0] * lengths[1]
                && abs(e.ba.dot(e.bc)) <= 1e-6 * lengths[0] * lengths[2]
                && abs(e.bg.dot(e.bc)) <= 1e-6 * lengths[1] * lengths[2]
            guard right else { continue }
            let same = boxes.contains { other in
                (other.b - e.b).length + (other.ba - e.ba).length + (other.bg - e.bg).length + (other.bc - e.bc).length < 1e-6 * scale
            }
            if !same { boxes.append(e) }
        }
        func unevenness(_ e: (b: Vector3, ba: Vector3, bg: Vector3, bc: Vector3)) -> Double {
            let lengths = [e.ba.length, e.bg.length, e.bc.length]
            return lengths.max()! / lengths.min()!
        }
        guard let chosen = boxes.min(by: { unevenness($0) < unevenness($1) }) else { return nil }
        var result: [String: Vector3] = [:]
        for corner in corners {
            result[corner.name] = chosen.b + chosen.ba * corner.a + chosen.bg * corner.b + chosen.bc * corner.c
        }
        return result
    }

    /// A solution of `rows · p = rhs` and a basis of the directions left free,
    /// or nil when the equations contradict each other.
    static func solve(_ rows: [[Double]], _ rhs: [Double], tolerance: Double) -> (particular: [Double], free: [[Double]])? {
        guard let width = rows.first?.count else { return nil }
        var matrix = zip(rows, rhs).map { $0 + [$1] }
        var pivots: [Int] = []
        var row = 0
        for column in 0..<width where row < matrix.count {
            guard let best = (row..<matrix.count).max(by: { abs(matrix[$0][column]) < abs(matrix[$1][column]) }),
                  abs(matrix[best][column]) > 1e-9 else { continue }
            matrix.swapAt(row, best)
            let pivot = matrix[row][column]
            matrix[row] = matrix[row].map { $0 / pivot }
            for other in matrix.indices where other != row {
                let factor = matrix[other][column]
                if factor != 0 { matrix[other] = zip(matrix[other], matrix[row]).map { $0 - factor * $1 } }
            }
            pivots.append(column)
            row += 1
        }
        for rest in row..<matrix.count where abs(matrix[rest][width]) > tolerance { return nil }
        var particular = Array(repeating: 0.0, count: width)
        for (index, column) in pivots.enumerated() { particular[column] = matrix[index][width] }
        var free: [[Double]] = []
        for column in 0..<width where !pivots.contains(column) {
            var direction = Array(repeating: 0.0, count: width)
            direction[column] = 1
            for (index, pivot) in pivots.enumerated() { direction[pivot] = -matrix[index][column] }
            free.append(direction)
        }
        return (particular, free)
    }
}
