import Foundation
import Testing
@testable import LearnLayer

/// How the mascot moves: easing with no overshoot, slow trips, morphing outlines, and
/// the small movements of feedback.
@Suite @MainActor
struct MascotMotionTests {
    private func settle(_ point: inout SmoothPoint, to goal: MascotPoint, smoothTime: Double, seconds: Double) -> [Double] {
        var speeds: [Double] = []
        let frames = Int(seconds * 60)
        for _ in 0..<frames {
            point.advance(toward: goal, smoothTime: smoothTime, dt: 1.0 / 60)
            speeds.append(point.speed)
        }
        return speeds
    }

    @Test func aValueEasesToItsTargetAndNeverPassesIt() {
        var value = SmoothValue(0)
        var last = 0.0
        for _ in 0..<(60 * 4) {
            value.advance(toward: 100, smoothTime: 0.3, dt: 1.0 / 60)
            #expect(value.value >= last - 1e-9)
            #expect(value.value <= 100 + 1e-9)
            last = value.value
        }
        #expect(abs(value.value - 100) < 0.5)
    }

    @Test func aPointSpeedsUpThenSlowsDown() {
        var point = SmoothPoint(MascotPoint(x: 0, y: 0))
        let speeds = settle(&point, to: MascotPoint(x: 200, y: 0), smoothTime: 0.3, seconds: 5)
        let peak = speeds.max() ?? 0
        #expect(peak > 0)
        #expect(speeds[0] < peak * 0.2, "it starts gently")
        let peakAt = speeds.firstIndex(of: peak) ?? 0
        #expect(peakAt > 5 && peakAt < speeds.count - 5, "the fastest moment is in the middle")
        #expect((speeds.last ?? 1) < 0.5, "it ends gently")
        #expect(abs(point.position.x - 200) < 0.5)
        #expect(abs(point.position.y) < 1e-9)
    }

    @Test func aTripAcrossThePageTakesMoreThanASecondAndFarerIsFasterButNotMuchLonger() {
        func seconds(to distance: Double) -> Double {
            var point = SmoothPoint(MascotPoint(x: 0, y: 0))
            let smooth = MascotKinematics.travelSmoothTime(distance: distance)
            for frame in 1...(60 * 10) {
                point.advance(toward: MascotPoint(x: distance, y: 0), smoothTime: smooth, dt: 1.0 / 60)
                if point.position.x >= distance * 0.95 { return Double(frame) / 60 }
            }
            return .infinity
        }
        let near = seconds(to: 80), far = seconds(to: 700)
        #expect(far > 1.0, "much slower than a quick spring")
        #expect(far < 4.0)
        #expect(far < near * 2, "twice as far is not twice as long")
        #expect(MascotKinematics.travelSmoothTime(distance: 500) > MascotKinematics.travelSmoothTime(distance: 50))
        #expect(MascotKinematics.travelSmoothTime(distance: 1e9) <= 0.44)
        #expect(MascotKinematics.travelSmoothTime(distance: .nan) == MascotKinematics.travelSmoothTime(distance: 0))
        #expect(MascotKinematics.travelSmoothTime(distance: 100, returning: true) > MascotKinematics.travelSmoothTime(distance: 100))
    }

    @Test func theChaserEasesLeavesATrailAndSnapsWhenAsked() {
        let chaser = MascotChaser()
        let start = chaser.advance(to: MascotPoint(x: 10, y: 10), smoothTime: 0.4, now: 0, snap: false)
        #expect(start == MascotPoint(x: 10, y: 10))
        var now = 0.0
        var last = 10.0
        var trailed = false
        for _ in 0..<(60 * 6) {
            now += 1.0 / 60
            let position = chaser.advance(to: MascotPoint(x: 310, y: 10), smoothTime: 0.4, now: now, snap: false)
            #expect(position.x >= last - 1e-9)
            #expect(position.x <= 310 + 1e-9)
            last = position.x
            if !chaser.trail.isEmpty { trailed = true }
        }
        #expect(trailed)
        #expect(abs(last - 310) < 0.5)
        #expect(chaser.trail.isEmpty, "the trail has faded once it has arrived")
        let jumped = chaser.advance(to: MascotPoint(x: 0, y: 0), smoothTime: 0.4, now: now + 0.01, snap: true)
        #expect(jumped == MascotPoint(x: 0, y: 0))
        chaser.shift(byX: 5, y: 7)
        #expect(chaser.position == MascotPoint(x: 5, y: 7))
    }

    @Test func theOutlinesMorphPointByPoint() {
        #expect(MascotShapes.orbOutline.count == MascotShapes.samples)
        #expect(MascotShapes.penOutline.count == MascotShapes.samples)
        #expect(MascotShapes.arrowOutline.count == MascotShapes.samples)
        for point in MascotShapes.orbOutline { #expect(abs((point.x * point.x + point.y * point.y).squareRoot() - 1) < 1e-9) }
        for point in MascotShapes.penOutline + MascotShapes.arrowOutline {
            #expect((point.x * point.x + point.y * point.y).squareRoot() <= 1.0 + 1e-9, "inside the orb's circle")
        }
        #expect(MascotShapes.morphed(.settled(on: .orb)) == MascotShapes.orbOutline)
        #expect(MascotShapes.morphed(.settled(on: .pen)) == MascotShapes.penOutline)
        #expect(MascotShapes.morphed(.settled(on: .arrow)) == MascotShapes.arrowOutline)

        let half = MascotShapes.morphed(MascotMorph(orb: 0.5, pen: 0, arrow: 0.5))
        for index in half.indices {
            let expectedX = (MascotShapes.orbOutline[index].x + MascotShapes.arrowOutline[index].x) / 2
            let expectedY = (MascotShapes.orbOutline[index].y + MascotShapes.arrowOutline[index].y) / 2
            #expect(abs(half[index].x - expectedX) < 1e-9)
            #expect(abs(half[index].y - expectedY) < 1e-9)
        }
        #expect(MascotMorph(orb: 2, pen: 0, arrow: 2).normalized == MascotMorph(orb: 0.5, pen: 0, arrow: 0.5))
        #expect(MascotMorph(orb: 0, pen: 0, arrow: 0).normalized == MascotMorph.settled(on: .orb))
        #expect(!MascotMorph.settled(on: .orb).isShaped)
        #expect(MascotMorph.settled(on: .pen).isShaped)
    }

    @Test func theLastStretchOfAMorphHasNoPop() {
        func gap(_ a: [MascotPoint], _ b: [MascotPoint]) -> Double {
            zip(a, b).map { hypot($0.x - $1.x, $0.y - $1.y) }.max() ?? 0
        }
        for shape in [MascotShape.orb, .pen, .arrow] {
            let exact = MascotShapes.outline(shape)
            var last = MascotShapes.covering(.settled(on: .orb))
            var steps: [Double] = []
            // Walk from 0.85 to the full weight of `shape` in small steps.
            for step in 0...150 {
                let weight = 0.85 + 0.15 * Double(step) / 150
                let rest = 1 - weight
                let morph = shape == .orb
                    ? MascotMorph(orb: weight, pen: rest, arrow: 0)
                    : (shape == .pen ? MascotMorph(orb: rest, pen: weight, arrow: 0) : MascotMorph(orb: rest, pen: 0, arrow: weight))
                let now = MascotShapes.covering(morph)
                if step > 0 { steps.append(gap(last, now)) }
                last = now
            }
            #expect((steps.max() ?? 0) < 0.06, "\(shape) arrives without a jump")
            #expect(gap(last, exact) < 1e-9, "\(shape) ends on its exact outline")
        }
        #expect(MascotShapes.settleSnap(0.5) == 0)
        #expect(MascotShapes.settleSnap(0.999) > 0.999)
    }

    @Test func theBodySizeFollowsTheVoiceWithoutJumping() {
        func frame(_ presence: MascotPresence, level: Double) -> MascotFrame {
            VoiceMascot.demoFrame(presence: presence, expression: .happy, transient: nil, aim: .rest, level: level)
        }
        let state = MascotBodyState()
        var time = 1000.0
        _ = state.advance(frame: frame(.idle, level: 0), time: time)
        var last = state.advance(frame: frame(.idle, level: 0), time: time + 1.0 / 60).radiusFactor
        // Idle to a loud listening frame: the size glides, with no frame-to-frame jump.
        var biggest = 0.0
        for index in 0..<120 {
            time += 1.0 / 60
            let level = index.isMultiple(of: 2) ? 1.0 : 0.0
            let look = state.advance(frame: frame(.listening, level: level), time: time)
            biggest = max(biggest, abs(look.radiusFactor - last))
            last = look.radiusFactor
        }
        #expect(biggest < 0.05, "a jittery level does not make the orb jump")
        #expect(VoiceMascot.radiusFactor(presence: .listening, level: .nan, breathe: 0) == 0.48)
        #expect(VoiceMascot.radiusFactor(presence: .speaking, level: 9, breathe: 0) == 0.8)

        let floating = MascotBodyState()
        _ = floating.advance(frame: frame(.idle, level: 0), time: 5)
        _ = floating.advance(frame: frame(.thinking, level: 0), time: 5.02)
        let look = floating.advance(frame: frame(.thinking, level: 0), time: 5.04)
        #expect(look.idle > 0.8 && look.idle < 1, "the float fades out instead of snapping")
        #expect(look.thinking > 0 && look.thinking < 0.2, "the glow fades in")
    }

    @Test func theNibAndThePointAreWhereTheyShouldBe() {
        let pen = MascotShapes.tip(of: .pen)
        #expect(pen.x < 0 && pen.y > 0, "the nib is to the lower left")
        #expect(MascotShapes.tip(of: .arrow) == MascotPoint(x: 0, y: 0.95))
        #expect(MascotShapes.tip(of: .orb) == MascotPoint(x: 0, y: 0))
        let nearest = MascotShapes.penOutline.map { hypotenuse($0.x - pen.x, $0.y - pen.y) }.min() ?? 1
        #expect(nearest < 0.1, "the outline reaches the nib")
    }

    private func hypotenuse(_ x: Double, _ y: Double) -> Double { (x * x + y * y).squareRoot() }

    @Test func theBodyBlinksOftenEnoughToBeNoticedAndBrieflyEnoughToBeNatural() {
        #expect(abs(MascotKinematics.blink(at: 0.09) - 1) < 1e-9)
        #expect(MascotKinematics.blink(at: 1) == 0)
        #expect(abs(MascotKinematics.blink(at: 4.6 + 0.09) - 1) < 1e-6)
        var shut = 0
        for step in 0..<4600 where MascotKinematics.blink(at: Double(step) / 1000) > 0 { shut += 1 }
        #expect(shut > 100 && shut < 300)
    }

    @Test func feedbackMovesOnceAndSettles() {
        #expect(MascotKinematics.hop(age: -1) == 0)
        #expect(MascotKinematics.hop(age: 0.225) > 3)
        #expect(MascotKinematics.hop(age: 1.0) == 0)
        var tallest = 0.0
        for step in 0..<100 { tallest = max(tallest, MascotKinematics.hop(age: Double(step) / 100)) }
        #expect(tallest <= 7 && tallest > 3, "a small hop")

        var early = 0.0, late = 0.0
        for step in 0..<30 { early = max(early, abs(MascotKinematics.shake(age: Double(step) / 100))) }
        for step in 80..<110 { late = max(late, abs(MascotKinematics.shake(age: Double(step) / 100))) }
        #expect(early > late, "the shake dies away")
        #expect(early <= 3, "and is gentle")
        #expect(MascotKinematics.shake(age: 2) == 0)

        #expect(MascotKinematics.bulb(age: 0) == 0)
        #expect(MascotKinematics.bulb(age: 0.3) == 1)
        #expect(MascotKinematics.bulb(age: 2) == 1)
    }

    @Test func confettiIsThrownUpAndFadesOut() {
        let fresh = MascotConfetti.particles(age: 0)
        #expect(fresh.count == MascotConfetti.count)
        #expect(fresh.allSatisfy { $0.x == 0 && $0.y == 0 && $0.alpha == 1 })
        let later = MascotConfetti.particles(age: 0.6)
        #expect(later.allSatisfy { $0.alpha < 1 && $0.alpha > 0 })
        #expect(later.contains { $0.y < 0 }, "some pieces are still on their way up")
        #expect(MascotConfetti.particles(age: MascotConfetti.lifetime).isEmpty)
        #expect(MascotConfetti.particles(age: -1).isEmpty)
        #expect(Set(fresh.map(\.tone)).count == 4)
    }

    @Test func theFrameCarriesTheShapeAndRestsSmall() {
        let idle = VoiceMascot.frame(phase: .idle, speaking: false, level: 0, focus: nil, drawingCount: 0, reduceMotion: false)
        #expect(idle.shape == .orb)
        #expect(VoiceMascot.bodyScale(for: idle) == MascotKinematics.restScale)
        let writing = VoiceMascot.frame(
            phase: .presenting, speaking: true, level: 0.5, focus: 0, drawingCount: 1, reduceMotion: false, writing: true, shape: .pen
        )
        #expect(writing.shape == .orb, "the body never becomes a pen")
        #expect(VoiceMascot.bodyScale(for: writing) == 1)
        let still = VoiceMascot.frame(
            phase: .presenting, speaking: true, level: 0.5, focus: 0, drawingCount: 1, reduceMotion: true, writing: true, shape: .pen
        )
        #expect(still.shape == .orb, "Reduce Motion does not morph")
        let cheering = VoiceMascot.frame(
            phase: .idle, speaking: false, level: 0, focus: nil, drawingCount: 0, reduceMotion: false, transient: .correct
        )
        #expect(VoiceMascot.bodyScale(for: cheering) == 1)
        #expect(VoiceMascot.size >= 80, "about twice the previous body")
        #expect(VoiceMascot.perchBand >= VoiceMascot.size + 8)
    }

    @Test func aTargetEasesAlongItsLine() {
        let target = MascotTarget(
            shape: .pen, center: MascotPoint(x: 0, y: 0),
            path: [MascotPoint(x: 0, y: 0), MascotPoint(x: 100, y: 50)], startedAt: 10, duration: 2
        )
        #expect(target.tip(at: 9) == MascotPoint(x: 0, y: 0))
        #expect(target.tip(at: 11) == MascotPoint(x: 50, y: 25))
        #expect(target.tip(at: 13) == MascotPoint(x: 100, y: 50))
        #expect(target.isDrawing(at: 11))
        #expect(!target.isDrawing(at: 13))
        let moved = target.moved(byX: -10, y: 5)
        #expect(moved.path[0] == MascotPoint(x: -10, y: 5))
        let still = MascotTarget(shape: .arrow, center: MascotPoint(x: 3, y: 4), path: [MascotPoint(x: 1, y: 2)], startedAt: 0, duration: 0)
        #expect(still.tip(at: 5) == MascotPoint(x: 1, y: 2))
        #expect(!still.isDrawing(at: 0))
    }

    @Test func aShapeMorphLastsBetweenEightTenthsAndOnePointTwoSeconds() {
        let changes: [(MascotShape, MascotShape)] = [(.orb, .pen), (.pen, .arrow), (.arrow, .orb)]
        for (from, to) in changes {
            let seconds = MascotKinematics.morphDuration(from: from, to: to)
            #expect(seconds >= 0.8 && seconds <= 1.2, "\(from) to \(to) took \(seconds)")
        }

        var morph = SmoothMorph(.settled(on: .orb))
        let pen = MascotMorph.settled(on: .pen)
        for _ in 0..<7 { morph.advance(toward: pen, dt: 1.0 / 60) }
        #expect(morph.value.weight(of: .pen) < 0.05, "a morph eases in")

        morph = SmoothMorph(.settled(on: .pen))
        var previous = MascotShapes.morphed(morph.value)
        var peak = 0.0
        let arrow = MascotMorph.settled(on: .arrow)
        for _ in 0..<120 {
            morph.advance(toward: arrow, dt: 1.0 / 60)
            let outline = MascotShapes.morphed(morph.value)
            for index in outline.indices {
                let step = hypotenuse(outline[index].x - previous[index].x, outline[index].y - previous[index].y)
                peak = max(peak, step)
            }
            previous = outline
        }
        #expect(peak > 0 && peak < 0.35, "the outline morphs fluidly instead of jumping")
        #expect(morph.value.weight(of: .arrow) > 0.95)

        let settled = MascotShapes.covering(.settled(on: .pen))
        #expect(settled == MascotShapes.penOutline, "a finished pen keeps the nib on the stroke")
        var previousRadius = 0.0
        for step in 0...8 {
            let weight = Double(step) / 8
            let blend = MascotMorph(orb: 1 - weight, pen: weight, arrow: 0)
            let outer = MascotShapes.covering(blend).map { hypotenuse($0.x, $0.y) }.max() ?? 0
            #expect(outer > 0.75, "the shape still fills most of the ring")
            let radius = MascotShapes.bodyRadius(orbRadius: 26, shapeRadius: 38, halo: 9, morph: blend)
            #expect(radius + 1e-9 >= previousRadius, "the size does not shrink mid-morph")
            previousRadius = radius
        }
        let filling = MascotMorph(orb: 0.4, pen: 0.6, arrow: 0)
        let filled = MascotShapes.bodyRadius(orbRadius: 26, shapeRadius: 38, halo: 9, morph: filling)
        #expect(abs(filled - (26 * 0.4 + 38 * 0.6 + 9 * 0.4)) < 1e-9, "the shape has reached the ring")
        let mid = MascotShapes.covering(MascotMorph(orb: 0.5, pen: 0.5, arrow: 0))
        let midInner = mid.map { hypotenuse($0.x, $0.y) }.min() ?? 0
        #expect(midInner > 0.4, "a half-morphed shape does not collapse inside the ring")
        let midRadii = mid.map { hypotenuse($0.x, $0.y) }
        var peaks = 0
        for index in midRadii.indices {
            let earlier = midRadii[(index + midRadii.count - 1) % midRadii.count]
            let later = midRadii[(index + 1) % midRadii.count]
            if midRadii[index] > earlier + 0.01, midRadii[index] > later + 0.01 { peaks += 1 }
        }
        #expect(peaks == 2, "the halfway shape is an oval")
    }

    @Test func thePenKeepsItsWidthAndTiltWhileDrawing() {
        let minimumAcross = 0.5
        let minimumAlong = 1.5
        let resting = MascotShapes.breadth(MascotShapes.penOutline, along: MascotShapes.tip(of: .pen))
        #expect(resting.across >= minimumAcross, "the barrel keeps its width")
        #expect(resting.along >= minimumAlong, "and its length")
        let nib = MascotShapes.tip(of: .pen)
        #expect(nib.x < 0 && nib.y > 0, "the nib is the lower left corner")
    }

    @Test func theNibIsOnTheStrokeAndTheBodyIsAboveItWhileWriting() throws {
        for kind in [MascotPreview.Kind.underline, .circle] {
            for step in 0...20 {
                let fraction = 0.02 + 0.96 * Double(step) / 20
                let sample = MascotPreview.sample(at: MascotPreview.time(of: kind, fraction: fraction))
                #expect(sample.beat == kind)
                let stroke = try #require(MascotPreview.strokePoint(of: kind, fraction: fraction))
                let nib = try #require(sample.nib)
                #expect(sample.shape == .pen)
                #expect(hypotenuse(nib.x - stroke.x, nib.y - stroke.y) < 1, "\(kind) \(fraction): the nib is on the stroke point")
                #expect(sample.center.y < stroke.y, "\(kind) \(fraction): the body is above the stroke")
                #expect(sample.center.x > stroke.x, "\(kind) \(fraction): and to the right, behind the nib")
            }
        }
        let held = MascotPreview.sample(at: MascotPreview.time(of: .circleHold, fraction: 0.5))
        let end = try #require(MascotPreview.circlePath.last)
        let heldNib = try #require(held.nib)
        #expect(hypotenuse(heldNib.x - end.x, heldNib.y - end.y) < 1)
        #expect(held.center.y < end.y)
    }

    @Test func theMorphingShapeIsCentredAndInsideItsRing() {
        for (from, to) in [(MascotShape.orb, MascotShape.pen), (.pen, .orb)] {
            var morph = SmoothMorph(.settled(on: from))
            let goal = MascotMorph.settled(on: to)
            for _ in 0..<90 {
                morph.advance(toward: goal, dt: 1.0 / 60)
                let weights = morph.value
                guard weights.orb > 0.04, weights.orb < 0.96 else { continue }
                let outline = MascotShapes.covering(weights)
                let xs = outline.map(\.x), ys = outline.map(\.y)
                let middle = MascotPoint(
                    x: ((xs.min() ?? 0) + (xs.max() ?? 0)) / 2,
                    y: ((ys.min() ?? 0) + (ys.max() ?? 0)) / 2
                )
                #expect(abs(middle.x) < 0.06 && abs(middle.y) < 0.06, "\(from) to \(to): centred in its ring, got \(middle)")
                let outer = outline.map { hypotenuse($0.x, $0.y) }.max() ?? 0
                #expect(outer <= 0.96, "\(from) to \(to): clear of the ring, reaches \(outer)")
                let centroid = MascotPoint(
                    x: xs.reduce(0, +) / Double(xs.count),
                    y: ys.reduce(0, +) / Double(ys.count)
                )
                #expect(hypotenuse(centroid.x, centroid.y) < 0.06, "the mass is centred too")
            }
        }
    }

    @Test func thePenBodyNeverHidesAGlyphWhileItUnderlinesAndCircles() throws {
        var faded = 0
        for kind in [MascotPreview.Kind.underline, .circle] {
            for step in 0...40 {
                let fraction = 0.02 + 0.96 * Double(step) / 40
                let sample = MascotPreview.sample(at: MascotPreview.time(of: kind, fraction: fraction))
                let coverage = MascotPreview.glyphCoverage(of: sample)
                if coverage >= MascotPreview.fadeCoverage {
                    faded += 1
                    #expect(sample.bodyOpacity <= 0.35, "\(kind) \(fraction): the body covers \(coverage) of the glyphs, so it fades")
                }
                #expect(coverage * sample.bodyOpacity <= 0.04, "\(kind) \(fraction): little of the formula is hidden")
                if coverage == 0 { #expect(sample.bodyOpacity == 1, "\(kind) \(fraction): clear of the glyphs, so opaque") }
            }
        }
        #expect(faded > 0, "the pen does pass over the formula, so the check is not vacuous")
        let rest = MascotPreview.sample(at: MascotPreview.time(of: .rest, fraction: 0.5))
        #expect(rest.bodyOpacity == 1)
    }

    @Test func thePreviewPassUnderlinesThenCirclesAndReturnsHome() throws {
        #expect(MascotPreview.beats.map(\.kind) == [
            .rest, .glide, .becomePen, .approach, .underline, .circle, .circleHold, .becomeOrb, .returnHome,
        ])
        #expect(MascotPreview.beats.first { $0.kind == .circleHold }?.seconds == 1)
        #expect(MascotPreview.stills.map(\.name) == [
            "00-corner", "01-glide", "02-morph-pen", "03-underline", "04-circle", "05-circled", "06-morph-orb", "07-return",
        ])
        let times = MascotPreview.stills.map(\.time)
        #expect(times == times.sorted())

        let rest = MascotPreview.sample(at: MascotPreview.time(of: .rest, fraction: 0.4))
        #expect(rest.beat == .rest)
        #expect(rest.shape == .orb)
        #expect(rest.highlight == nil)
        #expect(!rest.symbolBlue)
        #expect(hypotenuse(rest.center.x - MascotPreview.home.x, rest.center.y - MascotPreview.home.y) < 2)

        let trip = hypotenuse(
            MascotPreview.morphAnchor.x - MascotPreview.home.x,
            MascotPreview.morphAnchor.y - MascotPreview.home.y
        )
        let glyphTop = MascotPreview.glyphs.map(\.rect.y).min() ?? 0
        #expect(MascotPreview.morphAnchor.y + VoiceMascot.size / 2 < glyphTop, "the morph sits above the glyphs")
        let early = MascotPreview.sample(at: MascotPreview.time(of: .glide, fraction: 0.12))
        let moved = hypotenuse(early.center.x - MascotPreview.home.x, early.center.y - MascotPreview.home.y)
        #expect(early.shape == .orb)
        #expect(early.highlight == nil)
        #expect(moved > 1 && moved < trip * 0.25, "the glide eases in")

        let arrived = MascotPreview.sample(at: MascotPreview.time(of: .glide, fraction: 1) - 1.0 / 60)
        #expect(hypotenuse(arrived.center.x - MascotPreview.morphAnchor.x, arrived.center.y - MascotPreview.morphAnchor.y) < 24)

        let pen = MascotPreview.sample(at: MascotPreview.time(of: .becomePen, fraction: 1) - 1.0 / 60)
        #expect(pen.beat == .becomePen)
        #expect(pen.highlight == nil)
        #expect(pen.morph.weight(of: .pen) >= 0.95)

        let line = MascotPreview.sample(at: MascotPreview.time(of: .underline, fraction: 0.55))
        #expect(line.highlight == .underlineFormula)
        #expect(line.shape == .pen)
        #expect(!line.symbolBlue)
        #expect(line.stroke > 0.2 && line.stroke < 0.9)
        #expect(MascotPreview.underlinePath.count == 2)
        #expect(MascotPreview.underlinePath[0].y == MascotPreview.underlinePath[1].y, "one straight stroke")
        let lineStart = MascotPreview.underlinePath[0]
        let anchor = MascotPreview.lineAnchor
        #expect(anchor.x > lineStart.x + 16, "the pen's body is to the right of its tip")
        #expect(anchor.y < lineStart.y - 26, "and above it, like a hand writing")
        let settling = MascotPreview.sample(at: MascotPreview.time(of: .approach, fraction: 0.5))
        #expect(settling.shape == .pen)
        #expect(settling.highlight == nil)
        let landed = MascotPreview.sample(at: MascotPreview.time(of: .approach, fraction: 1) - 1.0 / 60)
        #expect(hypotenuse(landed.center.x - anchor.x, landed.center.y - anchor.y) < 6, "the pen has settled before it writes")
        let formulaLeft = MascotPreview.glyphs.map(\.rect.x).min() ?? 0
        let formulaRight = MascotPreview.glyphs.map { $0.rect.x + $0.rect.width }.max() ?? 0
        for step in 0...20 {
            let gliding = MascotPreview.sample(at: MascotPreview.time(of: .glide, fraction: Double(step) / 20))
            let overlaps = gliding.center.x + VoiceMascot.size / 2 > formulaLeft
                && gliding.center.x - VoiceMascot.size / 2 < formulaRight
            if overlaps {
                #expect(gliding.center.y + VoiceMascot.size / 2 < glyphTop, "the glide stays above the formula")
            }
        }
        let circled = MascotPreview.symbolRect
        let tee = try #require(MascotPreview.glyphs.first { $0.text == "t" })
        #expect(circled.x + circled.width + MascotPreview.symbolPadding <= tee.rect.x, "the circle stops before the next glyph")

        let ring = MascotPreview.sample(at: MascotPreview.time(of: .circle, fraction: 0.55))
        #expect(ring.highlight == .circleSymbol)
        #expect(!ring.symbolBlue, "the symbol waits until the circle closes")
        #expect(ring.shape == .pen)
        #expect(ring.stroke > 0.2 && ring.stroke < 0.9)
        #expect(MascotPreview.circleStrokeWidth >= 4)

        let held = MascotPreview.sample(at: MascotPreview.time(of: .circleHold, fraction: 0.5))
        #expect(held.beat == .circleHold)
        #expect(held.highlight == .circleSymbol)
        #expect(held.stroke == 1)
        #expect(held.symbolBlue)
        #expect(held.shape == .pen)

        var seen: [String] = []
        var cursor = 0.0
        while cursor <= MascotPreview.duration {
            let highlight = MascotPreview.sample(at: min(cursor, MascotPreview.duration - 1e-4)).highlight
            let name: String
            switch highlight {
            case .underlineFormula: name = "underline"
            case .circleSymbol: name = "circle"
            case nil: name = "none"
            }
            if seen.last != name { seen.append(name) }
            cursor += 0.05
        }
        #expect(seen == ["none", "underline", "circle", "none"])

        let home = MascotPreview.sample(at: MascotPreview.duration - 1.0 / 60)
        #expect(home.beat == .returnHome)
        #expect(home.shape == .orb)
        #expect(home.highlight == nil)
        #expect(home.morph.weight(of: .orb) >= 0.95)
        #expect(hypotenuse(home.center.x - MascotPreview.home.x, home.center.y - MascotPreview.home.y) < 24)
    }
}
