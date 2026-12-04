# Cérebro do LearnLayer: como funciona hoje, o que falta, como deveria funcionar e prompt para o Fable

*Preparado a 12 nov 2026 (hora de Lisboa). Análise só de leitura do repositório em `~/Documents/Projetos/LearnLayer`. A cópia local está no ramo `fix/thinking-counts-as-alive`, mas as pastas `Memory/`, `Brain/`, `Notch/` e `Home/` são iguais às do `main`. A estrutura de `~/Library/Application Support/LearnLayer/memory.json` foi vista só em contagens, sem abrir o conteúdo.*

---

## 1. Como funciona hoje

### Resumo
Neste momento há dois "cérebros" que não comunicam:

1. Existe um **motor real** e bem pensado em `LearnLayer/Memory/` (grafo, crença por conceito, preferências observadas e um planeador de explicações). Está **quase desligado**: grava pouco, não aprende nada e só influencia uma parte pequena das explicações.
2. O **ecrã Memória** que aparece no screenshot desenha **dados inventados** (`BrainSampleData`). Os «492 questions asked» são falsos: é a soma dos `questionCount` dos 40 conceitos de exemplo (198 + 113 + 83 + 59 + 39 = 492).

### 1.1 Modelo de dados (motor real)
| Peça | Ficheiro | O que guarda |
|---|---|---|
| Grafo | `LearnLayer/Memory/MemoryStore.swift` | `MemoryNode` (`kind`: question, concept, document, explanation; `data` em JSON; datas; *tombstone* `deletedAt`) e `MemoryEdge` (`src`, `dst`, `type`, `weight`, `source`). Os tipos de aresta usados são `from` (pergunta→documento), `asked_about` (pergunta→conceito), `answered_by` (pergunta→explicação) e `uses` (explicação→conceito). `prereq_of` existe em `linkPrereq()`, mas nada o chama. |
| Crença por conceito | `LearnLayer/Memory/ConceptBelief.swift` | Beta(α, β) de "consegue fazer sem ajuda", com esquecimento (meia-vida de 45 dias que cresce com cada sucesso confirmado). Estados `new`, `learning`, `fluent` e `rusty`. Os eventos (`similarCorrect`, `similarWrong`, `guidedCorrect`, `reask`, `replay`, `explainBetter`, `harderQuiet`, `fastSteps`) têm pesos escalados pela dificuldade (1–5). Um sucesso propaga 30 % para os pré-requisitos. |
| Preferências observadas | `LearnLayer/Memory/ObservedPreferences.swift` | Cinco dimensões (`analogy`, `visual`, `algebra`, `voice`, `help`) com sinais (`mascot(ask)`, `explainBetter`, `hint`, `replay`, `expand`, `neverExpand`, `interruptVoice`, `dragGraph`, `showSolution`), por contexto `área|estado|tipo`, com decaimento e "congelamento" quando não melhoram os resultados. |
| Planeador | `LearnLayer/Memory/ExplanationPlanner.swift` | É determinístico. Produz o `ExplanationPlan` (`mode`, `depth`, `maxSteps`, `collapseRoutineSteps`, `hintFirst`, `revealFinalResult`, `checkQuestion`, `channel` voz/texto, `voiceBudgetChars`, `anchors`, `standing`, `emphasis*`, `pointer`, `voiceStyle`) e um `promptBlock` JSON de ~120–250 tokens. Inclui *fading* por número de encontros, "véspera de exame" e deteção de uso abusivo (*gaming*). |
| Piso pedagógico | `LearnLayer/Memory/PedagogicalFloor.swift` | Um exercício abre com uma dica. Só «mostra tudo» ou «mostra a resolução» desbloqueia logo tudo. |
| Persistência | `~/Library/Application Support/LearnLayer/memory.json` | É um único ficheiro JSON (`Snapshot`) e a sincronização é opcional. `BrainSync.swift` e `BrainSyncCrypto.swift` dividem-no em 16 *shards* cifrados no cliente, e `MemorySync.swift` trata do envio. Ambos estão desligados por consentimento (`memorySync: false`). |
| Desenho original | `docs/research/cerebro-explicacao-adaptativa.md` (27 out, ~100 KB) | É o documento de investigação que deu origem a este motor. Define as regras «sem anéis de domínio, sem contadores, sem "Rever agora"» e o mapa «mostra o que aconteceu, não como estás». |

### 1.2 Como os conceitos são extraídos (o maior problema)
`ConceptSlug.make(text)` (`MemoryStore.swift:679`) devolve **as primeiras 4 palavras da pergunta**, por exemplo `local/calcule-o-volume-do`. Por isso:
- cada pergunta gera o seu próprio "conceito" e duas perguntas sobre integrais nunca se ligam;
- não há ligações conceito↔conceito nem pré-requisitos;
- a "área" da pergunta vem de `StudyStore.currentSubject` (código legado) e, quando não há disciplina, cai em "math".

O modelo de resolução **já devolve** `"topic"` com 2–4 palavras (`AI/ExplanationPrompt.swift:46`, usado em `ReaderModel.swift:202`), mas isso só vai para o `StudyStore` legado e não para a memória.

Contagens reais em `memory.json`:

| | Quantidade |
|---|---|
| Perguntas | 162 |
| "Conceitos" (≈1 por pergunta) | 141 |
| Documentos | 44 |
| Explicações | 13 |
| Arestas `asked_about` / `from` / `answered_by` / `uses` | 165 / 162 / 13 / 13 |
| Sinais / resultados / *skills* | 0 / 0 / 0 |
| Crenças com evidência | 0 de 138 |
| Instruções permanentes | 0 |

O ficheiro **não muda desde 4 nov, 21:08**.

### 1.3 Onde se grava e onde não
- **Grava a pergunta** (sem a explicação) em `Reader/ReaderModel.swift:96`, quando se faz ⌥-clique dentro do leitor de PDF da app.
- **Grava a pergunta e a explicação** em `AI/ExplanationProvider.swift:68`, apenas no caminho das *fórmulas* (equação isolada).
- **Não grava nada** no ⌥-clique noutras apps (`Anywhere/AnywhereController.swift:375` e `:473`, `Anywhere/DocumentPreread.swift:215`), que é o caminho principal do produto. É provavelmente por isso que o ficheiro parou a 4 nov.
- **Sinais de comportamento:** só `Explanation/ExplanationSession.swift` (o explicador de fórmulas) chama `observe(...)`, com `explainBetter`, `hint`, `showSolution`, `similarCorrect` e `guidedCorrect`. O `QuestionSession` (exercícios por ⌥-clique) **não emite nenhum sinal**: passos abertos, repetições da voz, «porquê?» e follow-ups não são registados.

### 1.4 A memória influencia a explicação?
- **Fórmulas:** sim, em parte. O `plan.promptBlock` vai para o prompt (`ExplanationProvider.swift:59–64`) e o `cacheToken` do plano entra na chave da cache.
- **Exercícios (⌥-clique), o caso principal:** praticamente não. `QuestionSession.plan` (`Problems/QuestionSession.swift:1345`) só é usado para a direção de voz `VoiceTutorDirective.pointing(plan, …)` (`:1388`), ou seja, para decidir se a mascote aponta primeiro para a figura. O pedido de resolução (`Problems/ProblemPrompt.swift`, `AI/ExplanationPrompt.swift` v14) **não recebe o plano** nem nada da memória.
- Como todas as crenças estão sem evidência (estado `new`), o plano sai **sempre igual**. Na prática, o cérebro não adapta nada.

### 1.5 O ecrã Memória (o do screenshot)
- **Janela:** `Home/HomeWindowView.swift`, com a barra lateral Study (Memory, Documents), Account e Settings. O `HomeRoute.memory` mostra `BrainScreen(nav:)`.
- **Mapa:** `Brain/BrainGraphView.swift` (`BrainScreen`, 672 linhas) é um SwiftUI `Canvas` dentro de `TimelineView(.animation(minimumInterval: 1/30))`, desenhado sobre um `NSVisualEffectView` (o fundo desfocado). O layout vem de `Brain/BrainGraphModel.swift`: forças com semente fixa (`SeededGenerator(seed: 2026)`, calculado uma vez), afastamento por rótulo, atração ao centro de cada disciplina, deriva lenta, *pan* e *zoom*.
- **Codificação visual:** o tamanho é o nº de perguntas, o brilho azul marca a "última sessão" e o anel tracejado marca "não começado". O título usa `questionTotal` de `BrainSampleData` (`BrainGraphView.swift:39` e `:346`).
- **Inspetor:** `Brain/BrainInspectorView.swift`, com a lista de perguntas de exemplo e o botão «Explain another way», que grava uma instrução permanente real (`MemoryStore.shared.addStanding`). É a única ligação entre o ecrã e o motor real.
- **Documentos:** `Brain/FoldersScreen.swift` e `FolderDetailView.swift`, também com dados de exemplo (exames nacionais inventados, "Professora Ana Sousa", miniaturas desenhadas).
- `Brain/BrainKit.swift:45` tem o selo «A prototype with sample data. Nothing here is saved yet.»
- Os testes atuais são `LearnLayerTests/BrainTests.swift` (dados de amostra e layout) e `MemoryBrainTests.swift` (motor).

### 1.6 Menu do ⌥-clique
- O menu está em `Problems/QuestionOverlay.swift:656` e usa `Explanation/ChoiceList.swift`.
- **Cabeçalho:** «O que queres fazer?» (`What do you want to do?`).
- **Opções:** `1` Dá-me uma dica, `2` Deixa-me tentar, `3` Mostra a resolução / Mostra a explicação, `4` Perguntar sobre este exercício. As teclas 1–4 escolhem uma opção e o Enter escolhe **a primeira (a dica)**.
- **Estilo:** texto branco de 18 pt sem caixa, número a 45 % de opacidade, azul ao passar o rato e uma sombra.
- A ação está em `QuestionSession.choose(_:)` (`Problems/QuestionSession.swift:952`), com os modos `hint`, `tryIt`, `solution`, `followUp` e `variant`.
- **Inconsistência:** as equações isoladas usam `ChoiceList.forStandaloneEquation` com o cabeçalho «O que pretende fazer?» (trata por *você*), enquanto o resto da app trata por *tu*.
- **Choque com a visão:** o produto é «⌥-clique e resolve», mas o Enter abre a dica e o `PedagogicalFloor` força `hintFirst` nos exercícios.

### 1.7 Notch
- **Controlador:** `Notch/NotchPillController.swift` (um `NSPanel` ao nível `.statusBar`).
- **Vista:** `Notch/NotchPillView.swift`. Cada botão (`NotchGlyphButton`) é um SF Symbol de 16 pt, **todo em azul**, num botão de 34×32 sem rótulo visível; o nome só aparece no *tooltip* (`.help`).
- **Lista de ações:** `Notch/NotchAction.swift`, pela ordem do screenshot:
  - `captureScreen` (`camera.viewfinder`, «Turn on ⌥-click in any app» ou «Capture the screen»);
  - `openWindow` (`macwindow`);
  - `captureArea` (`viewfinder`);
  - `explainSelection` (`text.cursor`);
  - um divisor;
  - `documents` (`folder`);
  - `memory` (`point.3.connected.trianglepath.dotted`).
  
  Com um exercício aberto, a lista passa a uma só linha: «Ask about this exercise».
- **Estados:** `Notch/NotchMode.swift` tem `idle`, `hover`, `exercise`, `toast`, `speaking`, `listening` e `prompt` (prioridade decidida em `resolve`). A altura vem de `IslandState.expandedDepth`.
- **Problemas visuais:**
  - não há hierarquia (tudo azul, nenhum ícone primário);
  - ícones sem rótulo, e três deles quase iguais (ecrã, janela, área);
  - o "cérebro" é um ícone genérico de grafo;
  - não há estado "a resolver" nem "passo n/N" no notch.

### 1.8 Código legado que contradiz a visão
`Study/` (`ReviewCard`, `ReviewPanelController`, `ReviewView`, `WeakSpotsView`, `TodayOverviewView`) ainda é revisão espaçada e "pontos fracos". `NotchPillController.swift:15` continua a instanciar `ReviewPanelController()` e o `App/SelfTest.swift:173` mostra-o.

---

## 2. O que falta (lacunas face à visão)

1. **Conceitos verdadeiros.** Falta uma taxonomia curricular estável (Matemática A, FQ A, Bio-Geo, Português, Filosofia e Cálculo do superior), em que cada pergunta liga a 1–4 conceitos canónicos e os conceitos ligam entre si (pré-requisito, relacionado).
2. **Gravar em todos os caminhos.** O ⌥-clique noutras apps tem de gravar a pergunta, a explicação, o documento e a página (com a miniatura do recorte).
3. **Sinais silenciosos no `QuestionSession`.** Hoje o caminho principal não regista nada.
4. **Memória no pedido de resolução.** O plano tem de chegar ao `ProblemPrompt` e ao `MascotLessonPrompt`, e tem de mudar a profundidade, o número de passos, a voz e os exemplos-âncora.
5. **Erros típicos (*misconceptions*).** Não são modelados: falta um nó "erro típico" por conceito e feedback dirigido.
6. **Exemplos-âncora.** Falta usar «já viste isto em…» com perguntas reais anteriores.
7. **Ligar o ecrã Memória aos dados reais.** Remover `BrainSampleData` da UI e acabar com o «492» falso.
8. **Integração no painel da resolução.** Falta mostrar «Já viste isto em…», *chips* de conceitos que abrem o mapa e uma linha que explica a adaptação, com opção de a anular.
9. **Menu do ⌥-clique alinhado com o produto.** A resolução deve ser a ação principal (Enter), com um desenho mais claro e tratamento por *tu* em todo o lado.
10. **Notch.** Precisa de hierarquia, rótulos, estados ("a ler", "a resolver", "passo 2/5", voz) e um desenho nativo.
11. **Retirar a revisão espaçada do caminho visível** (`Study/`, `ReviewPanelController`).
12. **Validação.** Faltam métricas e um registo (local) que mostrem se a adaptação ajuda, com o custo por explicação.

---

## 3. Como deveria funcionar

### 3.1 Princípios (com base na ciência da aprendizagem)
| Princípio | Evidência | O que significa no LearnLayer |
|---|---|---|
| Ajustar a quantidade de ajuda ao que a pessoa já sabe | *Expertise reversal effect* (Kalyuga et al., 2003; Kalyuga, 2007) e teoria da carga cognitiva (Sweller) | Um principiante recebe passos completos, figura e voz. Quem já domina recebe a solução curta e o passo-chave. Explicar demais a quem sabe **prejudica**. |
| Exemplos resolvidos e *fading* | *Worked-example effect* (Sweller & Cooper, 1985; Renkl & Atkinson, 2003; meta-análise de Barbieri et al., 2023, g≈0,48 em matemática) | Na primeira vez, um exemplo resolvido completo. Nos encontros seguintes com o mesmo conceito, os passos rotineiros colapsam. O *fading* acontece **entre encontros**, não dentro de uma sessão. |
| Autoexplicação | Chi et al. (1989, 1994); Renkl | Em cada passo, o *porquê* aparece primeiro e o cálculo depois. Há um «porquê?» opcional por passo, sem perguntas obrigatórias. |
| Feedback dirigido ao erro típico | Investigação sobre *misconceptions* e *refutation texts* (Tippett, 2010) e feedback elaborado (Shute, 2008) | Quando o conceito tem um erro típico conhecido, ou a pessoa já o cometeu, a explicação desmonta-o de forma explícita: «É comum pensar X; aqui não, porque…». |
| Grafo de pré-requisitos e *knowledge tracing* | BKT (Corbett & Anderson, 1995); com poucos dados, modelos bayesianos simples igualam o DKT (Wilson et al., 2016; Gervet et al., 2020); *knowledge spaces* (Doignon & Falmagne) | É a crença Beta por conceito que já existe, com propagação pelos pré-requisitos. Se um pré-requisito é fraco, a explicação começa com uma ponte de um passo. |
| Codificação dupla e contiguidade espacial e temporal | Paivio; Mayer (*multimedia learning*: sinalização, contiguidade, redundância) | Figura e passo aparecem lado a lado. A voz **aponta** para a figura em vez de ler o texto que já está no ecrã (princípio da redundância). O passo e a zona da figura acendem ao mesmo tempo. |
| *Concreteness fading* | Fyfe, McNeil, Son & Goldstone (2014) | Para conceitos novos, vai do concreto (a figura 3D do sólido, valores numéricos) ao abstrato (o integral geral). Para quem já domina, salta direto ao abstrato. |
| ZPD e *scaffolding* com retirada | Vygotsky; Wood, Bruner & Ross (1976) | Dá a ajuda mínima que desbloqueia: uma ponte, um passo-chave ou a solução completa, conforme o estado. A ajuda retira-se à medida que a crença sobe. |
| Prática de recuperação **pedida pela pessoa** | Roediger & Karpicke (2006). Os riscos de dependência estão em Bastani et al. (PNAS 2025) | **Sem flashcards nem revisões agendadas.** Depois da resolução fica disponível um único botão opcional, «Tenta uma parecida». É o melhor sinal de verdade sobre o que a pessoa sabe, mas nunca é imposto. |
| Não usar "estilos de aprendizagem" | Pashler et al. (2008) | Nada de rótulos como "aluno visual". Usam-se preferências **observadas**, contextuais e reversíveis (as 5 dimensões que já existem). |
| A fluidez engana | Deslauriers et al. (PNAS 2019) | "Gostei" nunca serve como recompensa. Os sinais válidos são «parecida certa», «não voltou a perguntar» e «não pediu "explica melhor"». |

### 3.2 O grafo (o que guardar)
**Nós:**
- **Pergunta:** texto, documento, página, retângulo do recorte (para a miniatura), língua, dificuldade 1–5 (do modelo), resultado final e *hash*.
- **Explicação:** o JSON da resolução, o plano usado e os passos, cada um com o seu conceito.
- **Conceito:** um `id` canónico, como `mat.calculo.integral.volume-revolucao-anilhas`, com o nome em pt-PT e EN e a disciplina.
- **Erro típico:** por exemplo «π(R−r)² em vez de π(R²−r²)», ligado a um conceito.
- **Documento:** com as suas páginas.

**Arestas:**
- `pergunta —usa→ conceito`, com papel `principal` ou `apoio`;
- `passo —usa→ conceito`;
- `conceito —pré-requisito→ conceito`;
- `conceito —relacionado→ conceito`;
- `pergunta —parecida→ pergunta`;
- `passo —erro_típico→ erro`;
- `pergunta —de→ documento/página`.

**Extração de conceitos (no mesmo pedido, sem custo extra relevante, cerca de 60–100 tokens de saída):**
1. O prompt de resolução recebe a **lista fechada** de conceitos da disciplina (só os `id` curtos, ou um subconjunto pré-filtrado por palavras-chave locais).
2. O modelo devolve `concepts: [{id, role}]`, um `concept` por passo, `misconceptions: [id|novo]` e `difficulty`.
3. Um conceito novo proposto pelo modelo fica "pendente" até aparecer duas vezes. Só então entra na taxonomia local. Os duplicados juntam-se por semelhança de nome.
4. Os pré-requisitos vêm de uma **taxonomia curada** (JSON no *bundle*, versionada), não do modelo. É assim que se garante a regra de nunca mostrar matemática errada.

### 3.3 Sinais a captar em silêncio (todos locais)
| Sinal | Onde se mede | Leitura (fraca, média ou forte) |
|---|---|---|
| Escolha no menu (dica, tentar, resolução, perguntar) | `QuestionSession.choose` | Média: pedir a dica num conceito "fluente" baixa a crença. |
| Passo aberto, expandido ou repetido; tempo em cada passo | Vista de passos e `focusStepForVoice` | Fraca a média: replay ≥2 conta como `replay` e mais de 3× a mediana pessoal sugere dificuldade nesse passo. |
| «Porquê?» / «explica melhor» num passo | Botão do passo, voz | Média: `explainBetter` e a dimensão `help`. |
| Voz ligada ou desligada, voz interrompida, velocidade | `SpeechActivity`, `VoiceTutor` | Preferência `voice` e orçamento de caracteres. |
| Arrastar o gráfico, rodar o 3D, tocar na figura | Vistas de figura | Preferência `visual` (figura primeiro). |
| Follow-up feito (texto) | `followUp` | Média: indica o passo em que ficou a dúvida, ligado ao conceito desse passo. |
| A mesma pergunta ou o mesmo conceito outra vez em ≤10 min | Grafo | `reask`, média. |
| «Tenta uma parecida»: certa sem dica / com dica / errada | Modo `variant` | **Forte:** `similarCorrect`, `guidedCorrect` ou `similarWrong`, e o erro típico observado. |
| «Deixa-me tentar» com resposta verificada | `tryIt` e `recheckAttempt` | **Forte**, como acima. |
| Conceito mais difícil sem voltar a perguntar durante 7 dias | Grafo | Fraca: `harderQuiet`. |
| Passos vistos depressa, sem repetições | Vista de passos | Muito fraca: `fastSteps`. |

**Anti-ruído:**
- os pesos são escalados pela dificuldade;
- nada é atribuído a um conceito "de apoio" com o mesmo peso do principal;
- as preferências ficam limitadas a ±1 nível e são "congeladas" se não melhorarem os resultados (já existe);
- nunca se inferem emoções (proibido pelo AI Act, art. 5.º, n.º 1, al. f).

### 3.4 Estado por conceito
`ConceptState = { p (Beta α/β), incerteza, encontros, último encontro, estado: novo|a aprender|fluente|enferrujado, erros típicos vistos [id: n], pré-requisitos fracos [ids], âncoras: [ids de perguntas resolvidas, as mais recentes e parecidas], preferências contextuais (analogy, visual, algebra, voice, help) }`

O ponto de partida é o motor atual (`ConceptBelief` e `ObservedPreferences`), que já está bem desenhado. O que falta é alimentá-lo com conceitos verdadeiros e sinais verdadeiros.

### 3.5 Como cada explicação se adapta (regras de decisão)
O cérebro escolhe o **conteúdo**, nunca bloqueia a escolha da pessoa. Se ela pede «Mostra a resolução», recebe a resolução. O menu tem sempre as mesmas opções no mesmo lugar.

| Situação | Plano |
|---|---|
| Conceito **novo** | Exemplo resolvido completo: 5–6 passos finos, o porquê antes do cálculo, a figura primeiro (*concreteness fading*: valores e figura antes da fórmula geral), voz ligada (se a pessoa usa voz) a apontar para a figura, vocabulário simples. |
| Pré-requisito com p < 0,4 | Ponte de um passo no início: «Antes: o volume de um disco é πr²·h; aqui cada fatia é um disco com um buraco.» Um *chip* liga ao conceito em falta no mapa. |
| A **aprender** (2.º e 3.º encontros) | *Fading*: os passos rotineiros colapsam (abrem com um toque), o passo-chave fica em destaque e há um «porquê?» opcional nesse passo. Inclui uma âncora: «Como na 3b) da Ficha 2, há 2 dias.» Voz mais curta (≈550 caracteres). |
| **Fluente** | Direto: resultado, passo-chave e verificação rápida. Sem voz por omissão e com os passos colapsados (*expertise reversal*). Uma linha discreta diz «Versão curta, porque já resolveste 3 parecidas» e oferece «Explica tudo». |
| **Enferrujado** (era fluente, decaiu) | Lembrete de 1–2 linhas sobre a ideia central, o exemplo-âncora que a pessoa já viu e depois a resolução normal. |
| Erro típico conhecido para o conceito ou já cometido | Um passo de refutação curto e explícito: «Cuidado: não é π(R−r)², é π(R²−r²), porque…». A figura marca o raio exterior e o interior. |
| Pediu «explica melhor» no mesmo passo | Muda de representação (figura, analogia ou mais álgebra, segundo a dimensão observada), sem repetir o mesmo texto mais devagar. |
| Véspera de exame (muitas perguntas em 40 min) | Explicações mais curtas e sem pergunta de verificação (já existe). |
| Muitas resoluções seguidas só a ver o resultado (*gaming*) | Passa a mostrar mais estrutura (passo-chave primeiro), **sem mensagens moralistas** (já existe). |

**Mascote e voz** (tanto em pt-PT, sempre com sotaque de Portugal, como em EN):
- começa **depois** de a resolução aparecer;
- explica passo a passo, e o passo atual fica marcado na lista e na zona correspondente da figura ao mesmo tempo (contiguidade temporal e sinalização);
- não lê o que está escrito: aponta e acrescenta o porquê;
- o orçamento de voz vem do plano.

### 3.6 Como o mapa deve visualizar isto
**O que mostra:** o que aconteceu (perguntas, ligações, de onde vieram) e uma **familiaridade discreta**, não uma nota.

> **Decisão do Dinis (12 nov):** por agora o mapa **não** mostra familiaridade nem domínio; ignora as linhas sobre preenchimento por familiaridade abaixo.

**Ponto a decidir:** o documento de investigação de 27 out proibia indicadores de domínio. Proposta de compromisso, que o Dinis tem de aprovar:
- o preenchimento do nó é monocromático azul, com a saturação a crescer com a familiaridade;
- não há vermelho nem verde, nem percentagens, nem contadores de "a rever".

**Layout e zoom:**
- **Zoom semântico.** O nível L0 mostra constelações por disciplina, o L1 os conceitos (o enquadramento inicial), o L2 as perguntas como satélites com a miniatura do recorte do PDF, e o L3 reabre a explicação guardada.
- **Posição estável:** forças com semente fixa e posições guardadas, para que o mapa não mude de sítio entre aberturas. Os pré-requisitos ficam "por baixo" dos conceitos que dependem deles (gravidade vertical ligeira).

**Codificação visual:**
- **Tamanho:** log(nº de perguntas).
- **Preenchimento:** a familiaridade.
- **Contorno tracejado:** visto uma só vez.
- **Arestas:** pré-requisito como linha fina com direção, relacionado como pontilhado.
- **Halo suave:** o que foi tocado na última sessão, que se desvanece em 7 dias.

**Ao clicar num conceito**, abre um painel com:
- as perguntas (miniatura, documento, página e data), cada uma com «Abrir explicação» e «Abrir no PDF»;
- os erros típicos já vistos («caíste aqui 1×»), em tom neutro;
- os conceitos ligados, em *chips*.

**Lista e pesquisa:**
- a alternativa **Lista** é cronológica e funciona com VoiceOver;
- a pesquisa cobre o texto das perguntas e os conceitos.

**Dados e estados:**
- **só dados reais;** o estado vazio diz «A tua memória começa na primeira pergunta.»;
- a pessoa pode renomear ou juntar conceitos e apagar qualquer nó (RGPD).

**Fundo:** opaco, escuro neutro, em vez do desfoque do ambiente de trabalho. É mais legível e mais "premium".

### 3.7 Integração no painel da resolução
- **Linha «Já viste isto em…»:** a pergunta anterior mais parecida («Ficha Cálculo 2 · 3b) · há 2 dias»), que reabre essa pergunta.
- **Chips de conceito** no topo («Volume de revolução», «Integral definido»): ao passar o rato, mostram a ligação; ao clicar, abrem a Memória focada nesse conceito.
- **Linha de adaptação** (transparência e controlo): «Versão curta, já dominas isto · Explica tudo», ou «Comecei pelo disco porque é a base disto · Saltar».
- **Rodapé discreto:** «Tenta uma parecida» (opcional).

### 3.8 Menu do ⌥-clique (UX)
**Cartão:**
- cartão compacto escuro e nativo junto à pergunta, com material e raio de 12 pt;
- no topo, uma pré-visualização da pergunta reconhecida («3 c) Calcula o volume…»), que confirma o que foi lido.

**Opções:**
- **↩ Mostra a resolução** é a principal (é o produto);
- `1` Dá-me uma dica · `2` Deixa-me tentar · `3` Pergunta sobre isto;
- cada opção tem ícone e *keycap*, e o Esc fecha;
- trata sempre por **tu**, incluindo nas equações isoladas.

**Cérebro no menu:** uma linha opcional do cérebro, «Parecida com a 3b) que resolveste», que nunca muda a ordem das opções.

**Transição:** o cartão transforma-se no painel da resolução (*matched geometry*) e o *skeleton* dos passos aparece enquanto resolve.

**Decidido pelo Dinis:** o Enter abre a resolução; o `PedagogicalFloor` (dica primeiro) deixa de ser forçado no Enter. Continua a existir como opção e como plano para quem faz *gaming*.

### 3.9 Notch (visual)
**Forma e comportamento:**
- **Forma:** preto puro colado ao notch físico, com curvatura contínua, a expandir com uma mola suave e respeitando Reduzir movimento.
- **Em repouso:** invisível, só o notch.
- **Ao passar o rato:** expande e mostra **ícone e rótulo curto**.

**Grupos e rótulos:**
- **Perguntar:** «Ecrã», «Área», «Janela», «Texto».
- **Abrir:** «Documentos», «Memória».

**Hierarquia e ícones:**
- os ícones são brancos e o azul fica só para a ação principal e os estados ativos;
- o ícone da Memória deve ser próprio (um nó com ligações ou um cérebro de linha fina), não o grafo genérico.

**Estados:**
| Estado | O que mostra |
|---|---|
| A ler | Um ponto que pulsa |
| A resolver | Uma linha de progresso fina azul (sem brilhos) |
| A explicar | «Passo 2/5» e uma forma de onda da voz |
| A ouvir | Um microfone |
| Aviso (*toast*) | Uma linha |
| Exercício aberto | «Perguntar sobre isto» e os follow-ups |

**Acessibilidade e consistência:**
- tooltips com o atalho;
- VoiceOver com as mesmas palavras;
- nunca números nem selos (CLAUDE.md).

### 3.10 Como saber se está a resultar
Tudo é medido localmente e só sai com consentimento:
- taxa de «explica melhor»;
- novas perguntas sobre o mesmo conceito em ≤10 min;
- «parecida certa sem dica»;
- tempo até fechar;
- custo por explicação (tokens e voz).

Antes de ligar a adaptação para toda a gente, faz-se uma comparação A/B local (plano adaptativo contra plano fixo) com as perguntas reais do Dinis.

---

## 4. Prompt para o Fable

> Copia tudo o que está entre as linhas para o Claude (Fable), aberto no repositório `~/Documents/Projetos/LearnLayer`.

---

És o engenheiro e designer principal do LearnLayer (app macOS em SwiftUI/AppKit). Escreve sempre em português de Portugal. Lê primeiro `CLAUDE.md`, `AGENTS.md`, `docs/research/cerebro-explicacao-adaptativa.md` e `BRAIN_REPORT.md`.

### Objetivo
Transformar o "cérebro" do LearnLayer no melhor método de explicação possível, baseado em ciência da aprendizagem. Isto inclui redesenhar o menu do ⌥-clique, o notch e o ecrã Memória.

O núcleo do produto não muda. A pessoa faz ⌥-clique numa pergunta e recebe a resolução. Depois, a mascote explica passo a passo e marca o passo e o sítio correspondente na figura.

O cérebro trabalha em silêncio. Lembra-se do que a pessoa já sabe, do que errou e de como percebe melhor, e usa isso para decidir **como** explicar: mais curto ou mais detalhado, mais ou menos voz e passos, uma ponte para o pré-requisito, exemplos parecidos com os que já viu, e o erro típico a desmontar.

**Proibido:** flashcards, revisões agendadas, sequências (*streaks*), notas, contadores, selos e mensagens moralistas.

### O que existe (verifica tu mesmo)
- **O motor real está em `LearnLayer/Memory/`:**
  - `MemoryStore` guarda o grafo em `memory.json`;
  - `ConceptBelief` é a crença Beta com esquecimento;
  - `ObservedPreferences` tem as 5 dimensões;
  - `ExplanationPlanner` produz o plano e o `promptBlock`;
  - `PedagogicalFloor`;
  - `BrainSync` e `BrainSyncCrypto`.
  
  O motor está bem desenhado, mas está quase desligado.
- **Problemas que encontrei:**
  - `ConceptSlug.make` usa as primeiras 4 palavras da pergunta como "conceito", por isso não há conceitos verdadeiros nem ligações entre eles;
  - o ⌥-clique noutras apps (`Anywhere/AnywhereController.swift`, `Anywhere/DocumentPreread.swift`) não grava nada na memória;
  - o `QuestionSession` não emite sinais;
  - o plano não entra no `ProblemPrompt` (só serve para a voz apontar, em `QuestionSession.swift` ~1345/1388);
  - o `memory.json` real tem 162 perguntas, 0 sinais e 0 crenças com evidência.
- **O ecrã Memória** (`Brain/BrainGraphView.swift`, `BrainGraphModel.swift`, `BrainInspectorView.swift`) e os Documentos (`FoldersScreen.swift`, `FolderDetailView.swift`) desenham `BrainSampleData`, que é inventado. O «492 questions asked» é falso.
- **Menu do ⌥-clique:** `Problems/QuestionOverlay.swift` (~656) e `Explanation/ChoiceList.swift`. O Enter escolhe a dica e as equações isoladas usam «O que pretende fazer?» (trata por *você*).
- **Notch:** `Notch/NotchPillView.swift`, `NotchAction.swift`, `NotchMode.swift`, `IslandState.swift` e `NotchPillController.swift`. Tem ícones todos em azul sem rótulos e não mostra estados de resolução nem de passo.
- **Legado de revisões:** `Study/` (`ReviewPanelController` ainda é instanciado no `NotchPillController`).

### Método de explicação (implementar)
Baseia cada regra nestes resultados de investigação, e cita-os nos comentários e no plano:
- *expertise reversal* e carga cognitiva (Kalyuga; Sweller);
- exemplos resolvidos com *fading* entre encontros (Renkl & Atkinson);
- autoexplicação (Chi): o porquê antes do cálculo;
- feedback dirigido ao erro típico (*refutation*);
- grafo de pré-requisitos e *knowledge tracing* do tipo BKT/Beta (é o que já existe);
- codificação dupla e os princípios de Mayer (sinalização, contiguidade, redundância: a voz aponta, não lê);
- *concreteness fading* (Fyfe et al.);
- *scaffolding* e ZPD com retirada da ajuda;
- recuperação **só a pedido** («Tenta uma parecida», opcional);
- nada de "estilos de aprendizagem" (Pashler).

1. **Conceitos verdadeiros.**
   - Cria uma taxonomia curada e versionada (JSON no *bundle*) com `id` estáveis, nomes em pt-PT e EN, disciplina e **pré-requisitos**. Cobre Matemática A, Física e Química A, Biologia e Geologia, Português, Filosofia e Cálculo I/II do superior.
   - No pedido de resolução que já existe, o modelo devolve `concepts:[{id, role}]`, um conceito por passo, os erros típicos e a dificuldade (1–5), escolhendo da lista enviada.
   - Um conceito novo fica pendente até aparecer duas vezes.
   - Migra os nós `local/...` antigos sem perder perguntas.
   - Os pré-requisitos vêm da taxonomia, nunca do modelo.
2. **Gravar sempre.** Todos os caminhos (leitor, Anywhere, pré-leitura, fórmulas) gravam a pergunta, a explicação, o documento, a página e o retângulo do recorte.
3. **Sinais silenciosos no `QuestionSession` e nas vistas de passo:**
   - opção escolhida;
   - passo aberto, expandido ou repetido, e o tempo em cada passo;
   - «porquê?» e «explica melhor»;
   - voz ligada, desligada ou interrompida;
   - interação com o gráfico ou o 3D;
   - follow-ups (ligados ao passo e ao conceito);
   - pergunta repetida em ≤10 min;
   - resultado de «Deixa-me tentar» e de «Tenta uma parecida».
   
   Liga cada sinal aos `BeliefEvent` e `PreferenceSignal` que já existem. Nunca inferir emoções.
4. **Plano no pedido.** O `ExplanationPlan` passa a entrar no `ProblemPrompt` e no `MascotLessonPrompt`, com:
   - o estado de cada conceito principal;
   - os pré-requisitos fracos;
   - 1–2 âncoras (perguntas anteriores parecidas, com documento e página);
   - os erros típicos a desmontar;
   - o orçamento de passos e de voz.
   
   O plano entra no `cacheToken`. As regras são as da tabela «Como cada explicação se adapta» do ficheiro `~/Desktop/LearnLayer-Next-Steps/cerebro-learnlayer.md` (§3.5). O cérebro muda o **conteúdo**, nunca bloqueia a escolha da pessoa: «Mostra a resolução» mostra a resolução.
5. **Mascote.** Começa depois de a resolução aparecer. O passo atual e a zona da figura ficam marcados ao mesmo tempo. A voz em pt-PT tem sempre sotaque de Portugal.

### Redesenho da UI e UX (mostra primeiro um plano e mockups)
**A. Menu do ⌥-clique:**
- cartão nativo junto à pergunta, com a pré-visualização da pergunta lida;
- **↩ Mostra a resolução** é a ação principal; `1` dica, `2` tentar, `3` perguntar;
- ícones e *keycaps*, Esc fecha;
- trata por *tu* em todo o lado;
- uma linha opcional do cérebro («Parecida com a 3b) que resolveste»);
- transição *matched geometry* para o painel, com *skeleton* enquanto resolve.

**B. Notch:** redesenho completo, premium e com aspeto nativo de macOS.
- **Forma e movimento:** preto colado ao notch físico, curvatura contínua, mola suave (e Reduzir movimento).
- **Conteúdo:** grupos «Perguntar» (Ecrã, Área, Janela, Texto) e «Abrir» (Documentos, Memória), cada um com ícone e rótulo curto, e tooltips com o atalho.
- **Hierarquia:** ícones brancos; o azul fica só para o principal e os estados ativos.
- **Estados:** a ler, a resolver (linha fina de progresso), a explicar («Passo 2/5» e forma de onda), a ouvir, aviso, exercício aberto.
- **Ícone da Memória:** um ícone próprio.
- **Regras:** sem números nem selos, com VoiceOver.

**C. Ecrã Memória:**
- **Dados:** liga-o a dados **reais** e retira o `BrainSampleData` da UI (pode ficar só para testes e para `-brainShot`).
- **Mapa:** zoom semântico (disciplinas → conceitos → perguntas com a miniatura do recorte → reabrir a explicação), clusters por disciplina e layout estável com pré-requisitos por baixo.
- **Codificação:** tamanho = log(perguntas); **sem indicador de domínio** (decisão do Dinis: o mapa mostra só temas, perguntas e ligações; sem familiaridade, percentagens, cores de nota nem "a rever"; o cérebro usa as crenças só internamente); arestas com direção para os pré-requisitos; halo para a última sessão.
- **Painel ao clicar:** perguntas (miniatura, documento, página e data), «Abrir explicação», «Abrir no PDF», erros típicos vistos em tom neutro e conceitos ligados.
- **Resto do ecrã:** fundo opaco e legível, Lista cronológica, pesquisa, renomear, juntar e apagar.

**D. Painel da resolução:**
- *chips* de conceito que abrem a Memória focada no conceito;
- «Já viste isto em… (documento · alínea · há N dias)»;
- uma linha de adaptação com a opção de a anular («Versão curta, já dominas isto · Explica tudo»);
- «Tenta uma parecida» opcional.

**E. Revisões:** retira o `Study/` (revisões) da UI e do notch. Não o apagues sem perguntar; deixa-o desligado.

### Regras obrigatórias
- **Nunca fazer push nem merge** sem pedido explícito do Dinis. Trabalha num ramo novo (por exemplo `feat/cerebro-v2`), com commits locais pequenos.
- **Nunca fazer commit** de `OpenQuestionLaunch.swift`, `ZZMorphFramesScratch.swift` nem `Tools/install-local.sh`.
- **Testes:** corre só as classes relacionadas (`-only-testing:LearnLayerTests/<Classe>`, por exemplo `MemoryBrainTests`, `BrainTests`, `NotchActionTests`, `NotchGlyphTests`, `ChoiceCheckTests` e as classes novas que criares). Escreve testes para a taxonomia, a extração, os sinais e as regras do planeador.
- **Nunca mostrar matemática errada.** Os resultados continuam a passar pelos verificadores que já existem. O recorte da pergunta só se mostra em último recurso.
- **Nada de dados falsos na UI final.** O estado vazio é honesto.
- **Localização:** pt-PT e EN no `Localizable.xcstrings`, com todas as strings novas traduzidas e tratamento por *tu*.
- **Paleta:** branco/preto e um único acento azul do sistema, como diz o `CLAUDE.md`.
- **Custos:** reporta o custo de tokens e de voz por explicação, antes e depois, e o custo da tua sessão.
- **Antes de mudanças grandes:** mostra o plano, mockups e capturas (claro e escuro) e espera pela aprovação do Dinis.
- **Instalação local:** mantém a convenção da build Debug. O `Info.plist`/`LSEnvironment` usa `LEARNLAYER_API_BASE` e `LEARNLAYER_SITE_BASE` = `https://learnlayer-api-test.dinnisz.workers.dev`, e a assinatura é feita com «LearnLayer Local Signing» e `Config/LearnLayer.entitlements`.
- **Sem deploy** de produção, **sem mexer no Paddle live** e sem fazer deploy das alterações por commitar ao `backend/wrangler.toml`.
- **Nunca ler segredos do Keychain.**
- **Privacidade:** tudo local por omissão; a sincronização só acontece com consentimento e cifrada (já existe).

### Entregas, por fases (para no fim de cada fase e mostra o resultado)
1. **Plano e mockups:**
   - plano técnico com o esquema da taxonomia, as alterações ao prompt, a lista de sinais e a tabela de regras;
   - mockups do menu, do notch, da Memória e do painel;
   - estimativa de custo.
2. **Cérebro:**
   - taxonomia, extração e migração;
   - gravação em todos os caminhos;
   - sinais;
   - plano no `ProblemPrompt`;
   - testes.
3. **UI:**
   - menu do ⌥-clique e painel da resolução;
   - notch;
   - Memória com dados reais;
   - capturas antes e depois.
4. **Validação:**
   - correr 10 perguntas reais do Dinis (por exemplo a ficha de Cálculo 2 em `~/Desktop/LearnLayer-Next-Steps/video-apresentacao/`) com o plano fixo e com o adaptativo;
   - comparar a duração, o número de passos, o custo e a qualidade;
   - relatório final com os ficheiros mudados, os testes corridos e os custos.

---
