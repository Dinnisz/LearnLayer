//
//  AnywhereController.swift
//  LearnLayer
//

import AppKit
import Observation
import SwiftUI

/// LearnLayer in any app: ⌥-click a question and the same stage as in the
/// reader opens over that app, the question written out from its text.
/// Nothing is read or sent before the click.
@MainActor
final class AnywhereController {
    static let shared = AnywhereController()

    let model = AnywhereModel()
    private var panel: StagePanel?
    private var blur: NSVisualEffectView?
    private var trustTimer: Timer?

    /// Starts listening for ⌥-click if the Accessibility permission is there.
    func startIfAllowed() {
        guard AccessibilityReader.isTrusted else { return }
        let monitor = ClickMonitor.shared
        monitor.onOptionClick = { [weak self] point in self?.optionClick(at: point) }
        monitor.onEscape = { [weak self] in self?.escape() }
        monitor.isOwnWindow = { point in
            let flipped = CGPoint(x: point.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - point.y)
            return NSApp.windows.contains { $0.isVisible && $0.frame.contains(flipped) && !($0 is StagePanel) }
        }
        model.isEnabled = monitor.start()
        AccessibilityReader.enableRunningBrowsers()
        NotchPillController.shared.island.offersAnywhere = !model.isEnabled
    }

    /// Asks for the permission, then starts as soon as it is granted.
    func turnOn() {
        AccessibilityReader.requestTrust()
        trustTimer?.invalidate()
        var checks = 0
        trustTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                checks += 1
                if AccessibilityReader.isTrusted {
                    timer.invalidate()
                    self?.startIfAllowed()
                } else if checks > 80 {
                    timer.invalidate()
                }
            }
        }
    }

    // MARK: A click

    private func optionClick(at point: CGPoint) {
        if model.question != nil { finishClosing() }
        // The panel stays away while reading: over the point, it would be
        // what the Accessibility API finds there.
        hidePanel()
        let screen = screen(containing: point)
        model.isDimmed = false
        // "Reading…" only if it takes a while (Chrome building its tree).
        var isDone = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, !isDone else { return }
            self.model.notice = Notice(text: String(localized: "Reading…"), at: self.local(point, on: screen))
            self.show(on: screen)
            self.panel?.ignoresMouseEvents = true
        }
        // Reading another app's tree can take a moment: off the main thread.
        Task.detached(priority: .userInitiated) {
            let found = AccessibilityReader.question(at: point)
            await MainActor.run {
                isDone = true
                self.show(on: screen)
                self.panel?.ignoresMouseEvents = false
                self.opened(found, at: point, on: screen)
            }
        }
    }

    private func opened(_ found: ScreenQuestion?, at point: CGPoint, on screen: NSScreen) {
        AnywhereLog.record(found, at: point)
        guard let found else {
            model.notice = Notice(text: String(localized: "Couldn’t read this here."), at: local(point, on: screen))
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                guard let self, self.model.question == nil else { return }
                self.model.notice = nil
                self.hidePanel()
            }
            return
        }
        let question = ExamQuestion(screen: found)
        let session = QuestionSession(question: question, images: [], timing: nil)
        session.load()
        var frame = local(found.frame, on: screen)
        let ink = WrittenInk.image(of: found.text, width: max(260, min(frame.width, 820)))
        frame.size = ink.size
        model.notice = nil
        model.source = found
        model.question = ActiveQuestion(session: session, sourceFrame: frame, ink: ink)
        model.isClosing = false
        model.isDimmed = true
        NotchPillController.shared.island.question = session
        panel?.makeKeyAndOrderFront(nil)
    }

    // MARK: Closing

    func requestClose() {
        guard model.question != nil else { return }
        model.isClosing = true
        model.isDimmed = false
    }

    /// Esc: a similar question steps back to the original, else close.
    func escape() {
        if let session = model.question?.session as? QuestionSession, session.mode == .variant {
            session.backToOriginal()
        } else if model.question != nil {
            requestClose()
        } else {
            model.notice = nil
            hidePanel()
        }
    }

    func finishClosing() {
        if let active = model.question, let session = active.session as? QuestionSession {
            remember(session, ink: active.ink)
            if NotchPillController.shared.island.question === session { NotchPillController.shared.island.question = nil }
        }
        model.question = nil
        model.isClosing = false
        model.isDimmed = false
        model.source = nil
        hidePanel()
    }

    /// A question worked on in another app becomes a review card, under that app's name.
    private func remember(_ session: QuestionSession, ink: NSImage) {
        guard let grade = session.reviewGrade, let solution = session.solution, let part = session.part else { return }
        let source = model.source?.appName ?? "Screen"
        StudyStore.shared.recordQuestion(
            label: session.question.label, statement: String(session.question.text.prefix(400)), solution: part,
            subject: solution.subject, topic: part.topic, image: ink, documentName: source, pageIndex: 0, grade: grade
        )
    }

    // MARK: The panel

    private func hidePanel() {
        panel?.orderOut(nil)
        ClickMonitor.shared.interceptsEscape = false
    }

    private func show(on screen: NSScreen) {
        ClickMonitor.shared.interceptsEscape = true
        let panel = self.panel ?? makePanel()
        panel.setFrame(screen.frame, display: true)
        panel.orderFrontRegardless()
        self.panel = panel
    }

    private func makePanel() -> StagePanel {
        let panel = StagePanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.onEscape = { [weak self] in self?.escape() }

        // The app behind, blurred by the window server: no screen capture needed.
        let container = NSView()
        let blur = NSVisualEffectView()
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.alphaValue = 0
        blur.autoresizingMask = [.width, .height]
        container.addSubview(blur)
        let host = NSHostingView(rootView: AnywhereView(model: model, controller: self))
        host.autoresizingMask = [.width, .height]
        container.addSubview(host)
        panel.contentView = container
        self.blur = blur
        model.onDimChange = { [weak self] dimmed in
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.25
                self?.blur?.animator().alphaValue = dimmed ? 1 : 0
            }
        }
        return panel
    }

    // MARK: Coordinates

    /// Global top-left points (Accessibility) to the panel's top-left points.
    private func local(_ point: CGPoint, on screen: NSScreen) -> CGPoint {
        let top = NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY
        return CGPoint(x: point.x - screen.frame.minX, y: point.y - (top - screen.frame.maxY))
    }

    private func local(_ rect: CGRect, on screen: NSScreen) -> CGRect {
        CGRect(origin: local(rect.origin, on: screen), size: rect.size)
    }

    private func screen(containing point: CGPoint) -> NSScreen {
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        let flipped = CGPoint(x: point.x, y: top - point.y)
        return NSScreen.screens.first { $0.frame.contains(flipped) } ?? NSScreen.main ?? NSScreen.screens[0]
    }
}

/// A small word near the click: reading, or that nothing could be read.
struct Notice: Equatable {
    let text: String
    let at: CGPoint
}

@Observable
final class AnywhereModel {
    var isEnabled = false
    var question: ActiveQuestion?
    var isClosing = false
    var notice: Notice?
    var source: ScreenQuestion?
    var isDimmed = false {
        didSet { if isDimmed != oldValue { onDimChange?(isDimmed) } }
    }
    @ObservationIgnored var onDimChange: ((Bool) -> Void)?
}

/// A borderless panel that can take typing (answers, questions) without
/// bringing LearnLayer to the front; Esc goes to the controller.
final class StagePanel: NSPanel {
    var onEscape: (() -> Void)?

    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }
}

struct AnywhereView: View {
    let model: AnywhereModel
    let controller: AnywhereController

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            if let question = model.question {
                QuestionOverlay(
                    active: question,
                    isClosing: model.isClosing,
                    onRequestClose: { controller.requestClose() },
                    onClosed: { controller.finishClosing() }
                )
                .id(question.id)
            }
            if let notice = model.notice {
                Text(verbatim: notice.text)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(.black.opacity(0.75)))
                    .position(x: notice.at.x + 40, y: notice.at.y - 18)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: model.notice)
    }
}

/// The question's text in white, set as it would be lifted from a page.
enum WrittenInk {
    static func image(of text: String, width: CGFloat) -> NSImage {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 17),
            .foregroundColor: NSColor.white,
            .paragraphStyle: style,
        ]
        let string = NSAttributedString(string: text, attributes: attributes)
        let bounds = string.boundingRect(with: CGSize(width: width, height: 2000), options: [.usesLineFragmentOrigin, .usesFontLeading])
        let size = CGSize(width: ceil(bounds.width) + 12, height: ceil(bounds.height) + 8)
        return NSImage(size: size, flipped: true) { _ in
            string.draw(with: CGRect(x: 6, y: 4, width: width, height: bounds.height + 4), options: [.usesLineFragmentOrigin, .usesFontLeading])
            return true
        }
    }
}

extension ExamQuestion {
    /// A question read from another app: its label (if it starts with one)
    /// and its text, which is also the whole group the model sees.
    init(screen: ScreenQuestion) {
        let text = TextNormalizer.normalize(screen.text)
        let label = Self.leadingLabel(of: text) ?? "Q"
        self.init(
            label: label, group: label, pageIndex: 0, labelBounds: .zero, bounds: screen.frame,
            text: text, groupText: text, groupLabels: [label]
        )
    }

    private static func leadingLabel(of text: String) -> String? {
        let pattern = try! NSRegularExpression(pattern: #"^\s*(?:(?:Questão|Pergunta|Exercício|Question|Exercise|Problem)\s+(\d{1,2})|([IVX]+\.\d+)\)|\(?(\d{1,2})[\.\)]|\(?([a-h])\))"#)
        guard let match = pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        for group in 1...4 {
            if let range = Range(match.range(at: group), in: text) { return String(text[range]) }
        }
        return nil
    }
}

/// Which apps ⌥-click could read, to decide what to build next (a browser
/// extension, a capture). Only counts and app names; never the text.
enum AnywhereLog {
    static func record(_ found: ScreenQuestion?, at point: CGPoint) {
        guard let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("LearnLayer", isDirectory: true).appendingPathComponent("anywhere-log.jsonl")
        else { return }
        let app = found?.appName ?? NSWorkspace.shared.frontmostApplication?.localizedName ?? ""
        let entry: [String: Any] = [
            "date": ISO8601DateFormatter().string(from: Date()),
            "app": app,
            "read": found != nil,
            "method": found?.method ?? "",
            "characters": found?.text.count ?? 0,
            "hasImage": found?.hasImage ?? false,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: entry), var line = String(data: data, encoding: .utf8) else { return }
        line += "\n"
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? Data(line.utf8).write(to: url)
        }
    }
}
