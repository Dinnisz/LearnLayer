# O que a app Swift tinha e a app Tauri não tem (2026-12-04)

A app Swift deixou de ser mantida. Esta lista é o que fica dela que ainda não está em `app/`, para não se perder.
Feita sem correr a app Swift: comparação dos 333 ficheiros `.swift` do `main` do `Dinnisz/LearnLayer` (`d13a75e`)
com o código da app (nomes portados e `// Port of`), das commits do Swift posteriores à última referência portada
(`5701363`, 2026-11-20), e dos ramos que só existem na cópia local do repositório antigo.

## 1. Funcionalidades que faltam

| O quê | Ficheiro Swift | Estado na app Tauri |
|---|---|---|
| Cache do áudio da voz (o mesmo texto não se sintetiza duas vezes) | `AI/SpeechAudioCache.swift` | Não existe. Cada «Explica-me» repetido volta a pagar a voz premium. |
| Cache partilhada de respostas e áudio entre alunos (perguntas de exame públicas) | `AI/SharedAnswerCache.swift`, `docs/shared-answer-cache.md` | Não existe na app nem no backend (o Swift também só tinha o cliente). |
| Dados impressos uma vez para a folha toda («Considere g = 10 m s⁻²» no cabeçalho) enviados com a pergunta | `Problems/PageGivens.swift` (commit `346977f`) | Não encontrado. A confirmar num exame com dados no cabeçalho. |
| Diagramas temporais: as linhas preenchidas desenhadas a azul por cima do diagrama impresso | `Timing/TimingOverlay.swift` | A lógica está portada (`core/timing/`), o desenho por cima da página não. |
| Memória: pastas por disciplina com miniaturas, cartão do conceito («inspector») e a doca dos quatro ajudantes | `Brain/FolderDetailView`, `PageThumbnail`, `BrainInspectorView`, `BrainCompanions`, `BrainNavigator` | A Memória tem o mapa e a lista (`ui/windows/main/panes/MemoryPane.tsx`); estes ecrãs não. |
| Resolução de uma equação linha a linha, como num caderno | `Explanation/SolvingView.swift`, `Math/SolutionCards.swift` | O explicador de fórmulas tem passos e morph; este ecrã próprio não. A confirmar se ainda era usado. |
| Correção de letras perdidas pelo OCR («ara guardar» → «para guardar») | `Problems/LocalTranscriberSpelling.swift` | Não portado. O Windows usa outro OCR; no Mac a app Tauri usa o Vision e pode precisar. |
| Leitura de glifos de fontes de símbolos e CID diretamente do PDF | `Problems/PDFContentText.swift` e commits locais `ba4aadc`, `c24b129`, `b13fa52` | O pdf.js trata das fontes; não se sabe se os casos-limite batem. |
| Contador de chamadas pagas por pergunta (só em debug) | `AI/APICallLog.swift`, `Voice/VoiceTutorSpend.swift` | Não existe. Só servia para as avaliações. |

## 2. O que não se porta, de propósito

- Modos de avaliação e diagnóstico (`App/*Evaluation.swift`, `HeadlessSolve`, `StageCheck`, `SelfTest`, `MathCheck`,
  `OpenQuestionLaunch`, `TalkKeyProbe`…): a secção 8 do `CLAUDE.md` deixa-os de fora até o Dinis os pedir.
- Pacote `Study/` (revisões, cartões, «Weak spots», «Today»): estava a ser desligado no Mac.
- Atualizações pela Sparkle (`Updates/*`, `Tools/make-appcast.sh`, `Tools/release.sh`): substituídas pelo `updater`
  do Tauri e pelo `.github/workflows/release.yml`.
- Leitor de fórmulas local Pix2Text (`Tools/fetch-mathocr-model.sh`, `Tools/LocalOCR/`).
- Coisas só do macOS/AppKit sem equivalente: `DataMigration` (sandbox), `HomeCommands`, `ReaderCommands`,
  `DocumentAccess`, `MathTypesetCache`, `KeychainStore` (aqui é o Credential Manager / Keychain pelo `keyring`).

## 3. Trabalho do Swift que nunca chegou ao GitHub

Só existe na cópia local `~/Documents/Projetos/LearnLayer`. Se essa pasta for apagada, perde-se.

- **`feat/getlearnlayer-domain` tem uma commit a mais do que o PR #145:** `73c0a8e` «Production database: point
  Hyperdrive at the new Neon project» (`backend/wrangler.toml`, `docs/LANCAMENTO-PRODUCAO.md`).
- **Alterações por guardar** no ramo `fix/transcription-groups-math-rules`: `CLAUDE.md`, o projeto Xcode,
  `OpenRouterClient.swift`, e os limites do Worker de teste em `backend/wrangler.toml` (500 pedidos por dia).
  Ficheiros novos nunca guardados: `AGENTS.md`, `Tools/install-local.sh`, `docs/brand/`, `docs/ideas/`,
  `docs/landing-media/` (2,8 MB), `docs/marketing/` (19 MB), `docs/plano-creditos.md`, `docs/plano-landing-noturno.md`,
  `docs/plano-medias-landing.md`, `marketing-videos/` (6,5 MB).
- **Ramos sem cópia no GitHub** (commits que não estão no `main`): `fix/preread-after-first-click` (19),
  `fix/usage-served-model` (17, mexe também no backend), `feat/3d-figure-proto` (28), `fix/thinking-counts-as-alive` (6),
  `fix/flattened-exact-equation` (5), `chore/headless-fresh-solve` (4), `feat/lesson-3d-only-when-new` (3),
  `fix/optclick-stale-selection` (2), `fix/test-worker-cheap-first` (1, backend), `feat/structured-followups` (1),
  e cópias de segurança (`backup/noturno-prefilter` 86, `backup/test-final-3cd7eb9`, `test/*`).
  Ficam por ver uma a uma: algumas ideias podem já ter sido refeitas na app Tauri.

## 4. Commits do Swift posteriores à referência portada

O porte foi feito a partir de `5701363` com o trabalho local de então juntado (`docs/PROGRESSO.md`, 2026-11-20).
No `main` do Swift há depois disso 23 commits na app. As de 2026-11-10 (texto de apoio, listagens de código com
cores do editor, eixo y em x = 0, respostas com várias soluções, captura de área) parecem ser esse trabalho local
e várias têm teste na app Tauri (por exemplo «checks a list of solutions as a set»). A única claramente nova é
`4a9e1a2` (2026-12-04, teto semanal de créditos), que a app Tauri já tem (`core/account/accountModel.ts`).
Para conferir uma a uma: `git log --no-merges 5701363..d13a75e -- LearnLayer` neste repositório.
