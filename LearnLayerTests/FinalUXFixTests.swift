import CoreGraphics
import Foundation
import Testing
@testable import LearnLayer

/// The single tutor body, the calmer stay near the content, one voice, balanced file access.
@Suite @MainActor
struct FinalUXFixTests {
    // MARK: One mascot

    @Test func theFigureSphereStartsWhereTheCornerBodyRests() throws {
        // A 400 × 200 picture of a 10 × 5 scene drawn at (100, 50) in the window: 40 points per unit.
        let canvas = CGRect(x: 100, y: 50, width: 400, height: 200)
        let start = MascotStart.world(resting: CGPoint(x: 140, y: 230), canvas: canvas, width: 10, height: 5)
        let point = try #require(start)
        #expect(abs(point.x - 1.0) < 1e-9)
        // 230 is 180 below the canvas top: 20 points above its bottom, half a unit up.
        #expect(abs(point.y - 0.5) < 1e-9)
    }

    @Test func aBodyOutsideThePictureStartsAtItsNearestEdge() throws {
        let canvas = CGRect(x: 100, y: 50, width: 400, height: 200)
        let far = try #require(MascotStart.world(resting: CGPoint(x: 900, y: -40), canvas: canvas, width: 10, height: 5))
        #expect(abs(far.x - 9.7) < 1e-9 && abs(far.y - 4.7) < 1e-9)
        #expect(MascotStart.world(resting: nil, canvas: canvas, width: 10, height: 5) == nil)
        #expect(MascotStart.world(resting: .zero, canvas: .zero, width: 10, height: 5) == nil)
    }

    @Test func aTripStartsFromTheBodyAndFallsBackToTheCorner() throws {
        let trip = MascotTrip(target: Point2D(x: 3, y: 2), shown: true)
        let scene = Illustration(
            title: "t", width: 6, height: 6, duration: 8, parameters: nil,
            elements: [.init(kind: .point, x: trip.x, y: trip.y)], mascotHoldsUntil: trip.holdsUntil
        )
        let compiled = CompiledIllustration(scene)
        #expect(compiled.isDrawable)
        let element = scene.elements[0]
        // Before the trip: where the stage says the body is.
        let given = ["t": 0.0, "mascotX": 5.0, "mascotY": 1.0]
        let beforeX = try #require(compiled.value(element.x, given))
        let beforeY = try #require(compiled.value(element.y, given))
        #expect(beforeX == 5.0 && beforeY == 1.0)
        // After it: at the target, wherever it started.
        let arrived = ["t": trip.moveEnd + 1, "mascotX": 5.0, "mascotY": 1.0]
        let afterX = try #require(compiled.value(element.x, arrived))
        let afterY = try #require(compiled.value(element.y, arrived))
        #expect(abs(afterX - 3.0) < 1e-6 && abs(afterY - 2.0) < 1e-6)
        // With no stage the corner stands in, so the figure still draws.
        let alone = try #require(compiled.value(element.x, ["t": 0]))
        #expect(abs(alone - CompiledIllustration.defaultMascotStart.x) < 1e-9)
        #expect(scene.mascotHoldsUntil == trip.morphEnd)
    }

    @Test func thePhysicsFiguresMarkTheirTrip() throws {
        for figure in PremadeFigure.animatedGallery where ["motionScene", "verticalThrow", "inclinedBlock"].contains(figure.type) {
            let scene = try #require(figure.compile(title: "t", language: "Portuguese (Portugal)"))
            #expect(scene.mascotHoldsUntil != nil, "\(figure.type)")
            #expect(scene.elements.contains { $0.x?.contains("mascotX") == true }, "\(figure.type)")
        }
    }

    // MARK: Staying near the content

    @Test func theBodyWaitsBesideTheEndOfWhatItPointedAt() {
        let target = MascotTarget(
            shape: .arrow, center: MascotPoint(x: 200, y: 300),
            path: [MascotPoint(x: 100, y: 300), MascotPoint(x: 220, y: 300)], startedAt: 0, duration: 1
        )
        let spot = target.dwellPoint(bodySize: 84)
        #expect(spot.x > 220 && spot.y < 300)
        #expect(hypot(spot.x - 220, spot.y - 300) < 120)
        // A target with no line waits by its centre.
        let still = MascotTarget(shape: .orb, center: MascotPoint(x: 50, y: 60), path: [], startedAt: 0, duration: 0)
        #expect(still.dwellPoint(bodySize: 84).x > 50)
    }

    @Test func waitingIsCalmerThanTravelling() {
        for distance in [10.0, 100.0, 600.0] {
            #expect(MascotKinematics.dwellSmoothTime(distance: distance) > MascotKinematics.travelSmoothTime(distance: distance))
        }
        #expect(MascotKinematics.dwellDeadZone > 0)
    }

    // MARK: One voice

    @Test func theIntroLineUsesTheVoiceOfEveryReply() {
        let reply = SpeechVoicePlan.selection(
            locale: VoiceTutorProvider.tutorLocale, storedVoice: "river", model: SpeechPrice.defaultModel
        )
        let filler = SpeechVoicePlan.selection(locale: ThinkingFiller.locale, storedVoice: "river", model: SpeechPrice.defaultModel)
        #expect(ThinkingFiller.locale == VoiceTutorProvider.tutorLocale)
        #expect(filler == reply)
        #expect(filler.voice == SpeechVoicePlan.europeanPortugueseVoice)
        // The Mac's voice is the one shared choice, too.
        let installed = [
            SystemVoiceChoice(name: "Luciana", language: "pt-BR", identifier: "br"),
            SystemVoiceChoice(name: "Joana", language: "pt-PT", identifier: "pt"),
        ]
        #expect(SystemVoicePlan.pick(locale: ThinkingFiller.locale, available: installed)?.identifier == "pt")
        #expect(SystemVoicePlan.pick(locale: VoiceTutorProvider.tutorLocale, available: installed)?.identifier == "pt")
    }

    // MARK: Files

    @Test func aScopeIsStoppedOnceAndNeverForAFileOutsideAScope() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("scope-\(UUID().uuidString).pdf")
        try Data("x".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let scope = SecurityScope(url)
        scope.stop()
        scope.stop()
        #expect(!scope.isActive)
    }

    @Test func aBookmarkFindsTheFileAgainAndNotAMissingOne() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("bookmark-\(UUID().uuidString).pdf")
        try Data("x".utf8).write(to: url)
        let link = try #require(DocumentBookmark.make(for: url))
        let found = try #require(DocumentBookmark.resolve(link))
        #expect(found.url.standardizedFileURL.lastPathComponent == url.lastPathComponent)
        try FileManager.default.removeItem(at: url)
        #expect(DocumentBookmark.resolve(link) == nil)
    }

    @Test func aPDFArrivingTwiceInAMomentOpensOnce() {
        let inbox = DocumentInbox()
        let url = URL(fileURLWithPath: "/tmp/exam.pdf")
        let now = Date()
        inbox.receive([url], now: now)
        inbox.receive([url], now: now.addingTimeInterval(0.4))
        #expect(inbox.pending == [url])
        inbox.receive([URL(fileURLWithPath: "/tmp/notes.txt")], now: now)
        #expect(inbox.pending == [url])
        #expect(inbox.take() == url)
        #expect(inbox.take() == nil)
        // Later, the same file is a new request.
        inbox.receive([url], now: now.addingTimeInterval(5))
        #expect(inbox.pending == [url])
    }

    // MARK: Selecting text

    @Test func onlyAStillSingleClickOpensAnEquation() {
        #expect(ReaderPDFView.isPlainClick(moved: 0, clickCount: 1, selection: ""))
        #expect(!ReaderPDFView.isPlainClick(moved: 30, clickCount: 1, selection: "x = 2"))
        #expect(!ReaderPDFView.isPlainClick(moved: 1, clickCount: 2, selection: "x"))
        #expect(!ReaderPDFView.isPlainClick(moved: 2, clickCount: 1, selection: "x"))
    }
}
