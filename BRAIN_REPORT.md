# Brain report (branch `feat/brain-folders`)

Prototype UI/UX only: sample data, no ML, agents, backend, network or paid calls, no keys. Local commits, nothing pushed.

## What was built (`LearnLayer/Brain/`)
- **Disciplinas** (`FoldersScreen`, `FolderDetailView`, `PageThumbnail`): a grid of subject folders (Matemática A, Física e Química A, Biologia e Geologia, Português, Filosofia, and an empty Inglês). Each folder is drawn: a coloured back with a tab, up to three page thumbnails peeking out, a front panel with symbol badge, mastery ring, "exames · exercícios" and a "a rever" pill. Hover lifts the folder and fans the pages; press scales it; opening a folder moves the badge with `matchedGeometryEffect`. Folder view: breadcrumb (⌘[ / Esc), header with mastery ring, kind filter, search, sort segmented control, document grid with drawn first pages (curves, histograms, v–t graphs, cells, quotes, idea trees), empty states (no results with Lupa; empty folder with Eco and a dashed drop zone).
- **Cérebro** (`BrainGraphModel`, `BrainGraphView`, `BrainInspectorView`): 40-node concept map on a `NSVisualEffectView` material canvas. Seeded force layout settled once (identical every launch), slow drift on top, entrance ripple (nodes spring in, edges draw), pan (drag with glide, two-finger scroll), zoom (pinch, ⌘/⌃ + scroll, buttons, fit), hover/selection focus (neighbours at full opacity, the rest at 0.15), subject filter chips that double as legend, size = exercises done, brightness = mastery, dashed ring = not started. Click opens an inspector card (mastery ring, state, weekly sparkline, linked exercises, connected topics, "Rever agora", "Abrir na pasta"); double-click frames the subgraph; Esc closes.
- **Helpers** (`BrainCompanions`): a guide card plus a dock for Lupa / Compasso / Eco / Voz in the corner of the map; Lupa and Eco also appear in the folder empty states.
- **Reduce Motion / Reduce Transparency**: the map stops drifting, the timeline pauses, fades and camera moves snap, hover lifts and entrances are dropped; panels become opaque.
- **Badge**: "Em desenvolvimento" in every header and in the sidebar.
- **Entry points**: notch pill menu rows "Disciplinas" and "Cérebro" (island grows to 8 rows) open the `brain` window; DEBUG `-brainShot <folders|folder|brain|brain-inspector>` (+ optional `-brainShotSubject <maths|…|english>`) opens that screen.

## Helper cut-outs
Vision's foreground mask (Swift script, `~/llxfer/brain-tools/cutout.swift`) for Lupa, Compasso and Voz; Eco (concentric rings, no "foreground") by background-colour matting with the body disc kept opaque. Bodies were scaled so the rings match (same size, ±3%), on one 800 px transparent canvas, and added as `Helper-*.imageset`. Known flaw: Eco's lower-right drop shadow leaves a few ragged crumbs on its rim; invisible at the 30–64 pt sizes used.

## Iteration log (screenshots in `~/llxfer/brain-shots/r1…r4`, window only, dark + light, pt-PT)
- **r1**: sort segmented labels collapsed to "R N A"; a dashed "Nova pasta" card duplicated the header button and overflowed; map canvas was a flat grey with weak glow; graph cut off under the chips; every document thumbnail showed the same curve; empty state had clipped Eco rings.
- **r2** (fixed): fixed-size segmented control; removed the duplicate card; canvas darker with a soft accent pool, stronger glow, larger size range; fit now clears the header and dock; thumbnails vary by document; equal-height document cards; wider sidebar (no "Geolo…"); dashed drop zone; weekly sparkline fills the inspector.
- **r3** (fixed): smaller guide card, graph shifted off it, taller area sparkline, space under Eco.
- **r4**: last placement tweak (graph clear of the guide card). Remaining nits: "Funções" and "Funções exponenciais" labels sit close; one Português node can touch the guide card when it drifts.

## Tests (`LearnLayerTests/BrainTests.swift`, run with `-only-testing:LearnLayerTests/BrainTests`, 15 pass)
Sample data (counts, unique ids, links valid/unique, no islands, cross-subject links, ranges, folder sums, one empty folder), deterministic non-overlapping layout, size ∝ practice, hit testing, launch-arg parsing and navigator state, pt-PT: key strings, every "Brain prototype" catalog entry has a complete pt-PT text including plural forms, and every literal `Text/Label/help/Button` in `Brain/` exists in the catalog. No existing test was touched.

## Builds
Debug and Release both build. Only the BrainTests were run.

## Not done / decisions for you
- Drag-and-drop of PDFs only highlights; New folder, Add PDF, Review now do nothing (labelled in tooltips).
- Subject names, document titles and concept names are verbatim sample data, not in the catalog.
- I could not check Reduce Motion or Reduce Transparency visually (no way to flip the setting from the shot script); the code paths are simple but unseen.
- Hover/press states were judged from code and one accidental hover in a capture, not from a recording.
- Translucent backdrop: the window screenshot shows the blur against my desktop; over a busy wallpaper contrast should be re-checked.
- The Settings window and Brain window do not share `SettingsPalette` (it is private); `BrainPalette` copies its values. Worth merging if you keep both.
- Verify the notch rows really bring the window to front (same activation dance as Settings; I used the `-brainShot` path, not a click).
