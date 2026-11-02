import CoreGraphics
import Testing
@testable import LearnLayer

@Suite @MainActor
struct StageLayoutTests {
    @Test func aShortWindowUsesTheCompactStage() {
        #expect(Stage.isCompact(CGSize(width: 480, height: 360)))
        #expect(Stage.isCompact(CGSize(width: 1440, height: 400)))
        #expect(!Stage.isCompact(CGSize(width: 1100, height: 800)))
        #expect(!Stage.isCompact(CGSize(width: 1370, height: 830)))
        #expect(!Stage.isCompact(CGSize(width: 1440, height: 900)))
        #expect(Stage.compactWindowHeight == 420)
    }

    @Test func formulasLeadTheSolutionsRightColumn() {
        #expect(SideColumnItem.order(formulas: true, figure: true, graph: true, illustration: true)
            == [.formulas, .figure, .graph, .illustration])
        #expect(SideColumnItem.order(formulas: true, figure: true, graph: false, illustration: false)
            == [.formulas, .figure])
        #expect(SideColumnItem.order(formulas: false, figure: true, graph: true, illustration: false)
            == [.figure, .graph])
        #expect(SideColumnItem.order(formulas: false, figure: false, graph: false, illustration: false).isEmpty)
    }
}
