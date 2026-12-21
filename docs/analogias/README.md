# Analogias 3D na explicação da mascote

Cada ligação abre a lista de clareza com os vídeos antes e depois e o registo de cada lição.

| Etapa | Vídeos | Registos | Custo acumulado |
|---|---:|---:|---:|
| [Base e Cálculo](calculo/README.md) | 6 | 3 | 0 USD |
| [Cenas-modelo](modelos/README.md) | 16 | 8 | 0 USD |
| [Primeiro lote de exames](exames/README.md) | 16 | 8 | 0 USD |

As [19 lições de referência](../../app/core/metaphors/fixtures/scores) foram escritas para reprodução local. Apenas os dois primeiros «antes» de Cálculo vêm das lições guardadas. Os outros 17 reconstituem a experiência anterior com o código de 799ed795. Os 38 MP4 têm som e imagem e duram entre 10 e 15 segundos. A voz de sistema dá a duração de cada frase. Os excertos mostram a vista React e WebGL. A avaliação foi feita pelo autor, sem estudo com alunos ou [chamadas externas](../ANALOGIAS-TESTES-AO-VIVO.md).

## Verificação

- O texto extraído pelo PDF.js chegou a R0 nas três questões de Cálculo e nas doze questões aplicáveis da ficha geral. Nas duas questões de fila e pilha foi também usada a resolução. A simplificação algébrica e a pergunta de gramática ficam fora deste conjunto. R0 confirma os dados. Para abrir a figura ainda são necessários os intervalos narrados e, nas cenas trabalhadas, os cinco planos previstos.
- Na janela completa em modo de demonstração verifiquei o amoníaco e o circuito em paralelo. Neste último ativei alto contraste e movimento reduzido. O valor pode viajar da legenda para a peça e do painel para a resposta se o destino estiver disponível. A transferência final e a escrita do diagnóstico não foram verificadas num executável instalado.
- Para registar localmente, iniciar com `LEARNLAYER_ANALOGY_DEBUG=1`. O ficheiro `analogies.jsonl` na pasta de dados contém os enunciados. Em cache não existe resposta crua. Nos ficheiros desta pasta, `fixture` identifica uma reprodução, com uma entrada de revisão e cinco registos de desenho pela mesma chave.
- A cópia limpa da app, sem o teste local não versionado `zzprobe.test.ts`, passou `npm test` (3 427 passaram e 12 foram ignorados), `npm run lint` e `npm run build`. O Vite avisou sobre ficheiros acima de 500 kB. Passaram `cargo fmt --check`, `cargo clippy` e os 26 testes de Rust.
- A soma dos tamanhos gzip dos JS e CSS de produção passou de 1 388 827 bytes em 33e0301 para 1 505 092. O acréscimo estimado das analogias é de 116 265 bytes, dos quais 3 437 nesta integração. A medição compara compilações completas.

## Limites da avaliação

A lupa e Taylor ainda precisam da evolução do gráfico para se entenderem sem texto. Nos balões, no mercado, nos degraus e em cinco cenas de exames, o objeto sozinho não identifica o conceito em três segundos. Há limites explicados sobretudo por símbolos no painel. Os cartões de erro só riscam confusões reconhecidas, como distância e deslocamento ou a soma em série no circuito paralelo. Não se reproduz no cartão um valor arbitrário vindo da fala. A verificação do guião controla a sequência e os dados, sem garantir o significado de toda a narração livre.

## Medição durante os vídeos finais

Picos de `renderer.info.render` nos fotogramas das referências, em Chrome com WebGL, a 960 × 540 e 20 imagens por segundo. Os máximos foram 33 526 triângulos e 60 chamadas de desenho. Esta amostra cobre os 95 planos das referências. Outras variantes de exercícios podem ter custos diferentes.

| Cena | Triângulos | Chamadas |
|---|---:|---:|
| zoom-lens-tangent | 31842 | 47 |
| speedometer-odometer | 4086 | 12 |
| car-prediction-taylor | 30200 | 49 |
| bucket-rate | 10586 | 22 |
| water-circuit | 28758 | 58 |
| balloons-vsepr | 18382 | 29 |
| balance-scale | 15570 | 28 |
| spring-mass | 8418 | 12 |
| market-stalls | 13110 | 15 |
| ice-skaters-push | 5474 | 11 |
| energy-stairs | 5336 | 14 |
| recycling-rock-cycle | 11198 | 22 |
| recipe-photocopy-protein | 5952 | 14 |
| two-pumps-circulation | 33526 | 60 |
| ball-landscape | 3260 | 8 |
| dance-couples-equilibrium | 13738 | 4 |
| marching-band-refraction | 8500 | 4 |
| half-cake-series | 1654 | 6 |
| turntable-zoom-complex | 1604 | 6 |

## Lote 1

Entraram as oito cenas de Física e Química. A onda progride, o gás comprime-se e as bolas atingem o solo juntas. A máquina e as engrenagens mostram a troca e a relação de velocidades. A frase identifica o fenómeno físico correspondente. Nenhuma exclusão.

3947 testes passaram, com 12 ignorados. Passaram typecheck, lint, build, cargo fmt --check, clippy em todos os alvos com avisos tratados como erros e os testes Rust. Vitest excluiu core/problems/zzprobe.test.ts. Acréscimo gzip face a 33e0301 de 117631 para 118216 bytes. Vídeos sem áudio da reprodução local com frases em português. Custo de 0 USD.

[rope-wave](lotes/1/rope-wave.mp4) · [particle-box-gas](lotes/1/particle-box-gas.mp4) · [coin-flip-decay](lotes/1/coin-flip-decay.mp4) · [vending-machine-photoelectric](lotes/1/vending-machine-photoelectric.mp4) · [two-balls-drop](lotes/1/two-balls-drop.mp4) · [ball-on-string](lotes/1/ball-on-string.mp4) · [gears-transformer](lotes/1/gears-transformer.mp4) · [dodgem-collisions](lotes/1/dodgem-collisions.mp4)

## Lote 2

Entraram oito cenas. As setas das orbitais e os ovos passam a destacar um elemento presente no plano. O exemplo redox exige dador e recetor explícitos e confirmação dos papéis na resolução. As unidades compostas do momento de inércia já são reconhecidas. O lint indicou uma dependência a declarar no efeito de desenho. Sem exclusões.

4051 testes passaram, com 12 ignorados. Passaram typecheck, lint, build, cargo fmt --check, clippy em todos os alvos com avisos tratados como erros e os testes Rust. Vitest excluiu core/problems/zzprobe.test.ts. Acréscimo gzip face a 33e0301 de 118216 para 118940 bytes. Vídeos sem áudio da reprodução local com frases em português. Custo de 0 USD.

[egg-carton-mole](lotes/2/egg-carton-mole.mp4) · [sandwich-limiting](lotes/2/sandwich-limiting.mp4) · [sponge-buffer](lotes/2/sponge-buffer.mp4) · [mountain-pass-activation](lotes/2/mountain-pass-activation.mp4) · [hand-off-redox](lotes/2/hand-off-redox.mp4) · [orbital-hotel](lotes/2/orbital-hotel.mp4) · [duck-doppler](lotes/2/duck-doppler.mp4) · [spinning-skater](lotes/2/spinning-skater.mp4)

## Lote 3

Entraram oito cenas. As duas últimas abrem Matemática. Verifiquei a inversão do movimento no tubo, a travagem, a expansão, a separação, a lotação, a rotação e as contagens. O símbolo da probabilidade fecha com vírgula decimal. Nenhuma exclusão.

4155 testes passaram, com 12 ignorados. Passaram typecheck, lint, build, cargo fmt --check, clippy em todos os alvos com avisos tratados como erros e os testes Rust. Vitest excluiu core/problems/zzprobe.test.ts. Acréscimo gzip face a 33e0301 de 118940 para 117374 bytes. Vídeos sem áudio da reprodução local com frases em português. Custo de 0 USD.

[bus-brake-inertia](lotes/3/bus-brake-inertia.mp4) · [piston-ac](lotes/3/piston-ac.mp4) · [flywheel-inductor](lotes/3/flywheel-inductor.mp4) · [dance-floor-heat](lotes/3/dance-floor-heat.mp4) · [magnets-bonds](lotes/3/magnets-bonds.mp4) · [full-bus-saturation](lotes/3/full-bus-saturation.mp4) · [doubling-jar](lotes/3/doubling-jar.mp4) · [galton-board](lotes/3/galton-board.mp4)

## Lote 4

Oito referências de Matemática passaram. A máquina exige as duas leis do exemplo e o saco sem reposição exige oito bolas. As fatias representam a soma de pontos médios. A grelha torna mais difícil distinguir a curva em miniatura. A leitura da transformação precisa da folha em movimento. Sem exclusões.

4259 testes passaram, com 12 ignorados. Passaram typecheck, lint, build, cargo fmt --check, clippy em todos os alvos com avisos tratados como erros e os testes Rust. Vitest excluiu core/problems/zzprobe.test.ts. Acréscimo gzip face a 33e0301 de 117374 para 118029 bytes. Vídeos sem áudio da reprodução local com frases em português. Custo de 0 USD.

[marble-bag](lotes/4/marble-bag.mp4) · [function-machine](lotes/4/function-machine.mp4) · [door-walker-limit](lotes/4/door-walker-limit.mp4) · [stairs-slope](lotes/4/stairs-slope.mp4) · [bread-slices-volume](lotes/4/bread-slices-volume.mp4) · [graph-sheet-moves](lotes/4/graph-sheet-moves.mp4) · [river-boat-vectors](lotes/4/river-boat-vectors.mp4) · [paper-fold-mirror](lotes/4/paper-fold-mirror.mp4)

## Lote 5

As oito cenas ligam o movimento ao cálculo. A queda das peças, a bifurcação e a deformação da grelha são visíveis. No mapa, o caminhante indica a subida e a frase distingue a derivada local do percurso inteiro. A sombra e as setas são pequenas em miniatura. Sem exclusões.

4363 testes passaram, com 12 ignorados. Passaram typecheck, lint, build, cargo fmt --check, clippy em todos os alvos com avisos tratados como erros e os testes Rust. Vitest excluiu core/problems/zzprobe.test.ts. Acréscimo gzip face a 33e0301 de 118029 para 118611 bytes. Vídeos sem áudio da reprodução local com frases em português. Custo de 0 USD.

[dominoes-induction](lotes/5/dominoes-induction.mp4) · [garden-paths-tree](lotes/5/garden-paths-tree.mp4) · [sun-shadow-projection](lotes/5/sun-shadow-projection.mp4) · [bike-wheel-valve](lotes/5/bike-wheel-valve.mp4) · [hiking-map](lotes/5/hiking-map.mp4) · [trail-on-hill](lotes/5/trail-on-hill.mp4) · [cart-in-wind](lotes/5/cart-in-wind.mp4) · [rubber-grid](lotes/5/rubber-grid.mp4)

## Lote 6

Oito referências, incluindo rotacional e fluxo. Nas seis de Biologia, o fecho do ADN e as cartas usam a sequência e o quadro validados. O movimento mostra separação e combinação. As letras só se leem no fecho. Sem exclusões.

4467 testes passaram, com 12 ignorados. Passaram typecheck, lint, build, cargo fmt --check, clippy em todos os alvos com avisos tratados como erros e os testes Rust. Vitest excluiu core/problems/zzprobe.test.ts. Acréscimo gzip face a 33e0301 de 118611 para 117830 bytes. Vídeos sem áudio da reprodução local com frases em português. Custo de 0 USD.

[paddle-wheel](lotes/6/paddle-wheel.mp4) · [rain-net](lotes/6/rain-net.mp4) · [lock-key-enzyme](lotes/6/lock-key-enzyme.mp4) · [zipper-dna](lotes/6/zipper-dna.mp4) · [card-decks-meiosis](lotes/6/card-decks-meiosis.mp4) · [sieve-osmosis](lotes/6/sieve-osmosis.mp4) · [relay-neuron](lotes/6/relay-neuron.mp4) · [trophic-relay-energy](lotes/6/trophic-relay-energy.mp4)

## Lote 7

Entraram as oito cenas. As camadas acumulam-se da base para o topo e a chave chega ao cacifo calculado. A validação da tabela de dispersão já não tenta indexar uma chave ausente. As funções dos organelos e a memória imunitária precisam da frase para identificar a analogia. Sem exclusões.

4646 testes passaram, com 12 ignorados. Passaram typecheck, lint, build, cargo fmt --check, clippy em todos os alvos com avisos tratados como erros e os testes Rust. Vitest excluiu core/problems/zzprobe.test.ts. Acréscimo gzip face a 33e0301 de 117830 para 118442 bytes. Vídeos sem áudio da reprodução local com frases em português. Custo de 0 USD.

[cell-factory](lotes/7/cell-factory.mp4) · [security-immune](lotes/7/security-immune.mp4) · [car-greenhouse](lotes/7/car-greenhouse.mp4) · [newspaper-pile-strata](lotes/7/newspaper-pile-strata.mp4) · [soup-convection-plates](lotes/7/soup-convection-plates.mp4) · [labeled-boxes-variables](lotes/7/labeled-boxes-variables.mp4) · [light-switches-logic](lotes/7/light-switches-logic.mp4) · [lockers-hash](lotes/7/lockers-hash.mp4)

## Lote 8

Integrei as sete cenas abaixo. Retirei odometer-binary porque as rodas simétricas escondem o transporte entre posições sem algarismos. A fila e a lista apresentam a ordem verificada no fecho. A pesquisa, o grafo e a recursão usam exemplos explícitos de treino.

4744 testes passaram, com 12 ignorados. Passaram typecheck, lint, build, cargo fmt --check, clippy em todos os alvos com avisos tratados como erros e os testes Rust. Vitest excluiu core/problems/zzprobe.test.ts. Acréscimo gzip face a 33e0301 de 118442 para 118999 bytes. Vídeos sem áudio da reprodução local com frases em português. Custo de 0 USD.

[phone-book-binary](lotes/8/phone-book-binary.mp4) · [recipe-algorithm](lotes/8/recipe-algorithm.mp4) · [restaurant-queue](lotes/8/restaurant-queue.mp4) · [road-map-graph](lotes/8/road-map-graph.mp4) · [russian-dolls-recursion](lotes/8/russian-dolls-recursion.mp4) · [train-cars-linked-list](lotes/8/train-cars-linked-list.mp4) · [circular-flow-pipes](lotes/8/circular-flow-pipes.mp4)

## Lote 9

Entraram as oito cenas abaixo. As caixas mostram apenas a inclusão total da primeira figura AAA. A métrica usa a contagem explícita da resolução. O tribunal destaca a bancada na apresentação da prova. Os afluentes identificam duas causas da Revolução Francesa. Sem exclusões neste lote.

4856 testes passaram, com 12 ignorados. Passaram typecheck, lint, build, cargo fmt --check, clippy em todos os alvos com avisos tratados como erros e os testes Rust. Vitest excluiu core/problems/zzprobe.test.ts. Acréscimo gzip face a 33e0301 de 118999 para 119059 bytes. Vídeos sem áudio da reprodução local com frases em português. Custo de 0 USD.

[one-oven-bakery](lotes/9/one-oven-bakery.mp4) · [rubber-band-elasticity](lotes/9/rubber-band-elasticity.mp4) · [bridge-argument](lotes/9/bridge-argument.mp4) · [courtroom](lotes/9/courtroom.mp4) · [nested-boxes-classes](lotes/9/nested-boxes-classes.mp4) · [drumbeat-meter](lotes/9/drumbeat-meter.mp4) · [house-argumentative-text](lotes/9/house-argumentative-text.mp4) · [river-causes-history](lotes/9/river-causes-history.mp4)

## Verificação final das variantes

Depois do lote 9, a revisão das variantes e da geometria fixa fez passar o acréscimo gzip de 119 059 para 119 436 bytes face a 33e0301. Passaram 4 865 testes Vitest, com 12 ignorados, e 26 testes Rust. Passaram também typecheck, lint, build, cargo fmt e clippy. O [relatório final](../RELATORIO-CODEX-ANALOGIAS-CENAS.md) descreve os limites e a validação ao vivo que falta.
