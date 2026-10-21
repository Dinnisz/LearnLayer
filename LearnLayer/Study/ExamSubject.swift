import Foundation

/// The national-exam subjects a student typically sits. Stored as the same
/// English names the tutor writes on a PDF; the student can still type another.
enum ExamSubject: String, CaseIterable, Identifiable {
    case mathematicsA = "Mathematics A"
    case mathematicsB = "Mathematics B"
    case macs = "MACS"
    case physicsChemistryA = "Physics and Chemistry A"
    case biologyGeology = "Biology and Geology"
    case portuguese = "Portuguese"
    case philosophy = "Philosophy"
    case historyA = "History A"
    case geographyA = "Geography A"
    case english = "English"
    case french = "French"
    case descriptiveGeometryA = "Descriptive Geometry A"
    case economicsA = "Economics A"

    var id: String { rawValue }
}
