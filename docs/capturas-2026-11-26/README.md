# Verificação visual — 26 de novembro de 2026

Capturas reais do Safari no Mac, com a app Vite em `overlay.html?demo=calculus` (apenas desenvolvimento). Cada exercício tem enunciado e resposta fixos e usa os componentes de produção. Não são capturas de uma sessão autenticada com geração pelo modelo nem da app nativa Windows. Não há capturas anteriores à implementação.

| Item | Implementação e verificação | Limites |
| --- | --- | --- |
| 1 | Gradiente e derivada direcional sobre curvas de nível; restrição e gradientes de Lagrange. Testes numéricos, rejeição de expressões inválidas e ajuste local dos sliders. | Verificação automática da resposta compara resultados escalares explicitamente identificados; não interpreta provas em texto livre. |
| 2 | Plano tangente, fatias parciais e classificação pelo Hessiano na vista three.js existente. Testes de sela/extremos e deslocação do ponto na UI. | Hessiano degenerado é inconclusivo; derivadas numéricas. |
| 3 | Green com integrais independentes do bordo e domínio; Stokes e Gauss com rotacional, divergência e orientação. Testes analíticos e slider do raio. | Green usa discos; Stokes discos em z=kx; Gauss esferas. Campos 3D restritos a F=(-ay+bx,ax+by,bz). Não é um integrador geral de superfícies. |
| 4 | Bolas, ligações, rótulos, arcos de ângulo, rotação com rato, sliders e reposição. Geometrias e visibilidade testadas. | Catálogo H2O, NH3, CH4, CCl4, BF3 e CO2. Não suporta moléculas arbitrárias. |
| 5 | Blue a pensar, explicar, celebrar e preocupado; confetti curto para acerto, sequência de dias e nível. Persistência local, deduplicação e supressão durante leitura/narração. | Nível local a cada dez exercícios; sem sincronização entre dispositivos. Testes de datas, níveis, duplicados e supressão; UI de acerto e leitura. |

O renderer pesado fica lazy, reutiliza o contexto WebGL nos sliders e pára quando está inativo/fora de vista. Respeita redução de movimento. Não foi medido um benchmark de 60 fps num portátil médio nem testada visualmente a preferência do sistema. Não foi validado o percurso completo de abrir um exame, pedir a resposta ao modelo e acompanhar a resolução em ambas as plataformas.

Validação local: lint, typecheck, suite Vitest, build web, testes Rust (20) e bundle nativo macOS. O teste do PDF CDI3 é ignorado apenas quando falta `exames/CDI3-2teste-2025-26.pdf`, tal como outros testes dependentes de fixtures ausentes. O build web emite avisos de chunks acima de 500 kB. Resultados de CI Windows/macOS são registados no PR.

## Capturas

### 1 — Gradiente, direção alterada e Lagrange

![Gradiente](01-gradiente.png)
![Direção alterada](01-gradiente-slider.png)
![Lagrange](01-lagrange.png)

### 2 — Sela, plano tangente e ponto deslocado

![Superfície](02-superficie.png)
![Ponto deslocado](02-superficie-slider.png)

### 3 — Green, raio alterado, Stokes e Gauss

![Green](03-green.png)
![Raio alterado](03-green-slider.png)
![Stokes](03-stokes.png)
![Gauss](03-gauss.png)

### 4 — Água, ângulo explorado e rotação

![Água](04-molecula.png)
![Ângulo alterado](04-molecula-slider.png)
![Rodada](04-molecula-rodada.png)

### 5 — Resposta certa e leitura sem partículas

![Acerto](05-recompensa.png)
![Leitura](05-leitura-sem-particulas.png)
