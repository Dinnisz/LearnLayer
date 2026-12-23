# Metáforas 3D da mascote

## Fase 0 · 20 de dezembro de 2026

Ramo `feat/metaphor-library-3d` a partir de `33e0301`. O build de referência contém Three.js no módulo assíncrono SolidCanvas (544,29 kB, 135,58 kB gzip). Overlay ocupa 13,24 kB gzip. Não encontrei a pasta explicacoes-3d. A referência visual disponível é SolidCanvas e a descrição da secção 9.

1. Definir o catálogo de dados, índice e adereços em core/metaphors. Montar a galeria DEV em overlay/main.tsx.
2. Implementar os três modelos iniciais, reaproveitar Figure3DFraming.distance, beginTurn, continueTurn e draggedView, medir geometrias e libertação.
3. Integrar a seleção e a v16 em lessonRequest, LessonRequests.key/userText/sanitize, LessonStreamReader, decodeBeat e MascotLessons. Validar também a resposta completa. Abrir PR em rascunho.
4. Ligar LessonPlayer, useRaisedBeat, SideFigures, RaisableFigure e GuideSpots.setLesson. Testar a lição gravada, Esc e reposição.
5. Construir as quatro ondas por disciplina com CircuitSolver, divergenceCurl, molecularAngle, surfaceDifferential, parseExpression e evaluate. Medir a cobertura.
6. Verificar acessibilidade, custo, documentação, revisão e CI Windows.

Próximo passo da fase 1 — adereços e galeria. A validação usa uma cópia dos ficheiros do índice, sem modificar ficheiros locais alheios. O teste local não seguido zzprobe procura um PDF numa pasta diferente e falha também no Prettier.

## Referências previstas por metáfora

| Id | Área | Fonte a consultar |
|---|---|---|
| water-circuit | physics | OpenStax University Physics 1–3 |
| restaurant-queue | computing | Morin, Open Data Structures / OpenStax Introduction to Computer Science e MIT 2.810 |
| bucket-rate | math | OpenStax Precalculus 2e, Introductory Statistics |
| ball-landscape | physics | OpenStax University Physics 1–3 |
| paddle-wheel | calculus | OpenStax Calculus 1–3 |
| rain-net | calculus | OpenStax Calculus 1–3 |
| balloons-vsepr | chemistry | OpenStax Chemistry 2e |
| energy-stairs | physics | OpenStax University Physics 1–3 |
| balance-scale | math | OpenStax Precalculus 2e, Introductory Statistics |
| function-machine | math | OpenStax Precalculus 2e, Introductory Statistics |
| graph-sheet-moves | math | OpenStax Precalculus 2e, Introductory Statistics |
| bike-wheel-valve | math | OpenStax Precalculus 2e, Introductory Statistics |
| doubling-jar | math | OpenStax Precalculus 2e, Introductory Statistics |
| dominoes-induction | math | OpenStax Precalculus 2e, Introductory Statistics |
| half-cake-series | math | OpenStax Precalculus 2e, Introductory Statistics |
| garden-paths-tree | math | OpenStax Precalculus 2e, Introductory Statistics |
| marble-bag | math | OpenStax Precalculus 2e, Introductory Statistics |
| galton-board | math | OpenStax Precalculus 2e, Introductory Statistics |
| paper-fold-mirror | math | OpenStax Precalculus 2e, Introductory Statistics |
| river-boat-vectors | math | OpenStax Precalculus 2e, Introductory Statistics |
| sun-shadow-projection | math | OpenStax Precalculus 2e, Introductory Statistics |
| turntable-zoom-complex | math | OpenStax Precalculus 2e, Introductory Statistics |
| door-walker-limit | math | OpenStax Precalculus 2e, Introductory Statistics |
| stairs-slope | math | OpenStax Precalculus 2e, Introductory Statistics |
| speedometer-odometer | calculus | OpenStax Calculus 1–3 |
| zoom-lens-tangent | calculus | OpenStax Calculus 1–3 |
| bread-slices-volume | calculus | OpenStax Calculus 1–3 |
| hiking-map | calculus | OpenStax Calculus 1–3 |
| rubber-grid | calculus | OpenStax Calculus 1–3 |
| trail-on-hill | calculus | OpenStax Calculus 1–3 |
| car-prediction-taylor | calculus | OpenStax Calculus 1–3 |
| cart-in-wind | calculus | OpenStax Calculus 1–3 |
| spring-mass | physics | OpenStax University Physics 1–3 |
| rope-wave | physics | OpenStax University Physics 1–3 |
| duck-doppler | physics | OpenStax University Physics 1–3 |
| ice-skaters-push | physics | OpenStax University Physics 1–3 |
| spinning-skater | physics | OpenStax University Physics 1–3 |
| bus-brake-inertia | physics | OpenStax University Physics 1–3 |
| ball-on-string | physics | OpenStax University Physics 1–3 |
| two-balls-drop | physics | OpenStax University Physics 1–3 |
| dance-floor-heat | physics | OpenStax University Physics 1–3 |
| particle-box-gas | physics | OpenStax University Physics 1–3 |
| flywheel-inductor | physics | OpenStax University Physics 1–3 |
| marching-band-refraction | physics | OpenStax University Physics 1–3 |
| vending-machine-photoelectric | physics | OpenStax University Physics 1–3 |
| coin-flip-decay | physics | OpenStax University Physics 1–3 |
| gears-transformer | physics | OpenStax University Physics 1–3 |
| piston-ac | physics | OpenStax University Physics 1–3 |
| dance-couples-equilibrium | chemistry | OpenStax Chemistry 2e |
| mountain-pass-activation | chemistry | OpenStax Chemistry 2e |
| orbital-hotel | chemistry | OpenStax Chemistry 2e |
| sandwich-limiting | chemistry | OpenStax Chemistry 2e |
| egg-carton-mole | chemistry | OpenStax Chemistry 2e |
| sponge-buffer | chemistry | OpenStax Chemistry 2e |
| hand-off-redox | chemistry | OpenStax Chemistry 2e |
| magnets-bonds | chemistry | OpenStax Chemistry 2e |
| full-bus-saturation | chemistry | OpenStax Chemistry 2e |
| dodgem-collisions | chemistry | OpenStax Chemistry 2e |
| cell-factory | biology | OpenStax Biology 2e |
| zipper-dna | biology | OpenStax Biology 2e |
| recipe-photocopy-protein | biology | OpenStax Biology 2e |
| lock-key-enzyme | biology | OpenStax Biology 2e |
| relay-neuron | biology | OpenStax Biology 2e |
| security-immune | biology | OpenStax Biology 2e |
| two-pumps-circulation | biology | OpenStax Biology 2e |
| sieve-osmosis | biology | OpenStax Biology 2e |
| card-decks-meiosis | biology | OpenStax Biology 2e |
| trophic-relay-energy | biology | OpenStax Biology 2e |
| soup-convection-plates | geology | Earle, Physical Geology 2e |
| newspaper-pile-strata | geology | Earle, Physical Geology 2e |
| car-greenhouse | geology | Earle, Physical Geology 2e |
| recycling-rock-cycle | geology | Earle, Physical Geology 2e |
| labeled-boxes-variables | computing | Morin, Open Data Structures / OpenStax Introduction to Computer Science |
| russian-dolls-recursion | computing | Morin, Open Data Structures / OpenStax Introduction to Computer Science |
| phone-book-binary | computing | Morin, Open Data Structures / OpenStax Introduction to Computer Science |
| lockers-hash | computing | Morin, Open Data Structures / OpenStax Introduction to Computer Science |
| train-cars-linked-list | computing | Morin, Open Data Structures / OpenStax Introduction to Computer Science |
| road-map-graph | computing | Morin, Open Data Structures / OpenStax Introduction to Computer Science |
| recipe-algorithm | computing | Morin, Open Data Structures / OpenStax Introduction to Computer Science |
| light-switches-logic | computing | Morin, Open Data Structures / OpenStax Introduction to Computer Science |
| odometer-binary | computing | Morin, Open Data Structures / OpenStax Introduction to Computer Science |
| bridge-argument | logic | OpenStax Introduction to Philosophy, cap. 5 |
| nested-boxes-classes | logic | OpenStax Introduction to Philosophy, cap. 5 |
| courtroom | logic | OpenStax Introduction to Philosophy, cap. 5 |
| market-stalls | economics | OpenStax Principles of Economics 3e |
| one-oven-bakery | economics | OpenStax Principles of Economics 3e |
| rubber-band-elasticity | economics | OpenStax Principles of Economics 3e |
| circular-flow-pipes | economics | OpenStax Principles of Economics 3e |
| house-argumentative-text | text | OpenStax Writing Guide / IAVE Português e História |
| river-causes-history | text | OpenStax Writing Guide / IAVE Português e História |
| drumbeat-meter | text | OpenStax Writing Guide / IAVE Português e História |

## Fase 1 · Galeria

59 adereços, primitivas, materiais e galeria DEV. Testes dos adereços e do registo. [Cinco vistas](capturas-metaforas/fase-1/LEIA-ME.md). Seguem-se os três primeiros modelos e os testes do motor em Node.

## Fase 2 · Três primeiras cenas

[199 capturas em nove folhas](capturas-metaforas/fase-2/LEIA-ME.md). Galeria, motor e testes das três cenas, 10 variantes. A seguir, v16 e recuos R0–R2.

## 20 de dezembro · Revisão das fases 1 e 2 antes de retomar a 3

O documento de referência passa a ser docs/PROMPT-ASTRA-BIBLIOTECA-3D.md. O anexo usado desde a fase 0 já continha as 8 fichas-modelo e as 83 compactas, os adereços, os níveis Q/E/I, o índice de conceitos, a cobertura, as fotografias e o plano em dez fases após a leitura. O limite de código já era de 120 kB gzip. A comparação integral dos dois ficheiros mostra alterações nas secções 0.2, 9, 10, 12 e 14. O orçamento sobe de 40 000 para 80 000 triângulos. Mantêm-se 60 chamadas de desenho e 400 partículas. O acabamento passa a incluir materiais físicos, ambiente partilhado, ACES, contraluz, cantos boleados, biséis, sombras de contacto e figuras articuladas.

O pedido posterior acrescenta estados neutro e em foco, revisão das silhuetas e das legendas, separação do grafo e do aro, restrições à câmara, alterações às três cenas e uma seleção mais curta de fotografias. O ramo mantém os commits das fases 0 a 2. A implementação parcial da v16 foi guardada à parte para os commits visuais não a incluírem. A seguir vêm a fase 3 (v16), a 4 (palco), as ondas 5 a 8, a fase 9 (acessibilidade e desempenho) e a 10 (entrega). Os três ficheiros de referência ficam fora do Git.

Revisões concluídas. [Adereços e escala](capturas-metaforas/fase-1-revisao/LEIA-ME.md) e [dez variantes e comparações](capturas-metaforas/fase-2-revisao/LEIA-ME.md). Fase atual 3. Retomar a v16 e os testes de recuo.

## Fase 3 · Escolha e validação

Esquema e prompt v16, índice de gatilhos, preferência, cache, validação de dados e [três recuos](capturas-metaforas/fase-3/LEIA-ME.md). Testes, lint e build passam na cópia limpa. Próximo passo — palco e reprodução com a lição gravada.

## Fase 4 · Palco

[Reprodução com dados locais](capturas-metaforas/fase-4/LEIA-ME.md), encerramento pelo Esc e regresso no fim. A narração foi simulada. PR #109 em rascunho. Segue-se a fase 5, Física e Química.

## Revisão da fase 4 antes da onda A

[Seis comparações da lição](capturas-metaforas/fase-4-revisao/LEIA-ME.md). A cópia da secção 9 no disco ainda indicava uma fita e um cartão. Segui as indicações mais recentes do Dinis. O palco passou a usar a camada da figura sem caixa, texto do passo ou limite por baixo, três rótulos, mapa completo acessível e espaço para a mascote. Na saída a cena desvanece no próprio lugar. Corrigido o troço de cano junto ao medidor. Segue-se a fase 5.

## Fase 5 · Física e Química

[31 cenas e respetivas limitações](capturas-metaforas/fase-5/LEIA-ME.md), 34 no catálogo. Verificações de conservação, rotacional, fluxo, ângulos, Balmer e quociente de equilíbrio. Início dos exemplos independentes para cobertura. Segue-se a fase 6.

## Fase 6 · Matemática e Cálculo

[24 novas cenas](capturas-metaforas/fase-6/LEIA-ME.md), 58 no catálogo. Casos de cobertura, variantes para potencial elétrico e validação adicional de relações. Próxima fase, Programação, Lógica e Economia.

## Fase 7 · Programação, Lógica e Economia

[16 cenas e quatro estados da fila](capturas-metaforas/fase-7/LEIA-ME.md). 74 metáforas registadas. Próxima fase, Biologia, Geologia, texto e relatório de cobertura.

## Fase 8 · Biologia, Geologia e texto

[Últimas 17 cenas](capturas-metaforas/fase-8/LEIA-ME.md). Catálogo com 91 entradas e 123 combinações de cena e variante. [Cobertura da amostra](METAFORAS-3D-COBERTURA.md). Segue-se a fase 9, com a verificação de acessibilidade e desempenho.

## Fase 9 · Acessibilidade e desempenho

[Seis cenas em quatro modos e perfil](capturas-metaforas/fase-9/LEIA-ME.md). Verificadas 123 variantes em três modos, a lição local e a saída com Esc. O primeiro desenho demorou 40,1 a 112,5 ms no ensaio da galeria com SwiftShader. Falta confirmar em Windows com gráfica integrada. A fase seguinte reúne as 91 cenas e a documentação para revisão.

## Fase 10 · Documentação e entrega

[Catálogo e guia](METAFORAS-3D.md) com 48 cenas quantitativas, 22 estruturais e 21 ilustrativas. [As 91 em quatro modos](capturas-metaforas/fase-10/LEIA-ME.md) e medição em Apple M4. O build acrescenta aproximadamente 107,93 kB gzip. Passaram o lint, o build e 3 336 testes na cópia limpa. O perfil predefinido de uma cena de Cálculo exige confirmação para se verem os valores. Corrigiram-se dois limites truncados em português e inglês.

O estado de integração e revisão fica no [PR 109](https://github.com/Dinnisz/LearnLayer/pull/109). A validação local usa a lição gravada sem pedidos pagos. Continuam por verificar a experiência com leitor de ecrã e a apresentação física em Windows. A revisão cabe ao Dinis. O ramo não é fundido automaticamente.

### Verificação da fase 10 com as preferências do sistema

[Antes e depois em duas larguras](capturas-metaforas/fase-10/cores-forcadas.png). Numa lição com cores forçadas e movimento reduzido, o contador passou de 76 desenhos ao fim de 1,2 s para dois no arranque, mantendo-se nos dois durante a narração. A perda do contexto WebGL passou para o poster sem perder a descrição em inglês. Esc fechou a cena e o foco do teclado manteve-se fora dela. Em 91 ensaios com gráfica Apple M4, o segundo pedido de animação ocorreu entre 23,5 e 67,9 ms após o sinal.

### Correção após a fase 10 — lição do NH₃

[Foto do passo dos 107°](capturas-metaforas/nh3/licao-nh3.png). Na reprodução local da pergunta, a resolução menciona primeiro os 109,5° ideais. A cena passa em R0, mantém os dois passos com valores e mostra três balões de ligação e um de par livre. O catálogo passou à versão 7 para evitar reutilizar a validação anterior em cache. O registo em DEV conserva a resposta crua em `script.rawResponse`.

A revisão dos outros casos incluiu a ocupação do subnível p, os resultados da meiose, a ordem dos estratos, a contagem de sílabas métricas e a pesquisa binária. Os testes medem também o arco das sete variantes VSEPR. A lição dos canos manteve a corrente de 6 A. Os dois ensaios usaram respostas locais, sem chamadas pagas.

Na cópia dos ficheiros do ramo passaram 3 347 testes, com 12 ignorados. Lint e build passaram. O acréscimo face a 33e0301 é de cerca de 107,57 kB gzip em JavaScript e CSS. O JavaScript de produção não contém o campo `rawResponse`.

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

### Verificação da animação das 91 cenas

[Galeria com pesquisa](capturas-metaforas/movimento/index.html) · [Lição completa na aplicação](capturas-metaforas/movimento/NH3-aplicacao.mp4) · [Base](capturas-metaforas/movimento/base/LEIA-ME.md) · [A](capturas-metaforas/movimento/A/LEIA-ME.md) · [B](capturas-metaforas/movimento/B/LEIA-ME.md) · [C](capturas-metaforas/movimento/C/LEIA-ME.md) · [D](capturas-metaforas/movimento/D/LEIA-ME.md)

- A correção do amoníaco já integrava a referência a886d85b. As 91 cenas receberam a base e 87 tiveram alterações próprias. As engrenagens, a onda na corda, o percurso no relevo e a circulação com duas bombas mantiveram as sequências originais.
- As quatro ondas reúnem 91 comparações de cinco segundos, 123 tiras de seis fotogramas e 123 tiras reduzidas. Cada vídeo percorre todas as ações de uma variante representativa. A base tem um conjunto equivalente. As reproduções por onda usam as frases da lição e o simulador WebGL com legendas. A gravação da interface da aplicação inclui a mascote. A voz local Joana acompanha as durações das sete falas.
- A referência de teste contém 236 assinaturas de estado e pose final para as 123 variantes. O teste percorre ainda sete instantes em ambos os sentidos. Na comparação local de píxeis WebGL a 384 × 224, sem rótulos HTML, as 236 imagens finais coincidiram com a referência. A correção exclui as guias temporárias do enquadramento e das sombras. Os materiais originais voltam a ser partilhados no fim.
- No Chrome com ANGLE Metal e Apple M4, o ensaio da interface do NH₃ deu 331 desenhos em 5,512 s, cerca de 60 por segundo. O percentil 95 do intervalo entre desenhos foi 23,3 ms. No ensaio separado das 123 variantes, com 45 amostras da primeira ação de cada uma a 960 × 540 e sem interface HTML, a maior média foi de 1,07 ms por desenho. Este ensaio não mede a cadência de apresentação no ecrã.
- O JavaScript e CSS do build cresceram cerca de 7,24 kB gzip face ao início da animação. Somados à medição anterior de 107,57 kB, dão cerca de 114,81 kB face a 33e0301, dentro dos 120 kB. Passaram os limites de triângulos, instâncias e chamadas de desenho nas três configurações dos testes.
- Na cópia limpa do ramo passaram 3 356 testes e 12 ficaram ignorados. Passaram também o lint, o build, cargo fmt --check, cargo clippy e os 26 testes Rust. O teste local não versionado zzprobe.test.ts precisou de uma ligação temporária para a pasta exames e passou também. A ligação foi retirada.
- O tempo da fala real é estimado a partir da fração narrada e do tempo decorrido. As fases seguem o relógio da ação e a duração efetiva dos intervalos varia com a frase. O modo reduzido usa quatro poses por omissão e entre quatro e seis nas ações com marcações próprias. A validação em Windows e a medição de todas as cenas com a interface completa continuam por fazer.

### Revisão de acabamento · entrada, enquadramento e azul único

[Tabela cena a cena](REVISAO-ANIMACOES-3D.md)

- A figura entra com desfoque do fundo, subida de 12 px, escala de 0,92 para 1 e as peças a juntarem-se com 40 ms de intervalo. A saída e o modo reduzido usam esbatimentos. A narração começa sem esperar pela entrada.
- O enquadramento passa a ser calculado por ação a partir do contorno das peças. A câmara desliza entre ações e a rotação faz-se em torno do centro da figura.
- Com uma peça em foco, os outros azuis descansam num tom pálido. Num conjunto numerado em foco, só o membro mais recente fica azul. Quando a peça tem um detalhe azul próprio, só esse detalhe fica azul. O forno ganhou uma resistência azul (`one-oven-bakery/standard/choose` atualizada de propósito) e os poros da esponja passaram a ser o detalhe azul. O alto contraste não muda.
- Os pares livres dos balões nascem no nó e crescem ao longo da sua direção, sem mudar a pose final. O elástico usa um tubo com espessura real que afina ao esticar. Na Balança de pratos, o saco é 1,6× maior, com o laço azul visível (`balance-scale/standard/balance` atualizada de propósito), e o rótulo de um conjunto prende-se a uma peça que dura, nunca a uma pista passageira (`.cue`).
- As três cenas com nota C mudaram de pose final, e as assinaturas foram atualizadas de propósito no ficheiro de referência. A Bola num fio mostra a órbita esbatida (`ball-on-string/standard/cut`). No Elástico da procura o anel estreita ao esticar (`rubber-band-elasticity/standard/stretch`). Nos Afluentes da História a água desce o rio e divide-se pelos dois braços do delta (`river-causes-history/standard/merge`). As outras 120 assinaturas ficam iguais.
- O build cresce 1,45 kB gzip, cerca de 116,3 kB face a 33e0301. Passaram 3 356 testes (12 ignorados), o lint, o build, cargo fmt, cargo clippy e os 26 testes Rust. O teste local zzprobe.test.ts, que não faz parte do ramo, ficou de fora.


### Ferramentas da mascote · anel, frase falada, fantasma e ponte para a realidade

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

- Bolo às fatias: a etiqueta da soma parcial segue a vírgula decimal da língua (2026-12-21).

- Pontuação de cinco planos: quando o modelo acerta os quatro primeiros e pára na frase de limite, o quinto (o resultado) passa para a frase seguinte, em vez de a cena desaparecer toda (Taylor na ficha de Cálculo, 2026-12-21).

- A frase de limite pode estar no quarto plano ou no último (como o modelo a pôs na lição ao vivo de Taylor); tem de haver exatamente uma entre os cinco (2026-12-21).

### Pontuação de cinco planos tolerante (2026-12-21)

A regra «os cinco planos exatos ou nada» deitava fora lições ao vivo que estavam certas. Agora a app ajusta as frases encenadas pelo modelo à pontuação da cena: um passo em falta vai para a frase seguinte, passos seguidos da mesma ação juntam-se quando há menos frases, frases a mais mantêm a pose, a frase de limite pode estar em qualquer posição e um intervalo desviado é substituído pelo da pontuação. Só recusa quando o modelo encena menos de três momentos diferentes, usa só ações que a cena não tem, ou (cenas estruturais) uma estrutura que não se confirma. Uma imagem de limite só toca na frase de limite. O registo das analogias guarda as reparações em `review.repairs`. Teste: `scoreRepair.test.ts`, 10 mutações em cada uma das 19 lições de referência (antes 48 de 190 passavam, agora 190) e dois casos errados por lição que continuam recusados.

## Estilo calmo (2026-12-21)

`app/ui/metaphors/quiet.ts` desliga, em todas as cenas, as etiquetas, as linhas, o painel lateral, os distintivos, o fantasma e a órbita. O resultado final passa para o fim da frase dita. As poses não mudaram. Antes e depois de 4 cenas em `docs/analogias/simples/`.

## Só as cenas integradas são oferecidas (2026-12-21)

`app/core/metaphors/integrated.ts` marca as 19 cenas com pontuação de cinco planos, lição de referência e resultado. `MetaphorSelector.candidates` só oferece essas ao modelo, por isso as outras 72 deixam de aparecer aos alunos até serem integradas. `MetaphorSelector.rank` mantém a ordenação do catálogo inteiro, e os testes de cobertura e de evidência passaram a usá-lo. O teste `integrated.test.ts` garante que nenhuma cena por marcar é oferecida. Próximo passo: `docs/PROMPT-CODEX-ANALOGIAS-CENAS.md`.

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

Lote 8 · Retirei odometer-binary após a revisão. Sem algarismos, a rotação de discos simétricos não mostra o transporte entre posições. Falta uma representação física dos dois estados. Nas lições estruturais, a verificação dos símbolos antecede os cálculos de caminhos e fatoriais.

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
- 2026-12-21: verificação estrutural reposta em `metaphorLesson.ts`; teste de coerência entre a última frase e o resultado (`LessonBoard.test.tsx`); correções de texto em rope-wave, ball-on-string, cell-factory, orbital-hotel e drumbeat-meter.
- 2026-12-21: peso. A lista de cenas integradas passa a sair da tabela de guiões (`score.ts`, `scored`), e o inglês deixa de repetir o título (= `holds[0]`) e os nomes de peças iguais ao id (`eggs` → «Eggs»): `catalog.ts` preenche-os. Soma gzip -9 de JS+CSS: 1 508 927 → 1 506 939 bytes (acréscimo face a 33e0301: 119 565 → 117 577 com a base compilada aqui; 120 100 → 118 112 com a base do relatório do Codex, 1 388 827).
- 2026-12-21: `quiet.tags` (letras que nomeiam peças, até 3 caracteres, teste em `quiet.test.ts`), 16 marcas por cena em vez de 8; lock-key-enzyme, courtroom e sieve-osmosis com movimento novo a meio (poses finais iguais, `endpoints.json` intacto); sieve-osmosis retirada das cenas oferecidas (89 integradas).
- 2026-12-21: anel de foco e anel tracejado do limite desligados (`quiet.ring: false`); só a cor azul da peça marca o foco.

## Primeiras 25 cenas (2026-12-21)

- `integrated.ts`: `launched` substitui `withheld`. Uma cena entra na lista quando passa `pointer.test.ts` (em cada frase há uma peça azul visível e, fora da frase do limite, a frase nomeia-a) e `framing.test.ts` (nada cortado, nada por baixo da legenda, figura com mais de 55 % da largura ou da altura).
- `pointer.ts` substitui as regras «só o membro mais novo» e «só o pormenor azul» de `sceneObjects.ts`.
- `MetaphorCanvas.tsx`: o renderer vive num `ref` durante a aula; `pointAt` muda o azul sem reconstruir a figura. Medido em modo de desenvolvimento: 2 contextos por aula de cinco frases (um é a dupla montagem do StrictMode), antes 6.
- `endpoints.json`: mudaram só as poses de trophic-relay-energy, full-bus-saturation, balance-scale (`toEquation`) e marble-bag.

## As 90 cenas em aulas reais (2026-12-22)

- `launched` passa a ser `scored`: 90 cenas. `sieve-osmosis` volta, com lição de referência nova.
- Aulas pedidas ao modelo da app (deepseek-v4.1-flash): 90 perguntas, uma por cena. Tocam 89. `car-prediction-taylor` recusa o cosseno, que a cena não sabe desenhar.
- Perguntas novas, que não serviram para afinar nada: 40, tocam 39. A que não toca é uma velocidade que sobe e depois desce (`speedometer-odometer` só sobe).
- Pedido por voz sem resolução: todas as cenas tocam só com a ideia, menos as quatro cuja imagem seria a resposta ou outra função (`balloons-vsepr`, `orbital-hotel`, `sandwich-limiting`, `car-prediction-taylor`), que ficam para a voz.
- Voz da app (Gemini Flash TTS, Achernar), 54 frases de 11 aulas: mediana de 7,7 s por frase e 30 a 47 s por aula de cinco frases. O avanço da imagem segue a voz pela posição no texto. Medido nas pausas de pontuação, o desvio é de 0,18 s na mediana e 0,7 s no pior caso. A naturalidade da voz não foi avaliada.
- `liveLessons.test.ts` guarda os casos que falharam ao vivo.
- `endpoints.json`: mudaram só as duas poses de `vending-machine-photoelectric` (a moeda entra na ranhura).
- Junção com o ramo das primeiras 25 cenas: ficam os desenhos novos de 10 cenas, o guião v18 e a `illustration.ts` desse ramo, sobre a base das 90. 14 aulas reais repetidas com o v18 (8 com resolução, 6 só com a ideia): tocam 13. A outra é `sandwich-limiting` antes da resolução, que fica para a voz de propósito.
