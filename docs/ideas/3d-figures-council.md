# LearnLayer — Council verdict: interactive 3D figures

**Date:** 2026-11-03

## Process
Five advisors (Contrarian, Executor, Expansionist, First Principles, Outsider) answered independently. Peer review:
- **Strongest:** Executor. It gives a concrete JSON schema, a day-by-day MVP and a validation rule.
- **Biggest blind spot:** Expansionist. It underweights the solo-dev scope risk it names itself, and it proposes LLM-written specs.
- **All missed:** (a) whether PDF figure crops already cover most of the need, so the question is what 3D adds; (b) how the 3D figure relates to the existing step/box ops; (c) a plan for measuring demand; (d) the SceneKit deprecation timeline.

**Caveat:** the advisors' exam-frequency figures (from "1 in 10" to "≤3–5% of questions") are estimates from memory and are unverified. Before committing, count the real items in 5–10 past exams.

## Already in the app (don't repeat)
2D Canvas premades (graphs, parabola, projectile, wave, lens, Riemann, Taylor, "Multivariable" animated). Step playback and sliders. LLM picks a premade and params, with a fallback. The mascot-to-physics-scene glide. PDF figure crops. Ops: zoom, highlight, underline, circle, crossOut, point, arrow, step, box.

## Verdict & score /10 (now) and score after launch
**Don't build it before launch.** It is a good post-launch differentiator, but it covers a minority of questions.
- **Score now: 4/10.** The advisors gave 3, 4, 5, 5 and 6.
- **Score after launch: 7/10.** That holds only if usage data shows Mat A Oxyz questions are frequent and students fail them. It would be 8/10 with a uni-surfaces extension.

## Value & which subjects
- **Mat A 12.º, Geometria no espaço:** the main case. It is roughly 1 item per exam, so about 5–8% of points (unverified). The difficulty is the algebra, but a view of the plane/solid helps with visualising.
- **1st-year uni STEM:** surfaces z=f(x,y), level sets, quadrics. This is the strongest pedagogic fit and a bigger market, but the "Multivariable" 2D premades already partly cover it.
- **Chemistry (VSEPR):** a small item, often answered in words. Later.
- **Physics fields and Biologia:** negligible.

## UX
- Drag orbits with light inertia. Double-click or a "reset" button restores the view, and named-view chips (frontal, topo, iso) snap to a view.
- On mention, the figure enlarges to about 50%, centred, and the rest dims. The written solution stays reachable, and it collapses when the beat ends.
- The user's drag always overrides the mascot. The mascot resumes after about 3 s idle.
- Mascot-driven views are the default, tied to beats and limited to preset views. Slow auto-spin runs only while idle.
- Reduce Motion: snap cuts, no spin, a "next view" button and keyboard arrows. Add VoiceOver text descriptions.
- Labels use the exam's letters (A, B, V), and axes are colour-coded.

## Lesson JSON (concrete ops with example)
Add one optional `fig3d` per lesson, plus these ops inside `show`:
- `view`: a preset or az/el/zoom with a duration.
- `hl3`: a named point, edge, face, plane or vector.
- `label`.
- `section` for a plane cut.
- `enlarge` on or off.

Rules:
- Targets must be named entities from the spec, and unknown targets are dropped silently.
- At most one camera keyframe per beat.
- Geometry is computed in code from the numbers in the question, not trusted from the LLM.

```json
{"fig3d":{"kind":"pyramid","params":{"base":"square","a":4,"h":6},
  "labels":{"A":[0,0,0],"V":[2,2,6]}}}
{"say":"Vê a face ABV","show":[
  {"op":"enlarge","on":true},
  {"op":"view","az":35,"el":20,"dur":1.2},
  {"op":"hl3","target":"face:ABV"},
  {"op":"section","plane":[1,-2,3,6]}]}
```

## Tech choice (SceneKit vs RealityKit vs Canvas; parametric vs LLM spec; cost per question)
- **SceneKit:** recommended. It is stable on macOS, `SCNView` gives orbit and hit-testing, and it handles spheres and shading. It is soft-deprecated, so keep the renderer behind a protocol.
- **RealityKit:** heavier on macOS and clumsier for simple geometry. Skip it.
- **Canvas pseudo-3D:** matches the existing style, but it has depth-sorting problems with planes and spheres. Use it only as a fallback for wireframes.
- **Model source:** parametric premades with named vertices (cube, pyramid, prism, cone, cylinder, sphere, plane, line, vector, axes, surface). The LLM emits only params and labels. Don't use free-form LLM scenes.
- **Cost:** about +300 output tokens, roughly $0.0002–0.0005 per lesson on Flash. Engineering time is the real cost.

## Risks
- Opportunity cost: landing page and notarization come first.
- A confidently wrong figure is worse than none. It needs validation against the solver and a fallback to the PDF crop.
- Mismatch with the printed PDF figure.
- Overlay and gesture conflicts with scroll and PDF gestures.
- Scope creep towards a general 3D engine.
- SceneKit deprecation.
- A second testing surface (camera, accessibility).

## MVP scope (with days)
About 8–10 working days, after launch.
- **Days 1–2:** SceneKit wrapper, orbit, Oxyz axes, and the sphere, cube and pyramid primitives.
- **Days 3–4:** labelled points, a plane from its equation, a line, and prism/cone/cylinder.
- **Days 5–6:** `view`, `hl3` and `enlarge` ops, the prompt template and validation.
- **Days 7–8:** Reduce Motion, VoiceOver, 2D fallback, and tests on 10 real exam questions.
- **Days 9–10:** buffer.

Out of scope: chemistry, physics, surfaces and free camera keyframes.

If something is needed sooner, a 1-day spike is possible: axes, a sphere and a plane, with drag only.

## Open questions for Dinis
1. In the real exam corpus, how many Mat A items need 3D? Count past papers before committing.
2. Is this a launch marketing demo, or a retention feature?
3. Is the uni-STEM market a priority? If so, build surfaces first.
4. Should the solution stay visible while the figure is enlarged?
5. Is a dependency on soft-deprecated SceneKit acceptable?

---

## Appendix: advisor answers (Claude Sonnet 5.5 via local claude -p, total council cost $0.22)

## Contrarian cost 0.0314264 dict_keys(['claude-sonnet-5-5'])
**Contrarian verdict: mostly a distraction right now.**

**(1) Value is narrow.** Mat A 12.º 3D content is real but small. Geometria no espaço (Oxyz, planes, spheres, pyramids/cubes inscribed in a coordinate frame) shows up in roughly one item per exam, often as a Grupo I multiple choice or a short Grupo II. Most of those items come with a printed 3D figure that the PDF crop already shows. The student's difficulty is the algebra (normal vectors, plane equations, distances), not rotating the solid. Física e Química A has almost no 3D. VSEPR is 10.º/11.º Química, and the exam asks for it in words or with a printed drawing. Biologia has none. Uni STEM multivariable surfaces are the strongest use, but that is a small slice of your audience. Estimated payoff: ≤3–5% of questions.

**(2) UX traps.**
- Enlarging to half the screen and hiding the solution while the mascot talks fights the step-by-step written solution you already built.
- Mascot "handling" the figure means camera choreography. Bad choreography is worse than a static image, and nauseating if the camera swings mid-sentence.
- Drag rotation conflicts with scroll and the PDF's own gestures.
- Reduce-motion means a static fallback anyway, so you maintain two modes.
- A 3D view gives students no way to read exact coordinates, which is what the question needs. A good 2D oblique projection with labelled points often teaches better.

**(3) Lesson JSON.** The new ops (rotateTo, cameraKeyframe, highlightFace/Edge/Point) are cheap to define, but the cost is on the model side. DeepSeek Flash must emit correct 3D references (vertex names, face IDs) for a figure it can't see. Expect hallucinated vertices and wrong views. You'd need validation and fallbacks for every op, which is the same work you did for 2D, multiplied.

**(4) Tech.** SceneKit is soft-deprecated, but it works, it's quick to ship, and it has built-in camera control and picking. RealityKit on macOS is heavier and has worse ergonomics for simple geometry. Canvas pseudo-3D (a rotation matrix plus painter's algorithm) is the pragmatic MVP: it matches your existing 2D toolchain, makes highlights and labels trivial, and avoids a new framework. It breaks on hidden-face sorting for non-convex solids. Parametric premades (sphere, cube, pyramid, cone, plane + axes) are reliable and nearly free per question. An LLM-written scene spec is a hallucination magnet, and Sonnet-level cost per question would erase your $0.001 lesson economics.

**(5) Risks.** The biggest is opportunity cost: you're pre-launch, with notarization and the landing page pending. Others: a wrong figure is worse than none (students trust it). Each solid needs per-type tests. It adds a new testing surface (camera, gestures, a11y/VoiceOver). It also invites scope creep toward a general 3D engine.

**(6) MVP, if you must.** One premade, "Oxyz axes + point/line/plane/sphere", in Canvas, drag-to-rotate, with two ops (`rotateTo` preset views, `highlight` by name). No enlarge choreography. Ship only if the question has a matching param schema, otherwise fall back to the PDF crop.

**(7) Score: 3/10 for doing it now.** The idea is fine for a post-launch backlog, justified only if usage data shows Mat A geometry questions are frequent and failing. Launch first, then measure.
## Executor cost 0.0334284 dict_keys(['claude-sonnet-5-5'])
**Executor view: build it, but small, and not before launch.**

**(1) Value.** Mat A (12.º) has 3D geometry in Oxyz in most exams: planes, lines, spheres, and solids like cubes, pyramids and prisms. It usually appears as one or two questions per paper, and many are analytic, so the 3D figure only helps with the "visualise" step. Física e Química A has few 3D needs: fields, and molecular geometry in the 10.º/11.º content. Biologia has almost none. 1st-year uni gets the most use from surfaces z=f(x,y), level sets and vectors. Estimate that 5–8% of Mat A questions benefit, so this is a differentiator rather than core.

**(2) UX.**
- Drag to orbit, with inertia and double-click to reset.
- On mention, the figure animates to a centred ~50% overlay with the rest dimmed, then returns afterwards.
- Auto-orbit is slow and only runs while the mascot speaks. User drag cancels it.
- Honour Reduce Motion: use static snap views (front, top, side) with a "next view" button instead of a spin.
- Add a VoiceOver text description of the solid.

**(3) JSON ops.** Add a `fig3d` object per lesson and new ops inside `show`:
```json
{"fig3d":{"id":"f1","kind":"pyramid","params":{"base":"square","a":4,"h":6},
 "labels":{"A":[0,0,0],"V":[2,2,6]}}}
{"op":"camera","fig":"f1","az":35,"el":20,"zoom":1.2,"dur":1.2}
{"op":"hl3","fig":"f1","target":"face:ABV"}
{"op":"hl3","fig":"f1","target":"edge:AV"}
{"op":"hl3","fig":"f1","target":"point:V"}
{"op":"plane","fig":"f1","eq":[1,-2,3,6]}
{"op":"enlarge","fig":"f1","on":true}
```
Camera is tweened between keyframes, and a missing target is ignored. Validate that every target exists, or drop the op.

**(4) Tech.**
- **SceneKit:** use it. It's stable on macOS, has `SCNView` with `allowsCameraControl` for free orbit, supports SCNGeometry primitives and custom meshes, and runs hit tests and text labels easily. Apple has soft-deprecated it, but it still works and is much quicker to ship than RealityKit.
- **RealityKit:** more future-proof but heavier on macOS, with less control over the camera.
- **Canvas pseudo-3D:** fits the existing style but gives poor interaction and no depth sorting. Use it only as a fallback.
- **Model source:** use parametric premades (sphere, cube, pyramid, prism, cone, cylinder, plane, line, point, surface z=f(x,y)). The LLM only emits params and labels, which fits the current premade pattern. Don't use LLM-written scene specs: they're unreliable. Cost is about +300 output tokens, or roughly $0.0002 per lesson.

**(5) Risks.** Wrong geometry coordinates from the LLM (validate against the solver). SceneKit deprecation. Visual style mismatch with the 2D Canvas figures. Layout and overlay bugs. Scope creep.

**(6) MVP, ~8–10 days.**
- Days 1–2: `SCNView` wrapper, orbit, axes Oxyz, and the sphere/cube/pyramid/prism/cone/cylinder primitives.
- Days 3–4: labelled points, a plane from its equation, and a line.
- Days 5–6: `camera`, `hl3` and `enlarge` ops, plus the prompt template and validation.
- Days 7–8: Reduce Motion, VoiceOver, a fallback to 2D, and tests on 10 real exam questions.
- Days 9–10: buffer.

Surfaces and VSEPR come later.

**(7) Score: 5/10 for now.** It's a nice differentiator, but landing and notarization come first. Ship those, then build this in the first post-launch sprint, and aim for an 8/10 afterwards.
## Expansionist cost 0.0327164 dict_keys(['claude-sonnet-5-5'])
**Expansionist view: 3D is the wedge that makes LearnLayer feel like a tutor and not a solver.**

**(1) Value.** Mat A (12º) has recurring Oxyz geometry: planes (equation from normal + point), lines (parametric/vector), spheres, pyramids/cubes inscribed in the referencial, distances, angles between planes. Roughly 1 of ~6–8 items per exam, usually a 10–15 point item. Fís-Quím: fields, 3D trajectories and VSEPR are mostly 2D in exams, so low frequency. Biologia: protein or DNA 3D, but rarely examinable. Uni STEM is where the upside is: multivariable surfaces, level curves, gradients, vector fields, quadrics, and linear algebra (a plane as the span of two vectors, an eigenvector's action). That's a much bigger and more underserved market than the national exam. Students with weak spatial intuition fail precisely here, and a static PDF figure gives them nothing.

**(2) UX.**
- Drag orbits with inertia, double-click resets the view, and a "Vista" chip snaps to named views (frontal, topo, isométrica).
- Mention triggers a smooth enlarge to ~50% with the rest dimmed, and it collapses when the beat ends. The user's drag always overrides the mascot, and the mascot resumes after about 3 seconds of idle.
- Default mode is mascot-driven camera keyframes tied to beats, because they are narrative. Auto-spin is only for the "idle" state.
- Reduce-motion: snap cuts instead of tweens, no auto-spin, and keyboard arrows for rotation. Add VoiceOver labels from the spec's caption.
- Colour-code the axes (x red, y green, z blue) and show labelled coordinates.

**(3) Lesson JSON.** Add a `scene3d` object and a few ops:
- `cam(view: "iso"|"top"|{az,el,zoom}, dur)`
- `hl3(id)` for point, edge, face or vector
- `reveal(id)` / `hide(id)`
- `slice(plane)` for cross-sections
- `trace(id)` for a moving point or line
- `label(id, text)`

Keep ids stable so beats reference `P`, `r`, `α`, and the existing step(n) and box(on:) ops can bind to them.

**(4) Tech.** Use SceneKit. It's mature, ships on macOS, and `SCNView` has built-in `allowsCameraControl`, and I'd still write custom orbit. RealityKit on macOS is heavier, and Canvas pseudo-3D can't do depth sorting for planes cleanly. Build a small declarative **Scene3DSpec**: points, segments, polygons, spheres, planes (as a clipped quad), vectors, parametric surfaces z=f(x,y), and axes. A native renderer feeds on the spec. The LLM writes the spec JSON, not code, and a validator clamps ranges and ids. Premades such as pyramid, cube and sphere with plane section come first, then LLM specs as the fallback. Cost is a few hundred extra output tokens, about $0.0005 on Flash, and Sonnet on retry.

**(5) Risks.** LLM coordinates are often wrong, so compute geometry deterministically from the given points rather than trusting it. Z-fighting, label clutter, and the occlusion of a plane that is infinite. Scope creep is the biggest, a solo dev can burn a month.

**(6) MVP (about 1–2 weeks).** Axes, points, segments, spheres, planes, polyhedra, `cam`, `hl3`, and enlarge. Use 6 premades for Mat A Oxyz and 2 surfaces for uni. No physics or chemistry yet.

**(7) Score: 6/10 now.** It's a strong differentiator and the uni angle expands the market. But it's pre-launch, and notarization and landing come first. Do it right after launch, using the Mat A MVP as a marketing demo.
## FirstPrinciples cost 0.0322364 dict_keys(['claude-sonnet-5-5'])
**First Principles advisor: 3D figures for LearnLayer**

**(1) Value and frequency.** Count the questions, not the idea. In Portuguese exams the 3D content is narrow:
- **Mat A (12.º):** Geometria no espaço appears in many exams, but mostly as Oxyz analytic geometry. Typical items are a plane equation, a line, a sphere, or a pyramid or cube inscribed in the axes. Roughly 1 of ~10 items per exam, so 5–8% of the points. The figure is usually printed in the PDF, which the app already crops.
- **Física e Química A:** Almost none needs interactive 3D. Fields and circuits work fine in 2D.
- **Chemistry:** VSEPR and molecule geometry is a recurring but small item, about 1 question per exam, often only a "name the geometry" question.
- **Biologia:** Essentially none, apart from molecule or protein models, which are rare.
- **Uni STEM:** Multivariable surfaces and 3D vectors matter more. But "Multivariable" 2D premades already exist.

So the pain is concentrated in Mat A Oxyz problems. Students struggle there because they can't visualize, and the printed figure is static and ambiguous. That is real learning value, but for about 6% of questions.

**(2) UX.** Drag-rotate is cheap and delivers most of the learning value. Enlarging to half the screen is good, and it should be dismissible. Mascot-driven camera moves are the differentiator, but auto-spin is a gimmick. Respect Reduce Motion: snap to the view instead of animating. Add a "reset view" button and a label for each element, since accessibility needs text, not just visuals.

**(3) JSON fit.** Add a small number of ops:
- `view(name|azimuth, elevation, dur)`
- `hl3(target: "face ABC" | "edge AB" | "point P" | "plane α")`
- `section(plane)`
- `scene(id)` to enter the figure

Targets must be named entities from the scene spec, so the LLM can't invent geometry. Each beat gets a camera keyframe at most.

**(4) Tech.** SceneKit is the pragmatic choice on macOS. It is deprecated-ish but works, has built-in drag camera control, and takes about a day to integrate. RealityKit is overkill and its macOS support for this use is clunkier. Canvas pseudo-3D (your own projection, with painter's-algorithm sorting) fits your existing stack and style and gives full control over highlights. It's fine for wireframes, planes and points, and it breaks on sphere shading and surfaces. For the model, I'd use parametric primitives with named vertices (cube, pyramid, prism, cone, cylinder, sphere, plane, line, vector, axes). The LLM fills in parameters and coordinates, as it already does for premades. A free-form LLM-written scene is riskier. Cost is about +$0.0002 per lesson in tokens, so unit economics are irrelevant. The cost is your engineering time.

**(5) Risks.**
- Wrong coordinates drawn confidently.
- Scope creep.
- Bundle size and render bugs.
- Notarization surprises with new frameworks (low).
- Time diverted from launch.

**(6) MVP.**
- Axes, points, lines, planes (finite patches), sphere, pyramid and cube, drawn in Canvas or SceneKit.
- Drag rotate.
- Three ops: `view`, `hl3`, `show scene`.
- Only Mat A Oxyz.
- Skip chemistry and surfaces.

About 1–2 weeks.

**(7) Score: 4/10 now.** It's a good feature for about 6% of questions, and the pre-launch blockers (landing page, notarization) matter more. Ship it after launch if Mat A Oxyz complaints show up in user feedback.
## Outsider cost 0.0297404 dict_keys(['claude-sonnet-5-5'])
**The Outsider (17, Portuguese student, also a parent): verdict on 3D figures**

**1. Value.** Honestly, I'd use it, but only for a few moments. In Matemática A (11.º and 12.º) the Oxyz geometry questions (planes, spheres, pyramids, cubes inside a referencial) appear about once per exam, usually in a Grupo II item. The pain is real: the picture in the PDF is a flat drawing and I can't "see" where the plane cuts the solid. Física e Química has a few 3D items (fields, molecular geometry in 10.º/11.º), but those are mostly memorised shapes. Biologia barely needs it, unless there's a protein or DNA model, and that's not a typical exam question. So it's roughly 1 question in 20 to 30 per exam. It isn't what I'd open the app for every day.

**2. UX.** Drag-to-rotate is natural, and everyone knows it from Google Maps. Enlarging to half the screen while the mascot talks is good. But I'd keep my attention on the voice and the written steps, so don't hide the solution. Auto-spin should be slow and stop the moment I touch it. The mascot "handling" the figure only works if it goes to specific views: front, top, and the angle where the plane cuts. Respect reduce-motion by jumping between views with no spin. Add a "reset view" button and labels on points (A, B, C), because exam questions use letters.

**3. Lesson JSON.** Keep it small: `view(name|azimuth, elevation)`, `highlight(face|edge|point|plane)`, `label`, `section(plane)`. I'd skip free camera keyframes at first. The model will get coordinates wrong, so the scene must come from the question's own numbers, checked by code.

**4. Tech.** Pseudo-3D in Canvas is a trap: the depth ordering and the hit-testing are painful. SceneKit is old but works on macOS, is simple, and is fine for spheres, planes and labels. RealityKit is newer but heavier for this. For a solo dev, SceneKit inside SwiftUI. I'd use parametric premades (sphere, cube, pyramid, cone, cylinder, plane, line, point) with params from the LLM, like your current 2D approach. A free-form LLM scene spec is more flexible but fails more often. Cost: pennies, since it's just a few more JSON fields.

**5. Risks.** Wrong geometry that confidently misleads a student, which is worse than no figure. The scope can grow forever. Rotating can feel like a gimmick if it doesn't help me solve the question. Also mismatches between the PDF figure and your 3D one.

**6. MVP.** An Oxyz scene with axes, points with labels, one sphere or a prism/pyramid, one plane, a line, drag rotation, 3 ops (view, highlight, label), and the enlarge animation. Only for Mat A. No molecules yet.

**7. Score.** The idea is nice and a good demo, but before launch the things that decide whether I pay are notarization, the landing page, and the quality of the core solutions. Do it after launch, or as a small 1-week spike.

**5/10**
