# LearnLayer — Council verdict: near-instant formulas (hybrid local + cloud)

Date: 2026-11-03

## Process
Five advisors (Contrarian, Executor, Expansionist, FirstPrinciples, Outsider) answered blind to the measurements. Peer review:
- **Strongest:** Executor. It gave a concrete algorithm, a strict "all glyphs and rules consumed" acceptance rule, and a precision target.
- **Biggest blind spot:** Expansionist. Its moat, offline and training-data claims are speculative. It proposes training a custom L2 model, which is 4–8 weeks of work, when TexTeller already exists.
- **Missed by all:** TexTeller 5/5 was not known to them. Everyone treated L2 as dead on the strength of October's pix2tex result. Nobody separated "model quality" from "model delivery" (size, cold load). Only the Contrarian and FirstPrinciples noted that prefetch makes most clicks instant.

## Measured results (Apple M4, 2026-11-03)

| Candidate | Licence | Size | Cold load | Warm latency | Accuracy (5 formulas) |
|---|---|---|---|---|---|
| PDF text layer (pdftotext) | n/a | ~0 | 0 | ~10 ms | 0/5 usable as-is; 5/5 reconstructable in principle with a custom layout step |
| pix2tex 0.1.4 | MIT | 116 MB | 33 s (incl. download) | 0.35–2.1 s | 3/5 (both Q3 cases formulas garbage) |
| TexTeller 1.0.2 | Apache-2.0 (code + weights) | ~1.1 GB cache (~300M params) | 47 s; first call 4.8 s | 0.65–1.4 s | 5/5 (needs light normalisation: `\[ \]`, `array` inside cases) |
| Texify | GPL/restrictive | not tested | excluded | excluded | excluded |
| pix2text-mfr | not tested | not tested | not tested | not tested | not tested |

PyTorch numbers only. CoreML numbers are unmeasured.

## Verdict & score /10
**6.5/10 as proposed. Re-sequenced: 8/10.**
- The crop is already instant. The real gap is the delay before rendered, selectable text.
- **Prefetch and cache** fix most of that gap in days. All advisors who raised it agree.
- **L1 (text layer)** is worth building only as a strict, conservative fast path.
- **L2:** TexTeller changes the picture on quality but not on delivery. It is too large and slow to start for a bundle, and it is untested on CoreML.
- **Cloud** stays as the fallback.

## Recommended design
1. **L0, prefetch and cache.** Run cloud transcription in the background on PDF open, page by page. Cache by page+bbox hash. Most clicks then hit the cache.
2. **L1, glyph reconstructor** (Reader only). Use scripts from font size and baseline, fractions and sqrt from vector rules, and CMEX pieces grouped into braces and sums. Accept only if all of these hold:
   - every glyph is mapped;
   - every rule is consumed;
   - there are no orphan small-font glyphs (the split-formula signature);
   - brackets balance;
   - SwiftMath parses it;
   - the alínea label matches;
   - Vision digits agree.
   Optionally, re-render and compare with the crop.
3. **L2, Anywhere.** Try the Safari DOM/MathML text first. Then evaluate TexTeller via CoreML as an on-demand download. Confidence signals: token probabilities, SwiftMath parse, Vision digits, and a mixed text/formula check.
4. **L3, cloud**, as today.

**UX:** the crop shows at once. A cache hit or an L1 accept cross-fades in. A cloud fallback gets a subtle shimmer. Never swap text the user is selecting or reading. Never show a low-confidence local result. Keep the crop one tap away, and add a "looks wrong" button that logs labels.

## App size & licences
- L1 adds about 0 MB. Write the glyph table yourself, and use PDFKit/CGPDF rather than GPL poppler.
- TexTeller is Apache-2.0. The ~1.1 GB cache includes extra formats, so the real model size is unknown.
- Ship L2 as an **on-demand download**, never in the bundle. Convert to CoreML or ONNX with quantization, and target under 300 MB and under 1 s on the Neural Engine. Check conversion feasibility first.
- Verify the licence of every weight and dataset.
- Memory on 8 GB Macs is a risk.

## Order of work
1. **Days 1–3:** eval set of 50–100 questions with gold LaTeX from cloud output plus manual fixes. Add logging.
2. **Days 3–5:** prefetch and cache.
3. **Days 5–7:** normaliser for TexTeller-style output (`\[ \]`, `array` → `cases`), and the Safari DOM/MathML path.
4. **Days 7–20:** L1 for scripts and linear formulas, then fractions, sqrt and split formulas. Measure acceptance rate and precision (above 99%).
5. **Days 20–25:** router and UX swap.
6. **Days 25–35 (optional):** TexTeller CoreML spike. Go only if latency is under 1 s and size is acceptable.

## Risks
- **Silent wrong formulas.** Strict gating, with a false-confident rate target under 1%.
- **Non-LaTeX or scanned PDFs.** They fall back to the cloud.
- **Test-set bias.** All 5 test PDFs are Computer Modern LaTeX.
- **Long tail:** matrices, piecewise definitions, aligned equations.
- **Font and encoding handling,** and glyph-table upkeep.
- **CoreML conversion** may fail or be slow.
- **Swaps** disrupt the reader.

## Open questions for Dinis
1. Do students actually wait for the LaTeX, or is it needed only for downstream features? That decides whether prefetch alone is enough.
2. How much of your traffic is Reader versus Anywhere?
3. What share of questions are linear, with no fractions or roots?
4. Is a roughly 300 MB on-demand download acceptable?
5. Would offline use sell the app?
6. What false-confident rate can you accept?

---

## Measured on Dinis's Mac (Apple M4), 2026-11-03, ~/ll-scratch/mathocr
Crops at 200 dpi (pdftoppm) of 5 formulas: a_q3_cases (arcsen(x/(1+x^2)) / (cosh x)^{1/x}, teste1a-CDI-1s-2526), b_q3_cases (π cos(e^{1/x})/2 / arctan(1/x^2), teste1a-CDI-1s-2223), a_sum (Σ k/2 = n(n+1)/4), a_set (A={x∈R:|x^2−2|≤2x+1}), b_g_cases (xe^{1−x^2} / sen(arccos x)). Crops of a_set/a_sum included a few neighbouring words ("e B", ", n ∈") by my crop error — both models transcribed those faithfully.
- pix2tex 0.1.4 (MIT, 116 MB weights, PyTorch): load 33 s cold (incl. 116 MB download); per image 0.35–2.1 s. Accuracy: simple 3/3 correct (a_set, a_sum, b_g_cases — sum added \left( \right) around k/2, harmless); both Q3 cases formulas garbage ("rcscn", "\mp cos", lost 2nd branch). 3/5.
- TexTeller 1.0.2 (Apache-2.0 code+weights, OleehyO/TexTeller, ~1.1 GB HF cache incl. formats; ~300M-param ViT encoder + decoder), PyTorch default device: load 47 s cold (weights cached); first call 4.8 s (graph warm-up), then 0.65–1.4 s per image warm. Accuracy: 5/5 semantically correct, including both Q3 cases formulas exactly (\operatorname{arcsen}, (\cosh x)^{\frac{1}{x}}, \dfrac{\pi\cos(e^{\frac{1}{x}})}{2}, \arctan\left(\dfrac{1}{x^2}\right)), "\text{se }" kept; output is wrapped in \[ \] and uses array inside cases (needs light normalisation for SwiftMath).
- Texify: GPL/restrictive weights — excluded (not tested). pix2text-mfr: not tested.
- PDF text layer: all 5 test PDFs (CDI tests/exams) are LaTeX with embedded Computer Modern Type1 fonts; every glyph is extractable with position and font size (pdftotext -bbox). But pdftotext -layout output shows fraction bars missing (vector rules), the 1/x exponent and the "2" denominator on separate lines, CMEX brace/sum pieces as stray chars. So 0/5 formulas are usable from plain text extraction; all 5 are in principle reconstructable from glyphs+font sizes+drawn rules (needs a custom layout reconstructor reading PDFKit/CGPDF path ops for rules). Simple inline formulas (a_set) are near-complete as text (only the superscript needs the font-size/baseline rule).


## Appendix: advisor answers (local claude -p, Sonnet 5.5)

## Contrarian cost 0.029198400000000003
**Contrarian verdict: the hybrid is three projects wearing one trench coat, and the payoff is small.**

**Core problem: "near-instant" is solved by the crop you already show.** The student sees the question instantly. Cloud adds 2-4 s of delay for something they can already read. You're optimizing perceived latency of a *redundant* view. Check whether anyone actually waits for the LaTeX, or whether it's only needed for downstream features (explanations, search, AI chat). If the latter, run the cloud call speculatively at PDF open and cache. That makes it near-instant at about 10% of the cost.

**Layer 1 (text layer) fails where it matters.**
- Fractions, sqrt, sums, integrals, limits and matrices are exactly the CDI/Mat A content, and they're the parts that get flattened. "Formula complete" is hard to define. A 2D layout reconstruction from glyph positions plus vector rules is a mini TeX-inverse parser. It is a research-grade problem, and the split-formula case is already failing.
- Worse, errors are silent. A wrongly assembled fraction (a/b+c read as a/(b+c)) looks plausible and has high "confidence". Your current alínea check and Vision digit cross-check don't catch structural errors. In a study tool, a confidently wrong formula is worse than a 3 s wait.
- It only works on LaTeX PDFs with CM fonts. Scanned exams, Word-exported exams, and Mat A national exams with different fonts or embedded images fall back anyway. Your test set is biased.
- A usable confidence signal is hard to build: glyph-count checks can't see structure, and round-trip rendering comparison needs a renderer plus image diff. That is itself a project.

**Layer 2 (on-device OCR) already lost.** The October council rejected it. Newer models (small VLMs via MLX or CoreML, e.g. a quantized 0.5-2B math OCR) exist, but they mean hundreds of MB to GB of download, licence checks per weight, and 1-5 s on-device anyway, which is no faster than cloud. Mixed Portuguese text and formula crops are the exact failure mode you saw. You'd also take on conversion, quantization and memory pressure on 8 GB Macs.

**Layer 3 confidence routing** needs calibrated confidence from layers 1 and 2. Both are weak, so you'll route wrongly in both directions: cloud calls anyway (no gain) or bad local output shown (harm).

**UX risk:** progressive swap (local → cloud) makes formulas change under the reader's eyes. That's jarring and erodes trust. Crop → final is calmer.

**Solo dev effort:** layer 1 is about 3-6 weeks to be decent, layer 2 about 4+ weeks plus ongoing model maintenance, and routing/eval adds more. This is months, in a market where users care about correctness and explanations, not formula latency.

**Cheaper alternatives:** prefetch and cache transcriptions per PDF page in the background, cache by crop hash, use a faster or streaming model, and show the crop plus a "transcribing" shimmer. Use the text layer only for *verification* (digit and symbol cross-check against the cloud result), not as a generator.

**Order if you insist:** build an eval set first, then prefetch, then text-layer verification only.

**Score: 3/10** as proposed (prefetch/cache alone: 8/10).
## Executor cost 0.0311384
**Executor view: hybrid is right, but ship it as "text-layer first, cloud second", and defer on-device OCR.**

**Layer 1: PDF text-layer reconstruction (days 1–10)**
Algorithm:
1. Extract glyphs with font, size, bbox, baseline (PDFKit or pdfium; pdftotext is only for prototyping).
2. Cluster lines by baseline. Use the question bbox, and attach neighbouring lines whose vertical overlap fits (this handles split formulas).
3. Script detection: a glyph is a superscript if size < 0.8× the base and its baseline is raised more than 0.25em. Subscript is the same, but lowered.
4. Extract vector rules from the content stream (thin filled rects or lines). A rule with glyphs above and below, whose x-range covers both, becomes `\frac{num}{den}`. A rule with a radical glyph to its left becomes `\sqrt{}`.
5. Map fonts to LaTeX: a CMMI/CMSY/CMR table, plus MSBM for ℝ/ℕ. CMEX pieces are grouped by stacking into `\left\{ … \right.`, `\sum`, `\int`.
6. Emit a LaTeX string, then validate it by parsing with SwiftMath.

**Confidence rules (local accepted only if ALL hold)**
- Every glyph is mapped (no unknown codepoints or fonts).
- Every rule is consumed by a frac or sqrt.
- The brackets and braces balance.
- SwiftMath parses the string.
- Everything is consumed: every glyph in the question bbox is used exactly once.
- No orphan small-font glyphs (a dangling exponent, which is the split-formula signature). If one appears, try joining the adjacent line. If that fails, go to the cloud.
- The alínea check passes: the text starts with the expected label.
- Optionally, the Vision digit cross-check agrees.

Anything else goes to the cloud. Log the reject reasons so you know which rules to build next.

**Layer 2: on-device OCR (don't build yet)**
Pix2tex and Texify were already rejected on size, speed and licence. For screenshots, the cloud stays the default. Revisit only if a permissively licensed model (Apache or MIT, under 100 MB, under 1 s on ANE) appears. Safari "Anywhere" pages often have DOM or MathML/KaTeX text, so grab that first. It is a cheap local win. Prioritise it over OCR.

**UX**
Progressive swap. Show the crop instantly, then swap in the local render when it is accepted (usually under 100 ms, so there is no visible flicker). If it goes to the cloud, keep the crop and show a subtle shimmer. Cross-fade on swap. Never show a low-confidence local render.

**Size and licences**
Layer 1 adds almost no size. Check the licence of any font-to-LaTeX table you borrow. Writing your own table is easy.

**Order**
1. Build a corpus of 30 exams and a gold set from the existing cloud transcripts.
2. Build layer 1 for simple lines, then fractions, then sqrt, then split formulas.
3. Measure the acceptance rate and the precision of accepted renders. Precision must be above 99%, because a wrong formula shown confidently is worse than a slow one.
4. Add the DOM/MathML path for Safari.
5. Revisit OCR later.

**Risks**
- Non-LaTeX PDFs (Word, scans) have different fonts, so they fall back to the cloud.
- Matrices, piecewise definitions and multi-line aligned equations are hard.
- Embedded subset fonts with custom encodings need ToUnicode handling.
- Silent wrong output, mitigated by the strict "all glyphs consumed" rule.

**Effort**
About 3–5 weeks solo for 70–85% coverage of LaTeX exams.

**Score: 8/10**
## Expansionist cost 0.0315984
**Expansionist view: build the hybrid, and treat the PDF text layer as the wedge.**

**Design.** A router with three tiers, one output contract (text + inline LaTeX + confidence + source tag).
- **L1, PDF layer (≈20–50 ms).** Cluster glyphs by position and font size. Rebuild sub/superscripts from size and baseline offset. Rebuild fractions and roots by pulling the vector rules from the content stream (PDFKit or CGPDF operators). A rule between two glyph groups is a fraction. A rule over glyphs is a sqrt. Glue CMEX pieces into braces, sums and integrals. Merge split-formula lines using the column and baseline logic.
- **L2, on-device OCR** for screenshots.
- **L3, cloud**, as today.

**Confidence signals.**
- **L1:** every glyph is mapped to a LaTeX token, with no unknown font or encoding. Every rule is matched to a parent (no orphan rules). Brackets and braces balance. The result parses in SwiftMath. The alínea check passes. The Vision digit multiset matches the PDF digits. The glyph bbox is covered by the clicked region.
- **L2:** token-level softmax (mean and min), bracket balance, SwiftMath parse, digit cross-check with Vision, and agreement between two decodes.
- **L3:** unchanged.

**Why this is the big upside.**
- Exams are digital LaTeX PDFs, so the majority of the reader's traffic can be exact, offline, zero-cost and instant. Cloud cost and latency then drop to a small share of traffic.
- The same rule-based rebuild works for every LaTeX-sourced PDF: textbooks, exercise sheets, other countries' exams. That is a data and distribution moat.
- Every L3 result becomes a free label. Log (PDF glyphs → cloud LaTeX) pairs to measure L1 and to train L2 later, with your own data and licence.
- Offline mode becomes a selling point for students.

**L2 model and licences.** Don't resurrect pix2tex. Options:
- Fine-tune a small permissive model (a TrOCR- or Donut-style encoder-decoder), convert it to CoreML, and run it on the Neural Engine. Aim for 50–150 MB at 4-bit and under 500 ms.
- Check Apple's on-device VLM options, such as Foundation Models, if they accept images by then.
- Synthetic training data is cheap: render LaTeX from Portuguese exam-style templates, which gives unlimited labels.
- Keep the model as a downloadable asset, not in the app bundle. Verify the licence of every weight and dataset (Apache or MIT only).

**UX.** Progressive swap:
1. The crop appears at once.
2. L1 result swaps in under 100 ms, with no flicker if it is confident.
3. If it isn't, show a subtle "refining" shimmer on the crop and run L2 or L3.
4. Never swap text that the user has started to read or select. Add a small "was this wrong?" button that feeds the labels.

**Order of work (solo dev).**
1. Build the logging and evaluation harness, with 50–100 exam questions and gold LaTeX from the cloud plus manual fixes (about 3 days).
2. L1 for simple, single-line formulas, with confidence gating. This covers about 60% of questions (1–2 weeks).
3. Fractions, roots and the split-formula case (2 weeks).
4. Router and UX swap (3 days).
5. L2 (4–8 weeks, and optional). Ship L1 first.

**Risks.**
- A wrong but confident L1 result is worse than a slow correct one. Gate conservatively and measure the false-confident rate, with a target under 1%.
- Font and encoding variety: Word-exported PDFs, scanned exams, Type 3 fonts.
- The long tail of structures: matrices, piecewise definitions, tables.
- L2 effort and quality are uncertain.

**Score: 8/10.** L1 is high-value and tractable. L2 is the risky part, so make it a later bet.
## FirstPrinciples cost 0.030404399999999998
**First Principles view: perceived latency, and what's cheapest to make instant**

**What the student perceives.** Under ~100 ms feels instant, under ~1 s feels fine, and 3–5 s feels like waiting. The crop already appears instantly, so the student isn't staring at nothing. The real problem is the gap before selectable, rendered text. Formulas matter most here because they are where the cloud step is slowest and where errors cost the most.

**Layer 1 (PDF text layer) is the right bet, but only as a narrow fast path.**
- It is free, offline, about 10 ms, has no licence cost, and is exact when it works. For LaTeX exam PDFs this covers a large share of the real use, since the Reader is the primary path.
- Reconstruction is a heuristic geometry problem: baseline shifts become `^`/`_`, rules become `\frac`, overlines become `\sqrt`, CMEX pieces become braces and sums. Don't try to be general. Handle a whitelist of constructs: scripts, simple fractions, sqrt, Greek letters, `\lim` and `\int` with limits.
- Confidence signals:
  - Every glyph is consumed by a known rule.
  - Every vector rule is matched to a fraction or sqrt.
  - Brackets balance.
  - The output parses in SwiftMath.
  - No unknown glyph or CMEX fragment is left over.
  - The split-formula case is detected via an orphan script or an unbalanced group at a line edge.
- Any leftover means "not confident", so fall through. A false positive is far worse than a fall-through, because the student studies a wrong formula.
- Strong cheap check: render the reconstructed LaTeX locally and compare it to the crop (pixel or Vision OCR digit overlap). This catches silent errors.

**Layer 2 (on-device OCR) is the weakest part, so defer it.** The October findings still stand: pix2tex is too slow and Texify and Nougat have licence problems. Core ML models fine-tuned for printed math could be faster, but they cost a model download, conversion work and a licence audit. They also fail on mixed text and formula crops, which is exactly what screenshots are. For Anywhere, keep the cloud call and just make it feel better (progressive UI, a streaming response, a prefetch). Revisit on-device only if the Layer 1 data show demand.

**Layer 3 (cloud)** stays as is, plus the existing alínea check and Vision digit cross-check. Add a client-side cache keyed by a page+bbox hash, and prefetch the next questions in the background once the PDF opens. Prefetch makes most clicks instant without any new model.

**UX.** Use a progressive swap: crop at once, then local text if confident (a quiet "local" badge is optional), otherwise the cloud result swaps in with a fade. Never show a low-confidence local guess as if it were final. Keep the crop one tap away for verification.

**Size and licences.** Layer 1 adds almost nothing to app size. Use PDFKit or a small pdfium-based extractor; avoid GPL poppler.

**Order of work.**
1. Prefetch and cache (days, biggest win per effort).
2. Layer 1 whitelist reconstructor with a SwiftMath parse check and a corpus test against cloud outputs as ground truth (2–3 weeks).
3. Measure the fall-through rate.
4. Only then decide on Layer 2.

**Risks.** Silent wrong formulas. Scanned or non-LaTeX PDFs, where there's no text layer or the fonts differ. A maintenance burden from the glyph tables. The split-formula edge cases.

**Score: 7/10.** Layers 1 and 3 plus prefetch are sound. Layer 2 as proposed would be premature.
## Outsider cost 0.0280664
**Outsider view (student using it; what I notice)**

I don't care how it works. I care that I tap a question and can read it, correctly, now.

**Design:** The layering is right, but the order of trust matters. Wrong math shown confidently is worse than a 3-second wait. As a student I'd copy that formula into my notes or my solution. So "instant" must never mean "instant and subtly wrong."

**The text-layer path (1):** Flattened structure is the killer. Missing fraction bars and sqrt overlines mean the text reads like "x+1 x−2" with no fraction. A wrong-but-plausible render looks right to me, and I won't notice. So "formula complete" must be conservative. Confidence signals: any CMEX glyph, any vertical stacking of baseline-aligned groups with no text between them (possible fraction), any horizontal rule near the glyphs (you can read vector rules from the PDF content stream, so use them), superscripts that land on a line break, or any non-whitelisted font means low confidence. Only pure linear formulas (no fractions, roots, big operators) should go the local route. For exams, that may be only 30–50% of the formulas, so measure that coverage before investing.

**Anywhere OCR (2):** This is the weakest layer, because the October council already saw the failures (slow, garbage on mixed text and formulas). Newer on-device models exist, but check each licence and Core ML speed on a base M1 before committing. Confidence signals: per-token probabilities, LaTeX that fails to parse in SwiftMath, and disagreement with Vision OCR digits. If it takes more than about 1 s, the cloud path is no worse from my side.

**UX:** Don't make me watch text change under my eyes. My order of preference:
1. The crop appears instantly, as today, and is always correct.
2. The local render replaces it only when confidence is high, with no visible flicker.
3. If the cloud result differs from the local one, show a subtle "updated" note rather than a silent swap, because silent swaps while I'm reading are disorienting.
4. Always let me tap to see the original crop. A "this looks wrong" button would also give you free labelled data.

**Size and licences:** Text layer is free. A model of up to about 100 MB is acceptable, but I'd rather download it on demand than have it in the install. Avoid GPL/non-commercial weights.

**Order of work:**
1. Measure how many questions are fully linear in the text layer.
2. Build a conservative text-layer renderer, with rule/CMEX detection routing to cloud.
3. Add a regression set of real exams, comparing against cloud output.
4. Only then consider on-device OCR, and probably skip it.

**Risks:** Silent errors, a growing pile of font-specific heuristics (non-LaTeX exams, scanned PDFs, other engines), and a solo dev maintaining a PDF-to-LaTeX reconstruction that is a research problem in itself.

**Score: 6/10.** Layer 1 is worth building as a narrow fast path, layer 2 is doubtful, and layer 3 is necessary. The risk is wrong formulas shown fast.

---

## Addendum (2026-11-03 16:25 Lisbon): Pix2Text MFR 1.5 and UniMERNet tiny, same 5 crops, Apple M4 CPU
| Model | Licence (code / weights) | Weights on disk | Cold load | Warm per formula | Accuracy |
|---|---|---|---|---|---|
| Pix2Text MFR 1.5 (ONNX, TrOCR-style) | MIT / MIT | 120 MB (encoder 87.5 + decoder 32.0 ONNX, fp32) | 4.1 s | 0.2–0.8 s | 5/5 (both Q3 exact; spaced tokens, `\operatorname{a r c s e n}` needs normalising; b_q3 uses aligned with \left\{) |
| UniMERNet tiny (PyTorch) | Apache-2.0 / Apache-2.0 | 430 MB .pth | 6.4 s | 0.7–1.4 s (10 s on runaway) | 4/5 (b_g_cases lost 2nd branch, runaway `\mathrm{~}` loop) |
| TexTeller 1.0.2 (PyTorch) | Apache-2.0 / Apache-2.0 | 1.19 GB model.safetensors (fp32) | 47 s | 0.65–1.4 s | 5/5 |
| pix2tex 0.1.4 (PyTorch) | MIT / MIT | 116 MB | 33 s (incl. download) | 0.35–2.1 s | 3/5 |
Recommendation: Pix2Text MFR 1.5 is the L2 candidate: already ONNX (onnxruntime runs from Swift/ObjC; CoreML EP available), smallest accurate model, fastest. TexTeller as quality reference only.
