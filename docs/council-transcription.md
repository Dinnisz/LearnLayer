# LearnLayer council: how to show the question beautifully, transcribed

Date: 2026-10-28. Four independent reviewers (subagents), each read the code and wrote a position. Full texts follow the decision.

## Question
In Anywhere mode the question panel shows the raw cropped screenshot (ugly). macOS Vision OCR garbles formulas and figure labels. Show the question as clean typeset content, with figures as clean crops, formulas in SwiftMath, a soft placeholder while loading, per-step say/highlight/focus still working, and no extra paid call per question unless cheap and justified.

## Evidence gathered
- **Vision/AX reviewer (measured, Preview + MatA635):** `AXDocument` works live in Preview and returns the file URL. PDFKit text is perfect for prose and options but scrambled for formulas (a piecewise f(x) came out as fragments). Vision accurate mode is perfect on prose, garbles formulas (confidence 0.3-0.5). So neither local source gives formulas. AXDocument in Chrome/Safari is often a blob/auth URL; screen-to-page mapping is not exposed by AX and needs fuzzy matching. Not verified: Chrome/Safari/Acrobat/Word.
- **ML reviewer (measured on this Mac; web search was denied, so "published" figures are from memory):** PP-OCR via ONNX is 15 MB and 0.5 s per crop, but drops Portuguese accents and mangles kΩ / subscripts. pix2tex is 116 MB, 3-9 s per crop on CPU, and produced garbage on mixed text+formula crops. PP-FormulaNet 0.2-0.7 GB, PaddleOCR-VL 0.5-1.8 GB (published), no mature CoreML/MLX path, 3-6 weeks of work. Texify (GPL/restrictive weights) and Nougat (non-commercial) are licence-excluded.
- **Cost reviewer (estimates, not live prices):** transcription inside the solve call is about +500 output tokens (about +$0.0013 to +$0.0025). A separate parallel Flash call is about $0.0017 and roughly doubles a Haiku solve, plus one more call against the monthly cap.
- **UX reviewer:** a wrong formula shown confidently is worse than a clean crop. Reserve the crop's aspect ratio, cross-fade, keep a verified fallback, and map focus onto the block actually displayed.

## Votes
| Reviewer | Recommends |
|---|---|
| Vision/AX | (a), Vision lines as instant placeholder, (e) only later as an extra |
| ML | (a); no on-device math-OCR stack |
| Cost/product | (f) separate parallel Flash call, cached by crop hash; (a) only as fallback |
| UX | (c) hybrid, with verification; figures always crops |

## Option verdicts
- (a) transcription in the same solve call: best formula quality, zero extra calls, small token cost. Weakness: it appears only as the model streams, and a misread digit can propagate.
- (b) on-device math-OCR: rejected. Size, 3-6 weeks, wrong LaTeX looks confidently right, and it fails on mixed crops (measured).
- (c) hybrid: local plain text first, then swapped for the model's. Rejected as shown text: text that changes under the student's eyes looks worse than a placeholder. Kept as a safety net: Vision's digits are used to check the model's numbers.
- (d) PaddleOCR: rejected. Text-only PP-OCR loses accents and formulas; formula models are 0.2-1.8 GB with no Swift path; a server needs a new service and is a second paid-like call.
- (e) AXDocument + PDFKit: works in Preview, not elsewhere; gives exact prose but not formulas, and needs fragile coordinate mapping. Deferred; not worth it now. The app does not do it today (no AXDocument/AXURL in the code).
- (f) separate Flash call in parallel: cheap but violates "no extra paid call" for a gain (a) delivers by streaming. Kept as the fallback if (a) proves too slow in the paid check.

## DECISION
**Option (a), with local help and a safe fallback. No extra model call.**
1. The solve JSON gets a first key `question`: ordered blocks `text` (prose with inline `$LaTeX$`), `formula` (display LaTeX), `figure` (box only). Each block carries its box in the crop (normalised). It is written before `subject`/`parts`, so it streams first.
2. Figures are never transcribed. The app finds figure regions locally (InkMap, free) and the model's figure box only picks which one (it is snapped to the local region; the model's box is used, slightly padded, only when none was found). The student sees clean crops of only those regions.
3. The question is typeset by the app (STIX Two, SwiftMath for formulas, sanitised) into the same white "lifted ink" the stage already uses, so the lift, dim and slide animations are unchanged.
4. While loading: a soft skeleton of bars in the crop's proportions that breathes (static under Reduce Motion). The raw crop is never shown first.
5. Trust: the numbers in the transcription are checked against the digits Vision read (digits are what Vision gets right). If the transcription misses or invents too many, the app shows the crop in a refined rounded card instead. Missing transcription (old cache, error) is the same fallback.
6. Highlights: the model is told to quote from its own transcription; the app looks quotes up in the typeset text and underlines them there, so highlights match what is displayed. Focus boxes (normalised to the crop) are mapped to the figure crop they fall in, or to the text block whose vertical span holds them; if they fall nowhere, no mark is drawn rather than a wrong one.
7. Say/step text is unchanged.

Why: it is the only option that gets formulas right with no extra call, no app size and days (not weeks) of work; the cost is about 100-300 output tokens. The reviewers' disagreement was only on the extra call: the cost reviewer's separate call is justified only if (a) delays the first paint too much, which the paid check will measure.

---
## Reviewer: vision-expert

# Vision/AX/PDFKit expert position

## Evidence (tests in /tmp/council/vision)
1. **AXDocument works live (verified).** Opened MatA635.pdf in Preview; the front window's `AXDocument` returned `file:///Users/.../MatA635.pdf`, and the window title gives "MatA635.pdf – Page 1 of 16" (current page, handy). The app is already non-sandboxed with AX trust, so this costs nothing in permissions. Not verified: Chrome, Safari, Acrobat, Word, Pages.
2. **PDFKit text layer is exact for prose, wrong for formulas (verified on page 3 of the 2019 national exam, MatA635).** Prose, "(C) 2 × 4! × 4!", "2.1. Averigue ... x = 3" came out perfect, with correct accents. The piecewise function f(x) came out as scrambled stray tokens: "] f x g Z ] ] [ \ 3 2 x 4 1 2 e x x x ] g 1 3 se # x 3 ...". Brackets from the brace glyph are separate characters, and the fraction numerators and denominators come out in the wrong order. The interval "]-∞, 3[" came out as "3- 6@ , 3". The text layer is useless for any formula built from glyph fragments (braces, fractions, roots, limits), which are common in Portuguese exams (the Equation Editor/MathType fonts).
3. **Vision accurate (pt-PT, en-US) on a 2x render of the same page**: prose is perfect (confidence 1.0), "x" for "×" is occasionally confused, and the interval comes out as "1-1, 0l". The piecewise function comes out as "(4-3-x(x+1)-282 / ex-3-1 / x2-9" at confidence 0.30–0.50. It reads the glyphs but loses the structure (superscripts flattened, sqrt/fraction lost). Vision does give confidence, which is a usable "this line is a formula" signal.
4. So neither source gives formulas. The only reliable route for math is a vision-language model reading the pixels (or an on-device math OCR, see below).

## Feasibility of (e)
- **Preview / Quartz-based viewers (Preview, Skim, PDF Expert, Acrobat partly):** AXDocument gives the file, so PDFKit gives the exact prose. Mapping is the hard part. The screenshot→page mapping has to be recovered, not read: AX exposes the scroll area and the page elements poorly. Preview's AXScrollArea has no per-page frames, so I would have to locate the click by *matching*. Take the Vision lines (already computed) and fuzzy-align them to `PDFPage.selection(for:)` lines on the page named in the title, via `findString`. It is feasible but it is a matching problem (zoom, scroll, 2-up and continuous modes, and multi-page crops all break any geometric formula). That is a week of edge cases, not a day.
- **Chrome/Edge/Brave PDF (PDFium plugin in a webview), Safari (PDFKit-in-web):** AXDocument gives the page URL. It may be a file:// URL, an https URL (Moodle, which needs auth/cookies to re-download), or a blob:/viewer URL. Chrome's AX tree for the plugin exposes text only when AX is on (which the app already forces), and the page index is not reliable. Coverage is partial and brittle.
- **Not covered at all:** Word/Pages/Google Docs (no PDF; AX text only, where the existing reader already works), scanned PDFs (no text layer, so Vision is needed anyway), Moodle quiz HTML (the DOM text is already read by AX, with formulas in MathJax, so unusable), screenshots and images.
- My estimate of real-world coverage for an exam-PDF student: Preview ~40–50%, browser ~35–45% (about half of those with a usable file URL), other ~10%. So (e) works for only about half of cases, and in those only for prose. It adds a second code path with its own bugs for a gain the model transcription would also give.

## Recommendation
**(a), with local Vision as the instant placeholder and the layout engine (the current design), plus (e) as an optional accuracy boost later, not as the base.**
- Put `transcription` in the existing solve call: ordered blocks `{type: text|formula|figure, text/latex, box}`, with boxes normalized on the crop. Marginal cost is some output tokens (about 200–500) and no extra call. Show the Vision lines (clean-typeset, confident ones, grey/soft) at once; swap to model blocks when the JSON arrives. Formulas render with SwiftMath.
- **Figures:** crop from the *pixels* the model's `figure` boxes name (or, locally, from the existing InkMap `figures(in:)`). Local ink detection already exists, so figure crops do not need the model. Give the model's box as an override.
- **Highlight consistency:** the quoted-text rule must match the displayed text. So match against the *transcribed* text (what the model returned), not Vision. Do this by asking the model to quote only from its own transcription, then normalize (whitespace, ×/x, diacritics) before matching.
- **Focus:** keep the normalized box on the crop; ask for per-block boxes in the transcription so focus can target a block.

## Critique of the others
- **(b)/(d) on-device math OCR / PaddleOCR:** PaddleOCR is mainly a text detector/recognizer; its formula model (PP-FormulaNet) needs Core ML conversion or a Python server. That adds a model of tens to hundreds of MB, a pipeline and a licence/size problem for an App Store-like Mac app, and the quality on Portuguese exam braces/fractions is unproven. Swift Core ML conversions of pix2tex-like models exist but I did not test any. Not worth the engineering for a v1.
- **(c) hybrid:** this is effectively (a) plus the local placeholder I recommend. The one risk is deciding what is "plain text" locally. Use Vision confidence <0.9, symbols (=, ^, √, ∫) or a figure overlap as the formula trigger; a mistake costs only a slightly less pretty placeholder.
- **(e) alone:** shown above to fail on formulas and cover about half the cases.

## Risks
- Model transcription errors in numbers (a wrong digit is worse than an ugly crop). Mitigate by showing the original crop on a tap/hover and checking digits against Vision's digit set (cheap consistency check: warn when the model's number tokens are missing from Vision's).
- Latency: the placeholder must not look like a blank; a soft shimmer over the Vision text works.
- Mapping drift if (e) is added later.

## Could not verify
Chrome/Safari/Acrobat AXDocument values; AX page frames in Preview; behaviour of a Core ML formula model; model transcription accuracy and cost (no API calls made); pixel-to-PDF coordinate matching in practice.

---
## Reviewer: ml-expert

# ML on-device math-OCR expert position

**Caveat on evidence.** WebSearch and WebFetch were denied in this session, so every "published" number below is from my memory of model cards and papers. I could not re-check them and they may be wrong. "Measured" means I ran it on this Mac (Apple Silicon, CPU only) in /tmp/council/ml. The pip and model downloads worked.

## Measured
- **PP-OCR text recognition via rapidocr-onnxruntime.** It ships PP-OCRv3 det+rec+cls, about 15 MB of ONNX in total. Load takes 0.85 s. A full A4 page at 200 dpi takes 1.3-2.0 s. A question crop takes about 0.5 s.
  - Portuguese prose: the line text is readable with confidence 0.9 or higher, but the **accents are dropped**. The default dictionary is Chinese+English, so "atomo", "emissao" and "razao" lose their diacritics. A Latin or Portuguese rec model (PP-OCRv5 multilingual) would be needed.
  - Circuit crops (icse1/crop00 and crop01): the question prose and the options come through. The unit "kΩ" becomes "k2" or "kQ" and "RTh" becomes "RTh = ２ kΩ ｅ VT" (the "VTh" subscript is lost). One option label became "B.1".
  - Figure labels (resistor values) are fragmented (confidence 0.56-0.7) and have no spatial structure. The graph axis ticks and legends on the MatA635 page are scattered as separate lines.
- **pix2tex / LaTeX-OCR (ViT+transformer, PyTorch, CPU).** The weights are 97 MB plus 18.5 MB for the resizer, about 116 MB. Load plus download took 30 s. Latency was 3-9 s per crop on CPU.
  - I fed it 4 crops from MatA635 that turned out to be the formula-sheet table, which mixes prose and formulas. That is not a clean single-formula test.
  - Result: it produced garbage with runaway `\qquad` loops. The one clean fragment was `(\log_a u)'=\frac{u'}{u\ln a}`, and even that carried a wrong symbol.
  - This confirms what pix2tex is documented to do: it handles one clean formula image, not mixed Portuguese text plus formulas.
  - I did not get a fair test on clean single-line equations, so I cannot give per-formula accuracy. The 4-crop result is a lower bound.
- `rapid_latex_ocr` has no wheel for Python 3.14. I did not try PP-FormulaNet ONNX or Texify (time-box, plus Python 3.14).

## Published (from memory, unverified)
- **PP-FormulaNet (PaddleOCR 3.x).** Variants S, L and Plus-S/M/L. Sizes are roughly 200 MB (S) to 700 MB (L/Plus-L). The authors claim it beats UniMERNet on Chinese+English formulas. The Apache-2.0 code and weights should be fine for a commercial app. The inference code is Paddle, with ONNX exports through paddle2onnx. It is an encoder-decoder with autoregressive decoding, so ONNX needs a KV-cache loop that you write yourself.
- **PaddleOCR-VL 0.9B.** About 0.9B parameters, so roughly 1.8 GB in fp16 and 0.5 GB at 4-bit. Reported as strong on OmniDocBench for text, formulas and tables. Apache-2.0, as I remember. Running it locally means a VLM runtime (vLLM or transformers), and I am not aware of a mature MLX or CoreML port. On a Mac it would take seconds to tens of seconds per crop.
- **Texify** (vikp, about 300M parameters, about 1.3 GB fp32). The code is GPL-3 and the weights carry a restrictive licence, so it is not usable in closed-source commercial work.
- **UniMERNet** has Apache-2.0 code. It is large, and the Tiny/Small/Base versions run from 100 MB to over 1 GB. There is no maintained CoreML export.
- **Nougat** is for full-page academic papers. It is about 350M parameters, slow, and its weights are CC-BY-NC. Rule it out.
- On the im2latex benchmark, pix2tex gets about 0.88 BLEU and about 0.1 edit distance. This is a benchmark of **clean synthetic single formulas**, so it does not predict exam-crop behaviour.

## Options table
| Option | Size | Latency | Formulas | Figure labels | Portuguese | Licence | Integration |
|---|---|---|---|---|---|---|---|
| Vision OCR (today) | 0 | ~0.3 s | garbles | poor | OK | system | done |
| PP-OCRv5 on ONNX (text) | 15-30 MB | 0.5 s (measured, v3) | none (dumps symbols) | fragments, no layout | needs a Latin model | Apache-2.0 | medium: ORT Swift pkg plus detection pre/post-processing |
| pix2tex | 116 MB (measured) | 3-9 s CPU (measured) | clean line: OK; mixed: garbage (measured) | none | none | MIT | high: PyTorch to CoreML is fragile (autoregressive, dynamic shapes) |
| PP-FormulaNet ONNX | 0.2-0.7 GB (published) | ~1-3 s (est.) | best open option for single formulas | none | none | Apache-2.0 | high: layout detector, per-formula crops and a decoder loop in Swift |
| PaddleOCR-VL 0.9B | 0.5-1.8 GB (published) | 5-30 s (est.) | good in principle | decent | claimed multilingual | Apache-2.0 | very high, or run on our server |
| (a) solve model returns transcription | 0 | free (same call) | best (frontier VLM) | can describe and label | native | n/a | low |

## Recommendation
**Option (a), with a cheap safety net. Do not ship an on-device math-OCR stack.**

1. Extend the solve call's JSON with `question_md`. This is text with inline `$...$` LaTeX, which SwiftMath renders. It also carries `options: [..]`, `figures: [{bbox: [x0,y0,x1,y1] normalised, caption}]`, and `has_figure_labels`. The model already sees the crop, so the added cost is output tokens only, which for a typical question is roughly 150-400 tokens.
2. Figures: crop the pixels from the original screenshot using the model's normalised boxes. Do not transcribe circuits as text. This gives the "clean crop of only the figure regions" Dinis wants.
3. Fallback: show the cropped image while streaming or on JSON failure. If the LaTeX fails to parse in SwiftMath, show the model's plain text for that span.
4. Optional cheap local aid: Vision OCR text sent as a hint in the same prompt. It is not needed for display.

**Critique of the others.**
- On-device formula OCR does not fit the content. My measurement shows open LaTeX-OCR models are trained on isolated formulas, so they fall apart on mixed Portuguese text, formulas and options in one crop. To fix that you must first add a layout and text/formula segmentation stage. That stage is what PP-StructureV3 and PaddleOCR-VL do, and it is where the hundreds of MB and the engineering cost go.
- It would replace one garbling problem with another: wrong LaTeX renders as confidently wrong math, which is worse for a study app than a raw crop.
- App size: PP-FormulaNet plus detection plus ORT is +0.3 to 1 GB. pix2tex via CoreML is +100 MB, with a conversion risk of one to three weeks. A VLM is +1 GB or more and is not realistic on-device with acceptable latency.
- ONNX Runtime for Swift exists (the onnxruntime-swift package, with a CoreML execution provider), but autoregressive decoding with a KV cache is a custom loop. Budget 3-6 weeks for FormulaNet plus layout, against 2-3 days for option (a).
- Server-side PaddleOCR-VL would add a new service, cost and latency. That is the same "extra model call" as a paid LLM call, but weaker.

**Residual risk of (a):** the model can misread a digit in a value or a circuit label, and the transcription and the solution then agree with each other but not with the page. Mitigation: always keep a "show original" tap on the crop. Evaluate it on the existing `.eval` crops with a transcription-diff check before shipping.

---
## Reviewer: cost-product-expert

# Cost / latency / product position

Facts from the repo: routing is cheapFirst (ModelRouting.swift). Gemini 3.8 Flash answers any question with a figure, plus physics, chemistry, biology and reading. Haiku 5.5 with a 2000-token thinking budget answers maths and unknown subjects. Sonnet is only an escalation. The backend reserves 3k micro-USD per Haiku call, 20k per Gemini call and 40k per Sonnet call (backend/src/pricing.ts), and charges the monthly cap per call. The solve prompt already streams JSON in a fixed key order ("subject", "figure", "parts"...). Anywhere's controller comment says that OCR and AX text come out garbled for formulas. A figure-transcription call already exists, with a `{"figure": string}` schema.

Assumptions (only the Haiku and Sonnet figures come from the brief; the rest I estimated):
- A question is 250 words of text plus formulas. That is about 350 text tokens plus about 150 LaTeX tokens, so roughly 500 output tokens. A 400-word question with heavy maths is about 800.
- Gemini Flash is about $2.5 per M output tokens. Haiku is about $5 per M. These are my estimates; check them against OpenRouter's live prices.
- The crop image costs about 1.5k input tokens.

| Option | Added cost/question | Added time to first content | Reliability | Complexity |
|---|---|---|---|---|
| (a) transcription key inside the solve call, written first and streamed | +500 output tokens: Haiku +$0.0025, Gemini +$0.0013 | Neutral if the transcription IS the first paint (it streams at about 80 tok/s, so about 6 s for 500 tokens). It delays "parts" and the answer by that same ~6 s. | Same call, same image, so quotes can be constrained to the transcription. | Low: one new schema key and a view. |
| (b) fully on-device | $0 | PDF text layer: <100 ms. Vision OCR: 0.3-0.8 s. Math-OCR model: 1-3 s plus a 100-300 MB model. | Formulas are wrong. The PDF text layer gives glyph soup, not LaTeX. Screens aren't PDFs. | High, and it never reaches the quality bar for formulas. |
| (c) hybrid | Cost of (a) or (f), but only when formulas or figures are present | 300 ms for plain text, ~6 s for formulas | Two renderers, so the displayed text can change under the student | Highest UX complexity: layout reflow, quote re-matching |
| (d) PaddleOCR on our server or device | Server: ~$0.0002 compute, plus new infra | 0.5-1 s | Better than Vision, but still weak on LaTeX | New infra, and a Cloudflare Worker can't run Paddle |
| (e) AXDocument to PDFKit | $0 | <100 ms | Exact text, but only when the app exposes AXDocument (Preview, Acrobat; browsers/Kindle don't), and formulas are still glyph soup | Low. A pure bonus, not a strategy |
| (f) separate cheap parallel call (Gemini Flash, structured output) | ~$0.0017 (image 1.5k in + 500 out), about +40% of a Gemini solve and +3x a $0.0005 Haiku explanation | Parallel, so zero added solve latency. Lands in ~3-5 s with no thinking, while the solve takes 10-20 s. | Reads the crop directly, which is the best source. | Medium: the call, the cache, and two sources of truth |

## Recommendation: (f), with the transcription cached; fall back to (a)-style streaming only if the cost is a problem

The transcription call needs no reasoning and works in a single pass over the crop, so it costs the least and is the fastest. It is also the only option where the displayed text is the same text the quotes are matched against. This is the case for a separate call:
- Putting 500 tokens in front of "parts" delays the first answer by 6 s on a model that's already slow with thinking. It also couples display quality to the solver's failures: a solve retry or a Sonnet escalation would re-bill and re-render the transcription.
- A separate call can be cached by the crop hash, so reopening a question (or re-asking, "Explain better") costs nothing. Offline: the cached copy renders, and the raw crop is the fallback.
- Running it against the first Anywhere crop is already free in terms of dependency: the solve still starts at the same moment.

The cost is real, though. Per question it adds about $0.0017, roughly doubling the cost of a Haiku solve, and it adds one more call against the monthly cap; CLAUDE.md-era work ("ask the model once per action", commit 037932f) suggests Dinis cares about call count. So justify it as follows: it is under 0.2 cent and removes the ugliest screen in the app.

## What the student sees
- 0-300 ms: a soft skeleton placeholder in the panel's shape. The raw crop is never shown.
- ~2-4 s: the transcription fades in section by section (streamed text). Formulas appear through SwiftMath as complete `$...$` spans arrive. Figures appear as crops.
- ~10 s: the solve's first content arrives, and the highlights and focus start to work.

## Critique
- (b) and (e) fail on the exact thing Dinis complained about, formulas. (e) is worth a cheap try when the AX document exists, but only to *check* the model's transcription, not to replace it.
- (a) saves an image's worth of input tokens, but it spends the user's attention on the longest model, and it makes the whole pipeline wait.
- (c) shows text that changes as it loads, and that's worse than a placeholder.
- (d) adds infrastructure for no formula gain.

## Wrong transcription: the mismatch problem
The highlights and say-quotes are matched against the text shown (Passage.locate). If the displayed text comes from call (f) and the quotes from the solver, which read the crop, a transcription error means a highlight cannot be found.
Mitigations:
1. Pass the transcription to the solver as the statement (as FigureTranscription already does for figures). The model then quotes the displayed text, so there is no mismatch. This does delay the solve by ~3-5 s, but the solver then needs no image in most cases: that saves 1.5k input tokens and offsets about a quarter of the cost.
2. Where a quote isn't found, fall back to the existing fuzzy match, and drop the highlight silently. Never show a wrong highlight.
3. "Focus" is a box on the crop. Keep the crop in memory and ask the transcriber for figure boxes (normalized) so the focus coordinates come from the same image. Don't make the transcriber produce focus; keep it in the solver.
4. Add a "Show original" toggle that shows the crop, for trust.

## Staged proposal
1. Stage 1 (1-2 days): the transcription call with Gemini Flash, structured output `{text (Markdown with $LaTeX$), figures:[{box}]}`, cached by crop hash; skeleton placeholder; SwiftMath render; solver unchanged. Measure on `-evalCropExplain`: transcription error rate, cost, p50 latency.
2. Stage 2: feed the transcription into the solver as the statement and skip the image when no figure. Re-measure the cost: it should be roughly neutral.
3. Stage 3: AX/PDFKit text layer, only as a cross-check or when the question is in a PDF.
4. Fall back to (a) only if Stage 1 costs more than 0.3 cent or its latency is above 6 s.

---
## Reviewer: ux-expert

# UX/visual expert position: the question in "Anywhere" mode

Recommendation: **(c) hybrid, shaped as progressive trust.** Show the clean crop first, instantly, in a refined card. Upgrade block by block to typeset content only where the model's transcription is verified. Figures are always crops. Never show unverified math as typeset.

## Principle
The question is the teacher's "paper". Two rules decide everything:
1. **A wrong formula shown with confidence is worse than a plain crop.** In the samples (ICSE circuits, `R_Th = 1,2 kΩ e V_Th = 9 V`, "1,5 kΩ" with a decimal comma), one wrong digit breaks the whole lesson. The crop is ugly but never lies.
2. **Layout never jumps.** The card reserves the crop's aspect ratio from the first frame.

## Wireframe (stage, left column, same slot the lifted ink uses today)
```
┌ card: 20pt radius, .ultraThinMaterial (opaque black with Reduce Transparency), 1px white 10% hairline, 24pt padding ┐
│ Prose run: STIX Two Text 19/27, white 92%          "Question 2. Consider the circuit in the figure ..."   │
│ Option rows: 12pt gap. Letter in a 22pt column, SF Pro Semibold 15, white 55%. Body in STIX 19.            │
│   A.  R_Th = 1,2 kΩ   e   V_Th = 9 V   (inline formulas: SwiftMath, same 19pt, baseline-aligned)           │
│ Display formula: centred, SwiftMath 22pt, 16pt vertical margin, no box                                     │
│ Figure: crop of the figure bbox only, 12pt radius, 8pt padding on a white #FFF plate, max width 100%       │
└────────────────────────────────────────────────────────────────────────────────────────────────────────────┘
```
- Dark-mode screenshots: invert nothing. A figure crop sits on its own plate. If the crop is mostly dark (luma < 0.3), use a dark plate with no border. Do not mix.
- A single figure beside short options (as in the samples) gets a two-column layout when the card is at least 640pt wide: options left, figure right, top-aligned. Below that, the figure stacks under the options.
- Options with their own figures: each row is a mini-card (letter, crop 120pt tall, caption). Use a 2x2 grid for four figure options.
- Type scale: body 19, option 19, formula 22, letters and labels 15 semibold. Scale uniformly with the stage zoom, never per block.
- Only one accent: system blue, used for highlights. Everything else is white and black.

## Loading and morph
- **t=0 (the lift):** the crop appears at its screen position and glides into the card with the existing spring. It is not a placeholder. This keeps the "lift from the page" feel and gives instant trust.
- While the model transcribes, add a skeleton only **over the card's chrome**: a 1.6s soft diagonal shimmer at 8% white over the crop, with no extra bars. With Reduce Motion, use a static 6% overlay and a small "Reading…" caption (catalog string).
- **Upgrade:** the transcription arrives and each block is verified. Cross-fade crop to typeset, 220ms ease-out, per block, staggered 40ms. The card height is set by the typeset layout, animated with `.spring(duration: 0.4, bounce: 0)` once, never per block. If typeset content is taller than the crop, grow downward only, with the top edge pinned. Never reflow while the student is reading. If the student has already focused a step, defer the swap to the next idle moment.
- Reduce Motion: pure 150ms fade, no height spring (snap the height).

## Partial or low-confidence
Verification means checking more than a confidence score:
- Compare the transcription's tokens (numbers, units, variables) against Vision OCR digits and the model's own re-read. Any mismatch in a number marks that block unverified.
- **Unverified block: keep the crop of that block**, trimmed to the block's bbox, in the same rounded plate. Do not show a warning badge. Mixed cards read as a "clean paper" with a few scanned snippets.
- If more than about 40% of blocks are unverified, or the structure is unclear, show the whole crop in the refined card (16pt radius, soft shadow `0.25 / r20`) and drop the transcription. The shadow in the current code (`0.45, r8`) looks like a raw screenshot; soften it.
- No "approximate" or "AI" labels. Silence by default; the state is communicated by the look.

## Highlights, focus, say
Give every block a stable ID with both a typeset rect and a crop-space rect (normalized to the crop from the model's bboxes).
- Highlight/underline quotes (StatementUnderlines): resolve the quoted string against the typeset text. Draw the blue underline under the matched glyph range, which works for prose and for SwiftMath via its atom ranges. For an unverified block (still a crop), fall back to a blue rounded rect on the block's bbox, so highlights are always consistent with what is on screen.
- Step focus (StepFocus ring/arrow): normalized crop coordinates map to the block whose bbox contains the centre. The ring uses the displayed block's frame (+6pt inset). For a figure, the ring uses the figure crop's frame, and the arrow points at the sub-region by linear map within that crop. A mismatch between a ring and a block that has not yet swapped is impossible, because the ring follows the displayed rendition.
- Focus dimming: dim the other blocks to 35% and keep the focused block at 100%, so "one thing at a time" is visible.

## The other options
- **(a) transcription in the solve call.** Best for trust, because the same model read and solved the question and context stays consistent. Worst for latency: the card sits as a crop for several seconds. Fine inside (c) as the upgrade source, but never as the only path.
- **(b) on-device only.** Fast and private, but garbled formulas are exactly what Dinis hates, and it needs a verification pass anyway. It is useful only for plain-text prose runs and as the digit-check source.
- **(d) PaddleOCR.** Heavy dependency, and formula recognition is still imperfect. Offers little over (a) for the added packaging risk.
- **(e) AXDocument → PDFKit text layer.** Perfect when it applies (exact text, free, instant, no errors), but it covers only PDF viewers, not images or web pages. Use it as a fast path: when it succeeds, mark all prose blocks verified at t=0. The model then only adds formula LaTeX and figure bboxes.

## Summary of beauty and trust
| Option | Beauty | Trust |
|---|---|---|
| (a) alone | high after delay | high |
| (b) | low (garbled formulas) | low |
| (c) hybrid + verification | high, progressive | high |
| (d) | medium | medium |
| (e) | high when available | very high |

Final: **(c), with (e) as an instant verified source and (a) as the formula/figure pass.** Always crop figures; never regenerate them.

---
