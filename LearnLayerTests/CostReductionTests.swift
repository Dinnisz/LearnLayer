import Foundation
import Testing
@testable import LearnLayer

@Suite struct CostReductionTests {
    @Test func questionImageDigestUsesContentNotLength() {
        let a = QuestionImageCache.digest([Data([1, 2, 3])])
        let same = QuestionImageCache.digest([Data([1, 2, 3])])
        let padded = QuestionImageCache.digest([Data([1, 2, 3, 0, 0, 0])])
        let second = QuestionImageCache.digest([Data([4, 5])])
        #expect(a == same)
        #expect(a != padded)
        #expect(a != second)
        #expect(QuestionImageCache.digest([]) == "")
    }

    @Test func solutionCacheKeyIncludesImageDigestAndPromptVersion() {
        let images = [Data([9, 8, 7])]
        let other = [Data([9, 8, 8])]
        let key = SolutionProvider.cacheIdentity(
            groupText: "1.1. Example", figureNote: nil, images: images, route: .fast,
            promptVersion: ProblemPrompt.version, renderingOnly: false
        )
        let same = SolutionProvider.cacheIdentity(
            groupText: "1.1. Example", figureNote: nil, images: images, route: .fast,
            promptVersion: ProblemPrompt.version, renderingOnly: false
        )
        let otherBytes = SolutionProvider.cacheIdentity(
            groupText: "1.1. Example", figureNote: nil, images: other, route: .fast,
            promptVersion: ProblemPrompt.version, renderingOnly: false
        )
        let otherPrompt = SolutionProvider.cacheIdentity(
            groupText: "1.1. Example", figureNote: nil, images: images, route: .fast,
            promptVersion: "0", renderingOnly: false
        )
        #expect(key == same)
        #expect(key != otherBytes)
        #expect(key != otherPrompt)
    }

    @Test func stageIllustrationKeyIgnoresPromptVersion() {
        let text = "2.3. Continuity of g."
        let answer = "g is continuous"
        let stage = IllustrationProvider.stageCacheKey(groupText: text, label: "2.3", answer: answer)
        let same = IllustrationProvider.stageCacheKey(groupText: text, label: "2.3", answer: answer)
        #expect(stage == same)
        #expect(stage != IllustrationProvider.stageCacheKey(groupText: text + " extra", label: "2.3", answer: answer))
        #expect(IllustrationProvider.key(groupText: text, label: "2.3", answer: answer, promptVersion: "0")
            != IllustrationProvider.key(groupText: text, label: "2.3", answer: answer))
    }

    @Test func anthropicSystemPromptGetsCacheControl() throws {
        let model = "anthropic/claude-sonnet-5.5"
        let content = OpenRouterMessages.systemContent(system: "STATIC", model: model, jsonOnlyRule: "JSON")
        let blocks = content as? [[String: Any]]
        #expect(blocks?.count == 2)
        #expect((blocks?[0]["cache_control"] as? [String: String])?["type"] == "ephemeral")
        let plain = OpenRouterMessages.systemContent(system: "STATIC", model: "openai/gpt-4", jsonOnlyRule: "JSON") as? String
        #expect(plain?.contains("STATIC") == true)
        #expect(plain?.contains("JSON") == true)
    }

    @Test func userContentCarriesImages() {
        let payload = OpenRouterMessages.userContent(text: "hi", images: [Data([0xFF, 0xD8])]) as? [[String: Any]]
        #expect(payload?.count == 2)
        #expect(payload?[0]["type"] as? String == "text")
        #expect((payload?[1]["image_url"] as? [String: String])?["url"]?.hasPrefix("data:image/jpeg;base64,") == true)
        #expect(OpenRouterMessages.userContent(text: "only", images: []) as? String == "only")
    }

    @Test func speechAudioCacheKeyIsStable() {
        let key = SpeechAudioCache.key(text: "Hello", voice: "en-US")
        #expect(key == SpeechAudioCache.key(text: "Hello", voice: "en-US"))
        #expect(key != SpeechAudioCache.key(text: "Hello", voice: "pt-PT"))
        let file = "SelfTest-speech-audio.json"
        let cache = DiskCache<Data>(fileName: file, maxEntries: 3)
        let clip = Data([1, 2, 3])
        cache.store(clip, for: key)
        #expect(cache.cachedScript(for: key) == clip)
    }
}
