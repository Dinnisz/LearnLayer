//
//  SelectionSession.swift
//  LearnLayer
//

import Foundation
import Observation

/// A selected passage the student asked about: what it asks, a hint, or an
/// explanation, whichever they pick.
@Observable
final class SelectionSession: SpotlightSession {
    enum State {
        case loading
        case needsKey
        case failed(String)
        case ready
    }

    enum Mode {
        case explain, asks, hint
    }

    let passage: String
    let context: String
    let image: Data?
    private(set) var state = State.loading
    private(set) var help: TextHelp?
    private(set) var mode: Mode?
    private(set) var showsGraph = false
    private(set) var parameterValue = 0.0
    private(set) var areaEnd: Double?
    private(set) var runID = 0
    private var task: Task<Void, Never>?

    init(passage: String, context: String, image: Data? = nil) {
        self.passage = passage
        self.context = context
        self.image = image
    }

    /// The first choice starts the request; opening the panel makes none.
    private(set) var hasStartedLoading = false

    func load() {
        hasStartedLoading = true
        task?.cancel()
        state = .loading
        task = Task { [passage, context, image] in
            do {
                let help = try await TextHelpProvider.help(passage: passage, context: context, image: image)
                guard !Task.isCancelled else { return }
                self.help = help
                parameterValue = help.graph?.draggableParameter?.value ?? 0
                state = .ready
            } catch ExplanationProvider.Failure.missingKey {
                state = .needsKey
            } catch let error where OpenRouterClient.isSignedOut(error) {
                state = .needsKey
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                state = .failed(error.localizedDescription)
            }
        }
    }

    func cancel() { task?.cancel() }

    func choose(_ mode: Mode) {
        self.mode = mode
        if !hasStartedLoading { load() }
    }

    var graph: ExplanationScript.Graph? { help?.graph?.isDrawable == true ? help?.graph : nil }

    func toggleGraph() { showsGraph.toggle() }

    func setParameterValue(_ value: Double) {
        guard let parameter = graph?.draggableParameter else { return }
        parameterValue = min(parameter.max, max(parameter.min, value))
    }

    func setAreaEnd(_ value: Double) { areaEnd = value }

    func replayCar() { runID += 1 }
}
