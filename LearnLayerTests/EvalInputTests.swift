import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct EvalInputTests {
    @Test func aMissingFileNamesThePathAndHowToStayAwake() {
        let directory = URL(fileURLWithPath: "/tmp/papers")
        let message = EvalInputs.missingFile(
            command: "-layoutCheck", fileName: "EvalLayout.json", directory: directory,
            expected: #"a JSON array of {"pdf", "page", "label", "width"}"#
        )
        #expect(message.contains("/tmp/papers/EvalLayout.json"))
        #expect(message.contains("missing"))
        #expect(message.contains("caffeinate -i"))
        #expect(message.contains("-layoutCheck"))
    }

    @Test func anUnreadableFileIsNotReportedAsMissing() {
        let url = URL(fileURLWithPath: "/tmp/EvalExam.json")
        let message = EvalInputs.unreadableFile(command: "-evalExam", url: url, expected: "JSON")
        #expect(message.contains("/tmp/EvalExam.json"))
        #expect(message.contains("could not be read"))
        #expect(!message.contains("missing"))
    }

    @Test func aMissingKeyIsNotAMissingFile() {
        let message = EvalInputs.missingAPIKey(command: "-evalFigures")
        #expect(message.contains("API key"))
        #expect(message.contains("JSON input was found"))
        #expect(!message.contains("missing"))
    }

    @Test func networkErrorsAreRetriedAndOtherFailuresAreNot() {
        #expect(NetworkFailure.isRetryable(urlCode: .timedOut))
        #expect(NetworkFailure.isRetryable(urlCode: .networkConnectionLost))
        #expect(NetworkFailure.isRetryable(urlCode: .notConnectedToInternet))
        #expect(!NetworkFailure.isRetryable(urlCode: .cancelled))
        #expect(!NetworkFailure.isRetryable(urlCode: .badURL))
        #expect(NetworkFailure.isRetryable(status: 429))
        #expect(NetworkFailure.isRetryable(status: 503))
        #expect(NetworkFailure.isRetryable(status: 524))
        #expect(!NetworkFailure.isRetryable(status: 400))
        #expect(!NetworkFailure.isRetryable(status: 401))

        #expect(OpenRouterClient.isTransient(URLError(.timedOut)))
        #expect(OpenRouterClient.isTransient(OpenRouterClient.Failure.http(status: 503, message: "unavailable")))
        #expect(!OpenRouterClient.isTransient(URLError(.cancelled)))
        #expect(!OpenRouterClient.isTransient(OpenRouterClient.Failure.http(status: 400, message: "bad schema")))
        #expect(!OpenRouterClient.isTransient(OpenRouterClient.Failure.unreadableReply("{")))
        #expect(!OpenRouterClient.isTransient(CancellationError()))

        #expect(OpenRouterClient.isTransientMessage("network: The request timed out."))
        #expect(!OpenRouterClient.isTransientMessage("The explanation was cut off"))
    }
}
