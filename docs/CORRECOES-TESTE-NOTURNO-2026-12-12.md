# Correções do teste noturno de 2026-12-12

Ramo `fix/teste-noturno-2026-12-12`, feito a partir do `main` (15088c9). Corrige os achados do relatório
`docs/RELATORIO-TESTE-NOTURNO-2026-12-12.pdf` que eram viáveis sem pôr outras coisas em risco. Cada correção tem um
teste que falha sem ela, e os PDFs do teste usados nos testes estão em `fixtures/test-pdfs/teste-noturno/`. Os PDFs
dos exames AP não entram no git (são do College Board); os testes que os leem saltam-se quando não existem.

Antes de cada mudança procurei porque é que o código estava assim (comentários, decisões, o código Swift). Os achados
que afinal eram decisões de propósito ficaram como estavam e estão explicados no fim.

## O que foi corrigido

### 1. Clique numa pergunta de uma linha abria a pergunta seguinte (P1, caso 02b)

- **Como ficava:** o Alt-clique em «2. Calcula lim x→0 sin(3x)/x» abria e resolvia a pergunta 3.
- **Causa:** em `app/core/anywhere/pdfQuestionRead.ts`, `withTallMathAbove` serve para apanhar a matemática que sobe
  acima da linha de uma pergunta (a primeira linha de uma matriz, a seta de um vetor). Tratava a linha «x→0 sin(3x)/x»
  da pergunta 2, alta por causa do índice do limite, como matemática da pergunta 3. Assim a área da 3 cobria a linha da 2.
- **Correção:** uma linha que está na mesma fila de texto que outra linha a começar na coluna do rótulo pertence a essa
  fila, e não à pergunta de baixo. A regra da matriz e da seta continua igual: os testes dela passam.
- **Teste:** `app/core/anywhere/clickIndexedLine.test.ts`.
- **Commit:** 5ad6a06.

### 2. Fórmulas em imagem não chegavam ao modelo (P1, casos 03a–d, 26a–b)

- **Como ficava:** «a expressão e as opções perderam-se na leitura do PDF», «equação em falta».
- **Duas causas:**
  - Uma pergunta cujas palavras pareciam completas ia só com o texto (`QuestionPages.textSuffices`), sem olhar para a
    tinta: as opções e a expressão em imagem ficavam de fora.
  - No Word (PDF 26) a equação é uma imagem ao lado de «Resolve a equação». A área da pergunta acabava onde acaba o
    texto, por isso a imagem não entrava no recorte nem no pedido.
- **Correção:**
  - `QuestionFigure.hasInkBeyondText`: se a área da própria pergunta tem tinta que não é texto, do tamanho de uma
    fórmula, a imagem vai (`app/ui/stage/Stage.tsx`, `prepare`).
  - `QuestionFigure.withInkBeside`: no Alt-clique num PDF, a área estende-se para a direita sobre uma imagem ao lado
    das palavras, mas só se não houver texto nenhum ao lado nessas linhas (para não invadir outra coluna).
  - O `sentArea` do palco passou a ver se a sessão levou imagem, em vez de repetir a decisão.
- **Verificação nos outros PDFs:** o alargamento só muda o PDF 26, entre 587 perguntas de todos os exames e fichas. A
  imagem passa a ir também em itens que têm mesmo desenho ou imagem e cujo texto não o dizia (Geografia A p. 9, o
  hero-practice com matemática desenhada, os traços para preencher do Francês B.4/B.5).
- **Teste:** `app/core/problems/inkBeyondText.test.ts`.
- **Commit:** 80c96fa.

### 3. Dados antes do «1.» ficavam de fora (P1, casos 06b, 18a, 20a, 23a, 24a/b)

- **Como ficava:** «o enunciado não indica z₁ e z₂», «não é possível sem a figura do circuito», «não consigo ver a tabela».
- **Causa:** as fichas põem os dados num parágrafo sem número antes da primeira pergunta. O detetor só junta
  enunciados de grupo («Grupo I», «2.» sobre «2.1.»).
- **Correção:** `withPagePreamble` em `app/core/problems/questionDetector.ts` trata esse parágrafo como o enunciado de
  todas as perguntas da página, no texto enviado e no recorte (com a figura entre ele e o «1.»). É o mesmo mecanismo
  do enunciado de grupo, que o palco já mostra. Para não estragar nada, só se aplica:
  - numa página cujas perguntas são todas soltas (sem alíneas, grupos ou enunciados);
  - a um parágrafo curto (até 400 caracteres) com uma pista de dados («considera», «seja», «na figura», «o gráfico»,
    «a tabela», «foram:», «=»…).
  Nunca se aplica a linhas de formulário («Nome: ____», «Duração»), a um texto para ler («Leia…», «Texto…») nem a uma
  pergunta que o detetor não numerou («Questão 1 −», opções «A.»).
- **Verificação nos outros PDFs:** nenhum exame nacional muda. Mudam as fichas 06, 18, 20, 23, 24 e 26 e o
  `physics-figure.pdf`, que passa a levar «Considere g = 10 m s⁻²».
- **Teste:** `app/core/problems/pagePreamble.test.ts`.
- **Commit:** e87adad.

### 4. Clicar no enunciado comum de uma pergunta com alíneas (a), (b), (c) não resolvia nenhuma (P2, N01, N03)

- **Como ficava:** «See parts (a), (b), and (c).»
- **Causa:** a função `stem` (em `app/core/problems/questionSession.ts`) só reconhecia troncos decimais («4» sobre
  «4.1»). «II.1» sobre «II.1(a)» era pedido ao modelo como uma parte própria.
- **Correção:** um rótulo com alíneas entre parênteses por baixo passa a ser só o enunciado delas. O clique resolve as
  alíneas e mostra a primeira, também quando o modelo só devolve «(a)». A regra decimal não mudou. Mudou um teste
  portado do Mac, que esperava «3» na lista de partes ao lado de «3(i)»; o próprio `partLabels` diz que um tronco é
  «only their statement».
- **Teste:** em `questionSession.test.ts`, «solves a statement's lettered parts when it is clicked».
- **Commit:** 401fda7.

### 5. Rótulo «\alpha» em código na figura 3D (P3, X02)

- **Correção:** um plano ou uma reta nomeados em LaTeX aparecem com a letra («α», «r₁»), em
  `app/core/illustrations/spaceFigure.ts`.
- **Teste:** em `spaceFigure.test.ts`.
- **Commit:** d04e15c.

### 6. Gráfico com tempos negativos (P2, M02)

- **Como ficava:** a velocidade v(t) de uma partícula com t ≥ 0 aparecia de t = −5 a 5.
- **Causa:** `domain()` (em `app/core/illustrations/functionGraph.ts`, porte do Swift) só lia intervalos com os dois
  lados («[0, 4]», «0 ≤ x ≤ 4») e, sem eles, caía em [−5, 5].
- **Correção:** um limite só de um lado («t ≥ 0», «x > 1», «t \geq 0») na variável da função faz o gráfico começar
  aí. Com um intervalo completo ou pontos calculados, tudo fica como antes.
- **Teste:** `app/core/illustrations/graphLowerBound.test.ts`.
- **Commit:** 1f2513d.

### 7. Na lição, a fórmula do passo aceso ficava azul sobre azul (P3, L05a)

- **Causa:** o termo que a mascote nomeia fica em letras azuis (decisão do Dinis de 2026-11-28: só as letras, sem
  marcador). Quando o termo é a fórmula inteira, isso fica sobre o fundo azul do passo aceso.
- **Correção:** dentro do passo aceso, o termo fica no mesmo azul, mais claro (`app/ui/stage/stage.css`).
- **Por verificar:** ainda não confirmei ao vivo, com a app aberta numa lição.
- **Commit:** 1f2513d.

## Não era da app

- **«m s□²» e o «B» solto no enunciado (P3):** vêm do PDF que o gerador de testes fez. A letra Arial não tem o «⁻» em
  expoente, e o «B» é o rótulo da figura que cai nesse recorte. O palco mostra o recorte do PDF tal como está. O
  «□ Marcar pergunta» do Moodle é o ícone da bandeira da própria página.

## O que ficou como estava, e porquê

- **Depois da pista, 3 e Enter não abrem a resolução (P2):** é de propósito. O conselho de 2026-11-23 (comentário em
  `ActionsFooter`, `Stage.tsx`) pôs o aluno a subir a «escada de ajuda» (Mais ajuda, passo a passo) antes de ver a
  resposta. O botão «Mostra a resolução» só aparece em «Deixa-me tentar» e «Perguntar». No Mac, as teclas 1–4 e Enter
  também só existem no menu inicial.
- **«Não percebi» cinzento e sem «Experimenta uma semelhante» (P4):** também é de propósito. Fica cinzento enquanto a
  resposta é verificada ou quando já veio do modelo forte, com a razão à vista. A semelhante só aparece quando
  `canPractiseVariant` (há uma fórmula verificada para trocar os números).

- **Grafia antiga («factorizar») (P3):** os prompts são copiados palavra a palavra do Mac (regra 6 do `CLAUDE.md`) e
  não pedem a grafia do Acordo de 1990. Corrigir depois exigia reescrever todo o texto do modelo (cartões, notas,
  pistas), uma mudança transversal. Fica para o Dinis decidir: acrescentar a regra ao prompt (muda a versão e a chave
  das caches) ou um pós-processamento só em pt-PT.

## O que ainda falta (não mexi)

- **Folha manuscrita: vai a página inteira e o modelo escolhe outro exercício (P2, 10b, 10c).** Pede que a região
  reconheça «3)» escrito à mão e diga ao modelo qual foi o item clicado.
- **Escolha múltipla sem a letra e sem a opção circulada (P2, 02c, 05c, 13b).**
- **Janela do gráfico sem o vértice nem os zeros (P2, 01a, 01b)** e o **gráfico que não bate com a tabela (P2, N01).**
  Pede que a janela inclua os zeros e os extremos calculados, e que a figura seja escondida quando não passa pelos
  pontos (x, y) da resposta.
- **Num ecrã grande, a resolução faz scroll com meio ecrã vazio (P2).** É uma mudança de disposição que deve ser
  vista ao vivo em vários ecrãs.
- **«Perguntar»: matemática em texto simples (P3)**, **moldura do Moodle no recorte (P3)**, **etiquetas por cima da
  fórmula (P3)**, **números de linha no excerto (P4)** e **legenda da figura em português com a app em inglês (P4).**

## Como verificar

Corri tudo em `app/`: `npm test` (2479 testes a passar), `npm run lint` e `npm run typecheck`. Não mexi em Rust nem no
backend. Na app, voltar a correr os casos do relatório com o piloto (`LearnLayer-testes-2026-12-12\gerador\lote.sh`
02b 03a 26a 20a 06b 18a 23a 24a N01 N03 M02 X02 L05a). As chamadas reais custam cerca de 0,02 USD por caso.
