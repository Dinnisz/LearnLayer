//
//  PremadeFigureAnimatedGallery.swift
//  LearnLayer
//

import Foundation

extension PremadeFigure {
    /// One worked sample of every animated type: the debug gallery draws them
    /// (`-illustrationCheck -premadeGallery`) and the tests check each one.
    static let animatedGallery: [PremadeFigure] = [
        sample("limitApproach", #"{"f": "(x^2-1)/(x-1)", "a": 1}"#),
        sample("tangentLine", #"{"f": "x^2/2", "a": 1, "xMin": -1, "xMax": 3}"#),
        sample("taylorPolynomials", #"{"function": "sin", "degrees": [1, 3, 5]}"#),
        sample("riemannSums", #"{"f": "x^2", "a": 0, "b": 2, "n": 6, "rule": "left"}"#),
        sample("revolutionVolume", #"{"f": "sqrt(x)", "a": 0, "b": 4}"#),
        sample("signTable", #"{"factors": [{"name": "x − 1", "root": 1}, {"name": "x + 2", "root": -2}, {"name": "x", "root": 0, "denominator": true}]}"#),
        sample("variationTable", #"{"f": "x^3-3*x", "xMin": -3, "xMax": 3, "points": [-1, 1]}"#),
        sample("piecewiseFunction", #"{"pieces": [{"f": "x+2", "from": -3, "to": 0, "text": "x + 2"}, {"f": "x^2", "from": 0, "to": 2, "fromClosed": true, "toClosed": true, "text": "x²"}]}"#),
        sample("rationalAsymptotes", #"{"numerator": "x^2+1", "denominator": "x-1", "xMin": -5, "xMax": 7}"#),
        sample("expLog", #"{"base": 2}"#),
        sample("seriesPartialSums", #"{"kind": "geometric", "ratio": 0.5, "count": 10}"#),
        sample("slopeField", #"{"f": "x-y", "solutions": [{"x": 0, "y": 1}, {"x": -2, "y": -1}]}"#),
        sample("polarCurve", #"{"kind": "cardioid"}"#),
        sample("parametricCurve", #"{"x": "sin(2*t)", "y": "sin(3*t)"}"#),
        sample("levelCurves", #"{"f": "x^2-y^2", "levels": [-4, -1, 0, 1, 4]}"#),
        sample("surface3D", #"{"f": "x^2-y^2", "xMin": -2, "xMax": 2, "yMin": -2, "yMax": 2}"#),
        sample("gradientField", #"{"f": "-(x^2+y^2)/4", "start": [{"x": 2.5, "y": -2}]}"#),
        sample("doubleIntegralRegion", #"{"lower": "x^2", "upper": "x", "a": 0, "b": 1}"#),
        sample("cylindricalSpherical", #"{"system": "spherical", "r": 3, "theta": 50, "phi": 40}"#),
        sample("vectorField2D", #"{"P": "-y", "Q": "x"}"#),
        sample("characteristicsPDE", #"{"a": 2, "b": 1, "phi": "exp(-x^2)"}"#),
        sample("arrayBars", #"{"values": [5, 2, 8, 1, 9, 3], "algorithm": "bubble"}"#),
        sample("arrayBars", #"{"values": [5, 2, 8, 1, 9, 3], "algorithm": "insertion"}"#),
        sample("arrayBars", #"{"values": [5, 2, 8, 1, 9, 3, 7], "algorithm": "merge"}"#),
        sample("arrayBars", #"{"values": [5, 2, 8, 1, 9, 3, 7], "algorithm": "quick"}"#),
        sample("binarySearch", #"{"values": [1, 3, 5, 7, 9, 11, 13, 15], "target": 11}"#),
        sample("linkedList", #"{"values": [4, 7, 2], "operation": "insert", "index": 1, "value": 9}"#),
        sample("linkedList", #"{"values": [4, 7, 2, 8], "operation": "delete", "index": 1}"#),
        sample("linkedList", #"{"values": [4, 7, 2], "operation": "traverse"}"#),
        sample("stackQueue", #"{"kind": "stack", "operations": ["push 3", "push 8", "push 5", "pop", "push 1"]}"#),
        sample("stackQueue", #"{"kind": "queue", "operations": ["enqueue 3", "enqueue 8", "enqueue 5", "dequeue", "enqueue 1"]}"#),
        sample("hashTable", #"{"size": 5, "keys": [12, 7, 22, 3, 17, 8]}"#),
        sample("binaryTree", #"{"values": [5, 3, 8, 1, 4, 7, 9]}"#),
        sample("binaryTree", #"{"values": [5, 3, 8, 1, 4, 7, 9], "traversal": "inorder"}"#),
        sample("heap", #"{"values": [7, 3, 9, 1, 5], "kind": "min", "extract": true}"#),
        sample("heap", #"{"values": [4, 10, 3, 8, 6, 9], "kind": "max"}"#),
        sample("graph", #"{"nodes": ["A", "B", "C", "D", "E"], "algorithm": "bfs", "source": "A", "edges": [{"from": "A", "to": "B"}, {"from": "A", "to": "C"}, {"from": "B", "to": "D"}, {"from": "C", "to": "D"}, {"from": "D", "to": "E"}]}"#),
        sample("graph", #"{"nodes": ["A", "B", "C", "D", "E"], "algorithm": "dfs", "source": "A", "edges": [{"from": "A", "to": "B"}, {"from": "A", "to": "C"}, {"from": "B", "to": "D"}, {"from": "C", "to": "D"}, {"from": "D", "to": "E"}]}"#),
        sample("graph", #"{"nodes": ["A", "B", "C", "D", "E"], "algorithm": "dijkstra", "source": "A", "edges": [{"from": "A", "to": "B", "weight": 4}, {"from": "A", "to": "C", "weight": 1}, {"from": "C", "to": "B", "weight": 2}, {"from": "B", "to": "D", "weight": 1}, {"from": "C", "to": "D", "weight": 5}, {"from": "D", "to": "E", "weight": 3}]}"#),
        sample("complexityChart", #"{}"#),
        sample("complexityChart", #"{"curves": ["1", "log n", "n", "n log n", "n^2", "2^n"], "nMax": 12}"#),
    ]
}
