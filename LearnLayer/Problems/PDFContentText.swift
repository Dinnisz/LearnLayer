//
//  PDFContentText.swift
//  LearnLayer
//

import CoreGraphics
import PDFKit

/// Glyphs from a page's content stream, including symbol-font operators that
/// PDFKit leaves out of `page.string`. The callbacks stay off the main actor;
/// they only fill a buffer the caller reads after the scan returns.
enum PDFContentText {
    static func glyphs(on page: PDFPage) -> [PDFReadingOrder.Glyph] {
        guard let ref = page.pageRef else { return [] }
        return glyphs(on: ref)
    }

    nonisolated static func glyphs(on page: CGPDFPage) -> [PDFReadingOrder.Glyph] {
        let stream = CGPDFContentStreamCreateWithPage(page)
        guard let table = CGPDFOperatorTableCreate() else {
            CGPDFContentStreamRelease(stream)
            return []
        }
        let buffer = ScanBuffer()
        buffer.stream = stream
        let info = Unmanaged.passUnretained(buffer).toOpaque()
        CGPDFOperatorTableSetCallback(table, "q", opSave)
        CGPDFOperatorTableSetCallback(table, "Q", opRestore)
        CGPDFOperatorTableSetCallback(table, "BT", opBegin)
        CGPDFOperatorTableSetCallback(table, "Tc", opCharacterSpacing)
        CGPDFOperatorTableSetCallback(table, "Tw", opWordSpacing)
        CGPDFOperatorTableSetCallback(table, "Tf", opFont)
        CGPDFOperatorTableSetCallback(table, "Tm", opMatrix)
        CGPDFOperatorTableSetCallback(table, "Td", opMove)
        CGPDFOperatorTableSetCallback(table, "Tj", opShow)
        CGPDFOperatorTableSetCallback(table, "TJ", opShowAdjusted)
        let scanner = CGPDFScannerCreate(stream, table, info)
        CGPDFScannerScan(scanner)
        CGPDFScannerRelease(scanner)
        CGPDFOperatorTableRelease(table)
        CGPDFContentStreamRelease(stream)
        return buffer.machine.glyphs
    }
}

private nonisolated func scanBuffer(_ info: UnsafeMutableRawPointer?) -> ScanBuffer? {
    guard let info else { return nil }
    return Unmanaged<ScanBuffer>.fromOpaque(info).takeUnretainedValue()
}

private nonisolated func opSave(scanner: CGPDFScannerRef, info: UnsafeMutableRawPointer?) {
    scanBuffer(info)?.machine.save()
}

private nonisolated func opRestore(scanner: CGPDFScannerRef, info: UnsafeMutableRawPointer?) {
    scanBuffer(info)?.machine.restore()
}

private nonisolated func opBegin(scanner: CGPDFScannerRef, info: UnsafeMutableRawPointer?) {
    scanBuffer(info)?.machine.beginText()
}

private nonisolated func opCharacterSpacing(scanner: CGPDFScannerRef, info: UnsafeMutableRawPointer?) {
    guard let buffer = scanBuffer(info), let value = popNumber(scanner) else { return }
    buffer.machine.setCharacterSpacing(value)
}

private nonisolated func opWordSpacing(scanner: CGPDFScannerRef, info: UnsafeMutableRawPointer?) {
    guard let buffer = scanBuffer(info), let value = popNumber(scanner) else { return }
    buffer.machine.setWordSpacing(value)
}

private nonisolated func opFont(scanner: CGPDFScannerRef, info: UnsafeMutableRawPointer?) {
    guard let buffer = scanBuffer(info) else { return }
    guard let size = popNumber(scanner), let name = popName(scanner) else { return }
    let font = buffer.font(named: name)
    buffer.machine.setFont(font, size: size)
}

private nonisolated func opMatrix(scanner: CGPDFScannerRef, info: UnsafeMutableRawPointer?) {
    guard let buffer = scanBuffer(info) else { return }
    var values: [Double] = []
    for _ in 0..<6 {
        guard let value = popNumber(scanner) else { return }
        values.append(value)
    }
    // The stack pops f, e, d, c, b, a.
    let f = values[0], e = values[1], d = values[2], c = values[3], b = values[4], a = values[5]
    buffer.machine.setMatrix(a, b, c, d, e, f)
}

private nonisolated func opMove(scanner: CGPDFScannerRef, info: UnsafeMutableRawPointer?) {
    guard let buffer = scanBuffer(info) else { return }
    guard let ty = popNumber(scanner), let tx = popNumber(scanner) else { return }
    buffer.machine.moveLine(tx: tx, ty: ty)
}

private nonisolated func opShow(scanner: CGPDFScannerRef, info: UnsafeMutableRawPointer?) {
    guard let buffer = scanBuffer(info), let codes = popCodes(scanner) else { return }
    buffer.machine.show(codes)
}

private nonisolated func opShowAdjusted(scanner: CGPDFScannerRef, info: UnsafeMutableRawPointer?) {
    guard let buffer = scanBuffer(info) else { return }
    var array: CGPDFArrayRef?
    guard CGPDFScannerPopArray(scanner, &array), let array else { return }
    for index in 0..<CGPDFArrayGetCount(array) {
        if let codes = arrayCodes(array, index) {
            buffer.machine.show(codes)
        } else if let kern = arrayNumber(array, index) {
            buffer.machine.adjust(kern)
        }
    }
}

private nonisolated func popNumber(_ scanner: CGPDFScannerRef) -> Double? {
    var value = CGPDFReal(0)
    guard CGPDFScannerPopNumber(scanner, &value) else { return nil }
    return Double(value)
}

private nonisolated func popName(_ scanner: CGPDFScannerRef) -> String? {
    var name: UnsafePointer<CChar>?
    guard CGPDFScannerPopName(scanner, &name), let name else { return nil }
    return String(cString: name)
}

private nonisolated func popCodes(_ scanner: CGPDFScannerRef) -> [Int]? {
    var string: CGPDFStringRef?
    guard CGPDFScannerPopString(scanner, &string), let string else { return nil }
    return codes(in: string)
}

private nonisolated func codes(in string: CGPDFStringRef) -> [Int] {
    let length = CGPDFStringGetLength(string)
    guard length > 0, let bytes = CGPDFStringGetBytePtr(string) else { return [] }
    return (0..<length).map { Int(bytes[$0]) }
}

private nonisolated func arrayCodes(_ array: CGPDFArrayRef, _ index: Int) -> [Int]? {
    var string: CGPDFStringRef?
    guard CGPDFArrayGetString(array, index, &string), let string else { return nil }
    return codes(in: string)
}

private nonisolated func arrayNumber(_ array: CGPDFArrayRef, _ index: Int) -> Double? {
    var value = CGPDFReal(0)
    guard CGPDFArrayGetNumber(array, index, &value) else { return nil }
    return Double(value)
}

private nonisolated final class ScanBuffer {
    var machine = PDFReadingOrder.TextMachine()
    var stream: CGPDFContentStreamRef?
    private var fonts: [String: PDFReadingOrder.ExamFont] = [:]

    func font(named name: String) -> PDFReadingOrder.ExamFont {
        if let cached = fonts[name] { return cached }
        let decoded = decodedFont(named: name) ?? PDFReadingOrder.ExamFont(widths: [:], characters: [:])
        fonts[name] = decoded
        return decoded
    }

    private func decodedFont(named name: String) -> PDFReadingOrder.ExamFont? {
        guard let stream else { return nil }
        guard let object = name.withCString({ CGPDFContentStreamGetResource(stream, "Font", $0) }) else { return nil }
        guard let font = dictionary(object) else { return nil }
        var characters: [Int: String] = [:]
        if let encoding = encodingDictionary(font) {
            var differences: CGPDFArrayRef?
            if CGPDFDictionaryGetArray(encoding, "Differences", &differences), let differences {
                var code = 0
                for index in 0..<CGPDFArrayGetCount(differences) {
                    var integer = CGPDFInteger(0)
                    var glyph: UnsafePointer<CChar>?
                    if CGPDFArrayGetInteger(differences, index, &integer) {
                        code = Int(integer)
                    } else if CGPDFArrayGetName(differences, index, &glyph), let glyph {
                        if let character = PDFReadingOrder.character(forGlyph: String(cString: glyph)) {
                            characters[code] = character
                        }
                        code += 1
                    }
                }
            }
        }
        if characters.isEmpty {
            for code in 32..<127 {
                characters[code] = String(UnicodeScalar(code)!)
            }
        }
        var widths: [Int: Double] = [:]
        var first = CGPDFInteger(0)
        var widthArray: CGPDFArrayRef?
        if CGPDFDictionaryGetInteger(font, "FirstChar", &first),
           CGPDFDictionaryGetArray(font, "Widths", &widthArray), let widthArray {
            for index in 0..<CGPDFArrayGetCount(widthArray) {
                var width = CGPDFReal(0)
                if CGPDFArrayGetNumber(widthArray, index, &width) {
                    widths[Int(first) + index] = Double(width)
                }
            }
        }
        return PDFReadingOrder.ExamFont(widths: widths, characters: characters)
    }

    private func dictionary(_ object: CGPDFObjectRef) -> CGPDFDictionaryRef? {
        var dictionary: CGPDFDictionaryRef?
        let matched = withUnsafeMutablePointer(to: &dictionary) {
            CGPDFObjectGetValue(object, .dictionary, UnsafeMutableRawPointer($0))
        }
        return matched ? dictionary : nil
    }

    private func encodingDictionary(_ font: CGPDFDictionaryRef) -> CGPDFDictionaryRef? {
        var encoding: CGPDFDictionaryRef?
        guard CGPDFDictionaryGetDictionary(font, "Encoding", &encoding) else { return nil }
        return encoding
    }
}
