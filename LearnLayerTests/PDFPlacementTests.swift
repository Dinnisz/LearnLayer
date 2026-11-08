import Foundation
import Testing
@testable import LearnLayer

/// A line the Mac reads on the screen is matched to the page's line it is, to place the page under the window.
@Suite
struct PDFPlacementTests {
    /// MAP2 23/24, page 4, folded as the placement folds them: four lines, two questions.
    let page = [
        "520sejaa2m33rtalquepa232escrevaa1comocombinaaolineardas",
        "matrizesa2aeiecalculeopolinumiocaracteristicodea1",
        "630sejaa2mnnrtalqueartra2tra3etra3tra4mostreque",
    ]

    @Test func wholeLinesMatchAsBefore() {
        #expect(PDFFigureSource.lineMatch("520sejaem3x3rtalquepai2131escrevaaicomocombin0linedas", among: page)?.index == 0)
        #expect(PDFFigureSource.lineMatch("matrizesaaeiecalculeopolinomiocaracterfsticodea", among: page)?.edge == .whole)
    }

    /// Q6's line read in two pieces: its start and its end, each a third anchor for the sparse page.
    @Test func piecesOfALineMatchItsStartAndEnd() {
        let start = PDFFigureSource.lineMatch("630sejaaemrtalquetacrtratra3", among: page)
        #expect(start?.index == 2 && start?.edge == .start)
        let end = PDFFigureSource.lineMatch("etra3tramostreque", among: page)
        #expect(end?.index == 2 && end?.edge == .end)
    }

    @Test func aPieceOfNoLineOrOfTwoAlikeIsNoAnchor() {
        #expect(PDFFigureSource.lineMatch("considereafuncaogdefinida", among: page) == nil)
        let twice = ["abcdefghijklmnopqrstuvwxyz0123", "abcdefghijklmnopqrstuvwxyz4567"]
        #expect(PDFFigureSource.lineMatch("abcdefghijklmnop", among: twice) == nil)
    }
}
