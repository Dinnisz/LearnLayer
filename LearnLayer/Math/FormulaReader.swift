//
//  FormulaReader.swift
//  LearnLayer
//

import Foundation
import CoreGraphics
import OnnxRuntimeBindings

/// Reads a formula from a picture on the Mac: the Pix2Text MFR 1.5 model (an image encoder and a
/// text decoder, as ONNX), greedy decoding, no network. The models load once, on first use.
nonisolated final class FormulaReader: @unchecked Sendable {
    struct Reading: Equatable, Sendable {
        /// The model's LaTeX, tokens spaced as it writes them ("\mathrm { s e ~ } x \leq 0 .").
        var raw: String
        /// The least and the mean log-probability of the tokens chosen.
        var minLogprob: Double
        var meanLogprob: Double
        var seconds: Double
        /// Why the decoding stopped: anything but its end token means the reading is not whole.
        var stop: Stop = .end
    }

    enum Stop: Equatable, Sendable {
        /// The model's end token.
        case end
        /// The same tokens over and over (a crop of prose, a cut structure): stopped there, not at the cap.
        case repeated
        /// The token cap or the time limit.
        case limit
    }

    enum ReadError: Error { case missingModel, badImage, badOutput, stopped }

    static let shared = FormulaReader()

    static let side = 384
    static let startID: Int64 = 1
    static let endID: Int64 = 2
    /// Far past any formula of a question: a brace of two rows with fractions and powers is 100–150 tokens.
    static let maxTokens = 512
    /// Only against a hung decoder. A loop is stopped by `endsInLoop` long before; a tighter clock cut whole
    /// formulas mid-way when several crops are read side by side (teste1a: «\begin{cases} { x e ^ { 1 - x ^ { 2»).
    static let maxSeconds = 30.0

    /// The model files are in the app.
    static var isAvailable: Bool {
        ["encoder_model.onnx", "decoder_model.onnx", "tokenizer.json"].allSatisfy { resource($0) != nil }
    }

    private static func resource(_ file: String) -> URL? {
        let name = (file as NSString).deletingPathExtension, ext = (file as NSString).pathExtension
        return Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "MathOCR")
            ?? Bundle.main.url(forResource: name, withExtension: ext)
    }

    private struct Loaded {
        var env: ORTEnv
        var encoder: ORTSession
        var decoder: ORTSession
        var tokens: [Int: String]
        var special: Set<Int>
    }

    private let lock = NSLock()
    private var loaded: Loaded?
    /// Its own lock: `load` holds `lock` for the whole load, and asking must not wait for it.
    private let flagLock = NSLock()
    private var isLoadedFlag = false

    /// Whether the models are in memory (a reading starts at once, not after a load of seconds).
    var isLoaded: Bool { flagLock.withLock { isLoadedFlag } }

    /// Loads the models ahead of the first reading.
    func warmUp() async {
        _ = try? load()
    }

    // MARK: Loading

    private func load() throws -> Loaded {
        lock.lock(); defer { lock.unlock() }
        if let loaded { return loaded }
        guard let encoderURL = Self.resource("encoder_model.onnx"), let decoderURL = Self.resource("decoder_model.onnx"),
              let tokenizerURL = Self.resource("tokenizer.json") else { throw ReadError.missingModel }
        #if DEBUG
        let start = Date()
        #endif
        let env = try ORTEnv(loggingLevel: .warning)
        let (encoder, encoderEP) = try Self.session(env: env, path: encoderURL.path)
        let (decoder, decoderEP) = try Self.session(env: env, path: decoderURL.path)
        let (tokens, special) = try Self.tokenizer(tokenizerURL)
        let result = Loaded(env: env, encoder: encoder, decoder: decoder, tokens: tokens, special: special)
        loaded = result
        flagLock.withLock { isLoadedFlag = true }
        #if DEBUG
        print("FormulaReader: loaded in \(Int(Date().timeIntervalSince(start) * 1000)) ms (encoder \(encoderEP), decoder \(decoderEP))")
        #endif
        return result
    }

    /// CoreML when it takes the model, else the CPU.
    private static func session(env: ORTEnv, path: String) throws -> (ORTSession, String) {
        do {
            let options = try ORTSessionOptions()
            let coreML = ORTCoreMLExecutionProviderOptions()
            coreML.useCPUOnly = false
            try options.appendCoreMLExecutionProvider(with: coreML)
            return (try ORTSession(env: env, modelPath: path, sessionOptions: options), "CoreML")
        } catch {
            let options = try ORTSessionOptions()
            return (try ORTSession(env: env, modelPath: path, sessionOptions: options), "CPU")
        }
    }

    /// The vocabulary (id → token) and the special ids, from tokenizer.json.
    private static func tokenizer(_ url: URL) throws -> ([Int: String], Set<Int>) {
        let data = try Data(contentsOf: url)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let model = json["model"] as? [String: Any], let vocab = model["vocab"] as? [String: Int] else { throw ReadError.badOutput }
        var tokens: [Int: String] = [:]
        for (token, id) in vocab { tokens[id] = token }
        var special: Set<Int> = [0, 1, 2]
        for added in json["added_tokens"] as? [[String: Any]] ?? [] {
            guard let id = added["id"] as? Int else { continue }
            if added["special"] as? Bool == true { special.insert(id) }
            if tokens[id] == nil, let content = added["content"] as? String { tokens[id] = content }
        }
        return (tokens, special)
    }

    // MARK: Reading

    /// `shouldStop`: asked before each token; true ends the reading at once (`ReadError.stopped`): its question
    /// was given up (out of time, or another formula of it was rejected).
    func read(
        _ image: CGImage, maxTokens: Int = FormulaReader.maxTokens, maxSeconds: Double = FormulaReader.maxSeconds,
        shouldStop: (@Sendable () -> Bool)? = nil
    ) throws -> Reading {
        let start = Date()
        let model = try load()
        if shouldStop?() == true { throw ReadError.stopped }
        let pixels = try ORTValue(tensorData: try Self.pixels(image), elementType: .float, shape: [1, 3, NSNumber(value: Self.side), NSNumber(value: Self.side)])
        guard let hidden = try model.encoder.run(withInputs: ["pixel_values": pixels], outputNames: ["last_hidden_state"], runOptions: nil)["last_hidden_state"]
        else { throw ReadError.badOutput }

        var ids: [Int64] = [Self.startID]
        var logprobs: [Double] = []
        var stop = Stop.limit
        while ids.count <= maxTokens {
            if Date().timeIntervalSince(start) > maxSeconds { break }
            if shouldStop?() == true { throw ReadError.stopped }
            let data = NSMutableData(bytes: ids, length: ids.count * MemoryLayout<Int64>.size)
            let input = try ORTValue(tensorData: data, elementType: .int64, shape: [1, NSNumber(value: ids.count)])
            guard let output = try model.decoder.run(withInputs: ["input_ids": input, "encoder_hidden_states": hidden], outputNames: ["logits"], runOptions: nil)["logits"]
            else { throw ReadError.badOutput }
            let shape = try output.tensorTypeAndShapeInfo().shape.map(\.intValue)
            guard let vocab = shape.last, vocab > 0 else { throw ReadError.badOutput }
            let logits = try output.tensorData()
            guard logits.length >= ids.count * vocab * MemoryLayout<Float>.size else { throw ReadError.badOutput }
            // The last position's scores: its argmax, and that token's log-probability (logit − logsumexp).
            let row = UnsafeBufferPointer(start: logits.bytes.assumingMemoryBound(to: Float.self) + (ids.count - 1) * vocab, count: vocab)
            var best = 0
            for index in row.indices where row[index] > row[best] { best = index }
            let top = Double(row[best])
            let sum = row.reduce(0.0) { $0 + exp(Double($1) - top) }
            logprobs.append(-log(sum))
            if Int64(best) == Self.endID { stop = .end; break }
            ids.append(Int64(best))
            if Self.endsInLoop(ids.dropFirst()) { stop = .repeated; break }
        }
        let raw = Self.decode(ids.dropFirst().map(Int.init), tokens: model.tokens, special: model.special)
        return Reading(
            raw: raw,
            minLogprob: logprobs.min() ?? 0,
            meanLogprob: logprobs.isEmpty ? 0 : logprobs.reduce(0, +) / Double(logprobs.count),
            seconds: Date().timeIntervalSince(start),
            stop: stop
        )
    }

    /// The shortest run of tokens that counts as a loop, and how many times running it must be said.
    static let loopSpan = 8
    static let loopRepeats = 3

    /// The tokens end in one run of `loopSpan` tokens or more said `loopRepeats` times running. A shorter run
    /// said over and over is caught too (a whole number of times, it makes a run as long). A formula repeats
    /// short pieces («} }», «^ {», «\frac {») but not a long one three times; a decoder that has lost its place does.
    static func endsInLoop<C: RandomAccessCollection>(_ ids: C) -> Bool where C.Element == Int64 {
        let tokens = Array(ids)
        var period = loopSpan
        while period * loopRepeats <= tokens.count {
            let from = tokens.count - period * loopRepeats
            if (from + period..<tokens.count).allSatisfy({ tokens[$0] == tokens[$0 - period] }) { return true }
            period += 1
        }
        return false
    }

    /// RGB on white, stretched to 384×384, scaled to [-1, 1], as NCHW float32.
    private static func pixels(_ image: CGImage) throws -> NSMutableData {
        let side = Self.side
        var rgba = [UInt8](repeating: 255, count: side * side * 4)
        let drawn = rgba.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: side, height: side))
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { throw ReadError.badImage }
        let plane = side * side
        var floats = [Float](repeating: 0, count: 3 * plane)
        for index in 0..<plane {
            for channel in 0..<3 {
                floats[channel * plane + index] = (Float(rgba[index * 4 + channel]) / 255 - 0.5) / 0.5
            }
        }
        return NSMutableData(bytes: floats, length: floats.count * MemoryLayout<Float>.size)
    }

    // MARK: Tokens

    /// Byte-level BPE: the tokens' characters stand for bytes (GPT-2's table), which are UTF-8.
    static func decode(_ ids: [Int], tokens: [Int: String], special: Set<Int>) -> String {
        let text = ids.filter { !special.contains($0) }.compactMap { tokens[$0] }.joined()
        var bytes: [UInt8] = []
        for scalar in text.unicodeScalars {
            if let byte = byteDecoder[scalar.value] { bytes.append(byte) } else { bytes.append(contentsOf: Array(String(scalar).utf8)) }
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// GPT-2's `bytes_to_unicode`, reversed.
    private static let byteDecoder: [UInt32: UInt8] = {
        var bytes = Array(33...126) + Array(161...172) + Array(174...255)
        var scalars = bytes
        var next = 0
        for byte in 0..<256 where !bytes.contains(byte) {
            bytes.append(byte)
            scalars.append(256 + next)
            next += 1
        }
        var table: [UInt32: UInt8] = [:]
        for (byte, scalar) in zip(bytes, scalars) { table[UInt32(scalar)] = UInt8(byte) }
        return table
    }()
}
