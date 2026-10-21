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
}
