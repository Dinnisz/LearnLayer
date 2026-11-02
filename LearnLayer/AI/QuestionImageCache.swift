//
//  QuestionImageCache.swift
//  LearnLayer
//

import CryptoKit
import Foundation
#if canImport(PDFKit)
import PDFKit
#endif

/// Keys and pictures sent with a question: hashed for the answer cache, cropped
/// to the detected question region before the model sees them.
enum QuestionImageCache {
    /// Stable digest of the JPEGs actually sent (content, not byte length).
    static func digest(_ images: [Data]) -> String {
        guard !images.isEmpty else { return "" }
        let material = images.map { data in
            SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        }.joined(separator: "|")
        return DiskCache<ProblemSolution>.key(for: material)
    }

#if canImport(PDFKit)
    /// Pictures cropped to the question (and its figures), at most 1100 px per side.
    static func modelImages(for question: ExamQuestion, on page: PDFPage, pages: [PDFPage]? = nil) -> [Data] {
        let listed = pages ?? QuestionPages.pages(for: question, on: page)
        if QuestionPages.textSuffices(for: question, pages: listed) { return [] }
        return QuestionPages.images(for: question, on: page, pages: listed)
    }

    /// When only JPEGs are already on hand, pass them through; otherwise crop from the page.
    static func modelImages(existing: [Data], question: ExamQuestion?, page: PDFPage?) -> [Data] {
        guard existing.isEmpty, let question, let page else { return existing }
        let cropped = modelImages(for: question, on: page)
        return cropped.isEmpty ? existing : cropped
    }
#endif
}
