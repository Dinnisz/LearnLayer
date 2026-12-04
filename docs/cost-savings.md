# Cost per explanation: what changed and what is behind a flag

Flags live in `LearnLayer/AI/CostFlags.swift` and read UserDefaults. Set one with a launch argument, for example `-learnLayerSharedAnswerCache YES`.

| Change | Default | Flag / setting |
|---|---|---|
| Stable cached prompt prefix | already in place; pinned by tests | none |
| Skip the classifier for a known subject | off | `learnLayerSkipKnownSubjectClassifier` |
| Escalation fix (MatA635 item 8) | on (raises quality) | none |
| Maths answer with no check at all goes to the strong model | off | `learnLayerRequireCheckForMath` |
| Premium (paid) voice is opt-in, counted apart | off | Settings, General, "Premium voice" |
| Shared answer and audio cache, client hook | off | `learnLayerSharedAnswerCache` plus `learnLayerSharedCacheURL` |
| Illustration model and token cap | unchanged | none |

## Prompt prefix

Every request is `system` (static for a language: instructions, the schema description, the JSON rule), then `user` (question, images, history). For Anthropic models the one `cache_control` breakpoint sits on the static system block and the rule follows it. Other providers (Gemini) cache a repeated prefix on their own and get the same order. Nothing in a system prompt depends on the question. `PromptPrefixTests` fail if that changes.

## Escalation (MatA635 item 8)

1. `QuestionSession.firstModelIsStrong` was true whenever Settings held a figure model other than Sonnet and the page had an image. With Gemini as the figure model, Gemini's answer counted as the strong model's: it was never confirmed, whatever its checks said. It now means "Sonnet wrote it".
2. The only check on item 8 restated the formula it came from (`cos(a)(1+sin a)/(2 sin a)` against `(1/tan a)(1+sin a)/2`). It passes for any figure. `AnswerAudit` treats an equality with the same names on both sides as no evidence; a maths or physics answer from a cheaper model whose checks are all of that kind is solved again by the strong model.
3. `confirmedSolution` used the figure model for a page, so "escalating" from Gemini asked Gemini again. It now asks Sonnet when the figure model is the model that just answered.
4. An escalated answer is remembered (`escalated-answers.json`), so reopening the question does not pay for a second escalation.
5. `drawingChecked` (a drawing that disagrees with the answer) only worked for the fast route. It now also applies to a cheaper first model on the strong route.

Of the 24 recorded A/B items, item 8 is the only one this rule changes: the other maths and physics items have numeric checks or none.

## Voice

`AppPreferences.premiumVoiceEnabled` defaults to off. Without it, `SpeechPlaybackPlan.engine` returns `.system` and the Mac reads aloud, billing nothing. With it on, each reply the paid voice reads is counted by `VoiceMeter` per month, apart from explanations, and its dollars are tagged `kind: "voice"` in `usage.jsonl` (`monthlyVoiceTotal`, `monthlyTextTotal`). Settings, AI & Usage shows "Voiced this month". An enforced allowance (100 on Plus, 250 on Pro in the pricing analysis) belongs on the server.

## Illustration

`IllustrationProvider` already uses `AISettings.defaultModel` (Haiku), not Sonnet, with two attempts at most. `maxTokens: 8000` is a ceiling that a normal reply does not reach; lowering it only risks cut-off replies, which are billed and then asked again. Left alone. At Haiku prices an illustration is about $0.002, so the pricing analysis line of $0.004 per explanation (which assumed Sonnet) is closer to $0.0005.
