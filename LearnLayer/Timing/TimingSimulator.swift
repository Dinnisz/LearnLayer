//
//  TimingSimulator.swift
//  LearnLayer
//

import Foundation

/// The model's answer for a timing diagram: the levels it expects in each
/// interval, and the circuit it read from the figure, which the app
/// simulates to check those levels.
struct TimingAnswer: Codable {
    struct Signal: Codable {
        var name: String
        var levels: [Int]
    }

    struct Element: Codable {
        /// The signal this element drives ("Q1", "Z").
        var signal: String
        /// "JK", "D", "T", "SR" flip-flop, or "comb" for a gate output.
        var kind: String
        /// "rising" or "falling" clock edge, for flip-flops.
        var edge: String?
        /// The clock signal's name, for flip-flops.
        var clock: String?
        /// Pin → boolean expression ("J" → "X + Q0", "D" → "Q1 ^ X", "out" → "Q1 * Q0'").
        var inputs: [Pin]
    }

    struct Pin: Codable {
        var pin: String
        var expression: String
    }

    var signals: [Signal]
    var circuit: [Element]
}

enum TimingSimulator {
    /// The levels of every row to fill, worked out from the circuit, or nil
    /// if the circuit can't be read. Flip-flops start at the model's first level.
    static func simulate(_ diagram: TimingDiagram, answer: TimingAnswer) -> [String: [Int]]? {
        let count = diagram.intervalCount
        var expressions: [String: [String: BooleanExpression]] = [:]
        for element in answer.circuit {
            var pins: [String: BooleanExpression] = [:]
            for pin in element.inputs {
                guard let parsed = try? BooleanExpression(pin.expression) else { return nil }
                pins[pin.pin.uppercased()] = parsed
            }
            expressions[element.signal] = pins
        }
        var values: [String: [Int]] = [:]
        for row in diagram.rows {
            if let given = row.given { values[row.name] = given }
        }
        let flipFlops = answer.circuit.filter { $0.kind.uppercased() != "COMB" }
        let gates = answer.circuit.filter { $0.kind.uppercased() == "COMB" }
        var state: [String: Int] = [:]
        for flipFlop in flipFlops {
            state[flipFlop.signal] = answer.signals.first { $0.name == flipFlop.signal }?.levels.first ?? 0
        }
        var result: [String: [Int]] = [:]
        for interval in 0..<count {
            var current: [String: Int] = state
            for (name, levels) in values where interval < levels.count { current[name] = levels[interval] }
            // Gates may feed each other: settle them over a few passes.
            for _ in 0..<4 {
                for gate in gates {
                    guard let output = expressions[gate.signal]?.values.first?.evaluate(current) else { return nil }
                    current[gate.signal] = output
                }
            }
            for name in diagram.rowsToFill.map(\.name) {
                result[name, default: []].append(current[name] ?? 0)
            }
            // At the boundary after this interval, clocked flip-flops update.
            guard interval < diagram.boundaries.count else { continue }
            let events = diagram.boundaries[interval].events.map { $0.lowercased() }
            for flipFlop in flipFlops {
                let clock = (flipFlop.clock ?? "CLK").lowercased()
                let edge = (flipFlop.edge ?? "rising").lowercased().hasPrefix("f") ? "falls" : "rises"
                guard events.contains("\(clock) \(edge)") else { continue }
                guard let pins = expressions[flipFlop.signal] else { return nil }
                let q = current[flipFlop.signal] ?? 0
                func pin(_ name: String) -> Int? { pins[name]?.evaluate(current) }
                switch flipFlop.kind.uppercased() {
                case "D":
                    guard let d = pin("D") else { return nil }
                    state[flipFlop.signal] = d
                case "T":
                    guard let t = pin("T") else { return nil }
                    state[flipFlop.signal] = t == 1 ? 1 - q : q
                case "JK":
                    guard let j = pin("J"), let k = pin("K") else { return nil }
                    state[flipFlop.signal] = (j == 1 && k == 1) ? 1 - q : j == 1 ? 1 : k == 1 ? 0 : q
                case "SR":
                    guard let set = pin("S"), let reset = pin("R") else { return nil }
                    state[flipFlop.signal] = set == 1 ? 1 : reset == 1 ? 0 : q
                default:
                    return nil
                }
            }
        }
        return result
    }
}

/// A boolean expression over signals: + or |, * · & or juxtaposition with
/// spaces, ^ or ⊕ for XOR, ' after or ! ~ ¬ before for NOT, 0 and 1.
struct BooleanExpression {
    private indirect enum Node {
        case constant(Int)
        case signal(String)
        case not(Node)
        case and(Node, Node)
        case or(Node, Node)
        case xor(Node, Node)
    }

    struct ParseError: Error {}

    private let root: Node

    init(_ text: String) throws {
        var parser = Parser(Array(text.replacingOccurrences(of: "̄", with: "'")))
        root = try parser.parseOr()
        guard parser.atEnd else { throw ParseError() }
    }

    /// 0 or 1, or nil when a signal has no value.
    func evaluate(_ values: [String: Int]) -> Int? {
        Self.evaluate(root, values)
    }

    private static func evaluate(_ node: Node, _ values: [String: Int]) -> Int? {
        switch node {
        case .constant(let value): return value
        case .signal(let name): return values[name] ?? values[name.uppercased()]
        case .not(let inner): return evaluate(inner, values).map { 1 - $0 }
        case .and(let a, let b):
            guard let x = evaluate(a, values), let y = evaluate(b, values) else { return nil }
            return x & y
        case .or(let a, let b):
            guard let x = evaluate(a, values), let y = evaluate(b, values) else { return nil }
            return x | y
        case .xor(let a, let b):
            guard let x = evaluate(a, values), let y = evaluate(b, values) else { return nil }
            return x ^ y
        }
    }

    private struct Parser {
        let characters: [Character]
        var index = 0

        init(_ characters: [Character]) { self.characters = characters }

        var atEnd: Bool {
            mutating get {
                skipSpaces()
                return index >= characters.count
            }
        }

        mutating func skipSpaces() {
            while index < characters.count, characters[index] == " " { index += 1 }
        }

        mutating func peek() -> Character? {
            skipSpaces()
            return index < characters.count ? characters[index] : nil
        }

        mutating func parseOr() throws -> Node {
            var node = try parseXor()
            while let next = peek(), next == "+" || next == "|" {
                index += 1
                node = .or(node, try parseXor())
            }
            return node
        }

        mutating func parseXor() throws -> Node {
            var node = try parseAnd()
            while let next = peek(), next == "^" || next == "⊕" {
                index += 1
                node = .xor(node, try parseAnd())
            }
            return node
        }

        mutating func parseAnd() throws -> Node {
            var node = try parseNot()
            while let next = peek() {
                if next == "*" || next == "·" || next == "&" || next == "." {
                    index += 1
                    node = .and(node, try parseNot())
                } else if next.isLetter || next == "(" || next == "!" || next == "~" || next == "¬" || next == "0" || next == "1" {
                    node = .and(node, try parseNot())
                } else {
                    break
                }
            }
            return node
        }

        mutating func parseNot() throws -> Node {
            if let next = peek(), next == "!" || next == "~" || next == "¬" {
                index += 1
                return .not(try parseNot())
            }
            var node = try parseAtom()
            while index < characters.count, characters[index] == "'" || characters[index] == "’" {
                index += 1
                node = .not(node)
            }
            return node
        }

        mutating func parseAtom() throws -> Node {
            guard let next = peek() else { throw ParseError() }
            if next == "(" {
                index += 1
                let inner = try parseOr()
                guard peek() == ")" else { throw ParseError() }
                index += 1
                return inner
            }
            if next == "0" || next == "1" {
                index += 1
                return .constant(next == "1" ? 1 : 0)
            }
            guard next.isLetter else { throw ParseError() }
            var name = ""
            while index < characters.count, characters[index].isLetter || characters[index].isNumber || characters[index] == "_" {
                name.append(characters[index])
                index += 1
            }
            return .signal(name)
        }
    }
}
