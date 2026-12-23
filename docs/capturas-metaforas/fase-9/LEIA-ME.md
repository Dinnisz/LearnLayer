# Fase 9 · Acessibilidade e desempenho

[Comparação das seis cenas em quatro modos](folha.png) e [perfil da galeria](desempenho.png). O poster SVG projeta as peças do último instante e mantém o mapa de leitura. As silhuetas simplificam os detalhes, sobretudo nas pessoas e superfícies côncavas. Corrigimos o preenchimento dos aros. O Alto Contraste usa materiais opacos com realce de contorno no próprio material e uma base escura no restaurante. Em movimento reduzido vê-se o estado final e setas em vez do escoamento animado.

## Medições

- As 123 combinações de cena e variante passaram em três modos. Máximos de 28 486 triângulos e 53 chamadas por cena nos estados de ensaio. A contagem inclui instâncias e sombras. Os testes verificam a libertação das geometrias e materiais.
- Build do Vite face a 33e0301, somando os tamanhos gzip arredondados do JavaScript de produção, 1 110,34 − 1 003,82 kB. Mais 0,73 kB de CSS da cena. Total estimado de 107,25 kB adicionais. A seleção carrega 78,97 kB ao iniciar a lição. A vista 3D carrega 9,74 kB de JavaScript à parte. Three.js é partilhado com as figuras.
- Com o vocabulário o200k_base, os blocos individuais têm em média 79,5 tokens. Com o limite de 1 830 caracteres nas fichas, a maior soma para três, incluindo cabeçalho, pedido e separadores, é 535 tokens. A combinação de balões, patinadora e canos dá 534 ao codificar de uma só vez. Em separado, o texto fixo pt da v16 sobe de 3 197 para 3 653 e o esquema JSON de 546 para 764. Não houve chamadas ao modelo.
- Ensaio local em Chromium sem janela, SwiftShader, 1 600 × 900. Abrir a galeria com `&profile=1&id=water-circuit&variant=parallel2`. A preparação começa 350 ms antes do sinal. Medimos a diferença entre data-start e data-first, ao regressar da primeira chamada a render. As seis cenas ficaram entre 40,1 e 112,5 ms. Em repouso, dez leituras consecutivas de data-frames deram 64. O contador parou. Falta cronometrar a apresentação física num portátil Windows com gráfica integrada e ouvir a lição num leitor de ecrã.
- Lição local repetida com três rótulos e mapa acessível completo. No fim e ao carregar em Esc ficaram zero cenas ampliadas. Na cópia limpa passaram 3 334 testes, com 12 ignorados pelo projeto. Lint e build passaram.

## Capturas

- [Água nos canos · Normal](water-circuit-single-open-end.png)
- [Água nos canos · Movimento reduzido](water-circuit-single-open-end-reduced-1.png)
- [Água nos canos · Alto Contraste](water-circuit-single-open-end-contrast-1.png)
- [Água nos canos · Sem WebGL](water-circuit-single-open-end-nowebgl-1.png)
- [O restaurante · Normal](restaurant-queue-fifo-arrive-end.png)
- [O restaurante · Movimento reduzido](restaurant-queue-fifo-arrive-end-reduced-1.png)
- [O restaurante · Alto Contraste](restaurant-queue-fifo-arrive-end-contrast-1.png)
- [O restaurante · Sem WebGL](restaurant-queue-fifo-arrive-end-nowebgl-1.png)
- [Balões num nó · Normal](balloons-vsepr-H2O-inflate-end.png)
- [Balões num nó · Movimento reduzido](balloons-vsepr-H2O-inflate-end-reduced-1.png)
- [Balões num nó · Alto Contraste](balloons-vsepr-H2O-inflate-end-contrast-1.png)
- [Balões num nó · Sem WebGL](balloons-vsepr-H2O-inflate-end-nowebgl-1.png)
- [Tábua de Galton · Normal](galton-board-standard-drop-end.png)
- [Tábua de Galton · Movimento reduzido](galton-board-standard-drop-end-reduced-1.png)
- [Tábua de Galton · Alto Contraste](galton-board-standard-drop-end-contrast-1.png)
- [Tábua de Galton · Sem WebGL](galton-board-standard-drop-end-nowebgl-1.png)
- [Duas bombas · Normal](two-pumps-circulation-standard-circulate-end.png)
- [Duas bombas · Movimento reduzido](two-pumps-circulation-standard-circulate-end-reduced-1.png)
- [Duas bombas · Alto Contraste](two-pumps-circulation-standard-circulate-end-contrast-1.png)
- [Duas bombas · Sem WebGL](two-pumps-circulation-standard-circulate-end-nowebgl-1.png)
- [Comboio de carruagens · Normal](train-cars-linked-list-standard-insert-end.png)
- [Comboio de carruagens · Movimento reduzido](train-cars-linked-list-standard-insert-end-reduced-1.png)
- [Comboio de carruagens · Alto Contraste](train-cars-linked-list-standard-insert-end-contrast-1.png)
- [Comboio de carruagens · Sem WebGL](train-cars-linked-list-standard-insert-end-nowebgl-1.png)
