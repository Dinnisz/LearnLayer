# Settings report (branch `feat/settings`)

Six local commits on top of `origin/main` (011139c). Nothing pushed, no PR, no paid API calls, main tree untouched.

## Per item

1. **Settings scene + notch item — done, not seen on screen.** A `Settings { SettingsView() }` scene already existed. It is now a `TabView` (General, Permissions, AI & Usage, Data & Privacy), opened with ⌘,. The notch panel has a new last row, "Settings…" / "Definições…" (`NotchPillView.showSettings`). It collapses the island, calls `NSApp.activate`, runs `openSettings()`, then activates again on the next run-loop turn and `makeKeyAndOrderFront`s the window whose identifier contains "settings". The island height is now 6 rows. I could not click it: this session has no GUI or Accessibility, so I did not check that the window really comes to front from the non-activating panel. Please try it.
2. **Permissions tab — done.**
   - ✓/✗ for Accessibility (`AXIsProcessTrusted`) and Screen Recording (`CGPreflightScreenCaptureAccess`), re-read every 1 s by a `.task` that stops when the tab closes.
   - One purpose line each, and "Open System Settings" buttons using the two deep links you gave.
   - A Restart button (`AppRelaunch.now`: `sh -c 'sleep 0.6; open -n <bundle>'`, then terminate).
   - An "⌥-click in any app" toggle (`AppPreferences.anywhereEnabled`). `ClickMonitor.start()` returns false before `CGEvent.tapCreate` when it is off, so no tap exists. `AnywhereController.startIfAllowed()` also installs no watchers and no timers when off, and `setEnabled` removes everything immediately. The island's "Turn on ⌥-click" row sets the switch back on.
   - The Screen Recording preflight can stay stale until the app restarts. The tab says to restart after allowing.
3. **Data & Privacy — done.**
   - "Export study data…" opens a summary sheet first (cards, how many are from exercises, documents, default subject, exam date, spend log). "Choose Where to Save…" then opens `NSSavePanel` and writes JSON (`StudyExport`).
   - "Reset study data…" has a destructive confirmation dialog. `StudyStore.resetAll()` clears cards, subjects, PDF links, exam date and subject, and deletes the `Cards/` PNGs. The API key, settings and `usage.jsonl` stay.
   - The privacy lines say exercise text and images go to OpenRouter, spoken text goes to ElevenLabs through OpenRouter, and PDFs stay on the Mac. Version and build come from the bundle.
   - The export leaves out PDF links, card images and the key.
4. **General — done.**
   - Default subject picker (moved here, with the exam countdown), Voice and Mascot toggles, Language (Same as the Mac / English / Português (Portugal)), and "How to use" with 3 lines.
   - **Voice off** makes the tutor session start muted. The orb's mute button still toggles it. `TutorSpeaker` now applies the mute to the Mac voice too (utterance volume 0), so the timeline keeps running. This is a small behaviour change beyond a plain flag.
   - **Mascot off** hides the orb on the exercise stage (`QuestionOverlay`). Other mascot placements (the inline voice canvas, `VoiceCheck`) are not gated.
   - **Language** writes `AppleLanguages` and offers Restart; it applies at the next launch.
5. **AI & Usage — done, partly.** The old form is `AIUsageSettingsTab`, with a new "This month" line.
   - **`usage.jsonl` did not exist anywhere in the code.** I added `UsageLog`, which appends `{date, model, cost, tokens}` (never prompts or replies) next to `cost-ledger.json` from `OpenRouterClient.record`.
   - **The monthly total starts at $0 and only counts calls made from this build on.** Earlier spend is not in any file.
   - `protocol UsageSource { entries() }` plus `monthlyTotal(containing:calendar:)` give the total. `UsageLog` is the real source.
   - `VoiceTutorSpend.record` is `#if DEBUG` only, so in Release the ElevenLabs speech spend never reaches the ledger or the log, and the monthly figure under-counts voice. I did not change this (cost-cap behaviour). It needs your decision.
   - (Fixed in Pass 3.)
   - **Greyed out in the test build: not done.** No UI-level test-build flag exists, only XCTest environment detection inside the ledger. The tab is not disabled.
6. **pt-PT — done.**
   - Fixed the leaks: Today, Review today’s cards, Weak spots, Capture an area, Explain selected text, Next, No reviews due today, Turn on ⌥-click.
   - The step bar's other buttons (Back, Show Answer) were already translated.
   - All new strings are translated.
   - While there I also translated every other catalog string that lacked pt-PT (about 130), so the catalog is now 100% pt-PT.
   - Style is European Portuguese, informal "tu" like the existing entries (ecrã, Definições, guardar, ficheiro). The catalog file keeps Xcode's formatting.
   - Not checked at runtime in pt-PT, so row widths and truncation are unseen (the island rows are `lineLimit(1)`).
7. **Signing — fixed in `project.pbxproj`.** Details below.

## Signing findings
- Before: `DEVELOPMENT_TEAM = WAQNK4TSVG` was set only on the app target's Debug configuration. The app's Release configuration and both LearnLayerTests configurations had `CODE_SIGN_STYLE = Automatic` with no team, so they were signed ad-hoc. Release or test builds therefore had a different identity, and macOS drops Accessibility and Screen Recording on each rebuild.
- Change: added `DEVELOPMENT_TEAM = WAQNK4TSVG;` to the two project-level configurations (Debug and Release), which every target inherits. Two lines, `plutil -lint` OK.
- Check: `codesign -dvv` on both built apps shows `Authority=Apple Development: dg.santos@outlook.pt (45L96GU886)` and `TeamIdentifier=WAQNK4TSVG`.
- Still true: a given user has to re-grant permissions once after the first build with the new identity if they had used the ad-hoc one. Stale entries need removing with "−" and adding again. Do not move the app between builds (TCC keys on bundle ID plus signature). Debug and Release products at different paths still share the identity, which is fine.

## Files changed
- Added: `LearnLayer/AI/UsageLog.swift`, `LearnLayer/Settings/{AppPreferences,GeneralSettingsTab,PermissionsSettingsTab,DataPrivacySettingsTab}.swift`, `LearnLayer/Study/StudyExport.swift`, `LearnLayerTests/SettingsTests.swift`.
- Renamed: `App/SettingsView.swift` → `Settings/AIUsageSettingsTab.swift`. A new `App/SettingsView.swift` is the TabView.
- Modified: `AI/OpenRouterClient.swift`, `Anywhere/{ClickMonitor,AnywhereController}.swift`, `Notch/{NotchPillView,NotchPillController,IslandState}.swift`, `Problems/QuestionOverlay.swift`, `Voice/{TutorSpeaker,VoiceTutorSession}.swift`, `Study/StudyStore.swift`, `Resources/Localizable.xcstrings`, `LearnLayer.xcodeproj/project.pbxproj`.

## Tests and builds
- `-only-testing` SettingsTests, CostLedgerTests, StudyStoreTests, AnywherePanelTests: 33 passed. The 13 new tests cover:
  - monthly total with a fake `UsageSource`, and `usage.jsonl` round trip;
  - preference defaults and persistence, and language → `AppleLanguages`;
  - Anywhere off installs no tap;
  - export summary and reset;
  - pt-PT keys for every new and fixed string, no Brazilian words, and the whole catalog having pt-PT.
- VoiceTutorTests, VoiceFlowTests, VoiceTurnRecoveryTests, MascotClickGuideTests: all passed (90 tests across these four suites, in one run).
- Debug build and Release build: both succeeded.
- I did not run the full suite or launch the app, so the UI is unseen.

## Not done or caveats
- The "greyed out in the test build" requirement (item 5) — no such flag.
- Window-front behaviour from the notch panel and every visual layout are unverified; the Settings window is fixed at 520×440.
- The spend log is empty until new calls happen, and Release under-counts speech (see item 5).
- Changing the language needs a restart; the SwiftUI strings are already localized, but the first pt-PT launch has not been looked at.

## Design pass
Two rounds, pt-PT screenshots of each tab (`~/llxfer/settings-shots/`). Window is now one size for every tab, 560×420 content (was 520×440), so it never resizes between tabs.

**General**
- Critique: "How to use" rows had mismatched icons (the `escape` symbol read as a clock), text at full weight competing with the controls, and the language-restart row was a loose HStack.
- Fix: fixed-width icon column and secondary text for the three tips, `xmark.circle` for Esc, the restart prompt is now a `LabeledContent` row with a small trailing button.

**Permissions**
- Critique: status, button and purpose line sat on one row with a long button, so the layout collapsed unevenly. "Reiniciar" floated outside the card, vertically misaligned with its wrapped text. The footer toggle explanation was a divider-separated row.
- Fix: each permission is title + purpose on the left, and on the right a status label (blue ✓ "Permitido" or grey ! "Não permitido") above a small button. Restart is the last row of the same card. The toggle's explanation is a real section footer. All buttons are `.small`.

**AI & Usage**
- Critique: the tab was taller than the window and cropped. The key `SecureField` was auto-focused and showed the "Palavras-passe…" AutoFill bubble. Four model fields and long footers were always visible.
- Fix: the key row has three states. With a key it shows "Saved in Keychain" and Remove. Without one it shows "Add Key…", which reveals the field and focuses it on the user's click (nothing is focused on open, so no AutoFill bubble; I checked the saved-key state only, and did not touch the Keychain to capture the empty one). "This month" moved under an "OpenRouter" heading. The model, speech model and voice id fields are in a collapsed "Advanced" disclosure with trailing-aligned values. Footers are short, secondary and left-aligned. Everything now fits without scrolling.

**Data & Privacy**
- Critique: two bare buttons with no explanation; Export and Reset looked identical.
- Fix: "Study data" section, each action has a title, a one-line explanation, and a trailing small button ("Exportar…", "Repor…"). The confirmation dialog and export sheet are unchanged.

**Cross-tab**
- A shared `SettingsFooter` keeps footers the same size, colour and alignment. First attempt used `.multilineTextAlignment(.trailing)` on the whole AI form, which right-aligned the footers. It is now scoped to the text fields.
- Nine new strings with pt-PT added to the catalog, and to the pt-PT test.
- Not checked on screen: the "Não permitido" state, the "Add Key…" and field states, the expanded "Advanced" group, and light mode, Reduce Transparency or larger text sizes. `SettingsTests` pass (13).

## Pass 3
**1. Voice spend in every build.**
- The whole ledger block in `OpenRouterClient` (`record`, `reserve`, `abandon`, the ledger file and the `usage.jsonl` append) was inside `#if DEBUG`, and so were the call sites. In Release, neither voice nor model calls reached the ledger or the log. The earlier note that only speech was missed was too narrow.
- Removed those guards, here and in `VoiceTutorSpend` and `VoiceTutorSession`. `VoiceCheck` stays DEBUG as a whole.
- Cap semantics are unchanged: `costCap` is only set by the `-costCap` launch argument (not parsed in Release), so with no cap `reserve` still always allows the call. Release now simply records what was spent.
- New test `voiceSpendReachesTheLedgerAndTheUsageLog` (no network): reserve and record a spoken text, then check the line in `usage.jsonl` and the ledger file. It looks for its own line, because the ledger override is process-wide and parallel tests can add lines.

**2. "Mascote" off, everywhere.**
- Placements: the exercise overlay was already gated in `QuestionOverlay`. Now also gated: the inline voice canvas (`VoiceTutorInlineView` passes no perched orb and no band; `VoiceCanvas`'s still-frame orb), `VoiceCheck`'s frames.
- The figure sphere: physics figures start with the mascot sphere flying in and morphing into the car, ball or block. With the mascot off, `MascotTrip.shown` is false: the object is at its target from the first frame, no sphere or face, and the lead-in is 0.3 s instead of 4.6 s. The preference is read when the figure is built, so a figure already cached or on screen keeps its old form until it is rebuilt.
- Not changed: `MascotDemoView` (a demo window, only reachable by launch argument).
- Tests: `mascotOffLeavesNoSphereInTheFigures` (no face, immediate morph, object at target at t=0 whatever the body's position) and `theMascotPreferenceIsTheOneEveryPlacementReads`. The existing `aTripStartsFromTheBodyAndFallsBackToTheCorner` now passes `shown: true`, so it no longer depends on this Mac's preference. The SwiftUI gating itself (`@AppStorage` in views) is not unit tested; there is no view-level harness.

**3. Visual states** (`~/llxfer/settings-shots/states/`, window-only; script `~/llxfer/settings/shots-states.sh`).
- DEBUG-only launch arguments, not compiled into Release: `-settingsForceNoKey`, `-settingsForceAddingKey`, `-settingsForcePermissionsDenied` (`SettingsDebugStates`). The Keychain and macOS privacy settings are never touched.
- Light mode needs `-NSRequiresAquaSystemAppearance YES` (`-AppleInterfaceStyle Light` was ignored). All four tabs look right in light.
- "Não permitido" looks fine: grey ! and label, button below, no overlap.
- No-key AI tab: found one problem. "Sem chave, é este Mac que fala" was in the footer of the Advanced group, away from the key. It is now the footer of the OpenRouter section when there is no key: "Sem chave, é este Mac que fala. Adiciona uma chave do OpenRouter para usar a IA e a voz paga." The Advanced footer lost that sentence. New string has pt-PT and is in the pt-PT test.
- Not checked: Reduce Transparency, larger text sizes, the expanded Advanced group.

**4. Tests and builds.**
- `-only-testing` SettingsTests, CostLedgerTests, VoiceTutorTests, FinalUXFixTests: 69 passed (ran VoiceFlowTests too in an earlier run, 94 passed).
- Release build (`-derivedDataPath /tmp/llwt-settings-dd`): succeeded. Debug build: succeeded.

## Pass 4 (v3): sidebar redesign
The user called the Settings "muito banal", so the window was rebuilt in the style of Cursor, Linear and Raycast settings. Screenshots: `~/llxfer/settings-shots/v3/r1…r7` (window-only, pt-PT, dark and light, plus no-key and permissions-denied states). Script: `~/llxfer/settings/shots3.sh <outdir>`.

**What changed**
- **Shell.** `SettingsView` is now a custom 208 pt sidebar plus a page. The window is 860×600 (min 760×520, resizable), the title bar is transparent and the sidebar runs under it. Sidebar rows have an SF Symbol and a label. The selected row is a soft rounded fill with a blue icon, and ⌘1…⌘5 jump between sections. The version sits at the foot of the sidebar. The old `TabView` is gone.
- **Sections:** Geral, Plano e utilização (new), IA e utilização, Permissões, Dados e privacidade. "Sobre" (the version) is a group at the end of Data & Privacy, and the version is also in the sidebar foot.
- **Kit (`Settings/SettingsKit.swift`).**
  - `SettingsPage` has a 22 pt title and a muted subtitle.
  - `SettingsGroup` is a rounded card (radius 10, 1 px border, slightly raised fill) with hairlines between rows. Light mode uses white cards, dark mode uses a 5% white fill.
  - `SettingsRow` has the title and a muted description on the left and the control on the right.
  - Also: small native switch, segmented controls, `Keycap` and `KeycapCombo` (⌥ + Clique, Esc, ⌘ ,), `SettingsBadge`, `SettingsProgressBar`, a rounded field style, and three button styles (quiet, blue, red) with a 0.97 press scale. Blue is the only accent.
- **Plano e utilização (preview only).**
  - Contents: a "Pré-visualização" badge, a current-plan card (Grátis, 20 explicações por mês), a usage bar (12 de 20 explicações usadas, Renova a 1 de novembro), "Comprar créditos", three plan cards (Grátis / Mensal 7,99 € / Anual 59 € with "Poupa 38%"), "Fazer upgrade", and an Account row ("Sessão não iniciada", disabled "Iniciar sessão").
  - The upgrade and credits buttons open an "Em breve" alert. There is no network, no payments, and nothing is read from anywhere.
  - Sample data to confirm or replace: the 12 used, the 20 allowance, the renewal date, and the **200 explanations per month** on the paid plans (I made that number up; the brief only gave Free's 20). A test checks that 38% matches 59 vs 12×7.99.
- **Kept:** permissions polling every second and the deep links, Restart, the Anywhere toggle, export and reset with their dialogs, the AI key states (saved, none, adding) with Remove, the real monthly spend from `UsageSource`, model, speech and voice fields (in a collapsible "Avançado" row), the talk key, the Voice and Mascot preferences, language with restart, and the default subject and exam countdown.
- **Debug args.** `-settingsShot general|plan|ai|permissions|data` and the three `-settingsForce*` arguments still work. Unknown or old stored ids fall back to General.
- **pt-PT.** 40 new strings, all European Portuguese (e.g. "Inicia sessão para teres o teu plano em todos os Macs", "7,99 €"). The catalog is still 100% pt-PT.

**Critique rounds (against Cursor-level polish)**
1. r1: The title bar was a separate lighter band, and the window opened at the minimum size. The plan cards were uneven: the badge pushed one price down and the buttons were narrow. Privacy statements were in medium weight like titles.
   - Fix: the sidebar now runs under a transparent title bar (set from `viewDidMoveToWindow`, then re-applied at 0.25 s because SwiftUI restyles the window). The first window per launch opens at 860×600. Card headers have a fixed height, and statements are in regular weight.
2. r5–r7: "Abrir Definições do Sistema" wrapped and then "Não permitido" broke into three lines. Fix: one-line labels with fixed width for the status and buttons. Plan buttons fill the card width through a `fillsWidth` option, because `fixedSize` had shrunk them. The Language group lost its duplicate "Idioma" heading.
- Final dark and light shots of all five sections, plus the no-key and denied states, look consistent. Light mode reads cleanly with white cards.

**Not checked**
- Reduce Transparency and larger text sizes.
- The "Avançado" row expanded (only the closed state was shot).
- The window opening from the notch panel (unchanged).
- A Mac that already has a saved Settings frame smaller than the minimum gets the minimum (760×520) until resized.
- The sidebar highlight and page switch use a 150 ms fade (a fade only, so it also suits Reduce Motion).

**Tests and builds**
- `-only-testing` SettingsTests: all passed, 16 tests including 3 new ones (sidebar ids, plan sample and price consistency, pt-PT keys for every new string and European price format). CostLedgerTests and StudyStoreTests ran with it.
- Release build succeeded (`-derivedDataPath /tmp/llwt-settings-dd-rel`); Debug build succeeded. SettingsTests, CostLedgerTests and StudyStoreTests: 33 passed.
