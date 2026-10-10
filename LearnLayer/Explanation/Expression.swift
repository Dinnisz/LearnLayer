//
//  Expression.swift
//  LearnLayer
//

import Foundation

/// A small maths expression the app evaluates itself, so curves, dragging and
/// checks need no model call. Supports + − * / ^, parentheses, implicit
/// multiplication (2x, 3(x+1)), the constants pi and e, and the functions
/// sin cos tan asin acos atan sinh cosh tanh exp ln log sqrt abs sign floor.
indirect enum Expression {
    case number(Double)
    case variable(String)
    case unary(Character, Expression)
    case binary(Character, Expression, Expression)
    case function(String, Expression)

    struct ParseError: Error, CustomStringConvertible {
        let description: String
    }

    static let functionNames: Set<String> = [
        "sin", "cos", "tan", "asin", "acos", "atan", "sinh", "cosh", "tanh",
        "exp", "ln", "log", "sqrt", "abs", "sign", "sgn", "floor",
    ]

    /// `singleLetterNames` reads written maths (at² is a·t², mgh is m·g·h), as
    /// in a solved line; otherwise whole words are names (eps0, sigma, phi), as
    /// in the expressions the model writes for the app.
    init(_ text: String, singleLetterNames: Bool = false) throws {
        var parser = Parser(text, singleLetterNames: singleLetterNames)
        self = try parser.parse()
    }

    /// Names that need a value: every identifier that isn't a function or constant.
    var variables: Set<String> {
        switch self {
        case .number: []
        case .variable(let name): ["pi", "π", "e"].contains(name) ? [] : [name]
        case .unary(_, let operand): operand.variables
        case .binary(_, let left, let right): left.variables.union(right.variables)
        case .function(_, let argument): argument.variables
        }
    }

    /// The value with the given variables; NaN when a variable is missing or
    /// the maths is undefined there.
    func evaluate(_ values: [String: Double]) -> Double {
        switch self {
        case .number(let value):
            return value
        case .variable(let name):
            switch name {
            case "pi", "π": return .pi
            case "e": return values["e"] ?? M_E
            default: return values[name] ?? .nan
            }
        case .unary(let op, let operand):
            let value = operand.evaluate(values)
            return op == "-" ? -value : value
        case .binary(let op, let left, let right):
            let a = left.evaluate(values), b = right.evaluate(values)
            switch op {
            case "+": return a + b
            case "-": return a - b
            case "*": return a * b
            case "/": return a / b
            case "^": return pow(a, b)
            default: return .nan
            }
        case .function(let name, let argument):
            let x = argument.evaluate(values)
            switch name {
            case "sin": return sin(x)
            case "cos": return cos(x)
            case "tan": return tan(x)
            case "asin": return asin(x)
            case "acos": return acos(x)
            case "atan": return atan(x)
            case "sinh": return sinh(x)
            case "cosh": return cosh(x)
            case "tanh": return tanh(x)
            case "exp": return exp(x)
            case "ln": return log(x)
            case "log": return log10(x)
            case "sqrt": return sqrt(x)
            case "abs": return abs(x)
            case "sign", "sgn": return x > 0 ? 1 : x < 0 ? -1 : 0
            case "floor": return x.rounded(.down)
            default: return .nan
            }
        }
    }

    /// x₀ → x0, so names match whether written with subscripts or digits.
    static func asciiSubscripts(_ text: String) -> String {
        String(text.map { character in
            guard let index = "₀₁₂₃₄₅₆₇₈₉".firstIndex(of: character) else { return character }
            return Character(String("₀₁₂₃₄₅₆₇₈₉".distance(from: "₀₁₂₃₄₅₆₇₈₉".startIndex, to: index)))
        })
    }

    // MARK: Parsing

    private struct Parser {
        private let characters: [Character]
        private let singleLetterNames: Bool
        private var index = 0

        init(_ text: String, singleLetterNames: Bool) {
            self.singleLetterNames = singleLetterNames
            // Accept the Unicode the PDF or the model may use.
            let normalised = text
                .replacingOccurrences(of: "−", with: "-")
                .replacingOccurrences(of: "·", with: "*")
                .replacingOccurrences(of: "×", with: "*")
                .replacingOccurrences(of: "√", with: "sqrt")
                .replacingOccurrences(of: "²", with: "^2")
                .replacingOccurrences(of: "³", with: "^3")
                .replacingOccurrences(of: "**", with: "^")
            characters = Array(Expression.asciiSubscripts(normalised))
        }

        mutating func parse() throws -> Expression {
            let expression = try parseSum()
            skipSpaces()
            guard index == characters.count else {
                throw ParseError(description: "Unexpected “\(characters[index])”")
            }
            return expression
        }

        private mutating func parseSum() throws -> Expression {
            var result = try parseProduct()
            while let op = peek(), op == "+" || op == "-" {
                index += 1
                result = .binary(op, result, try parseProduct())
            }
            return result
        }

        private mutating func parseProduct() throws -> Expression {
            var result = try parseUnary()
            while true {
                if let op = peek(), op == "*" || op == "/" {
                    index += 1
                    result = .binary(op, result, try parseUnary())
                } else if let next = peek(), next == "(" || next.isLetter || next.isNumber || next == "." {
                    // Implicit multiplication: 2x, 3(x + 1), a sin(x).
                    result = .binary("*", result, try parsePower())
                } else {
                    return result
                }
            }
        }

        private mutating func parseUnary() throws -> Expression {
            if let op = peek(), op == "-" || op == "+" {
                index += 1
                return .unary(op, try parseUnary())
            }
            return try parsePower()
        }

        private mutating func parsePower() throws -> Expression {
            let base = try parseAtom()
            if peek() == "^" {
                index += 1
                // Right-associative, and allows a sign: x^-1.
                return .binary("^", base, try parseUnary())
            }
            return base
        }

        private mutating func parseAtom() throws -> Expression {
            guard let next = peek() else { throw ParseError(description: "Expression ends too early") }
            if next == "(" {
                index += 1
                let inner = try parseSum()
                guard peek() == ")" else { throw ParseError(description: "Missing “)”") }
                index += 1
                return inner
            }
            if next.isNumber || next == "." {
                return .number(try parseNumber())
            }
            if next.isLetter || next == "_" {
                let name = parseName()
                if Expression.functionNames.contains(name) {
                    let argument: Expression
                    if peek() == "(" {
                        argument = try parseAtom()
                    } else {
                        argument = try parsePower()
                    }
                    return .function(name, argument)
                }
                return .variable(name)
            }
            throw ParseError(description: "Unexpected “\(next)”")
        }

        private mutating func parseNumber() throws -> Double {
            let start = index
            while index < characters.count, characters[index].isNumber || characters[index] == "." { index += 1 }
            // Scientific notation: 1e-3, but not the constant e on its own.
            if index + 1 < characters.count, characters[index] == "e" || characters[index] == "E",
               characters[index + 1].isNumber || ((characters[index + 1] == "-" || characters[index + 1] == "+")
                   && index + 2 < characters.count && characters[index + 2].isNumber) {
                index += 2
                while index < characters.count, characters[index].isNumber { index += 1 }
            }
            guard let value = Double(String(characters[start..<index])) else {
                throw ParseError(description: "Bad number")
            }
            return value
        }

        /// A function name, or a variable: one letter plus optional digits,
        /// subscripts or an underscore part (x0, v₀, t_1). Function names are
        /// matched first so "sinx" reads as sin(x).
        private mutating func parseName() -> String {
            let rest = String(characters[index...])
            for name in Expression.functionNames.sorted(by: { $0.count > $1.count }) where rest.hasPrefix(name) {
                let after = index + name.count
                if after >= characters.count || !(characters[after].isLetter && !isSubscript(characters[after])) || name.count > 2 {
                    index = after
                    return name
                }
            }
            if rest.hasPrefix("pi") {
                index += 2
                return "pi"
            }
            // Whole words are one name (phi, omega, dx, v0, t_1): the model
            // writes multiplication explicitly. A single letter followed by a
            // function name (xsin) still splits.
            // After a subscript or digit, a letter starts a new name: v0t is v0·t.
            var name = String(characters[index])
            index += 1
            var sawDigit = false
            while index < characters.count,
                  characters[index].isLetter || characters[index].isNumber || isSubscript(characters[index]) || characters[index] == "_" {
                let rest = String(characters[index...])
                if characters[index].isLetter,
                   singleLetterNames || sawDigit || Expression.functionNames.contains(where: { rest.hasPrefix($0) }) { break }
                if characters[index].isNumber || isSubscript(characters[index]) { sawDigit = true }
                name.append(characters[index])
                index += 1
            }
            return name
        }

        private func isSubscript(_ character: Character) -> Bool {
            "₀₁₂₃₄₅₆₇₈₉".contains(character)
        }

        private mutating func skipSpaces() {
            while index < characters.count, characters[index].isWhitespace { index += 1 }
        }

        private mutating func peek() -> Character? {
            skipSpaces()
            return index < characters.count ? characters[index] : nil
        }
    }
}
