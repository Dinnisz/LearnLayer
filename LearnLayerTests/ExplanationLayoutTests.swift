import CoreGraphics
import Foundation
import Testing
@testable import LearnLayer

/// The explanation's words on the left and its figures on the right, readable at every
/// window size, with the one tutor body resting beside them.
@Suite @MainActor
struct ExplanationLayoutTests {
    private func layout(width: CGFloat, height: CGFloat = 900, hasFigure: Bool = true) -> ExplanationLayout {
        let compact = Stage.isCompact(CGSize(width: width, height: height))
        let margin: CGFloat = compact ? 12 : 28
        return ExplanationLayout.make(
            windowWidth: width, margin: margin, stackedWidth: width - 2 * margin, hasFigure: hasFigure, compact: compact
        )
    }

    // MARK: Columns

    @Test func aWideWindowPutsTheWordsLeftAndTheFiguresRight() throws {
        let wide = layout(width: 1440)
        #expect(wide.arrangement == .sideBySide)
        let figure = try #require(wide.figureWidth)
        #expect(figure > 0)
        #expect(wide.textWidth >= ExplanationLayout.textMinimum)
        // Words, gutter, figures, left to right, inside the stage's margins.
        #expect(abs(wide.textWidth + wide.gutter + figure - wide.panelWidth) < 0.001)
        #expect(wide.panelWidth <= 1440 - 2 * 28 + 0.001)
    }

    @Test func theWordsKeepAReadableMeasureAndTheFigureTakesTheRest() throws {
        let huge = layout(width: 2560)
        #expect(huge.arrangement == .sideBySide)
        #expect(huge.textWidth == ExplanationLayout.readableMeasure)
        #expect(huge.figureWidth == ExplanationLayout.wideFigureMaximum)
        let large = layout(width: 1440)
        #expect(large.textWidth == ExplanationLayout.readableMeasure)
        let figure = try #require(large.figureWidth)
        #expect(figure > ExplanationLayout.figureMaximum)
        #expect(figure <= ExplanationLayout.wideFigureMaximum)
    }

    @Test func aMidSizeWindowSharesTheWidthAsBefore() throws {
        // 1100 wide: the figure gets 42 % of the 1044 between the margins, the words the rest.
        let mid = layout(width: 1100)
        #expect(mid.arrangement == .sideBySide)
        let figure = try #require(mid.figureWidth)
        #expect(abs(figure - 1044 * 0.42) < 0.001)
        #expect(abs(mid.panelWidth - 1044) < 0.001)
        #expect(mid.gutter == 32)
    }

    @Test func aNarrowWindowStacksTheFiguresUnderTheWords() {
        let narrow = layout(width: 640)
        #expect(narrow.arrangement == .stacked)
        #expect(narrow.figureWidth == nil)
        #expect(abs(narrow.panelWidth - (640 - 2 * 28)) < 0.001)
        #expect(narrow.textWidth == narrow.panelWidth)
    }

    @Test func aShortWindowKeepsTheFigureBesideTheSteps() throws {
        // Stacking would push the figure below the fold of a 400-high window.
        let short = layout(width: 480, height: 400)
        #expect(short.arrangement == .sideBySide)
        let figure = try #require(short.figureWidth)
        #expect(figure <= ExplanationLayout.compactFigureMaximum)
        #expect(short.gutter == 12)
        #expect(short.textWidth >= ExplanationLayout.compactTextMinimum)
    }

    @Test func noFigureMeansOneColumn() {
        let plain = layout(width: 1440, hasFigure: false)
        #expect(plain.arrangement == .stacked)
        #expect(plain.figureWidth == nil)
    }

    @Test func aWindowTooNarrowForReadableWordsStacks() {
        let tiny = ExplanationLayout.make(windowWidth: 300, margin: 12, stackedWidth: 276, hasFigure: true, compact: true)
        #expect(tiny.arrangement == .stacked)
        #expect(tiny.panelWidth == 276)
    }

    @Test func everyWidthStaysReadableAndInsideTheStage() throws {
        for width in stride(from: CGFloat(720), through: 2880, by: 40) {
            let each = layout(width: width)
            let content = width - 2 * 28
            #expect(each.arrangement == .sideBySide)
            #expect(each.textWidth >= ExplanationLayout.textMinimum)
            #expect(each.textWidth <= ExplanationLayout.readableMeasure)
            let figure = try #require(each.figureWidth)
            #expect(figure <= ExplanationLayout.wideFigureMaximum)
            #expect(each.panelWidth <= content + 0.001)
        }
    }

    // MARK: The body beside the content

    @Test func theBodyRestsBesideTheContentWhenThereIsRoom() {
        let huge = layout(width: 2560)
        let half = CGFloat(VoiceMascot.size) / 2
        #expect(huge.mascotHome.x - half >= huge.panelWidth)
        #expect(huge.mascotHome.x + half <= 2560 - 2 * 28)
        // Level with the top of the explanation, not in a far corner.
        #expect(huge.mascotHome.y == half)
    }

    @Test func aFullWidthPanelHasTheBodyJustAboveItsRightEnd() {
        let mid = layout(width: 1100)
        let half = CGFloat(VoiceMascot.size) / 2
        #expect(mid.mascotHome.y < 0)
        #expect(mid.mascotHome.x + half <= mid.panelWidth + 0.001)
        // Over the figure column, so a trip into the figure is short.
        #expect(mid.mascotHome.x > mid.textWidth + mid.gutter)
    }

    @Test func theRestingSpotStaysOnTheStage() {
        let size = CGSize(width: 800, height: 600)
        let inset = VoiceMascot.size / 2 + Double(MascotHome.edgeInset)
        let off = MascotHome.point(corner: .bottomTrailing, in: size, anchor: CGPoint(x: 2000, y: -300))
        #expect(off.x == 800 - inset && off.y == inset)
        let inside = MascotHome.point(corner: .bottomTrailing, in: size, anchor: CGPoint(x: 300, y: 200))
        #expect(inside == MascotPoint(x: 300, y: 200))
    }

    @Test func withoutContentTheBodyKeepsItsCorner() {
        let size = CGSize(width: 800, height: 600)
        let inset = 20 + VoiceMascot.size / 2
        #expect(MascotHome.point(corner: .bottomTrailing, in: size, anchor: nil) == MascotPoint(x: 800 - inset, y: 600 - inset))
        #expect(MascotHome.point(corner: .topLeading, in: size, anchor: nil) == MascotPoint(x: inset, y: inset))
        let nan = CGPoint(x: CGFloat.nan, y: 10)
        #expect(MascotHome.point(corner: .topLeading, in: size, anchor: nan) == MascotPoint(x: inset, y: inset))
    }

    @Test func draggingTheBodyAwayKeepsItInItsCornerUntilTheStageCloses() {
        let controller = MascotController()
        let saved = controller.corner
        defer { controller.corner = saved }
        controller.contentAnchor = CGPoint(x: 500, y: 300)
        #expect(controller.restingAnchor == CGPoint(x: 500, y: 300))
        controller.snapCorner(in: CGSize(width: 1000, height: 800), at: CGPoint(x: 50, y: 50))
        #expect(controller.restingAnchor == nil)
        controller.releaseContentAnchor()
        #expect(controller.contentAnchor == nil)
        controller.contentAnchor = CGPoint(x: 10, y: 20)
        #expect(controller.restingAnchor == CGPoint(x: 10, y: 20))
    }
}
