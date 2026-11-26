# Prompt para o Codex: teste geral da app no PC Windows (duas sessões)

Como usar: abre o Codex na pasta `learnlayer-windows` do PC Windows. Na primeira sessão cola o bloco **Comum** e depois
o bloco **Sessão 1**. Na segunda sessão (uma conversa nova) cola outra vez o **Comum** e depois o **Sessão 2**. O Codex
não tem contexto nenhum da app: tudo o que precisa de saber está nestes blocos.

---

## Comum (colar nas duas sessões)

Vais testar a app LearnLayer neste PC Windows e escrever um relatório de todos os problemas que encontrares.
**Não corriges nada:** não alteras código, não fazes commits, não fazes push. O único ficheiro que escreves é o
relatório (e o ficheiro de passagem entre sessões). Responde e escreve em português de Portugal.

### O que é a app
LearnLayer é um tutor para alunos do secundário português (exames nacionais) e do 1.º ano da faculdade. O aluno está a
estudar num PDF ou num site, carrega **Alt e clica numa pergunta** (no Mac é ⌥-clique), e a app abre por cima de tudo um
"palco": a pergunta lida da página, a página por trás escurecida, e um menu:

```
1  Dá-me uma pista        2  Deixa-me tentar
3  Mostra a resolução     4  Pergunta sobre este exercício
```

Teclas 1–4 escolhem, **Enter** abre a resolução, **Esc fecha tudo** (sempre, em qualquer estado).

Esta pasta é a app nova em Tauri 2 + React (TypeScript) + Rust, que serve para Windows e Mac com o mesmo código. Mapa:
- `core/`: lógica pura em TypeScript (prompts, verificação das contas, deteção das perguntas num PDF, lição falada).
- `ui/`: o que se vê (React). `ui/stage/` é o palco, `ui/lesson/` o «Explica-me», `ui/voice/` as vozes,
  `ui/figures/` as figuras, `ui/windows/main/panes/` as páginas da janela principal, `ui/windows/pill/` a pílula.
- `src-tauri/`: o nativo em Rust (`src-tauri/src/platform/windows/` é o código só do Windows: hook do rato, leitura
  do ecrã, OCR).
- `CLAUDE.md` descreve o produto inteiro e as regras (secções 1 a 3 e 5). `docs/PROGRESSO.md` diz o estado.
  `docs/DECISOES.md` tem as decisões já tomadas: **um comportamento que lá esteja justificado não é um bug.**
- `exames/` tem PDFs de teste (não estão no git): exames nacionais 2026 (`EX-MatA635…` Matemática A,
  `EX-FQA715…` Física e Química A, `EX-Port639…` Português, `EX-Ing550…` Inglês, etc.) e `Teste-figuras-novas.pdf`,
  com as soluções certas em `Teste-figuras-novas-solucoes.pdf`.

### Como deve funcionar (o que é "certo")
1. **Silêncio por defeito.** Nada aparece sem um gesto do aluno.
2. **Alt-clique em qualquer app** (Edge, Chrome, Acrobat, Word): o clique é engolido (nenhum link abre, nenhum texto é
   selecionado, a barra de menus da app não se ativa quando se larga o Alt). O palco abre em menos de ~150 ms com a
   pergunta como foi lida, mesmo antes de haver resposta do modelo. Junto ao cursor pode aparecer «A ler…» ou «Não
   consegui ler isto aqui.». Um clique dentro da própria LearnLayer não é intercetado. Atalho alternativo:
   Ctrl+Shift+Espaço lê a pergunta debaixo do cursor.
3. **Leitor de PDF próprio** (janela principal › Documentos, ou arrastar um PDF): clicar numa pergunta numerada (2.1.,
   4.2., I.1…) abre o mesmo palco. As opções (A)(B)(C)(D) e as páginas de cotações não contam como perguntas.
4. **Pista** não revela a resposta. **Deixa-me tentar** tem um campo «A tua resposta», que a app corrige sozinha
   (aceita `*`, `^`, `sqrt()`, `pi`; numa escolha múltipla, a letra). **Resolução**: a caixa da Resposta no topo, depois
   3 a 6 cartões numerados (título, fórmula, nota), uma coluna de Fórmulas e, quando faz sentido, uma figura calculada
   pela app (gráfico com parâmetro arrastável, quadro de sinais, figura 3D rodável, molécula, plano complexo…).
   Passar o rato num passo pinta a azul, no enunciado, os dados que esse passo usa. Na escolha múltipla, a opção certa
   fica circulada a azul.
5. **Verificação antes de mostrar.** A app refaz as contas do modelo. Se não batem, a Resposta fica esbatida com
   «A verificar…» enquanto um modelo mais forte confirma, e depois aparece a resposta confirmada. Isto é normal quando
   a resposta estava mesmo errada. **É um bug quando acontece numa resposta que estava certa e completa** (falso
   alarme): regista-o com o motivo, que fica em `%APPDATA%\LearnLayer\confirm-reasons.jsonl`.
6. **Nunca matemática errada.** Uma figura que não bate com a resposta não aparece. Uma fórmula nunca mostra texto
   vermelho do KaTeX (erro de LaTeX).
7. **«Explica-me»** (botão ao lado da Resposta, ou clicar na mascote, uma esfera azul com olhos): uma lição falada,
   passo a passo. Enquanto fala, acende o passo certo, sublinha palavras do enunciado, circula opções e pode rodar ou
   apontar a figura. Em português a voz é **de Portugal, nunca brasileira**. Em inglês usa o Kokoro (voz local) se
   estiver instalado; neste PC provavelmente não está, e então fala a voz do Windows, o que não é um bug.
8. **Tutor por voz:** manter **Ctrl+Win** carregadas, falar, largar. Ouve-se logo uma frase de abertura gravada e depois
   a resposta.
9. **Pílula** preta no topo do ecrã, ao centro. Com o rato por cima abre-se com ícones (capturar o ecrã, abrir a
   janela, capturar uma área, explicar texto selecionado, Documentos, Memória). Com um exercício aberto mostra «Ask
   about this exercise». A falar ou a ouvir mostra uma onda sonora. Nunca rouba o foco e não aparece no Alt-Tab. Há
   também um ícone na área de notificação (Abrir janela, Definições, Sair).
10. **Janela principal:** barra lateral com Documentos, Memória, Conta, Plano e uso, Geral, Permissões, IA e uso, Dados
    e privacidade. Planos Grátis, Plus e Pro: **os limites e preços vêm sempre do servidor** (`/v1/me`, `/v1/plans`),
    nunca escritos na app. «Upgrade» abre o site no browser (não a Paddle diretamente). Junto ao botão tem de estar
    «Billed by Paddle. Tax is included.» (ou a tradução).
11. **Todo o texto visível traduzido** (inglês e pt-PT). Uma chave crua ou texto inglês numa app em português é um bug.
    pt-PT, nunca brasileiro ("ecrã", não "tela"; "ficheiro", não "arquivo").
12. **Estilo:** branco/preto e um só azul. Respeitar o tema claro/escuro, «Efeitos de transparência» e «Mostrar
    animações» do Windows.
13. **Primeira vez (onboarding):** boas-vindas → língua → microfone → falar → permissões → experimentar (Alt-clique
    numa pergunta de exemplo) → aparência → plano → fim.

### Como correr
- Preparação: `git pull`, `npm ci`.
- Testes automáticos (não gastam nada): `npm test`, `npm run lint`, `npm run typecheck`, e na pasta `src-tauri`:
  `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings`, `cargo test`.
- App em desenvolvimento: `$env:LEARNLAYER_TEST_INPUT=1; npm run tauri dev`. Com esta variável podes usar
  `scripts/desktop-test/desk.ps1` (cliques, Alt-clique, teclas, capturas de ecrã) e `front.ps1` (ver o README dessa
  pasta). Sem ela o hook ignora cliques injetados: isso **não** é um bug.
- Instalador: `powershell -ExecutionPolicy Bypass -File scripts\build-installer.ps1` (sai para `dist\`, sem assinatura:
  o aviso do SmartScreen é esperado).
- Dados e registos da app: `%APPDATA%\LearnLayer\` (`anywhere-log.jsonl` diz de onde veio cada leitura,
  `anywhere-debug.json` a última leitura, `confirm-reasons.jsonl`, `model-timings.jsonl` com modelo, tempo e custo de
  cada pedido, `last-error.json`, `solutions.json` com as respostas guardadas).
- Capturas de ecrã para o relatório: `docs/capturas-codex/`.

### Regras
- **Só reportar.** Não alteres ficheiros fora de `docs/RELATORIO-CODEX-TESTE-GERAL.md`, `docs/CODEX-PASSAGEM.md` e
  `docs/capturas-codex/`. Nada de commits nem push.
- **Dinheiro:** abrir o palco não gasta nada. Escolher Pista, Tentar, Resolução, Pergunta ou «Explica-me» faz um pedido
  pago. Máximo **25 pedidos pagos no total das duas sessões**: conta-os no ficheiro de passagem. Uma pergunta já
  resolvida volta da cache sem custo, por isso repete preferencialmente as mesmas perguntas. Nunca chames a API
  diretamente (curl, scripts); só através da app.
- Não mexas no backend, na conta, em pagamentos, nem cliques em «Apagar conta» ou «Apagar dados». Não carregues em
  Upgrade até ao fim (basta ver que abre o browser certo; fecha a aba).
- Para entrar na conta, **pede ao Dinis** que entre pelo browser e espera que diga que entrou. Nunca escrevas
  palavras-passe nem códigos.

### Regras contra falsos alarmes
Antes de escreveres um problema no relatório:
1. **Reprodu-lo duas vezes.** Se só aconteceu uma vez, escreve-o em «Vistos uma vez», não na lista principal.
2. **Confirma contra a fonte do "certo"**: as secções acima, `CLAUDE.md`, `docs/DECISOES.md`, e as soluções em
   `exames/Teste-figuras-novas-solucoes.pdf`. Se uma resposta te parece errada, refaz a conta à mão e mostra-a.
3. **Separa a app do ambiente:** falta de Kokoro, de pacotes de voz pt-PT do Windows, de rede, de sessão iniciada, ou
   do `LEARNLAYER_TEST_INPUT`, não são bugs da app (podes anotá-los em «Ambiente»).
4. Se não tens a certeza de qual é o comportamento certo, põe o caso em «Dúvidas», com o que viste. Não o declares
   como bug.
5. Um aviso de lint ou de teste que já falha no `main` antes de mexeres em algo também conta: escreve-o com o comando e
   a saída exata.

### Formato do relatório (`docs/RELATORIO-CODEX-TESTE-GERAL.md`)
Começa por um resumo de 5 linhas (quantos problemas por gravidade, o que correu bem). Depois, um bloco por problema:

```
### [P1] Título curto do problema
- Gravidade: Crítico | Alto | Médio | Baixo
- Onde: funcionalidade e ecrã (ex.: Palco › Resolução, MatA 2026 item 7.2)
- Passos para reproduzir: 1. … 2. … 3. …
- Esperado: … (e de onde vem: secção X deste prompt, CLAUDE.md §…, solução do PDF)
- Observado: … (texto exato, valores, captura em docs/capturas-codex/…)
- Reproduzido: 2/2
- Registos: linha relevante de anywhere-log.jsonl / confirm-reasons.jsonl / last-error.json / consola
- Ficheiro suspeito (palpite, opcional): caminho e porquê
```

Gravidades: **Crítico** = crash, perda de dados, matemática errada mostrada como certa, gasto sem gesto do aluno, Esc
que não fecha. **Alto** = funcionalidade principal não funciona. **Médio** = funciona, mas mal (falso «A verificar…»,
texto não traduzido, figura que não aparece quando devia). **Baixo** = aspeto visual, texto.
No fim do relatório: secções «Vistos uma vez», «Dúvidas», «Ambiente» e «Pedidos pagos usados: N/25».

---

## Sessão 1 (colar depois do Comum)

Esta é a sessão 1 de 2. Foca-te em: instalação, testes automáticos, janelas, leitor de PDF e Alt-clique.

1. Corre todos os testes automáticos e regista os que falham (comando e saída).
2. Compila o instalador, instala-o e abre a app instalada. Verifica o onboarding do início ao fim (sem gravar nada
   pago). Depois fecha-a e passa à build de desenvolvimento.
3. **Sem sessão iniciada (não gasta nada):** pílula (estados, ícones, foco, Alt-Tab), ícone da área de notificação,
   janela principal (todas as páginas da barra lateral, tema claro/escuro, língua inglês ↔ português em Geral: procura
   texto por traduzir).
4. **Leitor de PDF:** abre cada exame de `exames/` e `Teste-figuras-novas.pdf`. Scroll, zoom, arrastar o ficheiro para
   a janela. Clica em pelo menos 3 perguntas por exame: o palco tem de mostrar a pergunta certa e completa, com o
   enunciado do grupo quando o item depende dele. Testa Esc, 1–4 e Enter (até ao menu; ainda sem escolher, para não
   gastar).
5. **Alt-clique noutras apps:** o mesmo PDF aberto no Edge e no Acrobat Reader (se existir), a página
   `referencia-mac/Tools/AnywhereProbe/quiz.html` no Chrome ou no Edge, e um `.docx` com perguntas numeradas no Word
   (podes criá-lo). Para cada um: texto completo? de onde veio (`method` em `anywhere-log.jsonl`)? tempo até ao palco?
   o clique e o Alt chegaram à app de baixo? Esc fecha com o foco noutra app? Faz cliques rápidos repetidos: o rato
   nunca pode congelar.
6. **Com sessão iniciada** (pede ao Dinis): no máximo 10 pedidos pagos nesta sessão. Escolhe 3 perguntas de
   `Teste-figuras-novas.pdf` (por exemplo 1.2, 4.1, 7.3) e 2 de exames (MatA e FQA): Resolução em cada uma, e compara a
   Resposta com as soluções. Vê a página Plano e uso antes e depois: o uso tem de subir.
7. No fim escreve o relatório (o que tens até aqui) e o ficheiro de passagem `docs/CODEX-PASSAGEM.md` com: o que
   testaste, o que ficou por testar, pedidos pagos usados, perguntas já resolvidas (para a sessão 2 as reusar sem custo),
   como ficou o ambiente (o que está instalado, se a sessão está iniciada) e problemas que suspeitas mas não
   confirmaste.

## Sessão 2 (colar depois do Comum)

Esta é a sessão 2 de 2. Lê primeiro `docs/CODEX-PASSAGEM.md` e `docs/RELATORIO-CODEX-TESTE-GERAL.md` e continua o mesmo
relatório (não o recomeces; numera os problemas novos a seguir aos que lá estão). Confirma primeiro, duas vezes, os
problemas que a sessão 1 deixou como suspeitos. Foca-te em: palco completo, figuras, voz e definições.

1. **Palco completo** (usa as perguntas já resolvidas, sem custo): Pista, Deixa-me tentar com uma resposta certa e uma
   errada (vê as mensagens e a recompensa da mascote), Resolução, passar o rato em cada passo (sublinhados no
   enunciado), escolha múltipla circulada, «Tenta uma parecida» (números novos e a app tem de dizer se acertaste),
   «Desenhar», esconder o gráfico, «Pergunta sobre este exercício».
2. **«A verificar…»:** em cada resolução nova, anota se apareceu e o motivo (`confirm-reasons.jsonl`). Confirma se a
   primeira resposta estava mesmo errada (falso alarme = Médio).
3. **Figuras:** nas perguntas de `Teste-figuras-novas.pdf` (gradiente, Lagrange, plano tangente, Green, Stokes, Gauss,
   moléculas H₂O, NH₃, BF₃, CH₄, CO₂): a figura aparece? bate com a resposta? os controlos deslizantes mexem a figura?
   a 3D roda? os textos estão traduzidos? Uma figura que mostra algo diferente da solução é **Crítico**.
4. **«Explica-me»** em 2 perguntas (uma em português, uma com a língua da app em inglês): a voz é pt-PT? cada frase
   acende o passo certo e o sublinhado certo? as pausas entre frases são curtas? Esc para tudo? Com a voz premium
   desligada, nenhum pedido `/v1/audio/speech` pode sair (vê `model-timings.jsonl` e a página IA e uso).
5. **Tutor por voz:** Ctrl+Win, diz «não percebi o passo 2», larga: ouve-se a abertura e depois a resposta? quanto
   tempo até começar a falar?
6. **Definições:** cada opção de Geral, Permissões, IA e uso, Dados e privacidade (exportar sim; apagar não). Desligar
   o Alt-clique em Geral tem de o desligar mesmo. Mudar a cor da mascote. Login e logout (pede ao Dinis para voltar a
   entrar): depois do logout a app não pode fazer pedidos.
7. **Ecrã:** escala do Windows a 100 % e 150 % (e 200 % se der); o palco cabe sem scroll num ecrã 1366×768? Alto
   Contraste ligado.
8. No fim: fecha o relatório com o resumo atualizado, «Pedidos pagos usados: N/25», e atualiza `docs/CODEX-PASSAGEM.md`
   com o que ficou por testar.
