# Explicações e figuras: o que existe e o que falta

> **Regra:** sempre que se mexer em explicações ou figuras, atualiza este documento no mesmo commit/PR: o que passou a existir, o que mudou e o que ainda falta.

**Última atualização:** 2026-12-15. O treino de Option/Alt + clique confirma o gesto a verde e avança para a cor da mascote, sem resolução guiada. A introdução termina nos planos. Foi removida a ficha final de movimento uniforme. Não se abre um PDF, não se inicia uma explicação nem se usam créditos. O leitor e as explicações normais mantêm o comportamento habitual.

**Atualização anterior:** 2026-12-08 (branch `claude/project-thread-0nwewx`: nas cenas de física a mascote já não faz de bola, carro ou bloco; aparece logo um objeto simples. As figuras animadas deixam de repetir: correm uma vez, ficam no fim e têm um botão para voltar a ver).

Legenda do estado: **Feito** (desenhado pela app, verificado e com testes), **Parcial** (existe, mas só cobre parte do tema), **Falta** (nada no código).

## Como funciona, em resumo

- A [biblioteca de metáforas 3D](METAFORAS-3D.md) inclui 91 cenas e 123 combinações de cena e variante. Na lição v18 a mascote pode escolher uma analogia ou dispensá-la. Quando a usa, explica onde deixa de valer.

- **Só a mascote mexe nas figuras** (74dc674, bff420e): o aluno já não arrasta a curva, não mexe em sliders nem controla os passos das animações. Pode rodar as figuras 3D com o rato quando a mascote não as está a rodar; não há controlos à vista. Numa lição, uma frase pode mudar o parâmetro da curva ou o fim da área sombreada (`core/lesson/lessonGraph.ts`, adição do Windows), os sliders das figuras 2D, ou rodar sólidos, moléculas e figuras do espaço. O que a mascote muda fica durante toda a lição e volta aos valores do exercício quando ela acaba. Nas tabelas, «sliders» quer dizer parâmetros que a mascote pode mover.
- O modelo nunca desenha: devolve JSON com números e expressões, e a app calcula a figura (regra 5 do `CLAUDE.md`). Uma figura que falha a verificação não aparece.
- **Figuras pré-feitas animadas:** um compilador por tipo em `core/illustrations/animated/<família>.ts`, todos registados em `core/illustrations/animated/animated.ts` (`compilers`, `animatedGallery`). Os tipos com sliders recompilam-se pelas regras de `core/illustrations/premadeFigure.ts`. Os testes da galeria (`animated.test.ts`, `batch2/3/4.test.ts`, `sliders.test.ts`, `figurePacing.test.ts`) verificam limites, sobreposições, movimento, passos e inglês sem português em todas as amostras.
- **Templates simples** (`illustrationTemplate.ts`: function, series, unitCircle, complexPlane, inclinedPlane, timeline, geometry) e os tipos simples de `premadeFigure.ts` (functionGraph, inclinedPlane, simpleCircuit, triangle, motionGraph, vectors, sineCosine, integralArea, parabola, circle, unitCircle, projectile, wave, lens, statsChart).
- **Escolha da figura ao lado da resolução:** `core/illustrations/figureTopic.ts` (complex, space, monotony, continuity, unitCircle, inclinedPlane, function) e `core/problems/questionFigure.ts`.
- **Catálogo extra dado ao modelo:** `core/illustrations/figureCapabilities.ts` (gradientDirectional, lagrange, solid3d com análise, greenTheorem, stokesTheorem, gaussTheorem, jacobianMap, vectorField3D, molecule3d).
- **Desenho:** `ui/figures/IllustrationView.tsx` (SVG com sliders e passos), `CurveGraph.tsx`, `SignTableView.tsx`, `CircuitView.tsx`, `SpaceFigureView.tsx`, `SolidView.tsx` + `SolidCanvas.tsx` (three.js, carregado só quando é preciso), `MoleculeView.tsx`.
- **Lição «Explica-me» e figuras:** `core/lesson/lessonFigure.ts` (figura 3D descrita parte a parte; uma frase realça, monta ou roda), `core/lesson/lessonFigure2D.ts` (sliders e rótulos das figuras 2D da app), `core/voice/mascotFigureFocus.ts`.
- Demonstrações: `overlay.html?demo=animated`, `?demo=circuit`, `?demo=morph` e a demonstração de Cálculo (`ui/windows/overlay/CalculusDemo.tsx`, com o jacobiano em polares e o campo (yz, xz, xy) como exercícios 7 e 8).

---

## Matemática A (secundário) e Cálculo 1

| Tema | Estado | Ficheiros | Commits | Notas |
|---|---|---|---|---|
| Gráfico de função com parâmetro arrastável | Feito | `core/illustrations/functionGraph.ts`, `graph.ts`, `ui/figures/CurveGraph.tsx` | 57729ff, d15206d, bddcfea, 7338359, 52363a0 | Levanta a caneta em saltos e polos; janela lida do enunciado («0 ≤ x ≤ 4»). |
| Quadro de sinais | Feito | `core/problems/signTable*`, `ui/figures/SignTableView.tsx`, `animated/calculus.ts` (`signTable`) | 57729ff, b152dbc, 5256b0e | Não aparece se os sinais não batem com a expressão. |
| Quadro de variação | Feito | `animated/calculus.ts` (`variationTable`) | b152dbc | |
| Limites, reta tangente | Feito | `animated/calculus.ts` (`limitApproach`, `tangentLine`) | b152dbc | Sliders. |
| Polinómios de Maclaurin/Taylor | Feito | `animated/calculus.ts` (`taylorPolynomials`) | b152dbc | |
| Somas de Riemann, área sob a curva | Feito | `animated/calculus.ts` (`riemannSums`), `premadeFigure.ts` (`integralArea`) | b152dbc, ba85c93 | |
| Sólido de revolução | Feito | `animated/calculus.ts` (`revolutionVolume`), `solid.ts`, `solidBuilder.ts` | b152dbc, fd8117c, 0b10016 | Em 3D, a fatia percorre [a, b] no passo do integral. |
| Exponencial e logaritmo, função por ramos, assíntotas | Feito | `animated/calculus.ts` (`expLog`, `piecewiseFunction`, `rationalAsymptotes`) | b152dbc | |
| Continuidade num ponto | Feito | `figureTopic.ts` (`continuity`) | 5ac56e4, d15206d | |
| Módulo, Bolzano (bisseção), sucessões | Feito | `animated/analysis.ts` (`modulus`, `bolzano`, `sequenceTerms`) | 4227cc2 | |
| Números complexos: plano de Argand, potências e raízes | Feito | `complexFigure.ts`, `animated/analysis.ts` (`argandPlane`) | ba85c93, 80bb0eb, 5271ac9, 9004c8b | Raízes de zⁿ = w verificadas contra a resposta. |
| Círculo trigonométrico, seno/cosseno | Feito | `illustrationTemplate.ts` (`unitCircle`), `premadeFigure.ts` (`sineCosine`) | ba85c93, 7cfad4b | |
| Geometria no espaço (Oxyz, retas, planos) | Feito | `spaceFigure.ts`, `spaceSteps.ts`, `ui/figures/SpaceFigureView.tsx`, `animated/space.ts` (`space3D`) | 59ef207, 960428b, ac50556, 45ea762 | Projeção cavaleira dos exames; o passo em foco acende pontos, arestas e planos. |
| Sólidos (prismas, pirâmides, cone, esfera…) | Feito | `solid.ts`, `solidBuilder.ts`, `figure3DFraming.ts`, `animated/space.ts` (`solids`), `ui/figures/SolidView.tsx` | c98884d, fd8117c, 9eda27d, 3b76bf1, 35f4b80, abf66c8 | Verificação do volume; rodável; montagem peça a peça. |
| Probabilidades: árvore e diagrama de Venn | Feito | `animated/probability.ts` | 52ae6b8 | Sliders. |
| Estatística (barras, caixa de bigodes) | Feito | `premadeFigure.ts` (`statsChart`) | ba85c93 | Só barras e boxplot. |
| Regra de Ruffini, derivação linha a linha | Feito | `animated/kinds.ts` (`ruffini`, `equationSteps`) | 660b0ed | |
| Explicador de fórmulas soltas (menu de estudo) | Feito | `core/explanation/explanation.ts`, `studyAction.ts`, `equationMorph.ts`, `handDrawn.ts` | 54ac38c, 5650b08, 158c434, f86a2f5 | Gráfico, zeros, monotonia, derivada, integral, domínio, sinais, resolver; uma linha transforma-se na seguinte. |

## Cálculo 2 (séries, equações diferenciais, curvas)

| Tema | Estado | Ficheiros | Commits | Notas |
|---|---|---|---|---|
| Somas parciais de séries | Feito | `animated/series.ts` (`seriesPartialSums`) | f4072ae | |
| Campo de declives com soluções (Runge–Kutta) | Feito | `animated/series.ts` (`slopeField`) | f4072ae | |
| Curvas polares e paramétricas | Feito | `animated/series.ts` (`polarCurve`, `parametricCurve`) | f4072ae | |
| Características de uma EDP de 1.ª ordem | Feito | `animated/multivariable.ts` (`characteristicsPDE`) | 422691e | |

## Cálculo 3 (várias variáveis)

| Tema | Estado | Ficheiros | Commits | Notas |
|---|---|---|---|---|
| Curvas de nível, região de um integral duplo, coordenadas cilíndricas e esféricas, campo vetorial 2D | Feito | `animated/multivariable.ts` | 422691e | |
| Gradiente, derivada direcional e Lagrange sobre curvas de nível | Feito | `core/illustrations/animated/differential.ts`, `figureCapabilities.ts` | e9385d4 | Sliders. Lagrange só marca gradientes paralelos quando a app o verifica. Capturas `01-*`. |
| Plano tangente, derivadas parciais, cortes, pontos críticos e sela | Feito | `surfaceAnalysis.ts`, `solidBuilder.ts`, `ui/figures/SolidCanvas.tsx` | fc041aa | 3D carregado só quando preciso; classificação pela Hessiana. Capturas `02-*`. |
| Teoremas de Green, Stokes e Gauss; rotacional e divergência | Feito | `core/illustrations/animated/vectorTheorems.ts` | 54674b5 | Com sliders; integrais de linha e de área calculados de forma independente. Capturas `03-*`. |
| Green num retângulo ou num triângulo | Feito | `core/illustrations/animated/vectorTheorems.ts` (`greenPolygon`, `greenPolygonIntegrals`), `statementFigure.ts` | (este branch) | Lido de «[0, 2] × [0, 1]», «0 ≤ x ≤ 3, 0 ≤ y ≤ 2» ou «triângulo de vértices (0, 0), (1, 0) e (0, 1)», em qualquer ordem dos vértices; sentido horário invertido. Integral de linha nos lados e de área por triângulos, independentes; o polígono desenhado com setas no sentido. |
| Figura de Stokes, Gauss, Green, campo 3D e jacobiano lida do próprio enunciado | Feito | `core/illustrations/statementFigure.ts`, `illustrationProvider.ts` | (este branch) | Correção do 5.2 (2026-11-27): F = (−3y+x, 3x+y, z) no disco x²+y² ≤ 1 em z = 0 saía como um círculo plano desenhado pelo modelo. Agora a app lê o campo, o disco ou a esfera, o plano z = kx e a normal do enunciado e mostra a sua figura sem chamar o modelo (e antes da cache, por isso um esboço guardado não volta), desde que bata com a resposta. A figura de Stokes/Gauss passou a ocupar o quadro qualquer que seja o raio, com a normal «n» e a fronteira «∂S» escritas. |
| Figuras de várias variáveis ao lado dos passos | Feito | `figureTopic.ts`, `core/lesson/lessonFigure.ts` | 2b2d32a | |
| Sliders e rótulos destas figuras na lição «Explica-me» | Feito | `core/lesson/lessonFigure2D.ts`, `core/lesson/mascotLessonProvider.ts` | e8e3b1c | Uma frase pode mexer num slider dentro do intervalo ou olhar para um rótulo. |
| Jacobiano / mudança de variáveis (polares, x = u+v e y = u−v, elipse, ou x(u,v), y(u,v) quaisquer) | Feito | `core/illustrations/animated/jacobian.ts` (`jacobianMap`), `figureTopic.ts` (`wantsAppFigure`) | (este branch) | Reescrito do esboço do Gemini (`jacobiano.html`) como figura nativa: grelha (u, v) e retângulo à esquerda, grelha deformada e imagem do retângulo à direita, vetores ∂/∂u e ∂/∂v, paralelogramo, J e área ≈ \|J\|·Δu·Δv, ∬ f dx dy = ∬ f·\|J\| du dv. O J numérico é comparado com o exato nos mapas com nome; um mapa que dobra o retângulo não aparece. A mascote move u₀, v₀, Δu, Δv (e a, b da elipse). Pedido em perguntas com «jacobiano», «mudança de variáveis» ou coordenadas polares num integral duplo. |
| Campos vetoriais 3D genéricos, div F e rot F num ponto, linha de campo | Feito | `core/illustrations/animated/field3D.ts` (`vectorField3D`), `figureTopic.ts` | (este branch) | Reescrito do esboço do Gemini (`campo-vetorial-3d.html`) no mesmo canvas 2D projetado do Stokes/Gauss (não em three.js, para ter os mesmos traços e rótulos): setas num cubo, mais compridas onde \|F\| é maior e mais apagadas atrás, linha de campo pelo ponto (RK4 nos dois sentidos), div F e rot F calculados pela app. Campos com nome (rotação, expansão, sela, (yz, xz, xy)) ou P, Q, R quaisquer. A câmara não roda sozinha: o aluno roda a vista (`view`) arrastando, e a mascote também a roda e move o ponto, a escala e a densidade. |
| Stokes, fluxo e Gauss em paraboloide, hemisfério, esfera, cilindro, cone, cubo/caixa e triângulo do primeiro octante (e os sólidos fechados) | Feito | `core/illustrations/animated/surfaceFlux.ts` (`surfaceFlux`), `statementFigure.ts` | (este branch) | A superfície em arame no mesmo canvas projetado do Stokes/Gauss, a normal «n» (para cima numa superfície aberta, para fora numa fechada e no lado do cilindro), a fronteira «∂S» com o sentido (anti-horário vista de cima), o campo sobre a superfície e o resultado. Os dois integrais são calculados de forma independente (Stokes: circulação na fronteira e fluxo do rotacional; Gauss: fluxo para fora e integral de div F no sólido); se não baterem a 1 %, a figura não aparece (por exemplo um campo com singularidade dentro). Lida do enunciado (z = 4 − x² − y², z ≥ 0; o sólido limitado por z = x² + y² e z = 4; x² + y² + z² = 4, z ≥ 0; cilindro x² + y² = 1, 0 ≤ z ≤ 3; z = √(x² + y²); [0, 1] × [0, 1] × [0, 1] ou 0 ≤ x ≤ 2…; x + y + z = 1 ou 2x + y + z = 2 no primeiro octante ou tetraedro). O aluno roda a vista arrastando; a mascote também. |
| Campos escritos como x i + y j + z k | Feito | `core/illustrations/statementFigure.ts` (`statedField`) | (este branch) | Com ou sem chapéu (î, ĵ, k̂), `\vec{i}`, `\hat{k}`; componentes em falta valem 0; o «i» de sin ou de pi não conta. |

Capturas de 2026-11-26: `docs/capturas-2026-11-26/` (gradiente, Lagrange, superfície, Green, Stokes, Gauss, molécula).

## Física

| Tema | Estado | Ficheiros | Commits | Notas |
|---|---|---|---|---|
| Cinemática: carro com x(t), v(t), a(t); lançamento vertical; gráficos de movimento; projétil | Feito | `animated/physics.ts`, `premadeFigure.ts` (`motionGraph`, `projectile`) | 1d68db5, ba85c93 | Desde 2026-12-08 (pedido do Dinis) a mascote já não entra na cena: a bola (branca, sombreada), o carro e o bloco estão lá desde o primeiro instante, sem olhos, e o movimento começa aos 2 s em vez dos 5,2 s. `MascotTrip` com `shown = false` continua a dar a posição do objeto. |
| Plano inclinado e diagrama de forças | Feito | `animated/physics.ts` (`inclinedBlock`), `animated/mechanics.ts` (`freeBody`), `figureTopic.ts` (`inclinedPlane`) | 1d68db5, fcb6e04 | |
| Movimento circular, energias, colisões, mola, roldanas (Atwood) | Feito | `animated/mechanics.ts` | fcb6e04 | Sliders. |
| Circuitos DC: resolvedor, verificação e esquema | Parcial | `circuit.ts`, `circuitLayout.ts`, `ui/figures/CircuitView.tsx`, `animated/mechanics.ts` (`resistorNetwork`) | 0556135, 12e5efc, d70bde7, 06a2124 | Esquema 2D verificado contra a resposta; o circuito 3D do Mac não foi portado (decisão: esquema 2D). |
| Eletromagnetismo: linhas de campo, equipotenciais, placas, campo de fio/espira/solenoide, Lorentz, Faraday e Lenz, RC, corrente alternada | Feito | `animated/electromagnetism.ts` | 01a0b7f | |
| Ótica: lentes, espelhos, refração e ângulo crítico, prisma, dupla fenda, espectro | Feito | `animated/optics.ts`, `premadeFigure.ts` (`lens`) | 5918f95 | |
| Ondas | Feito | `premadeFigure.ts` (`wave`) | ba85c93 | Só a onda simples. |
| Curva de aquecimento da água | Feito | `animated/heating.ts` | 61a1d53 | Sliders. |
| Diagramas temporais (eletrónica digital) | Feito | `core/timing/timing.ts` | 2d157a2 | Preenche o diagrama impresso na página. |

## Química

| Tema | Estado | Ficheiros | Commits | Notas |
|---|---|---|---|---|
| Moléculas 3D (geometria VSEPR, ângulos) | Parcial | `molecule.ts`, `lewisMolecule.ts`, `ui/figures/MoleculeView.tsx` | f564f3c, 2b2d32a | Só H2O, NH3, CH4, CCl4, BF3, CO2. O «Explain It» sabe da molécula (2b2d32a). Outras moléculas: só Lewis 2D. |
| Estruturas de Lewis passo a passo | Feito | `animated/chemistry.ts` (`lewisStructure`) | 0d16416 | |
| Perfil energético (com catalisador), titulação, tabela ICE, tendências periódicas, cinética (ordens 0, 1, 2) | Feito | `animated/chemistry.ts` | 0d16416 | Titulação pelo balanço de cargas exato; ICE verificada contra Kc. |
| Configuração eletrónica (diagrama de orbitais, regra de Hund) | Feito | `animated/kinds.ts` (`orbitalDiagram`) | 660b0ed | |

## Biologia e Geologia

| Tema | Estado | Ficheiros | Commits | Notas |
|---|---|---|---|---|
| Quadrado de Punnett | Feito | `animated/chemistry.ts` (`punnettSquare`) | 0d16416 | |
| Resto da Biologia e Geologia (ciclos, célula, geologia…) | Falta | — | — | Sem figuras próprias; só texto, excerto e citações. |

## Programação e Informática

| Tema | Estado | Ficheiros | Commits | Notas |
|---|---|---|---|---|
| Ordenações, pesquisa binária, lista ligada, pilha e fila, tabela de dispersão | Feito | `animated/algorithms.ts` | 7c05e9c, 158d28d | |
| Árvore de pesquisa, heap, BFS/DFS/Dijkstra, T(n) | Feito | `animated/structures.ts` | 5e2c3af | |
| Ciclo sobre vetor com tabela de traço, árvore de recursão | Feito | `animated/loops.ts` | e1b5d37 | |
| Fluxogramas com interpretador | Feito | `animated/flowchart.ts` | 733e563 | Soma, fatorial, mdc, paridade. |
| Portas lógicas | Feito | `animated/logic.ts` (`logicGates`) | 100584b | |
| Código com cores do VS Code (Dark+ / Light+) | Feito | `core/code/codeText.ts`, `ui/components/CodeBlockView.tsx` | 7878d37 | |

## Filosofia e lógica

| Tema | Estado | Ficheiros | Commits | Notas |
|---|---|---|---|---|
| Tabela de verdade | Feito | `animated/logic.ts` (`truthTable`) | bde14e5 | |
| Mapa de argumentos (validade, contraexemplo, solidez) | Feito | `animated/argument.ts` | 9816d6e | |
| Silogismos categóricos (Venn de três círculos) | Feito | `animated/syllogism.ts` | 7583dad | |
| Falácias | Feito | `animated/fallacies.ts` | 0867009 | Onze falácias com exemplo pt-PT. |
| Quadrado da oposição | Feito | `animated/square.ts` | 82b82dd | |

## Economia

| Tema | Estado | Ficheiros | Commits | Notas |
|---|---|---|---|---|
| Figuras de Economia (oferta e procura, custos…) | Falta | — | — | Nada no código. `functionGraph.ts` até bloqueia o gráfico em perguntas de Economia (como as de História, Filosofia, Português). |

## Disciplinas de texto (Português, História, Filosofia, línguas)

| Tema | Estado | Ficheiros | Commits | Notas |
|---|---|---|---|---|
| Excerto, citações sublinhadas, pontos-chave e resposta | Feito | `core/problems/passage*`, `statementQuotes*` | — | Não são figuras; ficam aqui para a lista ser completa. |

## Comum a todas as disciplinas (lição e mascote)

| Tema | Estado | Ficheiros | Commits | Notas |
|---|---|---|---|---|
| Metáforas 3D com limites e recuos | Disponível | `core/metaphors`, `ui/metaphors`, `mascotLessonPromptV18.ts` | [PR 109](https://github.com/Dinnisz/LearnLayer/pull/109) | [Catálogo](METAFORAS-3D.md) e [cobertura](METAFORAS-3D-COBERTURA.md). O aluno só roda a cena. |
| «Explica-me» com marcas sincronizadas | Feito | `core/lesson/mascotLesson*.ts`, `lessonEvidence.ts`, `morphPacer.ts` | 40efd8a, 5447945, 35e0f17, 2e75e1f | |
| Figura 3D na lição (realçar, montar, rodar) | Feito | `core/lesson/lessonFigure.ts` | 5d0404b, 975fe3e, bae887d | |
| Mascote vai à parte da figura que o passo acrescenta | Feito | `core/voice/mascotFigureFocus.ts` | 7273a7a | |
| As animações correm uma vez e têm um botão para voltar a ver | Feito | `ui/figures/IllustrationView.tsx`, `ui/figures/PlayButton.tsx`, `ui/figures/CurveGraph.tsx`, `ui/figures/figures.css` | (este branch) | Pedido do Dinis (2026-12-08): a bola, o carro e as outras figuras animadas repetiam sem parar. Agora a animação corre uma vez e fica na imagem final; no canto inferior esquerdo do desenho aparece um botão redondo (↺) que a corre outra vez. Com Reduzir movimento começa já na imagem final e só corre ao carregar no botão. Volta a correr sozinha quando a mascote muda um parâmetro da figura numa lição (não quando só a roda). No painel do gráfico, o carro debaixo da curva (que já só corria uma vez) ganha o mesmo botão. As figuras 3D (sólidos, moléculas, Oxyz) não repetiam nada sozinhas: só oscilam enquanto a mascote fala delas com a figura ao meio do ecrã, e isso ficou igual. |
| Controlos de passos (anterior, reproduzir, seguinte) | Feito | `ui/figures/IllustrationView.tsx` | 0cb71c0, 74dc674 | Retirados da vista em 74dc674: só a mascote anda pelos passos. |
| Só a mascote move gráficos e figuras; voltam aos valores do exercício no fim da lição | Feito | `core/lesson/lessonGraph.ts`, `lessonFigure2D.ts`, `ui/lesson/LessonUI.tsx`, `ui/stage/Stage.tsx`, `ui/figures/*` | 74dc674, bff420e | |
| Prompt da lição v15: 6 a 10 frases, uma analogia do dia a dia, quase sempre duas marcas por frase | Feito | `core/lesson/mascotLessonPromptV15.ts`, `mascotLessonPrompt.ts`, `mascotLessonProvider.ts`, `mascotLesson.ts` | (este branch) | Queixa do Dinis (2026-11-27): lições curtas, poucas animações e sem analogias. A v14 fica em `MascotLessonPromptV14` para comparar. Novo tipo de frase `analogy` (tem de ser física e matematicamente exata), novo campo `term` na marca de um passo, a figura 3D é usada em 3 a 5 frases e rodada com `yaw`, o gráfico e a figura 2D em 2 a 4. Limites: 12 frases, 4 marcas por frase, 8000 tokens. A versão entra na chave da cache, por isso as lições antigas não voltam. Ver `docs/DECISOES.md`. |
| A figura sobe ao meio do ecrã enquanto a mascote fala dela | Feito | `ui/lesson/RaisedFigure.tsx`, `ui/stage/Stage.tsx` (`useRaisedBeat`), `ui/figures/SolidCanvas.tsx`, `IllustrationView.tsx`, `SpaceFigureView.tsx`, `CurveGraph.tsx` | (este branch) | Porte do `Figure3DStage` do Mac, que faltava: numa frase sobre a figura 3D (ou com uma marca em `figure`), a figura sobe com mola do seu lugar para o meio (metade da largura, até 72 % da altura), o resto escurece, e a mascote fica à direita dela. Desenha-se de novo maior, e roda devagar sozinha se a frase não pede uma rotação (sólidos, Oxyz e figuras projetadas com `view`). Numa frase sobre o gráfico, o gráfico sobe. Volta ao lugar 0,45 s depois da última frase sobre ela; com Reduzir movimento só desvanece. |
| O passo de que a mascote fala fica aceso e o termo é realçado | Feito | `ui/stage/Stage.tsx` (`useStepEvidence`), `ui/lesson/termHighlight.ts`, `ui/stage/stage.css` | (este branch) | O passo aceso brilha a azul, com o número cheio, a fórmula maior e os outros passos esbatidos; a coluna faz scroll até ele e a mascote vai para o lado dele. O `term` da frase acende-se dentro do passo (CSS Custom Highlight API, sem reescrever o texto nem o KaTeX), só se existir letra a letra no que está desenhado. |
| Cada frase da lição é dita na língua da lição | Feito | `ui/voice/speaker.ts`, `ui/lesson/LessonUI.tsx`, `ui/voice/VoiceUI.tsx` | 9460ae7 | Queixa do Dinis: a voz inglesa não parecia a Kokoro. Frases curtas («Lei de Ohm») eram adivinhadas como português e iam à voz pt-PT, e a Kokoro dizia as frases uma a uma, com pausas e entoação partida. Agora a língua vem do pedido da lição, e a Kokoro diz até 320 caracteres num só clip. |
| Figura ampliada: maior, sem caixa, com o passo por baixo | Feito | `ui/lesson/RaisedFigure.tsx`, `ui/stage/Stage.tsx` (`RaisedStepCaption`), `ui/stage/stage.css` | (este branch) | Pedido do Dinis (2026-11-28: «amplia pouco» e «mete uma box preta»). Ocupa 70 % da largura e até 76 % da altura do ecrã. A figura flutua sem painel próprio sobre a página desfocada (blur de 22 px e só 38 % de escuro, como o palco da app Swift). Por baixo aparece o passo da resolução que a frase explica: o número, o título e a fórmula. |
| No enunciado, só as letras a azul por um momento | Feito | `ui/stage/Stage.tsx` (`cropMarks`, `TintLayer`), `ui/stage/stage.css` | (este branch) | Pedido do Dinis (2026-11-28): havia muito barulho visual. Enquanto a mascote ou o tutor de voz explicam, as palavras, os valores e as opções que a frase cita ficam com as letras azuis durante cerca de 2 s e voltam a branco. Deixa de haver anéis, preenchimentos, setas, notas, a lupa e as marcas de foco do passo. Uma caixa medida pelo modelo na imagem não é marcada, porque não é precisa. Fica só o risco por cima de uma opção errada. Os sublinhados ficam apenas para as citações verificadas letra a letra, ao passar o rato num passo. |
| Voz sem distorção e cada fala num só clip | Feito | `ui/voice/speaker.ts` | (este branch) | O áudio passava pelo `createMediaElementSource`, cuja reamostragem na WebView do Mac estragava os clips de 24 kHz. Na ronda seguinte passou a um elemento de áudio simples. Esse elemento era recusado quando começava segundos depois do clique, e falava a voz do Mac (relato do Dinis, 2026-11-28). Agora cada clip é descodificado num buffer e tocado pelo contexto de áudio da página. Esse contexto é acordado em qualquer clique ou tecla do palco (`unlockAudio`), e o nível para a mascote lê-se do próprio buffer. A Joana diz uma fala de até 320 caracteres num só clip, como a Kokoro. |
| A resposta fica à vista durante o «Explica-me»; o passo só se acende depois de estar à vista; o termo só muda de cor | Feito | `ui/stage/Stage.tsx` (`AnswerCard`, `useStepEvidence`, `revealStep`), `ui/stage/stage.css` | (este branch) | Pedido do Dinis (2026-11-28). A lição já não esconde a resposta enquanto chega a ela. Isso era o `LessonRun.hidesAnswer` do Mac, que o leitor ainda calcula mas o palco ignora. Um passo fora de vista é levado com scroll para um terço da altura da coluna, e só depois se acende. Se a coluna for mais baixa do que o passo, fica à vista o topo do passo. O termo da frase muda só a cor das letras para azul, sem o fundo de marcador. |
| A mascote acende-se logo ao clicar «Explica-me»; a voz portuguesa usa o v4 Turbo | Feito | `ui/lesson/LessonUI.tsx` (`waking`), `ui/stage/Stage.tsx`, `ui/stage/stage.css`, `ui/voice/speaker.ts` | (este branch) | Pedido do Dinis (2026-11-28). Enquanto a lição é pedida, a esfera brilha e pulsa a azul e fica em modo «a pensar». Antes não se via nada até à primeira frase. A Joana pede agora o ElevenLabs v4 Turbo em vez do Flash v2.5, que era o que a app Swift usava. O servidor só o dá nos planos pagos e no Grátis volta ao Flash. |
| O aluno pode rodar as figuras 3D com o rato (só a rotação) | Feito | `core/illustrations/figureTurn.ts`, `ui/figures/IllustrationView.tsx`, `SolidCanvas.tsx`, `SpaceFigureView.tsx`, `animated/vectorTheorems.ts`, `animated/multivariable.ts` | (este branch) | Pedido do Dinis (2026-11-27). Sólidos e moléculas (three.js) e figuras Oxyz rodam como antes; as figuras projetadas (Stokes, Gauss, campos 3D, superfícies com fluxo, coordenadas cilíndricas e esféricas, estas três primeiras com `view` novo) rodam com um arrasto horizontal, meio grau por pixel. Os sliders, pontos e botões continuam só da mascote. Se uma frase da mascote roda a figura, o arrasto fica parado até ela acabar e depois volta a vista do aluno. Arrastar já não seleciona texto nem deixa a figura esbatida (relato do Dinis no Stokes 5.1): as figuras que rodam levam `figure-turn` (sem `user-select`, sem arrastar imagens, seleção transparente) e `ui/figures/turnDrag.ts` cancela o clique, prende o ponteiro e limpa qualquer seleção durante o arrasto. |
| Pergunta por voz à mascote (tecla de falar ou clique na mascote) respondida como lição | Feito | `core/lesson/voiceDoubt.ts`, `ui/lesson/LessonUI.tsx` (`explainDoubt`), `ui/voice/VoiceUI.tsx` | (este branch) | Pedido do Dinis (2026-12-07): «explica a pergunta», «explica o passo 3 melhor» só viam o texto do enunciado. Com a resolução à vista, a pergunta vai para a lição (3 a 5 frases, regra das dúvidas do prompt v15) com tudo o que o «Explica-me» tem: passos e termos acesos, citações do enunciado, rótulos e caixas da figura, figura 3D rodada, gráfico. O passo nomeado é dito à lição. Sem resolução à vista, ou se não sair lição, responde a voz como antes. |
| A lição não para a meio para perguntar | Feito | `core/lesson/mascotLessonPromptV15.ts`, `mascotLesson.ts`, `ui/lesson/lessonPlayer.ts`, `LessonUI.tsx` | (este branch) | Pedido do Dinis (2026-12-07). O prompt pede `check` sempre nulo; se o modelo mandar um, é tirado, e a frase que só o introduzia («Antes de continuarmos, diz-me:») também. |

---

## Correções do teste noturno de 2026-12-12 (ramo `fix/teste-noturno-2026-12-12`)

- Figuras do espaço: um plano ou uma reta que o modelo nomeia em LaTeX («\alpha», «r_{1}») aparece com a letra («α», «r₁»), nunca com o comando (caso X02 do relatório).
- Gráfico de uma função: um limite só de um lado no enunciado («velocity at time t ≥ 0», «x > 1») faz o gráfico começar aí, quando não há intervalo nem pontos que digam outra coisa (caso M02: a velocidade aparecia em tempos negativos).
- Lição: o termo que a mascote nomeia, dentro do passo aceso (de fundo azul), fica num azul mais claro para se ler (caso L05a).

## Em curso / branches por juntar

- `claude/project-thread-81jlns` (2026-11-27): superfícies com campo (Stokes, fluxo, Gauss), campos i/j/k, Green em retângulo e triângulo e a rotação das figuras 3D pelo aluno, por juntar ao `main`. O jacobiano e o campo vetorial 3D já estão no `main`.
- `claude/project-thread-jxror6` (2026-11-27): «Explica-me» v15, figura ao meio do ecrã, passo e termo acesos e a língua da voz, por juntar ao `main`.
- Nada mais por juntar. O branch `backup/mac-live-test-2-before-8` é uma cópia de segurança de 2026-11-21 e não foi juntado.

## O que falta (resumo)

**Falta**
- Biologia e Geologia: tudo além do quadrado de Punnett.
- Economia: nenhuma figura.

**Parcial**
- Cálculo 3: superfícies fora da lista (toro, elipsoide, helicoide, superfícies dadas por parametrização r(u, v), paraboloides deslocados ou cortados por planos inclinados) e Green em regiões que não são círculo centrado na origem, retângulo ou triângulo ficam com o desenho do modelo.
- Química: moléculas 3D só para H2O, NH3, CH4, CCl4, BF3 e CO2.
- Física: circuitos só em esquema 2D (o 3D do Mac não foi portado).
- Matemática: estatística só com barras e boxplot; ondas só a onda simples.

### Biblioteca de metáforas 3D
Na fase 1, a galeria de desenvolvimento `overlay.html?demo=metaphors&props=1` reúne 59 adereços em seis famílias. Falta compor as cenas e ligar a lição. O aluno mantém a rotação como única intervenção.

Na fase 2, a galeria permite rodar o circuito hidráulico, o restaurante e o balde, correr ações, ver limites e recorrer ao poster SVG. O circuito distingue série e paralelo. O restaurante distingue FIFO e LIFO. O balde mostra acumulação e aproximação exponencial. Falta a escolha pela lição.

Na revisão das fases 1 e 2 há 60 adereços, três poses sem rosto e instâncias por pose, materiais físicos e luz de recorte, contornos no alto contraste e setas em movimento reduzido. O aluno pode rodar e inclinar a cena dentro dos limites. A lição ainda não escolhe as cenas.

Fase 3. A v16 substitui a obrigação de dar sempre uma analogia pela escolha de uma candidata ou nenhuma. O pedido tem em conta a memória. O descodificador reconhece as cenas e o limite e a aplicação acrescenta a frase em falta. A galeria permite comparar R0, R1 e R2. A v15 continua disponível para os testes. Falta integrar a subida e a descida no palco.

Fase 4. A lição mantém a cena e os valores até ao fim. O palco usa a camada transparente de RaisableFigure com prioridade para a metáfora. O passo ou o limite fica por baixo. Até três rótulos acompanham as peças e o mapa completo fica no nome acessível. GuideSpots reserva a margem do lado da peça para a mascote. A cena desvanece no centro ao terminar. No corte do cano o medidor fica ligado ao retorno. A rotação da mascote tem prioridade sobre o rato. O modo DEV de ensaio é `overlay.html?demo=sample&metaphors=1&mock=1`. Falta alargar às restantes disciplinas e verificar desempenho e acessibilidade.

Fase 5. Juntaram-se 31 cenas de Física e Química com testes numéricos e estruturais. Os perfis e campos usam variantes predefinidas. Falta generalizar a leitura do perfil da resolução e verificar os recuos de toda a biblioteca.

Fase 6. Há 16 novas analogias de Matemática e oito de Cálculo, incluindo a variante do mapa para o potencial elétrico. As fórmulas indefinidas fazem recuar para a imagem qualitativa. O mostrador de distância fica vazio sem valor validado. Faltam as ondas de Programação, Lógica, Economia, Biologia, Geologia e texto.

Fase 7. As cenas de estruturas reutilizam as simulações discretas da aplicação. As legendas podem identificar elementos do exercício na fila, lista e pesquisa. A variante stockFlow do balde permite falar de stocks e fluxos sem mostrar unidades de volume. O grafo ainda usa uma topologia fixa.

Fase 8. As analogias passam a cobrir também Biologia, Geologia e texto. Em Português, línguas e História, a seleção exige uma dúvida explícita. Em métrica a cena acompanha a contagem confirmada na resolução. O relatório de cobertura mede a seleção, sem avaliar a narração. Seguem-se as verificações de acessibilidade e desempenho.

Fase 9. A seleção e o palco carregam à parte. Há poster SVG, materiais opacos em Alto Contraste, setas e estado final ao reduzir o movimento. A cena para em repouso e fica em pausa quando o documento está oculto. O perfil da galeria mede o tempo até à primeira chamada de desenho concluída. A apresentação em hardware Windows e a leitura em voz alta pelo Narrador continuam por confirmar.

Na revisão final, os modelos de Cálculo com uma função predefinida exigem também evidência dessa função para escrever números. O balde exige os dados da variante. Se só houver o ponto ou o instante, mostra-se a estrutura sem valores. A leitura de fórmulas equivalentes escritas de outras formas continua limitada.

Fase 10. O [guia de manutenção](METAFORAS-3D.md) e as [folhas de contacto](capturas-metaforas/fase-10/LEIA-ME.md) reúnem as 91 cenas. Corrigiram-se duas frases de limite truncadas e a preparação guarda os materiais até ao primeiro desenho. Há agora um perfil em gráfica integrada Apple M4. A verificação manual no Narrador do Windows continua em aberto.

O ensaio com cores forçadas mostrou o cano branco sobre uma página branca. A camada escurece mais apenas com a paleta forçada e os rótulos mantêm as cores do sistema. Em janelas estreitas, os rótulos ocupam menos largura. O poster e a cena com movimento reduzido ignoram o progresso da narração enquanto a pose se mantém.

### Balões e geometria molecular do NH₃

A cena começa com três pares ligantes e um par não ligante. A app verifica todos os ângulos citados na resolução. Basta que um deles fique a uma distância de até 1° da referência. Assim, a menção a 109,5° antes dos 107° do NH₃ mantém a cena em R0. Se houver ângulos e nenhum corresponder, a cena recua para R1. O arco acompanha as direções das ligações.

Nas metáforas estruturais, a app compara cada valor de `scene.set` com a estrutura que confirmou. Aceita tanto `{lone: 1}` como `{bonding: 3, lone: 1}` no NH₃ e retira a cena do passo se os valores forem incompatíveis. A variante quantitativa do restaurante continua a usar os valores da resolução.

Em DEV, o registo local da lição em `lessons.json` inclui em `script.rawResponse` o texto que o modelo devolveu antes da validação. Inclui as cenas que a validação retirou. Só há registo quando a resposta pode ser descodificada como lição. Os registos antigos não permitem recuperar a resposta original.

[Foto da lição do NH₃](capturas-metaforas/nh3/licao-nh3.png). Para repetir o ensaio local, abrir `overlay.html?demo=sample&mock=1&metaphors=nh3` em DEV e escolher «Explica-me». A reprodução usa uma resposta de teste. Falta repetir a pergunta ao vivo.

### Movimento 3D · relógio da fala, presença, câmara e continuidade entre frases

A simulação recebe o tempo cúbico e o linear. Na lição, as peças partem da pose anterior e rodam pelo arco curto durante a mistura de 250 ms. As margens da fala são de 150 e 300 ms, proporcionais nas frases curtas. O movimento reduzido dissolve fotogramas fixos. A referência a886d85b fixa os valores e poses finais das 91 cenas, incluindo as variantes. Faltam as fases próprias das ondas A a D. As comparações usam WebGL local e a reprodução da lição usa as frases gravadas com voz sintetizada no Mac.

[Comparações, tiras e lição do NH₃](capturas-metaforas/movimento/base/LEIA-ME.md)

### Onda A · fases de movimento em Química e Física

O par livre comprime o ângulo calculado a partir da geometria tetraédrica. O traço ideal depende da referência na lição. As outras ações incluem encontros, transferências, enchimento sequencial, trajetórias e leituras dos instrumentos. As engrenagens e a onda na corda conservaram a sequência original com o novo relógio. O catálogo fixa o estado final, pelo que a rejeição da moeda e o ressalto dos carrinhos são demonstrações transitórias. O fotão usa o azul da aplicação e indica o comprimento de onda. Faltam B, C e D.

[Comparações, tiras e lição do NH₃](capturas-metaforas/movimento/A/LEIA-ME.md)

### Onda B · sequências, projeções e acumulação em Matemática e Cálculo

As 27 cenas abrangem os passos discretos, a área acumulada, a curva de previsão e a evolução de grandezas, incluindo o fluxo. O percurso trail-on-hill já acompanhava o relevo e recebeu só a base. As construções auxiliares desaparecem antes da pose final. Faltam C e D.

[Comparações, tiras e lição do NH₃](capturas-metaforas/movimento/B/LEIA-ME.md)

### Onda C · operações por etapas, argumentos e trocas

As 17 cenas apresentam a sequência entre a operação e a resposta. A fila reproduz cada comando antes do seguinte, a pilha levanta o prato do topo e a lâmpada reage 150 ms depois do contacto no relógio nominal. Os testes cobrem FIFO, LIFO e o atraso do interruptor. Falta a onda D.

[Comparações, tiras e lição do NH₃](capturas-metaforas/movimento/C/LEIA-ME.md)

### Onda D · transferências, ciclos naturais e construção do texto

As 17 cenas mostram a passagem entre etapas, a acumulação por estratos, o ritmo e a convergência dos afluentes. A circulação de duas bombas já corria em simultâneo e conserva a animação com a base partilhada. A métrica realça a última sílaba métrica contada. O modelo do guarda só admite o exemplo ilustrativo, sem parâmetro para distinguir cartões. Falta a verificação global de imagem, desempenho e build.

[Comparações, tiras e lição do NH₃](capturas-metaforas/movimento/D/LEIA-ME.md)

### Revisão das 91 analogias animadas

[Galeria local](capturas-metaforas/movimento/index.html) · [Lição do NH₃ na aplicação](capturas-metaforas/movimento/NH3-aplicacao.mp4)

As guias temporárias já não entram no cálculo da sombra nem da distância da câmara. As peças recuperam o material original quando a opacidade chega a 1. Os rótulos acompanham a presença e o valor do ângulo muda no próprio rótulo. Na fila, cada cliente alterna os membros durante o passo. O modo reduzido apresenta poses fixas, com instantes próprios para as ações que precisam de mostrar contacto, viragem ou separação.

A galeria permite escolher a onda, procurar pelo nome da cena ou da ação e alternar entre a base partilhada e a versão final. A versão original fica à esquerda. A reprodução na aplicação usa os seis passos e o resumo da lição local, com voz portuguesa sintetizada no Mac. A amostra de desempenho da interface completa cobre o NH₃ no M4. Falta medir a interface de todas as cenas com os diferentes equipamentos dos alunos.

### Entrada da figura, enquadramento e contenção do azul nas analogias 3D

[Revisão cena a cena](REVISAO-ANIMACOES-3D.md)

A figura já não aparece de repente. O fundo desfoca em 250 ms. A cena sobe 12 px e passa de 92 % a 100 % em 450 ms. As peças juntam-se de baixo para cima com 40 ms de intervalo, até 400 ms ao todo. Os rótulos aparecem por último e a câmara assenta 3° e 4 % de aproximação. A narração não espera pela entrada. A saída faz o inverso em 250 ms. Com movimento reduzido há só um esbatimento de 200 ms.

Cada ação passa a ter o seu enquadramento. A app mede o contorno de cada peça no início, a meio e no fim da ação, e a figura enche o centro do palco, deixando os lados aos rótulos. A rotação faz-se em torno do centro da figura. Entre ações a câmara desliza cerca de meio segundo, sem cortes. Com uma peça em foco, as outras peças azuis ficam num azul pálido e só a peça de que se fala fica no azul pleno. Num conjunto numerado em foco, só o membro mais recente fica azul. Quando a peça em foco tem um detalhe azul próprio, como a resistência do forno ou os poros da esponja, só esse detalhe fica azul. O alto contraste mantém o azul pleno em todas. Os pares livres dos balões nascem no nó. O elástico ganhou espessura real e afina ao esticar. A Bola num fio mostra a órbita esbatida, para se ver a saída pela tangente depois do corte. No Elástico da procura o anel estreita à medida que estica. Nos Afluentes da História a água desce o rio e divide-se pelos dois braços do delta. Falta rever as cenas no Windows e medir a entrada em equipamentos lentos. Na Balança de pratos, o saco é 1,6× maior, com o laço azul visível (`balance-scale/standard/balance` atualizada de propósito), e o rótulo de um conjunto prende-se a uma peça que dura, nunca a uma pista passageira (`.cue`).


### Ferramentas da mascote nas analogias 3D

- **Anel na peça.** A peça de que a mascote fala ganha um anel azul fino, desenhado como um traço de caneta. Uma peça pequena traz a câmara até 14 % mais perto e puxa o centro um pouco para ela. Uma peça que já enche o palco não leva anel.
- **Frase falada.** A frase que está a ser dita aparece por baixo da figura. A palavra que dá nome à peça em foco fica azul quando é dita, com uma linha fina até ao anel. A comparação ignora acentos e maiúsculas e aceita a palavra com outro final («balões» para «Balão maior»). A letra do exercício também acende a peça (x, R₁). Na frase do limite não há legenda, porque o cartão do limite já a ocupa. A figura sobe 6 % para a frase nunca a tapar.
- **Pausa na palavra-chave.** Enquanto essa palavra é dita, a ação para cerca de meio segundo no limite de fase mais próximo e recupera o tempo depois. Começa em 0 e assenta em 1 no mesmo momento (`core/metaphors/narration.ts`, `held`).
- **Rótulos.** O rótulo da peça em foco fica pleno e os outros esbatem. A letra do exercício entra no rótulo (Saco ↔ Incógnita x = 2), e um rótulo acende quando a sua letra é dita.
- **Antes e depois.** As peças que mudaram de sítio, ou saíram, desde a frase anterior deixam um fantasma branco a 18 %. O fantasma aparece enquanto se afastam e desaparece quando assentam. Só existe entre frases seguidas; o alto contraste não o mostra.
- **Tamanho mínimo.** Uma peça com rótulo com menos de cerca de 28 px traz a câmara até 12 % mais perto, uma vez por ação.
- **Acabamento.** Peças sólidas e azuis com um verniz suave, sombras de contacto mais escuras no centro e mais curtas, e uma entrada que assenta numa mola sem ressalto.
- **Analogia → realidade.** Uma ação pode ser a ponte para o que a analogia representa (`bridge`). Na frase do limite, se o guião não pedir outra cena, essa ação toca sozinha no mesmo sítio. Hoje só os balões a têm: viram a molécula de amoníaco. As outras cenas não têm uma contraparte 3D real que se possa desenhar no mesmo sítio.
- **Segunda ação.** A Balança de pratos ganhou «tirar o mesmo dos dois lados» (`subtract`), a Bancada de sandes «pôr à parte o que sobra» (`leftover`) e o Gás numa caixa «aquecer o gás» (`heat`). O modelo vê-as no catálogo. As ações que já existiam mantêm a pose final, e as três novas têm assinatura própria.
- **Falta:** a segunda ação nas restantes cenas de ação única (são 74, não 20); uma ponte analogia → realidade noutras cenas, que exige desenhar a contraparte; e uniformizar o nível de detalhe, que foi auditado (ver a revisão) mas não refeito.


### Segundas ações · terceira ronda

A segunda ação mostra o passo que a primeira deixa de fora. O valor que a cena ensina sai da fórmula da própria cena (`derive`), e os testes em `app/core/metaphors/secondActions.test.ts` comparam a animação com essa fórmula. As ações que já existiam mantêm a pose final.

- **Mola na mesa** · `heavier`: cai um segundo bloco igual e a oscilação abranda; o período cresce √2.
- **Bola num fio** · `faster`: a bola passa a andar ao dobro da velocidade, o fio não corta e a seta da tração cresce quatro vezes (m v² / r).
- **Onda na corda** · `higher`: o dobro da frequência à mesma velocidade, com o dobro das cristas na mesma corda.
- **Pares de dança** · `addReactant`: entram dois dançarinos do lado dos reagentes e forma-se um par novo (Le Chatelier).
- **Chave na fechadura** · `inhibitor`: um inibidor ocupa a fechadura e a chave pára antes; não sai produto.
- **Caixa de ovos** · `heavier`: a mesma dúzia de ovos mais pesados; a quantidade fica, a massa na balança duplica.
- **Duas bolas em queda** · `faster`: lançada ao dobro da velocidade, chega ao chão ao mesmo tempo e duas vezes mais longe; a bola esbatida guarda a primeira velocidade.
- **Esponja** · `overload`: caem cinco gotas; a esponja guarda as três primeiras e as outras ficam por cima (capacidade do tampão).
- **Carrinhos de choque** · `hotter`: mais quente, os carros encontram-se três vezes em vez de uma e param no mesmo sítio.
- **Máquina de funções** · `inverse`: o filme ao contrário; a saída entra, a entrada volta a sair e a roda gira ao contrário.
- **Frasco que duplica** · `linear`: ao lado do frasco, uma coluna que ganha N₀ por período, N₀ (1 + t/T), fica muito atrás.
- **Lupa na curva** · `secant`: sem lupa, uma secante por dois pontos vira a tangente quando o segundo ponto chega ao primeiro.
- **Crivo entre copos** · `flip`: mais soluto no copo da esquerda e a água volta para lá.
- **Bancas de mercado** · `demand`: a procura sobe 25 %, chegam mais dois clientes e o preço sobe para o novo equilíbrio da fórmula.
- **Tabuleiro de moedas** · `longer`: com o dobro da meia-vida, no mesmo tempo ficam mais moedas, N₀ 2^(−t/2T). O cartão da linha continua a mostrar o valor do exercício.
- **Máquina de venda** · `lowFrequency`: três moedas abaixo da frequência limiar, nenhuma aceite e nenhum rebuçado; mais luz não ajuda.
- **Engrenagens** · `stepDown`: as bobinas trocam, a roda pequena passa a ser a conduzida e gira Ns/Np vezes mais depressa (menos tensão, mais corrente).
- **Barco no rio** · `aimUpstream`: o motor aponta contra a corrente e o barco atravessa a direito, a √(vy² − vx²).
- **Passagem na serra** · `warm`: a serra fica igual (mesma Ea) e, com mais energia, três de quatro bolas passam; o catalisador baixa a serra, o calor levanta as bolas.


### Analogia → realidade · mais quatro pontes

Na frase do limite, quando o guião não pede outra cena, toca sozinha a ação marcada `bridge`, no mesmo sítio. Para além dos balões que viram a molécula:

- **Água nos canos** · `toCircuit`: os canos dão lugar a fios finos (com um intervalo na pilha), cada estrangulamento a uma resistência IEC (um retângulo) e a bomba às duas placas da pilha. Os medidores ficam, como amperímetro e voltímetro.
- **Gás numa caixa** · `toGraph`: a caixa dá lugar ao gráfico p–V; a isotérmica pV = constante aparece em pontos e um ponto desliza do volume inicial até ao do exercício, com a pressão a subir até ao P da cena.
- **Onda na corda** · `toGraph`: a corda pára onde a viagem acaba e afina até ser a curva y(x) naquele instante, com eixos e o λ entre duas cristas.
- **Balança de pratos** · `toEquation`: por cima da balança aparece a equação a x + b = c x + d com os valores do exercício (2x + 1 = x + 3).

Os testes verificam que a pressão final é a da cena, que o λ mede a distância entre duas cristas, que a equação se cumpre com o x da cena e que há uma resistência por estrangulamento.

### A analogia não desaparece por um pormenor do modelo (2026-12-21)

Nas lições de Cálculo do Dinis (reta tangente, conta-quilómetros) o modelo escolheu a analogia certa, mas nenhuma frase trazia cena: a validação deitava fora a cena inteira quando o modelo dava um valor que a app não confirma (por exemplo x = 1 sem ligação) ou uma peça com um nome que não existe. Agora:

- numa cena quantitativa, um valor não confirmado sai da cena e ela fica com os valores verificados; uma peça desconhecida passa a «nenhuma»; uma ação que não existe numa frase de analogia passa à primeira ação da cena;
- numa cena estrutural, uma estrutura não confirmada continua a não ser desenhada;
- uma frase de analogia sem cena (também nas lições já guardadas em cache) mostra a cena que já estava, ou a primeira ação.

### Registar localmente a revisão e a apresentação das analogias

Com LEARNLAYER_ANALOGY_DEBUG=1 no arranque, a app escreve analogies.jsonl na pasta de dados local. A chave liga pergunta, candidatas, versão, modelo, campos originais da resposta, revisão e cenas montadas. Em cache identifica a origem e não inventa uma resposta crua. O ficheiro contém enunciados, não roda automaticamente e pode ser apagado após o diagnóstico. Os dois excertos de docs/analogias/calculo reproduzem as lições locais em R1 com voz de sistema. Falta ligar os dados e os movimentos.

### Reconhecer os dados das duas fichas no texto extraído pelo PDF.js

Os testes guardam as quebras do PDF, incluindo índices e expoentes. As três questões de Cálculo e as doze aplicáveis da ficha geral chegam a R0, com resolução para as duas sequências de operações. O depósito converte litros por minuto para SI e restitui a unidade pedida. O hidrogénio usa hc da ficha quando indicado. A leitura é restrita às leis reconhecidas, não é um interpretador geral. Faltam os guiões e a reprodução sincronizada.

### Versão 17 da lição com fases do catálogo e intervalos narrados

Os guias são amostrados nas poses de cada ação. A versão da cache passou a 17 e a do catálogo a 8. A introdução continua em streaming, mas o bloco com cena aguarda a revisão. Só se desenha em R0 com três intervalos distintos. O jogador guarda a pose no fim do intervalo. Na cópia limpa passaram 3405 testes, lint, build e as verificações Rust. O acréscimo de JS e CSS é de 115 382 bytes gzip face a 33e0301. Faltam os guiões específicos, os gráficos e as gravações depois.

### Sincronizar as três lições de Cálculo com o gráfico e a resposta

Guiões validados em cinco frases, animação por intervalo, resultado calculado e gráficos ligados à lupa, ao velocímetro e à previsão. O contador já não revela a distância antes de a percorrer. Os seis vídeos, limites da leitura visual e registos estão em docs/analogias/calculo. Passaram 3409 testes, lint, build e Rust. Acréscimo de 117 991 bytes gzip. Falta levar a apresentação às oito cenas-modelo e fazer a transição até à resposta da página.

### Encenar oito analogias com a resolução e a experiência da mascote

O balde, canos, balões, balança, mola, mercado, patinadores e degraus ganharam cinco planos cada. A mola e a procura usam ações alternativas. O inglês reaproveita o catálogo sem duplicar 480 textos. A leitura sem legendas e os limites a reforçar estão em docs/analogias/modelos. Os testes passaram (3417, mais 12 ignorados), assim como lint, build e Rust. Acréscimo de 113 489 bytes gzip. Segue-se a seleção pelos exames de 2026.

### Adicionar oito guiões para temas das provas de 2026

Seleção local de oito temas de FQA, Matemática A e BG. Critério, vídeos, registos e limitações em docs/analogias/exames. As lições usam exercícios de demonstração e a cadeia animada respeita o comprimento confirmado. Passaram 3425 testes, lint, build e Rust. Acréscimo de 114 728 bytes gzip. Na janela completa a mascote ainda pode cobrir a resposta lateral.

### Validar as variantes e os intervalos antes da reprodução

A lição distingue circuitos em série e em paralelo, condensadores, moléculas com pares livres e saltos de absorção ou emissão. Frases silenciosas, intervalos ausentes e entradas antigas sem aprovação ficam sem movimento. Os testes cobrem o diagnóstico por frase e a identificação de moléculas inteiras. A validação verifica os dados e as ações, mas não compreende toda a fala livre.

### Ligar a legenda, as peças e a resposta e limitar os rastos 3D

A mascote deixa o painel desimpedido. A transferência depende de uma legenda ou caixa de resposta disponível e respeita a redução de movimento. A mola e o gráfico partilham a oscilação, com perda só no limite. Em R0, a mola pesada termina na fase calculada para a massa dupla, a separação dos patinadores respeita as massas, o nível do balde tem escala legível em litros e o bolo e a cadeia respeitam as contagens. Estas diferenças intencionais preservam as referências de pré-visualização em endpoints.json. A balança identifica a incógnita antes de retirar pesos. Os rastos só usam as chamadas de desenho que sobram. Falta comprovar a transição até à resposta no executável instalado.

### Rever as gravações e registar o custo dos 95 planos

O índice em docs/analogias/README.md reúne as 19 lições locais, 38 vídeos, 19 registos e listas de clareza. Os picos foram 33 526 triângulos, 60 chamadas de desenho e um acréscimo estimado de 116 265 bytes gzip. Passaram 3427 testes da app, lint, build e os 26 testes Rust. Custo de 0 USD. Ainda há cenas que precisam do painel para a leitura em três segundos e falta validar o percurso completo na instalação.

- Bolo às fatias: a soma parcial na etiqueta usa a vírgula decimal da língua (0,875 em vez de 0.875).

- Pontuação de cinco planos: quando o modelo acerta os quatro primeiros e pára na frase de limite, o quinto (o resultado) passa para a frase seguinte, em vez de a cena desaparecer toda (Taylor na ficha de Cálculo, 2026-12-21).

- A frase de limite pode estar no quarto plano ou no último (como o modelo a pôs na lição ao vivo de Taylor); tem de haver exatamente uma entre os cinco (2026-12-21).

### Pontuação de cinco planos tolerante (2026-12-21)

A regra «os cinco planos exatos ou nada» deitava fora lições ao vivo que estavam certas. Agora a app ajusta as frases encenadas pelo modelo à pontuação da cena: um passo em falta vai para a frase seguinte, passos seguidos da mesma ação juntam-se quando há menos frases, frases a mais mantêm a pose, a frase de limite pode estar em qualquer posição e um intervalo desviado é substituído pelo da pontuação. Só recusa quando o modelo encena menos de três momentos diferentes, usa só ações que a cena não tem, ou (cenas estruturais) uma estrutura que não se confirma. Uma imagem de limite só toca na frase de limite. O registo das analogias guarda as reparações em `review.repairs`. Teste: `scoreRepair.test.ts`, 10 mutações em cada uma das 19 lições de referência (antes 48 de 190 passavam, agora 190) e dois casos errados por lição que continuam recusados.

## Analogias 3D em estilo calmo (2026-12-21)

A pedido do Dinis («muito confusos, muitas animações, muito texto»), todas as cenas de analogia passam a seguir um único estilo, definido em `app/ui/metaphors/quiet.ts`:
- No ecrã ficam só a figura, a peça de que se está a falar (a única a azul) e uma linha com a frase dita. Nessa linha só fica azul a palavra que nomeia a peça.
- Saíram as etiquetas ao lado das peças e as suas linhas, a linha da palavra até à peça, o painel lateral (lista de correspondências, fórmulas, gráfico, nota riscada), as etiquetas a flutuar sobre as peças, o número que voava, a cópia esbatida da pose anterior, a órbita da câmara e a viragem de entrada.
- O contador do conta-quilómetros fica, porque faz parte do objeto.
- No último passo, o resultado (por exemplo «y = 2x − 1») aparece no fim da linha da frase.
- O anel de foco ficou mais fino. A câmara faz no máximo uma aproximação suave, só no terceiro plano.
- O leitor de ecrã continua a receber a correspondência completa pelo `aria-label`. O alto contraste mantém a frase a branco sobre preto e sublinha o resultado.
- `quiet.test.ts` confirma, nas 19 cenas integradas e numa amostra das outras, que nenhuma etiqueta é desenhada em nenhum momento.
- Para comparar: `?demo=metaphors&score=<id>` reproduz uma lição de referência, e `&loud=1` repõe o estilo antigo. Os vídeos estão em `docs/analogias/simples/`.
- O teste passou a correr nas 91 cenas do catálogo, com todas as variantes e cada peça em foco. Encontrou 26 cenas com partes a azul forte sem nenhuma peça em foco. Agora, sem foco, o azul fica no tom pálido (`quiet.blueOnlyOnFocus`), e o azul forte aparece só na peça de que se fala.
- Curvas pontilhadas mais leves: em Taylor, na lupa e na folha de gráficos, as curvas feitas de bolinhas muito juntas passam a mostrar uma bolinha sim, outra não (sempre com a primeira e a última). As poses não mudam. A lista está em `quiet.curves`. As filas em que o número conta (bactérias, ovos, moedas) nunca são desbastadas.
- Sinal do limite da analogia: na frase em que a analogia deixa de servir, o anel à volta da peça fica tracejado, pode abranger a peça inteira (o cano, a pista) e, se a frase não nomear nenhuma peça, rodeia a última de que se falou (`quiet.limitSign`). Fotogramas por plano, antes e depois, em `docs/analogias/simples/planos-*.jpg`.
- Revi a bola na paisagem, os balões, o mercado e os degraus. Não mudei as figuras: com o estilo calmo e o azul só na peça em foco, já se leem. No mercado ficam os cinco compradores e nos degraus os seis níveis, porque o número faz parte do conceito.
- Só as 19 cenas integradas são oferecidas ao modelo (`app/core/metaphors/integrated.ts`). As outras 72 não aparecem aos alunos até terem guião de cinco planos, lição de referência e resultado.

O teste do estilo calmo compara todos os identificadores com os do seletor. As referências conferem os intervalos e os resultados derivados. Uma peça temporária invisível já não impede o realce da peça principal. Seguem-se os lotes por disciplina.

Lote 1 · rope-wave e particle-box-gas passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 70 cenas sem guião.

Lote 1 · coin-flip-decay e vending-machine-photoelectric passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 68 cenas sem guião.

Lote 1 · two-balls-drop e ball-on-string passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 66 cenas sem guião.

Lote 1 · gears-transformer e dodgem-collisions passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 64 cenas sem guião.

Lote 2 · egg-carton-mole e sandwich-limiting passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 62 cenas sem guião.

Lote 2 · sponge-buffer e mountain-pass-activation passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 60 cenas sem guião.

Lote 2 · hand-off-redox e orbital-hotel passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 58 cenas sem guião.

Lote 2 · duck-doppler e spinning-skater passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 56 cenas sem guião.

O painel de comparação só é compilado em desenvolvimento. A versão distribuída conserva o resultado na frase e poupa cerca de 2 kB gzip. O efeito de desenho acompanha a ação e a duração. Faltam sete lotes.

Lote 3 · bus-brake-inertia e piston-ac passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 54 cenas sem guião.

Lote 3 · flywheel-inductor e dance-floor-heat passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 52 cenas sem guião.

Lote 3 · magnets-bonds e full-bus-saturation passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 50 cenas sem guião.

Lote 3 · doubling-jar e galton-board passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 48 cenas sem guião.

Lote 4 · marble-bag e function-machine passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 46 cenas sem guião.

Lote 4 · door-walker-limit e stairs-slope passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 44 cenas sem guião.

Lote 4 · bread-slices-volume e graph-sheet-moves passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 42 cenas sem guião.

Lote 4 · river-boat-vectors e paper-fold-mirror passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 40 cenas sem guião.

Lote 5 · dominoes-induction e garden-paths-tree passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 38 cenas sem guião.

Lote 5 · sun-shadow-projection e bike-wheel-valve passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 36 cenas sem guião.

Lote 5 · hiking-map e trail-on-hill passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 34 cenas sem guião.

Lote 5 · cart-in-wind e rubber-grid passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 32 cenas sem guião.

O modo calmo deixa de construir uma segunda cena para a pose esbatida. Etiquetas, linhas de chamada e transporte de valores ficam reservados à comparação local em desenvolvimento. A rotação e a descrição acessível mantêm-se. Restam quatro lotes.

Lote 6 · paddle-wheel e rain-net passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 30 cenas sem guião.

Lote 6 · lock-key-enzyme e zipper-dna passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 28 cenas sem guião.

Lote 6 · card-decks-meiosis e sieve-osmosis passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 26 cenas sem guião.

Lote 6 · relay-neuron e trophic-relay-energy passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 24 cenas sem guião.

O teste do fecho renderiza as respostas em português e inglês. Recusa resultados vazios, chaves por traduzir, valores indefinidos e pontos decimais em quantidades portuguesas. Faltam os três últimos lotes.

Lote 7 · cell-factory e security-immune passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 22 cenas sem guião.

Lote 7 · car-greenhouse e newspaper-pile-strata passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 20 cenas sem guião.

Lote 7 · soup-convection-plates e labeled-boxes-variables passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 18 cenas sem guião.

Lote 7 · light-switches-logic e lockers-hash passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 16 cenas sem guião.

Lote 8 · phone-book-binary e recipe-algorithm passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 14 cenas sem guião.

Lote 8 · restaurant-queue e road-map-graph passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 12 cenas sem guião.

Lote 8 · russian-dolls-recursion e train-cars-linked-list passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 10 cenas sem guião.

Lote 8 · circular-flow-pipes passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 9 cenas sem guião.

O painel comparativo e a linha entre palavra e peça ficam na demonstração de desenvolvimento. A versão distribuída conserva o estilo calmo e ganha espaço para o último lote. Faltam nove guiões.

Lote 9 · one-oven-bakery e rubber-band-elasticity passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 7 cenas sem guião.

Lote 9 · bridge-argument e courtroom passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 5 cenas sem guião.

Lote 9 · nested-boxes-classes e drumbeat-meter passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Ficam 3 cenas sem guião.

Lote 9 · house-argumentative-text e river-causes-history passam a ter cinco planos, limite e resposta na frase final. A seleção inclui as referências verificadas. Fica uma cena sem guião.

O tabuleiro de Galton, a montagem das sandes e o frasco recusam dados incompatíveis com as peças disponíveis. Os testes cobrem os três casos. Falta o contador binário.

As variantes de fluxo, de fila e de inibição ganharam planos próprios. O fecho distingue operações lógicas, extremos, decaimento em massa e frequência abaixo do limiar. Fica por representar o transporte binário.

Fecho dos nove lotes em docs/RELATORIO-CODEX-ANALOGIAS-CENAS.md. Há 90 referências e 71 vídeos novos. Faltam o contador binário e a avaliação com voz real.
- Onda na corda: a última frase da lição de referência passa a dizer a velocidade («A velocidade é comprimento de onda vezes frequência.»), que é o resultado mostrado (v = 10 m/s).
- Analogias (2026-12-21): as cenas de estrutura (fila, grafo, recursão, ADN…) voltam a passar pela verificação dos invariantes e pela fórmula da cena, com os valores por defeito onde o enunciado não dá números. O resultado final mostra «p³» (não «p^3»), «10 sílabas métricas» e o sinal menos tipográfico. A bola no fio e a fábrica da célula fecham com a frase da grandeza mostrada. Um teste novo exige que, quando a última frase nomeia uma grandeza (velocidade, população, período, corrente…), o resultado mostrado seja essa grandeza.
- Analogias (2026-12-21, revisão das cenas novas): nas cenas em que as peças se conhecem por uma letra ou número (fila do restaurante, lista ligada, ADN, quadro de Punnett, estratos, proteína, pesquisa binária, tabela de dispersão) essa marca volta a aparecer, pequena e em cima da peça, como o contador do conta-quilómetros (`quiet.tags`); números com unidades continuam fora. A fechadura aperta-se à volta da chave na frase do limite (encaixe induzido), no tribunal a prova é posta na bancada e levada à balança, que só inclina quando ela pousa, e na osmose o soluto bate na rede antes de a água atravessar. A osmose deixou de ser oferecida (`integrated.ts`, `withheld`): sem a frase, a imagem não se lê; a lição de referência ficou em `fixtures/withheld/`.
- Analogias (2026-12-21): deixa de haver anel à volta da peça de que se fala, nem o tracejado do limite (`quiet.ring`, `quiet.limitSign`); a peça a azul é o único destaque, como pediu o Dinis.
- Analogias (2026-12-21, primeiras 25 cenas): a lição só oferece as 25 cenas de `launched` (`integrated.ts`); as outras 64 com guião continuam no catálogo e na demonstração. O azul passa a cair na peça de que a frase fala (`core/metaphors/pointer.ts`): a peça inteira, ou só a parte certa dela (a peça seguinte do dominó, a barra de k, a água e não o balde). Na legenda ficam azuis o nome da peça («saco») e o que ela representa («incógnita»). A figura enche a moldura sem cortes, a legenda cresceu (17 a 24 px, pode ocupar duas linhas), a câmara fica quase de frente onde o nível importa (balança, queda, gráficos), há um só chão para as sombras e a aula usa um único contexto WebGL. Corrigidas: balança (os pesos valem x, o limite passa a ser os pesos negativos), autocarro cheio (o último passageiro fica mesmo de fora), saco (transparente, com as bolas dentro), baldes tróficos, roda (o arco da válvula), jornais. Falta: ouvir com a voz final em Windows e Mac, mostrar a alunos e rever as 64 cenas desligadas.
- Analogias (2026-12-22, todas ligadas e vistas em aulas reais): a lição passa a oferecer as 90 cenas com guião (`integrated.ts`), e não só as primeiras 25. Cada uma foi pedida ao modelo da app com um exercício verdadeiro, lida frase a frase contra a imagem e corrigida. Mudou:
  - **Escolha.** Os temas e as palavras que chamam cada cena foram alargados e pesados (`selection.ts`, `intent.ts`); uma equação com «x = 0» já não chama a balança.
  - **Números.** A cena só mostra valores do exercício quando algum resultado dela está escrito na resolução (`confirmedBySolution`, que aceita outra potência de dez, «√3/2» e «8/5»). Sem isso mostra a ideia, sem letras nem números do exercício (nível R1 com `idea`). Quando o exemplo da própria cena seria falso para o exercício (uma molécula, uma ocupação de orbitais, uma velocidade que desce num mostrador que só sobe), não aparece (`contradicts`). Num recuo («um canhão dispara a 200 m/s») a velocidade é a do segundo corpo (`firstSpeed`); num transformador abaixador a roda grande é o primário (`example`).
  - **Só a ideia (`state.idea`).** Sem valores confirmados, a cena não escreve resultado, número nem nome das peças (antes a última frase podia acabar em «I = undefined» e o conta-quilómetros mostrava os metros do exemplo), e a fila do restaurante anda com três pessoas sem nome. Vê-se com `?demo=metaphors&stills=1&idea=1&score=<id>`.
  - **Frases.** O modelo recebe, por cena, a descrição de cada plano com «N» no lugar do que depende do exemplo (`shots.ts`), para não copiar números nem comparações que não são do exercício. As lições de referência foram reescritas com o que a imagem mostra.
  - **Palavras a azul.** Só palavras inteiras; os nomes curtos exigem o acento («nó» não acende em «no») e «a», «e», «o» nunca são tomados por símbolos.
  - **Analogia pedida por voz sem a resolução aberta.** «Dá-me uma analogia», com Control + Option, abre a cena 3D (`lessonIdea.ts`, `explainDoubt`). O pedido não leva a resolução, e a aula não faz contas nem diz o resultado. Se nenhuma cena servir, responde a voz. As outras perguntas continuam na voz.
  - **Aula fraca com o segundo modelo em baixo.** Se a primeira aula salta um passo e o Sonnet falha, toca a primeira em vez de se perder (`mascotLessonProvider.ts`).
  - **Limites conhecidos.** A previsão de Taylor só existe para exponencial e seno. Balões (VSEPR), hotel de orbitais e sandes (reagente limitante) não aparecem antes da resolução, porque a imagem é a resposta. Português, línguas e História só entram a pedido.

## Analogias 3D nas aulas reais (2026-12-22)

Medido antes: em 25 perguntas escritas como nos exames, 10 nunca ofereciam a sua cena; e das 11 lições reais guardadas em que o modelo escolheu uma cena, só 2 chegaram a mostrá-la.

- **Escolha da cena** (`core/metaphors/cues.ts`, `selection.ts`): além dos nomes do tema, a app reconhece a forma como a pergunta é escrita («lança-se uma moeda 8 vezes», «duplica de 20 em 20 minutos», 5x + 2 = 2x + 14). «Despreze a resistência do ar» deixou de contar como tema. As 25 perguntas ficam em `fixtures/examWording.json` e `examWording.test.ts`.
- **Cena sem números** (`illustration.ts`): quando a app não consegue confirmar os valores, mas a imagem é verdadeira para o exercício (duas resistências em paralelo, uma fonte que se aproxima), a cena passa na mesma, sem valores escritos. Se um valor contradiz a resolução, ou se a imagem seria falsa (tanque a esvaziar, estratos invertidos, mais de três resistências), não aparece.
- **Pedir uma analogia** (`intent.ts`): reconhece «analogias», «metáfora», «do dia a dia», «em 3D», «é como se fosse» e outras formas. «Compara os dois resultados» não conta como pedido.
- **Antes de abrir a resolução** (`LessonUI.explainDoubt`, `lessonIdea.ts`): um pedido de analogia por voz mostra a cena da ideia. A mensagem ao modelo leva só a pergunta, sem a resolução, e proíbe dizer a resposta. Sem cena para o tema, responde a voz, como antes.
- **Cena pedida que não veio** (`LessonRequests.missesScene`): se o aluno pediu uma analogia, havia uma cena e a resposta não a traz, a app pergunta ao modelo de recurso antes de começar a falar.
- **Lição v18** (`mascotLessonPromptV18.ts`): usa a cena do catálogo quando a analogia é pedida. A mascote já não pede ao aluno que preveja, nem muda um valor do exercício.
- **Cenas corrigidas**: dominós (encostam sem se atravessarem), ponte (assenta nos pilares), chave e fechadura (a chave entra pelo buraco), bonecas (separadas e no mesmo chão), balde (vê-se a água a sair), cadeia trófica (a energia passa de balde em balde), catalisador (a bola atravessa a passagem mais baixa), degraus (a seta do avanço fica fora da escada). A placa de Galton desenha 3 a 8 filas, as do exercício.

- **Resultados à vista**: sem valores confirmados, ou antes de a resolução estar aberta, a cena não escreve nenhum resultado (`MetaphorState.idea`).
- **Comparação com a resolução** (`invariants.ts`): lê o resultado de cada linha, não o primeiro número da fórmula (em «T = 2π√(m/k)» lia 2), e aceita valores arredondados (0,31 em vez de 0,314).
- **Transformador e placa de Galton**: a roda maior é sempre a do lado com mais espiras, e a bola cai na coluna que a pergunta pede.
- **Valores lidos do enunciado** (`binding.ts`): aceita o número citado sem a unidade, a unidade por extenso («0,80 metros») e o nome copiado com a unidade («source(m/s)»). Um depósito em litros é convertido para os metros cúbicos da cena e a legenda mostra a unidade do exercício.
- **Guião da lição (v18)**: não supõe casos diferentes («e se fosse o dobro?») nem diz um valor errado para depois o corrigir em voz alta.
- **O que cada movimento significa** (`meanings.ts`): o modelo recebe, com cada uma das primeiras 25 cenas, uma frase com o significado. Numa aula real tinha dito que a tensão do transformador é como a velocidade da roda, quando a velocidade é a corrente.
- **Lição que se perdia** (`modelClient.ts`, `mascotLessonProvider.ts`): quando o modelo de recurso recusa o esquema através do servidor, a app repete o pedido com o esquema descrito no texto. Se o recurso falhar, fica a primeira lição, se servia.

As duas revisões (as 90 cenas e as correções das primeiras 25) estão juntas desde 2026-12-22: as 90 cenas com guião são oferecidas nas aulas.

## Quando aparece uma analogia (2026-12-24)

Medido antes, com 67 perguntas novas: a cena certa era oferecida em 36 das 43 que a deviam ter, e 3 das 24 que não a deviam ter recebiam uma. Em 165 alíneas já resolvidas, cerca de 34 só recebiam cenas sem relação. Depois: 43 de 43 e 0 de 24. As perguntas, com mais 30, ficam em `fixtures/whenOffered.json` e `whenOffered.test.ts`. Isto mede a oferta da app, não a escolha do modelo.

- **A resolução conta pelos títulos** (`selection.ts`, `headings`): uma cena que só uma nota da resolução nomeia («there is no resistance», «the speed doubles») já não é oferecida. Contam a pergunta, a dúvida, o tema, o que é pedido e os títulos dos passos.
- **Texto de grupo**: num enunciado longo, uma cena que a resolução da alínea nunca nomeia pertence a outra alínea e sai.
- **Palavras soltas**: «em série» deixou de valer por «série», e «f o g» por um f ao lado de um g. As letras e os símbolos (Ω, u·v, p ∧ q) leem-se na fórmula.
- **Nunca oferecidas**: a balança numa equação com quadrado, raiz, seno ou logaritmo ou numa equação diferencial; o frasco que duplica em código; o balde em perguntas de pH; o círculo trigonométrico em derivadas e integrais; a grelha na exponencial de matrizes.
- **Passam a ser oferecidas** (`cues.ts`): contagens («de quantas maneiras»), extrações «sem os repor», seno com o quadrante dado, complexos na forma exponencial, condução de calor, espécie que «se oxida», formalização de argumentos, limites laterais e volumes de revolução.
- **Ao vivo** (12 perguntas com o modelo real, aulas em inglês): nas 9 que deviam ter analogia, 7 aulas trouxeram a cena certa. No seno com o quadrante dado o modelo recusou a cena, por o catálogo a excluir das identidades trigonométricas; nos pares de sapatos escolheu-a, mas a app não a desenhou, porque não confirma a estrutura. As 3 que não deviam ter ficaram sem nenhuma.
- **Falta**: esses dois casos, e uma amostra ao vivo maior em português.

## Correções do teste da 0.1.4 (2026-12-30)

- **Perguntas sobre um texto** (`pdfQuestionRead.supportText`, `Stage.tsx`): o poema ou excerto passa a ir com a pergunta. A app já o lia, mas o ecrã nunca o entregava. Procura-o até três páginas atrás, em português, inglês e francês, sem as perguntas do meio, e não o envia quando a pergunta traz o seu próprio texto ou começa um grupo novo.
- **Valores no gráfico** (`functionGraph.ts`): o valor de uma expressão maior («F(4) − F(0) = 4² − 0²») já não é escrito como se fosse de F(0). Um valor que a curva não tem nesse ponto também não é escrito.
- **Lição v19** (`mascotLesson.ts`, `mascotLessonPromptV18.ts`): a mascote nunca risca uma linha certa da resolução, e só diz a que leva um erro depois de o confirmar.
- **Letras gregas** (`spaceFigure.ts`): um plano a que o modelo chama «alpha» aparece como α.
- **Falta:** ver as três correções na app com respostas novas do modelo.

## Correções da 0.1.5 (2026-12-31)

- **Um só sinal no ângulo dos balões** (`anchors.ts`, `LessonBoard.tsx`, `MetaphorCanvas.tsx`): na analogia da geometria molecular, a legenda e o quadro escreviam dois sinais seguidos antes do ângulo («θ = ≈ 90°»), porque o valor já trazia «≈».
- **Falta:** ver a legenda na app.
