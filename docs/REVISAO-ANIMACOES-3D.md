# Revisão das 91 analogias 3D

Revisão de 20 de dezembro de 2026, por cima da onda D do Astra (`c46d6b72`). Vi as 123 ações de todas as variantes em cinco momentos (0, ¼, ½, ¾ e fim) e dei a cada cena uma nota pelos seis critérios do pedido. A nota é a da cena antes desta revisão.

1. Lê-se como causa e efeito sem os rótulos.
2. Movimento com mola ou ease, sem saltos nem cortes.
3. Enquadramento: o assunto ao centro, nada cortado e rótulos sem se sobreporem.
4. Materiais.
5. Contenção: um só azul, na peça de que se fala.
6. Nível de pormenor.

**A** (boa como está): 53 · **B** (a polir): 35 · **C** (não se lê): 3

## O que mudou em todas as cenas

- **Entrada da figura.** O fundo desfoca em 250 ms. A cena sobe 12 px e passa de 92 % a 100 % em 450 ms, com ease-out. As peças juntam-se de baixo para cima com 40 ms de intervalo, até 400 ms ao todo. Os rótulos aparecem por último e a câmara assenta 3° de órbita e 4 % de aproximação. A narração não espera pela entrada. A primeira ação só se mexe quando a figura assenta e recupera esse tempo, acabando à mesma hora.
- **Saída.** O inverso em 250 ms, a esbater no lugar.
- **Movimento reduzido.** Só um esbatimento de 200 ms, sem escala, subida nem montagem.
- **Enquadramento por ação.** Antes, a distância da câmara vinha do centro das peças, com um mínimo fixo, e muitas cenas ficavam pequenas num quadro vazio. Agora a app mede o contorno de cada peça no início, a ¼, a ½, a ¾ e no fim da ação. A figura enche o centro do palco e deixa os lados aos rótulos. Gira em torno do seu próprio centro e a câmara desliza cerca de meio segundo entre ações, sem cortes.
- **Contenção do azul.** Com uma peça em foco, as outras peças azuis descansam num azul pálido do mesmo tom. Só a peça de que se fala fica no azul pleno. Quando o foco é um conjunto numerado (ovos, rodas, bonecas, jornais, degraus, pares), só o membro mais recente fica azul e os outros ficam brancos. Quando a peça em foco tem um detalhe azul próprio (a resistência do forno, os poros da esponja), só esse detalhe fica azul. O alto contraste mantém o azul pleno e continua a distinguir a peça em foco.

Nada disto muda as poses das especificações. Mudaram de pose final, de propósito, cinco assinaturas: as três cenas C, o Forno da padaria (ganhou a resistência) e a Balança de pratos (saco maior). As restantes 118 ficaram iguais.

## Cena a cena

### Onda A

| Cena | Nota | O que estava mal | O que mudei |
|---|---|---|---|
| Balões num nó (`balloons-vsepr`) | B | Pequena no quadro e com muito vazio; ao começar «inflate» os pares livres nascem como pontos soltos longe do nó. | Enquadramento por ação. Os pares livres nascem no nó e crescem ao longo da sua direção em «inflate» e «addLonePair»; fora do foco ficam em azul pálido. |
| Pares de dança (`dance-couples-equilibrium`) | B | Grupo apertado no centro de uma pista grande; difícil ver quem troca de par. | Enquadramento por ação (a pista enche o centro). |
| Carrinhos de choque (`dodgem-collisions`) | B | Carrinhos são caixas lisas; só as rodas são azuis; cena pequena. | Enquadramento por ação. |
| Caixa de ovos (`egg-carton-mole`) | B | Massa de ovos toda em azul saturado; pequena ao lado da balança. | Enquadramento por ação (maior). Só o ovo mais recente fica azul; os outros ficam brancos. |
| Autocarro cheio (`full-bus-saturation`) | A | Lê-se bem: o passageiro a mais fica de fora. | Entrada e enquadramento. |
| Bolas de mão em mão (`hand-off-redox`) | A | Passagem clara da bola entre as duas pessoas. | Entrada e enquadramento. |
| Ímanes em rede (`magnets-bonds`) | B | Os cubos que se afastam não dizem que são ímanes; pequena. | Enquadramento por ação. |
| Passagem na serra (`mountain-pass-activation`) | A | Serra e passagem legíveis; movimento suave. | Entrada e enquadramento. |
| Hotel das orbitais (`orbital-hotel`) | B | Setas finas dentro de uma caixa translúcida; leitura fraca. | Enquadramento por ação (maior). |
| Bancada de sandes (`sandwich-limiting`) | A | Pão e recheio legíveis; o que sobra vê-se. | Entrada e enquadramento. |
| Esponja (`sponge-buffer`) | B | Esponja toda azul e gotas pequenas. | Enquadramento por ação. A esponja fica branca e os poros, que retêm o ácido, são o detalhe azul. |
| Disco na paisagem (`ball-landscape`) | A | Paisagem e barras de energia claras. | Entrada e enquadramento. |
| Bola num fio (`ball-on-string`) | C | Sem a órbita desenhada, o corte não se lê como saída pela tangente; quase só uma bola num quadro vazio. | Órbita esbatida durante toda a ação (pose final atualizada de propósito); enquadramento por ação. |
| Travagem no autocarro (`bus-brake-inertia`) | A | O passageiro inclina-se para a frente; lê-se sem rótulos. | Entrada e enquadramento. |
| Tabuleiro de moedas (`coin-flip-decay`) | A | Moedas que viram; contagem visível. | Entrada e enquadramento. |
| Pista de dança (`dance-floor-heat`) | A | Agitação das pessoas lê-se como temperatura. | Entrada e enquadramento. |
| Pato em movimento (`duck-doppler`) | A | Anéis apertados à frente do pato; claro. | Entrada e enquadramento. |
| Estante de energia (`energy-stairs`) | B | Linhas de chamada longas; prateleiras pequenas. | Enquadramento por ação. |
| Volante de inércia (`flywheel-inductor`) | A | Volante e eixo claros. | Entrada e enquadramento. |
| Engrenagens (`gears-transformer`) | A | Duas rodas com dentes diferentes; claro. | Entrada e enquadramento. |
| Patinadores no gelo (`ice-skaters-push`) | B | Patinadores pequenos num gelo grande. | Enquadramento por ação. |
| Marcha na areia (`marching-band-refraction`) | A | A fila dobra ao entrar na areia. | Entrada e enquadramento. |
| Gás numa caixa (`particle-box-gas`) | A | Êmbolo desce, bolas aceleram. | Entrada e enquadramento. |
| Bomba alternada (`piston-ac`) | B | Cano e êmbolo legíveis, mas o vaivém tem pouco contraste. | Enquadramento por ação. |
| Onda na corda (`rope-wave`) | A | Onda percorre a corda; seta da velocidade clara. | Entrada e enquadramento. |
| Patinadora em rotação (`spinning-skater`) | A | Braços recolhidos, rotação mais rápida. | Entrada e enquadramento. |
| Mola na mesa (`spring-mass`) | A | Mola e bloco claros. | Entrada e enquadramento. |
| Duas bolas em queda (`two-balls-drop`) | B | Trajetória pontilhada boa, mas as bolas são pequenas. | Enquadramento por ação. |
| Máquina de venda (`vending-machine-photoelectric`) | B | Máquina grande, moeda e rebuçado pequenos. | Enquadramento por ação. |
| Água nos canos (`water-circuit`) | A | Circuito com bomba, gargalo e caudal; seis ações coerentes. | Entrada e enquadramento; câmara desliza entre ações. |

### Onda B

| Cena | Nota | O que estava mal | O que mudei |
|---|---|---|---|
| Balança de pratos (`balance-scale`) | A | Pratos equilibram; claro. | Enquadramento por ação. O saco é 1,6× maior, com o laço azul bem visível (pose final atualizada de propósito). O rótulo dos pesos fica preso aos pesos que assentam, não ao pedaço que cai. |
| Válvula da bicicleta (`bike-wheel-valve`) | A | A válvula roda e projeta seno e cosseno. | Entrada e enquadramento. |
| O balde e a torneira (`bucket-rate`) | A | Torneira, balde e saída legíveis nas seis ações. | Entrada e enquadramento; câmara desliza entre ações. |
| Fila de dominós (`dominoes-induction`) | B | Fila de dominós pequena e baixa no quadro. | Enquadramento por ação. |
| Caminho até à porta (`door-walker-limit`) | A | A pessoa aproxima-se da porta sem chegar. | Entrada e enquadramento. |
| Frasco que duplica (`doubling-jar`) | A | Frasco enche ao dobrar. | Entrada e enquadramento. |
| Máquina de funções (`function-machine`) | B | O mecanismo da máquina lê-se mal; entrada e saída pequenas. | Enquadramento por ação. |
| Tábua de Galton (`galton-board`) | A | Pregos, bola e colunas claros. | Entrada e enquadramento. |
| Caminhos no jardim (`garden-paths-tree`) | B | Caminhos azuis grossos dominam; o caminhante é pequeno. | Enquadramento por ação. |
| Gráfico no acetato (`graph-sheet-moves`) | A | Acetato desliza sobre a grelha. | Entrada e enquadramento. |
| Metades de um bolo (`half-cake-series`) | A | Fatias a metade; prato soma. | Entrada e enquadramento. |
| Saco de berlindes (`marble-bag`) | A | Saco e berlinde escolhido; claro. | Entrada e enquadramento. |
| Dobra no papel (`paper-fold-mirror`) | A | Dobra e imagem refletida. | Entrada e enquadramento. |
| Barco no rio (`river-boat-vectors`) | B | Barco pequeno no rio; vetores curtos. | Enquadramento por ação. |
| Degraus (`stairs-slope`) | A | Degraus, base e altura claros. | Entrada e enquadramento. |
| Sombra de uma vara (`sun-shadow-projection`) | A | Raios, vara e sombra claros. | Entrada e enquadramento. |
| Prato giratório (`turntable-zoom-complex`) | B | O prato domina; a seta do argumento é pequena. | Enquadramento por ação. |
| Pão às fatias (`bread-slices-volume`) | A | Fatias e tábua; soma visível. | Entrada e enquadramento. |
| Previsão do carro (`car-prediction-taylor`) | B | Carro e previsão pequenos, muito vazio. | Enquadramento por ação. |
| Carrinho ao vento (`cart-in-wind`) | A | Vento e carrinho; trabalho lê-se. | Entrada e enquadramento. |
| Mapa da serra (`hiking-map`) | A | Serra, caminhante e curvas de nível. | Entrada e enquadramento. |
| Roda de pás (`paddle-wheel`) | A | Roda no campo; quatro ações coerentes. | Entrada e enquadramento. |
| Chuva no aro (`rain-net`) | B | Gotas muito juntas à volta do aro; confuso a meio. | Enquadramento por ação. |
| Grelha de borracha (`rubber-grid`) | A | Grelha estica; célula clara. | Entrada e enquadramento. |
| Tablier do carro (`speedometer-odometer`) | A | Velocímetro e contador claros. | Entrada e enquadramento. |
| Trilho na encosta (`trail-on-hill`) | B | Encosta plana e trilho fino; o marco é pequeno. | Enquadramento por ação. |
| Lupa na curva (`zoom-lens-tangent`) | A | Lupa e reta tangente; claro. | Entrada e enquadramento. |

### Onda C

| Cena | Nota | O que estava mal | O que mudei |
|---|---|---|---|
| Caixas com etiquetas (`labeled-boxes-variables`) | B | Caixas pequenas no centro de um quadro vazio. | Enquadramento por ação (maior). |
| Interruptores (`light-switches-logic`) | B | Interruptores finos; a lâmpada só se lê no fim. | Enquadramento por ação. |
| Parede de cacifos (`lockers-hash`) | A | Chave e cacifos claros. | Entrada e enquadramento. |
| Contador binário (`odometer-binary`) | B | Rodas todas em azul saturado; dígitos pequenos. | Enquadramento por ação (maior). Só a roda que vira primeiro (o bit menos significativo) fica azul. |
| Lista telefónica (`phone-book-binary`) | A | Páginas e índice médio claros. | Entrada e enquadramento. |
| Receita à letra (`recipe-algorithm`) | B | Mesa grande, receita e prato pequenos. | Enquadramento por ação. |
| O restaurante (`restaurant-queue`) | A | Fila, balcão e pratos claros em sete ações. | Entrada e enquadramento; câmara desliza entre ações. |
| Mapa de estradas (`road-map-graph`) | A | O GPS percorre o grafo; claro. | Entrada e enquadramento. |
| Bonecas russas (`russian-dolls-recursion`) | B | Todas as bonecas em azul saturado. | Enquadramento por ação. Só a boneca mais pequena (a última chamada) fica azul. |
| Comboio de carruagens (`train-cars-linked-list`) | B | Carruagens pequenas e etiquetas soltas. | Enquadramento por ação (maior). |
| Ponte do argumento (`bridge-argument`) | A | Pilares e ponte; claro. | Entrada e enquadramento. |
| Tribunal (`courtroom`) | A | Balança, juiz e tribuna claros. | Entrada e enquadramento. |
| Caixas dentro de caixas (`nested-boxes-classes`) | A | Caixas dentro de caixas; claro. | Entrada e enquadramento. |
| Circuito do rendimento (`circular-flow-pipes`) | A | Fábrica, casa e canos em círculo. | Entrada e enquadramento. |
| Bancas de mercado (`market-stalls`) | B | Clientes e bancas apertados; preço pouco visível. | Enquadramento por ação. |
| Forno da padaria (`one-oven-bakery`) | B | Forno todo azul; bolo e pão pequenos. | Enquadramento por ação. O forno fica branco e a resistência é o único elemento azul (pose final atualizada de propósito). |
| Elástico da procura (`rubber-band-elasticity`) | C | Um anel fino com duas pontas; não se lê como elástico a esticar. | Elástico com espessura real (tubo de 0,14) que estreita e afina ao esticar (pose final atualizada de propósito); enquadramento por ação. |

### Onda D

| Cena | Nota | O que estava mal | O que mudei |
|---|---|---|---|
| Dois baralhos (`card-decks-meiosis`) | B | Cartas finas a flutuar; a divisão lê-se mal. | Enquadramento por ação. |
| A célula como fábrica (`cell-factory`) | A | Fábrica com núcleo, central e portaria. | Entrada e enquadramento. |
| Chave na fechadura (`lock-key-enzyme`) | A | Chave entra na fechadura; claro. | Entrada e enquadramento. |
| Fotocópia da receita (`recipe-photocopy-protein`) | A | Biblioteca, cópia e cozinheiro claros. | Entrada e enquadramento. |
| Estafeta nervosa (`relay-neuron`) | B | Atletas pequenos; o testemunho mal se vê. | Enquadramento por ação. |
| Seguranças à porta (`security-immune`) | A | Seguranças e porta claros. | Entrada e enquadramento. |
| Crivo entre copos (`sieve-osmosis`) | B | Crivo translúcido confuso com as bolas. | Enquadramento por ação. |
| Escada de baldes (`trophic-relay-energy`) | A | Baldes que esvaziam ao passar; claro. | Entrada e enquadramento. |
| Duas bombas (`two-pumps-circulation`) | A | Dois circuitos com bombas; claro. | Entrada e enquadramento. |
| Fecho de correr (`zipper-dna`) | A | Fecho abre e dentes novos entram. | Entrada e enquadramento. |
| Carro ao sol (`car-greenhouse`) | B | Carro e raios legíveis, mas o carro é quase todo azul. | Enquadramento por ação. |
| Jornais por ordem (`newspaper-pile-strata`) | B | Pilha toda em azul saturado. | Enquadramento por ação (maior). Só o jornal do topo, o mais recente, fica azul. |
| Reciclagem das rochas (`recycling-rock-cycle`) | A | Contentores e caminhos; ciclo claro. | Entrada e enquadramento. |
| Sopa em convecção (`soup-convection-plates`) | B | Panela e setas de convecção pequenas. | Enquadramento por ação. |
| Tambor do verso (`drumbeat-meter`) | B | Tambor bom, mas as sílabas são pontos pequenos no topo. | Enquadramento por ação. |
| Casa do argumento (`house-argumentative-text`) | A | Telhado, paredes e alicerce claros. | Entrada e enquadramento. |
| Afluentes da História (`river-causes-history`) | C | O rio são barras retas e a gota azul flutua sem ligação a nada. | A água desce o rio e divide-se pelos dois braços do delta (pose final atualizada de propósito); enquadramento por ação. |

## Segunda ronda · ferramentas da mascote

O que passou a existir em todas as cenas está em [EXPLICACOES.md](EXPLICACOES.md), na secção «Ferramentas da mascote nas analogias 3D». Em resumo: anel na peça em foco, frase falada por baixo com a palavra a azul, pausa na palavra-chave, rótulos esbatidos fora do foco, letra do exercício no rótulo, fantasma do estado anterior, tamanho mínimo das peças com rótulo, verniz e sombras mais nítidas, e a ponte analogia → realidade nos balões.

Segundas ações novas: Balança de pratos (`subtract`), Bancada de sandes (`leftover`) e Gás numa caixa (`heat`). Estão no catálogo que o modelo vê, e as poses finais das ações antigas não mudaram.

### Auditoria do estilo

O kit já é o mesmo em todas as cenas: caixas com cantos arredondados a 8 % do lado mais curto, a mesma paleta (branco, cinzento e um azul), os mesmos materiais e o mesmo boneco para as pessoas. O que varia é o número de peças:

- **Muito simples (3 a 6 peças):** Caixas dentro de caixas, Prato giratório, Passagem de testemunho redox, Odómetro binário, Forno da padaria, Dobrar o papel, Elástico da procura, Patinadora, Trilho na colina, Passo de montanha, Mola e Jornais por ordem.
- **Muito detalhadas (35 ou mais peças):** Duas bombas, Previsão do carro, Roda de pás, Rede de chuva, Fila do restaurante, Frasco que duplica, Folha de gráfico, Onda na corda e Máquina de venda. Quase todas estas peças são partículas ou bolas que fazem parte do sentido da cena, por isso não as cortei.

Não mudei o nível de detalhe nesta ronda. Fazê-lo bem exige redesenhar cena a cena e alteraria muitas poses finais.

## Terceira ronda · segundas ações e pontes

- **Tamanho:** as chaves de tradução das 91 cenas passaram a ser derivadas dos ids (eram 1 100 textos fixos), as traduções agrupam-se por cena e a fonte de cada cena ficou só no comentário do ficheiro. Em tempo de execução as chaves e os textos são os mesmos. O código das analogias desceu cerca de 9,7 kB gzip, de ≈119,6 para ≈109,9 kB, sem dividir o carregamento; o primeiro fotograma não mudou.
- **Segundas ações:** mais 19 cenas, em três lotes, escolhidas pelo uso no secundário (Física e Química, Matemática A, Biologia e Geologia). A lista está em [EXPLICACOES.md](EXPLICACOES.md), na secção «Segundas ações · terceira ronda». O catálogo que o modelo lê diz agora o que cada segunda ação mostra.
- **Pontes analogia → realidade:** canos → circuito, gás → gráfico p–V, corda → y(x), balança → equação, além dos balões → molécula. A Escada de energia já é um diagrama de níveis e não precisou de ponte; o Balde com torneira precisaria de um gráfico novo e ficou de fora.
- **Orçamento:** depois das 19 ações e das 4 pontes, o código das analogias está em ≈113,3 kB gzip (limite 120). A cena mais pesada tem 58 chamadas de desenho (Água nos canos com três ramos em paralelo; limite 60). As moedas da Máquina de venda passaram a discos para caberem.
- **Valores das linhas:** numa segunda ação «e se…» (meia-vida dupla, bobinas trocadas), o cartão da linha continua a mostrar o valor do exercício. O que muda vê-se na figura e diz-se na frase.

## O que fica por fazer

- Rever no Windows e num portátil lento: a entrada usa o relógio real e a câmara desliza a cada fotograma.
- A regra do membro mais recente é geral. Se uma lição quiser realçar o conjunto inteiro, precisa de uma opção própria.
- Segunda ação nas restantes 46 cenas de ação única (sobretudo Computação, Lógica, Texto, Geologia e as ilustrativas de Biologia), e pontes para o Balde com torneira e outras cenas onde a contraparte exija um gráfico novo.

## Ficheiros

As folhas antes/depois e os vídeos estão em `docs/revisao-3d/` (fora do git).

