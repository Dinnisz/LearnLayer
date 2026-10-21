//
//  PremadeFigureBatch4.swift
//  LearnLayer
//

import Foundation

/// Animated premade figures for logic, programming and philosophy. Same contract as the
/// earlier batches: the model gives `{ "type", "params" }`, the app does the logic and
/// draws; wrong or missing params return nil so free-form runs.
extension FigureCanvas {
    /// Step times where the step has finished just before whatever starts the next one, so a paused step
    /// shows exactly what that step added (the expressions are written with five decimals).
    mutating func recordSettledSteps(_ times: [Double]) {
        recordSteps(times.map { $0 > 0.05 ? $0 - 0.02 : $0 })
    }
}

extension PremadeFigure {
    enum Batch4Kind: String, CaseIterable {
        // Logic
        case truthTable, logicGates
        // Programming
        case flowchart, arrayLoop, recursionTree
        // Philosophy
        case argumentMap, syllogismVenn, fallacies, squareOfOpposition
    }

    func compileBatch4(title: String, language: String) -> Illustration? {
        guard let kind = Batch4Kind(rawValue: type) else { return nil }
        let scene: Illustration?
        switch kind {
        case .truthTable: scene = compileTruthTable(title: title, language: language)
        case .logicGates: scene = compileLogicGates(title: title, language: language)
        case .flowchart: scene = compileFlowchart(title: title, language: language)
        case .arrayLoop: scene = compileArrayLoop(title: title, language: language)
        case .recursionTree: scene = compileRecursionTree(title: title, language: language)
        case .argumentMap: scene = compileArgumentMap(title: title, language: language)
        case .syllogismVenn: scene = compileSyllogismVenn(title: title, language: language)
        case .fallacies: scene = compileFallacies(title: title, language: language)
        case .squareOfOpposition: scene = compileSquareOfOpposition(title: title, language: language)
        }
        // A figure the renderer could not draw is not offered: free-form runs instead.
        guard let scene, CompiledIllustration(scene).isDrawable, !scene.elements.isEmpty else { return nil }
        if scene.parameters?.isEmpty == false { return tagged(scene) }
        return scene
    }

    /// Sliders of batch 4 that pick an option or a count: the value is rounded, not stored as 2.37.
    static let batch4IntegerSliders: Set<String> = [
        "truthTable.law", "truthTable.connective",
        "logicGates.gate", "logicGates.inputs",
        "flowchart.n", "flowchart.a", "flowchart.b", "flowchart.program",
        "arrayLoop.length", "arrayLoop.k", "arrayLoop.target",
        "recursionTree.n",
        "argumentMap.form",
        "syllogismVenn.major", "syllogismVenn.minor", "syllogismVenn.conclusion", "syllogismVenn.figure",
        "fallacies.fallacy",
        "squareOfOpposition.given", "squareOfOpposition.value", "squareOfOpposition.existentialImport",
    ]

    /// Slider values as the figure should read them: choosing another flowchart program starts it from its own
    /// default inputs, not from the numbers of the program it replaces.
    func adjustingBatch4(_ values: [String: Double], params: inout [String: PremadeValue]) -> [String: Double] {
        guard type == "flowchart", let asked = values["program"] else { return values }
        let current = choiceIndex("program", keys: Self.flowchartPrograms) ?? 0
        guard Int(asked.rounded()) != current else { return values }
        for key in ["n", "a", "b"] { params.removeValue(forKey: key) }
        return values.filter { !["n", "a", "b"].contains($0.key) }
    }

    /// Applies one slider of a batch 4 figure; false when the key is not one of theirs.
    func mergeBatch4Parameter(_ key: String, _ value: Double, into params: inout [String: PremadeValue]) -> Bool {
        guard Batch4Kind(rawValue: type) != nil, Self.batch4IntegerSliders.contains("\(type).\(key)") else { return false }
        params[key] = .number(value.rounded())
        // A slider that sets the mood piece by piece replaces the "AAA-1" shorthand: its other pieces are kept.
        if type == "syllogismVenn" {
            if let text = params["mood"]?.string, let mood = Syllogism(mood: text) {
                for (name, value) in [("major", mood.major.rawValue), ("minor", mood.minor.rawValue),
                                      ("conclusion", mood.conclusion.rawValue), ("figure", mood.figure)] where name != key && params[name] == nil {
                    params[name] = .number(Double(value))
                }
            }
            params.removeValue(forKey: "mood")
        }
        // A slider that picks the connective or the law replaces a written expression.
        if type == "truthTable", key == "law" || key == "connective" {
            params.removeValue(forKey: "expression")
            if key == "law" { params.removeValue(forKey: "connective") } else { params.removeValue(forKey: "law") }
        }
        return true
    }

    // MARK: Reading params

    /// The index of an option written as its name or as a number; nil when absent or not one of `keys`.
    func choiceIndex(_ key: String, keys: [String]) -> Int? {
        guard let value = params[key] else { return nil }
        if case .string(let text) = value, let index = keys.firstIndex(where: { $0.lowercased() == text.lowercased() }) { return index }
        guard let number = value.number, number.isFinite, abs(number) < 1000 else { return nil }
        let index = Int(number.rounded())
        return keys.indices.contains(index) ? index : nil
    }

    /// A whole number param, rounded; nil when absent or not a sensible number.
    func integerParam(_ key: String) -> Int? {
        guard let number = numberParam(key), abs(number) < 1_000_000 else { return nil }
        return Int(number.rounded())
    }

    /// Width of one character of label text as it is drawn: more than `LabelBoard.charWidth`, which the renderer
    /// exceeds on capitals and accents, so text wrapped to this limit stays inside the box it is meant for.
    static let textCharWidth = 0.165

    /// How many characters of label text fit in `width` world units once `padding` is kept clear on each side.
    static func charLimit(width: Double, padding: Double) -> Int { Int((width - 2 * padding) / textCharWidth) }

    /// Words broken into lines of at most `limit` characters (a longer word keeps its own line).
    static func wrapped(_ text: String, limit: Int) -> [String] {
        var lines: [String] = []
        var current = ""
        for word in text.split(separator: " ") {
            let next = current.isEmpty ? String(word) : current + " " + String(word)
            if next.count > limit, !current.isEmpty {
                lines.append(current)
                current = String(word)
            } else {
                current = next
            }
        }
        if !current.isEmpty { lines.append(current) }
        return lines
    }

    /// One worked sample of every batch 4 type and its variants.
    static let batch4Gallery: [PremadeFigure] = [
        sample("truthTable", #"{"expression": "(p -> q) <-> (!q -> !p)"}"#),
        sample("truthTable", #"{"expression": "p & (q | r)"}"#),
        sample("truthTable", #"{"connective": "implies"}"#),
        sample("truthTable", #"{"law": "deMorgan1"}"#),
        sample("truthTable", #"{"law": "excludedMiddle"}"#),
        sample("truthTable", #"{"law": "contradiction"}"#),
        sample("logicGates", #"{"expression": "!(p & q) | r", "inputs": 5}"#),
        sample("logicGates", #"{"gate": "xor", "inputs": 2}"#),
        sample("logicGates", #"{"gate": "nand", "inputs": 3}"#),
        sample("flowchart", #"{"program": "sum", "n": 4}"#),
        sample("flowchart", #"{"program": "factorial", "n": 4}"#),
        sample("flowchart", #"{"program": "gcd", "a": 48, "b": 18}"#),
        sample("flowchart", #"{"program": "parity", "n": 7}"#),
        sample("arrayLoop", #"{"task": "sum", "values": [4, 7, 2, 9, 5]}"#),
        sample("arrayLoop", #"{"task": "max", "values": [4, 7, 2, 9, 5]}"#),
        sample("arrayLoop", #"{"task": "count", "values": [4, 7, 2, 9, 5, 6], "k": 5}"#),
        sample("arrayLoop", #"{"task": "search", "values": [4, 7, 2, 9, 5], "target": 9}"#),
        sample("recursionTree", #"{"function": "fibonacci", "n": 5}"#),
        sample("recursionTree", #"{"function": "factorial", "n": 4}"#),
        sample("argumentMap", #"{"form": "modusPonens"}"#),
        sample("argumentMap", #"{"form": "affirmingConsequent"}"#),
        sample("argumentMap", #"{"form": "validButUnsound"}"#),
        sample("argumentMap", #"{"premises": ["p -> q", "q -> r"], "conclusion": "p -> r", "premiseTexts": ["Se estudo, aprendo.", "Se aprendo, passo."], "conclusionText": "Se estudo, passo."}"#),
        sample("syllogismVenn", #"{"mood": "AAA-1", "S": "gato", "M": "mamífero", "P": "animal"}"#),
        sample("syllogismVenn", #"{"mood": "EIO-1", "S": "atleta", "M": "sedentário", "P": "campeão"}"#),
        sample("syllogismVenn", #"{"mood": "AAA-2", "S": "gato", "M": "mamífero", "P": "animal"}"#),
        sample("syllogismVenn", #"{"mood": "AAI-3", "S": "gato", "M": "mamífero", "P": "animal"}"#),
        sample("fallacies", #"{"fallacy": "adHominem"}"#),
        sample("fallacies", #"{"fallacy": "strawMan"}"#),
        sample("fallacies", #"{"fallacy": "falseDilemma"}"#),
        sample("fallacies", #"{"fallacy": "hastyGeneralization"}"#),
        sample("fallacies", #"{"fallacy": "affirmingConsequent"}"#),
        sample("squareOfOpposition", #"{"S": "gato", "P": "preto", "given": "A", "value": true}"#),
        sample("squareOfOpposition", #"{"S": "gato", "P": "preto", "given": "I", "value": false}"#),
        sample("squareOfOpposition", #"{"S": "gato", "P": "preto", "given": "E", "value": true, "existentialImport": false}"#),
    ]
}
