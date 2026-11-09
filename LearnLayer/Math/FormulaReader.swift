//
//  FormulaReader.swift
//  LearnLayer
//

import Foundation
import CoreGraphics
import OnnxRuntimeBindings

/// Reads a formula from a picture on the Mac: the Pix2Text MFR 1.5 model (an image encoder and a
/// text decoder, as ONNX), greedy decoding, no network. The models load once, on first use. The decoder with a
/// KV cache (`decoder_model_merged.onnx`, Tools/export-mathocr-past.py) feeds one token a step; without it, the
/// pinned decoder re-reads the whole sequence for each token.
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

    /// Which decoder reads: the cached one when it is in the app (`automatic`), or one of them (tests compare them).
    enum Decoding { case automatic, plain, cached }
    private let decoding: Decoding

    init(decoding: Decoding = .automatic) {
        self.decoding = decoding
    }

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
        ["encoder_model.onnx", "tokenizer.json"].allSatisfy { resource($0) != nil } && (hasPlainDecoder || hasCachedDecoder)
    }

    static var hasPlainDecoder: Bool { resource("decoder_model.onnx") != nil }
    static var hasCachedDecoder: Bool { resource("decoder_model_merged.onnx") != nil }

    private static func resource(_ file: String) -> URL? {
        let name = (file as NSString).deletingPathExtension, ext = (file as NSString).pathExtension
        return Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "MathOCR")
            ?? Bundle.main.url(forResource: name, withExtension: ext)
    }

    private struct Loaded {
        var env: ORTEnv
        var encoder: ORTSession
        /// The decoder that re-reads the whole sequence; nil until needed when the cached one reads.
        var decoder: ORTSession?
        var cached: CachedDecoder?
        var tokens: [Int: String]
        var special: Set<Int>
    }

    /// The merged decoder (optimum's `image-to-text-with-past`): past keys and values in, presents out.
    private struct CachedDecoder {
        var session: ORTSession
        /// Its `past_key_values.*` inputs, one decoder and one encoder key and value per layer.
        var pastNames: [String]
        static let heads = 8
        static let headSize = 32
    }

    private let lock = NSLock()
    private var loaded: Loaded?
    /// The cached decoder failed once (a model whose `use_cache_branch` is still bool): the plain one reads from then on.
    private var cachedFailed = false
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
        let cachedURL = decoding == .plain ? nil : Self.resource("decoder_model_merged.onnx")
        let plainURL = cachedURL == nil ? Self.resource("decoder_model.onnx") : nil
        guard let encoderURL = Self.resource("encoder_model.onnx"), cachedURL != nil || plainURL != nil,
              decoding != .cached || cachedURL != nil, let tokenizerURL = Self.resource("tokenizer.json") else { throw ReadError.missingModel }
        #if DEBUG
        let start = Date()
        #endif
        let env = try ORTEnv(loggingLevel: .warning)
        let (encoder, encoderEP) = try Self.session(env: env, path: encoderURL.path)
        var decoder: ORTSession?, cached: CachedDecoder?, decoderEP = ""
        if let cachedURL {
            let (session, ep) = try Self.session(env: env, path: cachedURL.path)
            let pastNames = try session.inputNames().filter { $0.hasPrefix("past_key_values.") }
            // Four per layer (decoder and encoder, key and value).
            guard !pastNames.isEmpty, pastNames.count % 4 == 0 else { throw ReadError.badOutput }
            cached = CachedDecoder(session: session, pastNames: pastNames)
            decoderEP = "\(ep), cached, \(pastNames.count / 4) layers"
        } else if let plainURL {
            (decoder, decoderEP) = try Self.session(env: env, path: plainURL.path)
        }
        let (tokens, special) = try Self.tokenizer(tokenizerURL)
        let result = Loaded(env: env, encoder: encoder, decoder: decoder, cached: cached, tokens: tokens, special: special)
        loaded = result
        flagLock.withLock { isLoadedFlag = true }
        #if DEBUG
        print("FormulaReader: loaded in \(Int(Date().timeIntervalSince(start) * 1000)) ms (encoder \(encoderEP), decoder \(decoderEP))")
        #endif
        return result
    }

    /// The plain decoder, loaded on first need when the cached one was loaded instead.
    private func plainDecoder() throws -> ORTSession {
        lock.lock(); defer { lock.unlock() }
        if let decoder = loaded?.decoder { return decoder }
        guard let env = loaded?.env, decoding != .cached, let url = Self.resource("decoder_model.onnx") else { throw ReadError.missingModel }
        let (decoder, _) = try Self.session(env: env, path: url.path)
        loaded?.decoder = decoder
        return decoder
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

        let greedy = { (step: ([Int64]) throws -> Logits) in
            try Self.greedy(start: start, maxTokens: maxTokens, maxSeconds: maxSeconds, shouldStop: shouldStop, step: step)
        }
        let decoded: (ids: [Int64], logprobs: [Double], stop: Stop)
        if let cached = model.cached, !lock.withLock({ cachedFailed }) {
            do {
                decoded = try greedy(try Self.cachedSteps(cached, hidden: hidden))
            } catch ReadError.stopped {
                throw ReadError.stopped
            } catch {
                #if DEBUG
                print("FormulaReader: the cached decoder failed (\(error)); the plain one reads from now on")
                #endif
                if decoding == .cached { throw error }
                lock.withLock { cachedFailed = true }
                decoded = try greedy(Self.plainSteps(try plainDecoder(), hidden: hidden))
            }
        } else {
            decoded = try greedy(Self.plainSteps(try plainDecoder(), hidden: hidden))
        }
        let (ids, logprobs, stop) = decoded
        let raw = Self.decode(ids.dropFirst().map(Int.init), tokens: model.tokens, special: model.special)
        return Reading(
            raw: raw,
            minLogprob: logprobs.min() ?? 0,
            meanLogprob: logprobs.isEmpty ? 0 : logprobs.reduce(0, +) / Double(logprobs.count),
            seconds: Date().timeIntervalSince(start),
            stop: stop
        )
    }

    /// A decoder's logits and how many positions they cover (the scores read are the last position's).
    private typealias Logits = (value: ORTValue, positions: Int)

    /// Greedy decoding from the start token: `step` gets the tokens so far and gives the logits for the next.
    private static func greedy(
        start: Date, maxTokens: Int, maxSeconds: Double, shouldStop: (@Sendable () -> Bool)?, step: ([Int64]) throws -> Logits
    ) throws -> (ids: [Int64], logprobs: [Double], stop: Stop) {
        var ids: [Int64] = [startID]
        var logprobs: [Double] = []
        var stop = Stop.limit
        while ids.count <= maxTokens {
            if Date().timeIntervalSince(start) > maxSeconds { break }
            if shouldStop?() == true { throw ReadError.stopped }
            let (output, positions) = try step(ids)
            let shape = try output.tensorTypeAndShapeInfo().shape.map(\.intValue)
            guard let vocab = shape.last, vocab > 0 else { throw ReadError.badOutput }
            let logits = try output.tensorData()
            guard logits.length >= positions * vocab * MemoryLayout<Float>.size else { throw ReadError.badOutput }
            // The last position's scores: its argmax, and that token's log-probability (logit − logsumexp).
            let row = UnsafeBufferPointer(start: logits.bytes.assumingMemoryBound(to: Float.self) + (positions - 1) * vocab, count: vocab)
            var best = 0
            for index in row.indices where row[index] > row[best] { best = index }
            let top = Double(row[best])
            let sum = row.reduce(0.0) { $0 + exp(Double($1) - top) }
            logprobs.append(-log(sum))
            if Int64(best) == endID { stop = .end; break }
            ids.append(Int64(best))
            if endsInLoop(ids.dropFirst()) { stop = .repeated; break }
        }
        return (ids, logprobs, stop)
    }

    private static func int64s(_ values: [Int64]) throws -> ORTValue {
        let data = NSMutableData(bytes: values, length: values.count * MemoryLayout<Int64>.size)
        return try ORTValue(tensorData: data, elementType: .int64, shape: [1, NSNumber(value: values.count)])
    }

    /// The pinned decoder: the whole sequence each step.
    private static func plainSteps(_ decoder: ORTSession, hidden: ORTValue) -> ([Int64]) throws -> Logits {
        { ids in
            guard let output = try decoder.run(withInputs: ["input_ids": try int64s(ids), "encoder_hidden_states": hidden], outputNames: ["logits"], runOptions: nil)["logits"]
            else { throw ReadError.badOutput }
            return (output, ids.count)
        }
    }

    /// The cached decoder: the first step reads the start token with empty pasts (`use_cache_branch` off) and
    /// keeps every present; later steps read the last token, with the decoder pasts of the step before and the
    /// encoder pasts of the first step (later steps give dummies for those).
    private static func cachedSteps(_ decoder: CachedDecoder, hidden: ORTValue) throws -> ([Int64]) throws -> Logits {
        let empty = try ORTValue(
            tensorData: NSMutableData(length: MemoryLayout<Float>.size) ?? NSMutableData(), elementType: .float,
            shape: [1, NSNumber(value: CachedDecoder.heads), 0, NSNumber(value: CachedDecoder.headSize)]
        )
        var past = Dictionary(uniqueKeysWithValues: decoder.pastNames.map { ($0, empty) })
        let outputNames = Set(["logits"] + decoder.pastNames.map { $0.replacingOccurrences(of: "past_key_values.", with: "present.") })
        return { ids in
            let first = ids.count == 1
            // uint8, not bool: the Objective-C bindings have no bool tensors (export-mathocr-past.py retypes it).
            let branch = try ORTValue(tensorData: NSMutableData(bytes: [UInt8(first ? 0 : 1)], length: 1), elementType: .uInt8, shape: [1])
            var inputs = past
            inputs["input_ids"] = try int64s(first ? ids : [ids[ids.count - 1]])
            inputs["encoder_hidden_states"] = hidden
            inputs["use_cache_branch"] = branch
            let outputs = try decoder.session.run(withInputs: inputs, outputNames: outputNames, runOptions: nil)
            guard let logits = outputs["logits"] else { throw ReadError.badOutput }
            for name in decoder.pastNames where first || name.contains(".decoder.") {
                guard let present = outputs[name.replacingOccurrences(of: "past_key_values.", with: "present.")] else { throw ReadError.badOutput }
                past[name] = present
            }
            return (logits, first ? ids.count : 1)
        }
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
