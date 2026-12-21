# Pedido ao Codex: integrar as cenas de analogia que faltam

Trabalhas no repositório LearnLayer (`/Users/dinissantos/Documents/Projetos/learnlayer-windows`), no ramo `feat/metaphor-library-3d`. Lê primeiro o `CLAUDE.md` da raiz: manda sobre tudo o que está aqui. A app está em `app/` (Tauri 2 + React + TypeScript). Respondes e escreves os documentos em português de Portugal; o código, os nomes e as mensagens de commit vão em inglês.

Trabalha sozinho até ao fim. Quando tiveres uma dúvida, escolhe a opção mais razoável e regista-a em `docs/DECISOES.md`. Não paras para perguntar.

## 0. Primeiro passo: só as cenas integradas chegam ao aluno

Antes de integrar qualquer cena, garante que uma cena sem guião nunca é oferecida ao modelo:

- Acrescenta uma marca `integrated` a cada cena do catálogo. Fica `true` só nas 19 que hoje têm uma linha em `score.ts`.
- `MetaphorSelector.candidates` (`app/core/metaphors/selection.ts`) devolve só cenas integradas. Assim, também só essas chegam ao prompt da lição.
- Acrescenta um teste que percorra as 91 cenas e confirme que uma cena não integrada nunca é candidata, para nenhuma pergunta de `coverage.fixtures.ts`.
- Os testes de cobertura que esperam uma cena não integrada passam a esperar nenhuma. Regista cada um destes casos no relatório. Não apagues os testes.
- Daí para a frente, só pões `integrated: true` numa cena quando ela passar em tudo o que se pede nas secções 1 a 4. É o último commit de cada cena.

Faz commit deste passo sozinho, antes do primeiro lote.

## 1. O que existe

Quando a mascote explica um exercício («Explica-me»), pode mostrar uma analogia 3D. Por exemplo, a corrente elétrica como água num cano. O catálogo tem 91 cenas, em `app/core/metaphors/specs/<área>/<id>.ts`.

Dezanove cenas estão **integradas**: a lição conta-as em cinco planos sincronizados com a fala. As outras 72 aparecem, mas só com a ação inteira, sem guião. O objetivo é integrar mais cenas, da mesma forma que as 19.

Para uma cena contar como integrada, precisa de quatro coisas. Usa como modelo `two-pumps-circulation`, `water-circuit` e `zoom-lens-tangent`.

1. **Uma linha de pontuação** em `app/core/metaphors/score.ts` (`scripts`). Formato: `<id do limite> ação/peça/de/até ×5`, pela ordem em que se fala.
   - O primeiro campo é o `id` de um dos `breaks` da cena.
   - Os cinco planos cobrem o enunciado, a peça que representa cada dado, o passo central, o limite da analogia e o fecho. O último plano acaba em `1`.
   - As ações e as peças têm de existir na cena. Os intervalos `de/até` estão em fração da ação (0 a 1) e mostram um momento em que a peça faz realmente aquilo que a frase diz. Confirma-o vendo a cena, não a adivinhar.
   - Se uma variante precisar de outra linha, trata-a em `score()` como já se faz para `bucket-rate` e `water-circuit`.
2. **Uma lição de referência** em `app/core/metaphors/fixtures/scores/<id>.json`, com o mesmo formato das 19 que lá estão.
   - `ctx.questionText` é uma pergunta real de exame português sobre o tema. Usa as perguntas de `app/core/metaphors/coverage.fixtures.ts` ou de `exames/`, quando existirem.
   - Tem cinco `beats` com frases curtas em pt-PT (nunca português do Brasil), com no máximo 8 palavras cada. O quarto beat é `kind: "limit"` e diz onde a analogia deixa de funcionar.
   - Os `score.test.ts` e `scoreRepair.test.ts` leem esta pasta sozinhos: cada ficheiro novo passa logo a ser testado.
3. **O resultado final** em `app/ui/metaphors/LessonBoard.tsx`: um `case "<id>"` que define `result`.
   - É o texto curto que aparece no fim da frase, no último plano: um valor com unidade (`I = 6 A`), uma fórmula (`y = 2x − 1`) ou uma palavra traduzida (`t("metaphor.…")`).
   - Os números saem sempre de `state.readouts`/`state.values` e da fórmula da própria cena (`derive`). Nunca escrevas um número à mão.
   - Usa a vírgula decimal portuguesa (`toLocaleString(state.locale ?? "pt-PT", …)`).
   - Não precisas de `rows` nem de `warning`: o estilo calmo já não os mostra.
4. **Textos novos** nos dois ficheiros, `app/core/i18n/windows/metaphors.en.json` e `metaphors.pt-PT.json`, com as mesmas chaves.

Se uma cena só tiver uma ação e não der para contar cinco momentos com sentido, cria uma **segunda ação** que mostre o passo que falta. Segue o padrão de `app/core/metaphors/secondActions.test.ts` e acrescenta-lhe um teste que leia o valor esperado da fórmula da cena.

## 2. Por que ordem

Faz em lotes de 8 cenas. Cada lote fecha com testes, commit e relatório antes de passares ao seguinte. A prioridade é a das perguntas que mais aparecem nos exames nacionais:

1. **Física e Química:** `rope-wave`, `particle-box-gas`, `coin-flip-decay`, `vending-machine-photoelectric`, `two-balls-drop`, `ball-on-string`, `gears-transformer`, `dodgem-collisions`, `egg-carton-mole`, `sandwich-limiting`, `sponge-buffer`, `mountain-pass-activation`, `hand-off-redox`, `orbital-hotel`, `duck-doppler`, `spinning-skater`, `bus-brake-inertia`, `piston-ac`, `flywheel-inductor`, `dance-floor-heat`, `magnets-bonds`, `full-bus-saturation`.
2. **Matemática e Cálculo:** `doubling-jar`, `galton-board`, `marble-bag`, `function-machine`, `door-walker-limit`, `stairs-slope`, `bread-slices-volume`, `graph-sheet-moves`, `river-boat-vectors`, `paper-fold-mirror`, `dominoes-induction`, `garden-paths-tree`, `sun-shadow-projection`, `bike-wheel-valve`, `hiking-map`, `trail-on-hill`, `cart-in-wind`, `rubber-grid`, `paddle-wheel`, `rain-net`.
3. **Biologia e Geologia:** `lock-key-enzyme`, `zipper-dna`, `card-decks-meiosis`, `sieve-osmosis`, `relay-neuron`, `trophic-relay-energy`, `cell-factory`, `security-immune`, `car-greenhouse`, `newspaper-pile-strata`, `soup-convection-plates`.
4. **O resto:** programação, economia, lógica e texto.

Se uma cena não tiver uma analogia honesta em cinco planos, não a forces. Regista em `docs/METAFORAS-3D-PROGRESSO.md` porquê e passa à seguinte.

## 3. Regras que não se podem partir

- **Estilo calmo** (`app/ui/metaphors/quiet.ts`). No ecrã fica só a figura, uma peça a azul e a frase dita. Não voltes a pôr etiquetas, linhas, painel lateral, números a flutuar nem a pose anterior esbatida. `quiet.test.ts` tem de continuar a passar nas 91 cenas. Nada de exceções por cena: se precisares de mudar o estilo, muda-o na configuração comum e explica porquê.
- **As poses que já existem não mudam.** `app/core/metaphors/fixtures/endpoints.json` guarda o hash de cada pose final: só acrescentas entradas no fim e nunca reordenas. Se uma cena precisar mesmo de outra pose, explica-o em `docs/DECISOES.md`.
- **As poses são funções puras de `u`.** Cada nova cena ou ação respeita os limites: 120 kB gzip no total, 80 000 triângulos, 60 chamadas de desenho e 400 instâncias (`sceneObjects.test.ts`).
- **Matemática certa.** Cada número que aparece sai da fórmula da cena e é verificado num teste. Uma figura que falha a verificação não aparece.
- **Um só azul**, reduzir movimento e alto contraste continuam a funcionar.
- **Só a mascote mexe nas figuras.** O aluno pode apenas rodar as figuras 3D.
- **Nunca chamas a API paga**, nem nos testes nem para «experimentar». Trabalhas só com as lições de referência.
- Não mexes em `backend/` nem em `landing/`. Não fazes push, não fazes merge e não crias PRs.
- Não alteres `app/core/problems/zzprobe.test.ts`, que não é teu. Nos testes, corre o vitest com `--exclude core/problems/zzprobe.test.ts`.
- Não faças commit de ficheiros `docs/PROMPT-*.md`.
- Commits pequenos, um por cena ou por par de cenas, em inglês, a terminar com a linha de coautoria que o repositório usa.
- Sempre que mexeres em explicações ou figuras, atualiza no mesmo commit `docs/EXPLICACOES.md` e `docs/METAFORAS-3D-PROGRESSO.md`: o que passou a existir, o que mudou e o que ainda falta.

## 4. Como verificas cada lote

1. Em `app/`, corre `npm run typecheck`, `npx vitest run --exclude core/problems/zzprobe.test.ts`, `npm run lint` e `npm run build`. Em `app/src-tauri`, corre `cargo fmt --check` e `cargo clippy --all-targets -- -D warnings`. Tudo tem de passar.
2. Vê cada cena nova a tocar a lição de referência. Arranca o Vite em `app/` (`npx vite --port 1420`) e abre `http://localhost:1420/overlay.html?demo=metaphors&score=<id>`; `&beat=0.6` acelera.
   - Grava um vídeo curto de cada cena (o Playwright e o Chromium já estão instalados) para `docs/analogias/lotes/<lote>/<id>.mp4`.
   - Vê o vídeo e pergunta: um aluno percebe a ideia em três segundos, sem texto? Se não, simplifica a cena com menos peças e o azul só no que importa, ou retira-a do lote.
3. Confirma que a peça azul em cada plano é a que a frase nomeia e que o resultado no fim da frase usa a vírgula decimal certa.

## 5. Quando acabares cada lote

Acrescenta a `docs/analogias/README.md` uma secção para o lote, com:
- as cenas integradas e as que deixaste de fora, e porquê;
- os testes que correste e o resultado;
- o peso do pacote gzip antes e depois;
- os vídeos.

Termina com `docs/RELATORIO-CODEX-ANALOGIAS-CENAS.md`: o que ficou feito, o que falta e o que precisa do Dinis, por exemplo um teste ao vivo que gasta dinheiro.
