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

    // MARK: Big screens

    @Test func theLaptopScreenIsDrawnAtItsOwnSizeAndABigOneLarger() {
        #expect(StageScale.factor(height: 956) == 1)
        #expect(StageScale.factor(height: 900) == 1)
        #expect(StageScale.factor(height: 360) == 1)
        #expect(abs(StageScale.factor(height: 1440) - 1440 / 956) < 0.0001)
        // A 5K screen stops at the largest step.
        #expect(StageScale.factor(height: 2880) == StageScale.maximum)
    }

    @Test func aBigScreenGrowsTheColumnsWithTheLetters() throws {
        let scale = StageScale.factor(height: 1440)
        let margin = 28 * scale
        let big = ExplanationLayout.make(
            windowWidth: 2560, margin: margin, stackedWidth: 2560 - 2 * margin, hasFigure: true, compact: false, scale: scale
        )
        #expect(big.arrangement == .sideBySide)
        #expect(abs(big.textWidth - ExplanationLayout.readableMeasure * scale) < 0.001)
        #expect(abs(big.gutter - 32 * scale) < 0.001)
        let figure = try #require(big.figureWidth)
        #expect(figure > ExplanationLayout.wideFigureMaximum)
        #expect(big.panelWidth <= 2560 - 2 * margin + 0.001)
        // At scale 1 the laptop's layout is the one it always had.
        let laptop = ExplanationLayout.make(windowWidth: 1470, margin: 28, stackedWidth: 1414, hasFigure: true, compact: false, scale: 1)
        #expect(laptop == ExplanationLayout.make(windowWidth: 1470, margin: 28, stackedWidth: 1414, hasFigure: true, compact: false))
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

    @Test func theCornerClearsADockOnTheBottomLeftOrRight() {
        let size = CGSize(width: 1440, height: 900)
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let margin = Double(MascotScreenClearance.margin)
        let half = VoiceMascot.size / 2
        // CGFloat, as the clearance is: `#expect` compares a CGFloat with a Double through an
        // implicit conversion inside its expansion, which fails even when both print 24.0.
        let menuBar: CGFloat = 24

        let bottomDock = CGRect(x: 0, y: 80, width: 1440, height: 900 - 80 - menuBar)
        let bottom = MascotScreenClearance.overlap(viewOnScreen: screen, visibleFrame: bottomDock)
        #expect(bottom.bottom == 80)
        #expect(bottom.top == menuBar)
        #expect(bottom.left == 0 && bottom.right == 0)
        let lowered = MascotHome.point(corner: .bottomTrailing, in: size, anchor: nil, clearance: bottom)
        #expect(lowered.x == 1440 - (20 + half))
        #expect(lowered.y == 900 - (80 + margin + half))
        // The whole body sits above the Dock, with the margin between them.
        #expect(900 - (lowered.y + half) >= 80 + margin)

        let leftDock = CGRect(x: 70, y: 0, width: 1440 - 70, height: 900 - menuBar)
        let left = MascotScreenClearance.overlap(viewOnScreen: screen, visibleFrame: leftDock)
        #expect(left.left == 70 && left.right == 0 && left.bottom == 0)
        let leading = MascotHome.point(corner: .bottomLeading, in: size, anchor: nil, clearance: left)
        #expect(leading.x == 70 + margin + half)
        #expect(leading.y == 900 - (20 + half))

        let rightDock = CGRect(x: 0, y: 0, width: 1440 - 70, height: 900 - menuBar)
        let right = MascotScreenClearance.overlap(viewOnScreen: screen, visibleFrame: rightDock)
        #expect(right.right == 70 && right.left == 0 && right.bottom == 0)
        let trailing = MascotHome.point(corner: .bottomTrailing, in: size, anchor: nil, clearance: right)
        #expect(trailing.x == 1440 - (70 + margin + half))
        #expect(trailing.y == 900 - (20 + half))

        // A menu bar taller than the usual 20pt inset moves a top corner down.
        let topped = MascotHome.point(corner: .topTrailing, in: size, anchor: nil, clearance: bottom)
        #expect(topped.y == Double(menuBar) + margin + half)
    }

    @Test func aHiddenDockAndAClearWindowLeaveTheCornerWhereItWas() {
        let size = CGSize(width: 1440, height: 900)
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let inset = 20 + VoiceMascot.size / 2
        // Auto-hide: the Dock takes no space, only the menu bar does.
        let hidden = CGRect(x: 0, y: 0, width: 1440, height: 876)
        let clearance = MascotScreenClearance.overlap(viewOnScreen: screen, visibleFrame: hidden)
        #expect(clearance.bottom == 0 && clearance.left == 0 && clearance.right == 0)
        #expect(clearance.top == 24)
        let home = MascotHome.point(corner: .bottomTrailing, in: size, anchor: nil, clearance: clearance)
        #expect(home == MascotPoint(x: 1440 - inset, y: 900 - inset))

        // A window that already sits inside the visible frame is not moved.
        let visible = CGRect(x: 0, y: 80, width: 1440, height: 796)
        let window = CGRect(x: 120, y: 160, width: 800, height: 600)
        #expect(MascotScreenClearance.overlap(viewOnScreen: window, visibleFrame: visible) == .none)
        let stage = CGSize(width: 800, height: 600)
        let plain = MascotHome.point(corner: .bottomTrailing, in: stage, anchor: nil)
        let clear = MascotHome.point(corner: .bottomTrailing, in: stage, anchor: nil, clearance: .none)
        #expect(clear == plain)
    }

    @Test func aRestingSpotUnderTheDockIsLiftedClearOfIt() {
        let size = CGSize(width: 1440, height: 900)
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let visible = CGRect(x: 0, y: 80, width: 1440, height: 900 - 80 - 24)
        let clearance = MascotScreenClearance.overlap(viewOnScreen: screen, visibleFrame: visible)
        let margin = Double(MascotScreenClearance.margin)
        let limit = 900 - (80 + margin + VoiceMascot.size / 2)
        let buried = MascotHome.point(corner: .bottomTrailing, in: size, anchor: CGPoint(x: 400, y: 880), clearance: clearance)
        #expect(buried == MascotPoint(x: 400, y: limit))
        let mid = MascotHome.point(corner: .bottomTrailing, in: size, anchor: CGPoint(x: 400, y: 200), clearance: clearance)
        #expect(mid == MascotPoint(x: 400, y: 200))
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
