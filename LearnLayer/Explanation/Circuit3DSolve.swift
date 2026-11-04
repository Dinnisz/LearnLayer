//
//  Circuit3DSolve.swift
//  LearnLayer
//

import Foundation

/// The app's own DC analysis of a circuit's netlist (nodal analysis with the batteries as
/// ideal sources): the currents it draws and the resistance seen between two terminals,
/// so a drawn circuit is checked against the solution instead of trusted.
enum CircuitSolver {
    /// Wires, closed switches and coils (in DC) as a tiny resistance, so their current is known too.
    private static let shortOhms = 1e-6

    /// The resistance of each part in DC: nil for an open part (capacitor, open switch,
    /// current source), and no answer at all when a part needs a value it lacks.
    private static func resistance(_ part: CircuitSpec.Component, scale: Double) -> (open: Bool, ohms: Double?)? {
        switch part.kind {
        case .resistor, .lamp:
            guard let value = part.value, value.isFinite, value > 0 else { return nil }
            return (false, value)
        case .wire, .inductor:
            return (false, shortOhms * scale)
        case .switch:
            return part.isClosed ? (false, shortOhms * scale) : (true, nil)
        case .capacitor, .currentSource:
            return (true, nil)
        case .battery:
            return (false, nil)
        }
    }

    /// Solves G·x = b by Gaussian elimination with partial pivoting; nil when singular.
    static func solve(_ matrix: [[Double]], _ vector: [Double]) -> [Double]? {
        var a = matrix, b = vector
        let n = b.count
        let scale = a.flatMap { $0 }.map(abs).max() ?? 1
        for column in 0..<n {
            guard let pivot = (column..<n).max(by: { abs(a[$0][column]) < abs(a[$1][column]) }),
                  abs(a[pivot][column]) > scale * 1e-14 else { return nil }
            a.swapAt(column, pivot)
            b.swapAt(column, pivot)
            for row in (column + 1)..<n where a[row][column] != 0 {
                let factor = a[row][column] / a[column][column]
                for k in column..<n { a[row][k] -= factor * a[column][k] }
                b[row] -= factor * b[column]
            }
        }
        var x = [Double](repeating: 0, count: n)
        for row in stride(from: n - 1, through: 0, by: -1) {
            var sum = b[row]
            for k in (row + 1)..<n { sum -= a[row][k] * x[k] }
            x[row] = sum / a[row][row]
        }
        return x.allSatisfy(\.isFinite) ? x : nil
    }

    /// Node voltages (relative to `ground`) and battery currents, by modified nodal analysis.
    /// `inject` adds a test current into nodes; `sources` false turns batteries into shorts
    /// and current sources off (to see the resistance between terminals).
    private static func analyse(_ spec: CircuitSpec, ground: String, inject: [String: Double] = [:], sources: Bool = true)
        -> (voltages: [String: Double], batteryCurrents: [String: Double])? {
        let values = spec.components.compactMap { $0.kind == .resistor ? $0.value : nil }.filter { $0 > 0 }
        let scale = max(values.min() ?? 1, 1e-6)
        let others = spec.nodes.filter { $0 != ground }
        let index = Dictionary(uniqueKeysWithValues: others.enumerated().map { ($1, $0) })
        let batteries = spec.components.filter { $0.kind == .battery }
        let size = others.count + batteries.count
        guard size > 0 else { return nil }
        var g = [[Double]](repeating: [Double](repeating: 0, count: size), count: size)
        var rhs = [Double](repeating: 0, count: size)
        for (node, amps) in inject { if let i = index[node] { rhs[i] += amps } }
        for part in spec.components {
            let i = index[part.from], j = index[part.to]
            if part.kind == .battery {
                if !sources {
                    // A short in place of the source.
                    let conductance = 1 / (shortOhms * scale)
                    if let i { g[i][i] += conductance }
                    if let j { g[j][j] += conductance }
                    if let i, let j { g[i][j] -= conductance; g[j][i] -= conductance }
                }
                continue
            }
            if part.kind == .currentSource {
                guard sources else { continue }
                guard let amps = part.value, amps.isFinite else { return nil }
                // Drives `amps` from `from` through itself to `to`.
                if let i { rhs[i] -= amps }
                if let j { rhs[j] += amps }
                continue
            }
            guard let r = resistance(part, scale: scale) else { return nil }
            guard !r.open, let ohms = r.ohms else { continue }
            let conductance = 1 / ohms
            if let i { g[i][i] += conductance }
            if let j { g[j][j] += conductance }
            if let i, let j { g[i][j] -= conductance; g[j][i] -= conductance }
        }
        if sources {
            for (k, battery) in batteries.enumerated() {
                guard let volts = battery.value, volts.isFinite else { return nil }
                let row = others.count + k
                // V(to) − V(from) = volts; its current enters `to` from inside.
                if let j = index[battery.to] { g[row][j] += 1; g[j][row] -= 1 }
                if let i = index[battery.from] { g[row][i] -= 1; g[i][row] += 1 }
                rhs[row] = volts
            }
        } else {
            for k in batteries.indices { g[others.count + k][others.count + k] = 1 }
        }
        guard let x = solve(g, rhs) else { return nil }
        var voltages = [ground: 0.0]
        for (node, i) in index { voltages[node] = x[i] }
        var currents: [String: Double] = [:]
        for (k, battery) in batteries.enumerated() { currents[battery.id] = sources ? -x[others.count + k] : 0 }
        return (voltages, currents)
    }

    /// The DC current through every part, from `from` to `to` (a battery's from − to +, so
    /// positive when it drives current out of +); nil when the netlist can't be solved.
    static func currents(_ spec: CircuitSpec) -> [String: Double]? {
        guard let ground = spec.components.first(where: { $0.kind == .battery })?.from ?? spec.nodes.first,
              let solved = analyse(spec, ground: ground) else { return nil }
        let values = spec.components.compactMap { $0.kind == .resistor ? $0.value : nil }.filter { $0 > 0 }
        let scale = max(values.min() ?? 1, 1e-6)
        var result: [String: Double] = [:]
        for part in spec.components {
            switch part.kind {
            case .battery:
                // Through the source from − to +.
                result[part.id] = -(solved.batteryCurrents[part.id] ?? 0)
            case .currentSource:
                result[part.id] = part.value ?? 0
            default:
                guard let r = resistance(part, scale: scale) else { return nil }
                if r.open { result[part.id] = 0; continue }
                let drop = (solved.voltages[part.from] ?? 0) - (solved.voltages[part.to] ?? 0)
                result[part.id] = drop / (r.ohms ?? 1)
            }
        }
        return result.values.allSatisfy(\.isFinite) ? result : nil
    }

    /// V(a) − V(b) with the terminals open, sources on; nil without a source or a solution.
    static func openCircuitVoltage(_ spec: CircuitSpec, between a: String, and b: String) -> Double? {
        guard spec.components.contains(where: { $0.kind == .battery || $0.kind == .currentSource }),
              spec.nodes.contains(a), spec.nodes.contains(b),
              let solved = analyse(spec, ground: b), let volts = solved.voltages[a], volts.isFinite else { return nil }
        return volts
    }

    /// The resistance seen between two nodes, sources turned off; nil when they aren't joined.
    static func equivalentResistance(_ spec: CircuitSpec, between a: String, and b: String) -> Double? {
        guard spec.nodes.contains(a), spec.nodes.contains(b), a != b,
              let solved = analyse(spec, ground: b, inject: [a: 1], sources: false),
              let volts = solved.voltages[a], volts.isFinite, volts > 0 else { return nil }
        // Open terminals with no path between them show up as an enormous value.
        return volts < 1e12 ? volts : nil
    }
}

/// A drawn circuit against the solution's answer: kept, corrected (values written in kΩ
/// as plain numbers), or refused, so the figure never shows a different circuit.
enum CircuitCheck {
    enum Verdict: Equatable {
        /// Nothing in the answer to check against, or it matches.
        case keep
        /// Every resistance was off by the same power of a thousand.
        case rescaled(Double)
        /// The one source points the other way from the answer's Thévenin voltage.
        case flipSource
        case refuse
    }

    /// Ohm values written in an answer ("R_ab = 3 kΩ", "21/13 kΩ", "3\,\text{k}\Omega"), in ohms.
    static func ohms(in answer: String) -> [Double] {
        var text = answer
        for (from, to) in [("\\Omega", "Ω"), ("\\,", " "), ("\\text{", ""), ("\\mathrm{", ""), ("{", ""), ("}", ""), ("−", "-")] {
            text = text.replacingOccurrences(of: from, with: to)
        }
        text = TextNormalizer.mathLettersToPlain(text)
        let pattern = #"(-?\d+(?:[.,]\d+)?)(?:\s*/\s*(\d+(?:[.,]\d+)?))?\s*(k|K|M|m)?\s*(?:Ω|ohms?\b)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            func group(_ i: Int) -> String? { Range(match.range(at: i), in: text).map { String(text[$0]) } }
            guard var value = group(1).flatMap({ Double($0.replacingOccurrences(of: ",", with: ".")) }) else { return nil }
            if let denominator = group(2).flatMap({ Double($0.replacingOccurrences(of: ",", with: ".")) }) {
                guard denominator != 0 else { return nil }
                value /= denominator
            }
            switch group(3) {
            case "k", "K": value *= 1e3
            case "M": value *= 1e6
            case "m": value *= 1e-3
            default: break
            }
            return value
        }
    }

    static func agree(_ a: Double, _ b: Double) -> Bool { abs(a - b) <= 0.01 * max(abs(a), abs(b)) + 1e-9 }

    /// Volt values in an answer ("V_Th = −3 V", "9\,\text{V}"), in volts.
    static func volts(in answer: String) -> [Double] {
        var text = answer
        for (from, to) in [("\\,", " "), ("\\text{", ""), ("\\mathrm{", ""), ("{", ""), ("}", ""), ("−", "-")] {
            text = text.replacingOccurrences(of: from, with: to)
        }
        text = TextNormalizer.mathLettersToPlain(text)
        guard let regex = try? NSRegularExpression(pattern: #"(-?\s*\d+(?:[.,]\d+)?)\s*(k|m)?\s*V\b"#) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard let range = Range(match.range(at: 1), in: text),
                  var value = Double(text[range].replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: ".")) else { return nil }
            if let prefix = Range(match.range(at: 2), in: text).map({ String(text[$0]) }) { value *= prefix == "k" ? 1e3 : 1e-3 }
            return value
        }
    }

    /// With terminals, the resistance between them must be one the answer gives.
    static func verdict(_ spec: CircuitSpec, answer: String) -> Verdict {
        guard let terminals = spec.terminals, terminals.count == 2 else { return .keep }
        let written = ohms(in: answer)
        guard !written.isEmpty else { return .keep }
        guard let measured = CircuitSolver.equivalentResistance(spec, between: terminals[0], and: terminals[1]) else { return .refuse }
        var verdict: Verdict = .refuse
        if written.contains(where: { agree($0, measured) }) {
            verdict = .keep
        } else if let factor = [1e3, 1e6, 1e-3].first(where: { factor in written.contains { agree($0, measured * factor) } }) {
            verdict = .rescaled(factor)
        }
        guard verdict != .refuse else { return .refuse }
        // A Thévenin voltage in the answer must be the one between the terminals.
        let voltages = volts(in: answer)
        guard !voltages.isEmpty, case .keep = verdict,
              let open = CircuitSolver.openCircuitVoltage(spec, between: terminals[0], and: terminals[1]) else { return verdict }
        if voltages.contains(where: { agree($0, open) }) { return verdict }
        let sources = spec.components.filter { $0.kind == .battery || $0.kind == .currentSource }
        if sources.count == 1, voltages.contains(where: { agree($0, -open) }) { return .flipSource }
        return .refuse
    }

    /// The premade to draw for this answer: as given, its resistances rescaled, or nil.
    static func reconcile(_ premade: PremadeFigure, answer: String) -> PremadeFigure? {
        guard var spec = CircuitSpec(premade: premade) else { return premade }
        switch verdict(spec, answer: answer) {
        case .keep:
            return premade
        case .refuse:
            return nil
        case .flipSource:
            for index in spec.components.indices where [.battery, .currentSource].contains(spec.components[index].kind) {
                let part = spec.components[index]
                spec.components[index].from = part.to
                spec.components[index].to = part.from
            }
            // The currents follow the source.
            if let solved = CircuitSolver.currents(spec) {
                for index in spec.components.indices { spec.components[index].current = solved[spec.components[index].id] }
            }
            return spec.premade
        case .rescaled(let factor):
            for index in spec.components.indices where spec.components[index].kind == .resistor {
                spec.components[index].value = spec.components[index].value.map { $0 * factor }
            }
            return spec.premade
        }
    }
}
