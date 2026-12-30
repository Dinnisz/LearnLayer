# Progresso — LearnLayer para Mac e Windows

> Se a sessão parar: lê este ficheiro primeiro e continua do «Próximo passo». Nunca recomeces do zero.

## Estado atual

### 2026-12-28 — alíneas sem o número da pergunta (ramo `fix/lettered-parts-statement`)
- Num PDF em que o «1.» se vê mas não existe como texto (regravado por outro programa), o clique na (b) levantava só a
  (b), sem o enunciado. `withUnnumberedStatement` em `core/problems/questionDetector.ts` junta-lhe agora o parágrafo
  logo por cima da (a), nunca o título nem a linha do nome. Testes em `unnumberedStatement.test.ts`.
- Vale para uma coluna. **Falta** ver na app a correr.

### 2026-12-24 — mudar a resolução por voz ou por escrito (ramo `claude/change-solution-by-asking`)
- Outro método para tudo ou para um passo, mais detalhe num passo e voltar à anterior: `core/problems/solutionChange.ts`,
  `QuestionSession.requestChange`, ligado à voz (`VoiceUI.tsx`) e ao campo «Pergunta sobre este exercício…».
- Testado a 2026-12-24 com os modelos reais em 4 exercícios (equação do 2.º grau, máximo de uma função, cinemática e uma
  equação sem raízes reais), direto à OpenRouter. O teste mostrou dois defeitos, já corrigidos: a decisão do Haiku ficava
  às vezes sem espaço para responder, e `EquationRoot` recusava um máximo certo («5, em x = 2») por pôr 5 na equação de x.
- **Falta** ver na app a correr, por voz, com figura e em perguntas de texto.

### 2026-12-12 — Definições redesenhadas e quatro temas (ramo `design/settings-themes`)
- Página nova **Voz e mascote**: as seis vozes como os planetas da landing, com as amostras gravadas (ouvir não gasta
  nada), a voz do computador como sétima escolha, a mascote num pequeno palco a falar ao ritmo da amostra e nas cinco
  cores, e a tecla de falar em teclas desenhadas.
- **Geral** reorganizado (Aspeto, cartão Voz e mascote, Idioma, Pedir ajuda, Como usar); **Conta** sem sessão
  com um cartão de entrada.
- Temas da janela: Clássico, Hermes, Céu, Meia-noite, Caderno (Definições › Geral › Aspeto). Capturas em
  `Documents\LearnLayer-temas\`. Decisão em `docs/DECISOES.md` (2026-12-12).
- **Próximo passo:** o Dinis escolhe o tema; ver Voz e mascote ao vivo no Mac.

### 2026-11-29 — relatório de lançamento (ramo `fix/launch-report-i1-i2-i5`)
- **I1:** o passo do microfone da introdução deixa de esperar para sempre. `Recorder.start` aceita um tempo limite
  (8 s na introdução). Sem resposta do sistema, o ecrã diz «Ainda não há resposta sobre o microfone.» e oferece
  «Tentar de novo» e «Abrir Definições». Continuar, Saltar e Voltar nunca dependeram do pedido; agora também não fica
  o microfone ligado se o pedido chegar depois de sair do ecrã. A causa na VM ARM continua por apurar (falta verificação
  do Dinis num Windows x64 físico).
- **I2:** Dados e privacidade diz que a gravação da tecla de falar é enviada ao OpenRouter para ser passada a texto e
  não fica guardada, e separa o que fica no computador do que é enviado quando se pede ajuda. A Conta deixou de dizer
  «Tudo o que estudas fica neste Mac».
- **I5:** sem sessão, o passo «Experimenta numa pergunta» avisa antes que as explicações precisam de conta, com o
  botão para entrar.
- **Melhorias pequenas:** «Como usar» mostra ⌥ no Mac e Alt no Windows. A mensagem do microfone já dizia
  «Definições › Privacidade e segurança › Microfone» no Windows (teste `core/i18n/windows.test.ts`).


### 2026-11-24 — prompt do Windows (PR #17, ramo `fix/2026-11-24-prompt`)
**Feito e confirmado ao vivo no Windows** (Edge, exame de EDO, `exames/CDI3-2teste-2025-26.pdf`):
- **Ponto 1:** o Alt-clique na (b) mostra só a (b), com as setas, sem o «(1)» nem a (a). A pista continua a saber o que é
  a matriz A.
- **Ponto 2.3:** enquanto o modelo forte confirma, a Resposta aparece esbatida com «A verificar…». Ao fim de 20 s passa a
  «Não consegui verificar…».
- **Ponto 4:** «Explica-me» em português, ao lado de «Resposta». As frações dentro de uma matriz saem em tamanho normal.
- **Ponto 5:** na pista, o rodapé mostra «Mais ajuda». Com a resolução à vista, mostra «Não percebi», desativado
  enquanto confirma e depois de o modelo forte responder.
- **Encontrado e corrigido ao vivo:**
  - um erro de sinal num passo («−λ·[−λ(1−λ)] = −λ²(1−λ)»): `StepAlgebra` refaz as contas com variáveis, e a resposta
    vai ao modelo forte, que acertou;
  - um anel à mão à volta da pergunta inteira: deixou de se desenhar;
  - a frase da Resposta na letra serifada da matemática: passou à letra do texto, com a fórmula no meio.

**MatA 2026 12 ao vivo (Edge):** o recorte já não leva o «13.». A primeira resposta, 1,429 %, aparece esbatida «a
verificar». O modelo forte corrige-a para **j ≈ 1,375 %**, o valor certo (`docs/captura-2026-11-24-mata12.png`). A
resolução já não falha.
- **Feito depois (pedido do Dinis):**
  - os ícones de desenhar e do gráfico ficam ao lado do «Não percebi»;
  - o enunciado ocupa no máximo 35 % da altura e a letra da Resposta é um pouco mais pequena, por isso a resolução
    tem mais espaço;
  - um «\;» já não parte a resposta em orações.
- **O «⇒» continua sozinho numa linha da Resposta da MatA 12.** Já tentei juntá-lo ao pedaço seguinte e pôr
  `\nobreak` depois da seta; nenhuma das duas resolveu. Por ver: como a caixa da resposta parte as linhas.
- **Gráfico de C(j):** a curva sem picos mostra-se inteira e há margem para os números do eixo dos y (commits 7338359 e
  741fdaf); falta vê-lo ao vivo.

**Ronda final de 2026-11-24 (ao vivo, MatA 2026, Edge):**
- **Item 10 (escolha múltipla):** o anel da opção certa fica exatamente à volta de «(C)». O rodapé mostra «Não percebi ·
  Desenhar» em palavras.
- **Item 11 (equação em ℂ):** a primeira resposta (com w = 1, errada) apareceu esbatida «a verificar». O modelo forte
  deu a certa: z = −√3/2 + i/2 ou z = √3/2 − i/2.
- **Passar o rato num passo:** a fórmula do enunciado que o passo usa fica pintada a azul, sem anel. Nas figuras
  continua o anel (`ui/stage/focusTint.ts`).
- **Corrigido:** a figura dos complexos escrevia «25π/3» para 2 × 5π/3. Agora escreve 10π/3 (`timesArgument`).
- **Corrigido:** `confirm-reasons.jsonl` e `last-error.json` nunca chegavam a ser escritos, porque não estavam na lista
  de ficheiros permitidos do Rust.
- ~~A figura do item 11 desenha w e w², mas a pergunta é z² = w.~~ Corrigido a seguir.

**2026-11-24, depois (pedido do Dinis: «faz o que falta»):**
- **«⇒» sozinho na Resposta (MatA 12): corrigido.** A causa era o `\;` do LaTeX, que é um espaço, mas era lido como um
  «;» a separar orações. A resposta partia-se em «…=15000\», «⇒\» e «j ≈ 1,375 %». Agora o `\;` não parte nada; o
  teste usa a resposta real.
- **Figura de zⁿ = w: corrigida.** Quando a pergunta pede as raízes («z² = w»), desenha w e as raízes z₀, z₁. Só aparece
  se as raízes forem iguais aos valores da Resposta; a primeira resposta errada (w = 1) não teria figura.
- **Falta ver ao vivo** (o Dinis estava a usar o PC): o gráfico de C(j) da MatA 12, a Resposta da MatA 12 numa linha e
  a figura nova do item 11.
- **Só no Mac:** o Dock (ponto 3) e a contagem das razões de confirmação nas respostas de EDO (`confirm-reasons.jsonl`).

**Por fazer:**
- **Ponto 3 (Dock):** o código está feito (`Platform::stage_insets`, `ui/stage/safeArea.ts`), mas falta testá-lo num Mac.
- **Ponto 2:** a contagem das razões nas respostas da EDO do Mac (`confirm-reasons.jsonl` nas builds de
  desenvolvimento). Neste PC, nas 11 respostas gravadas, a confirmação só dispara por razões reais.
- **Capturas:** as de cada modo do rodapé, nas várias disciplinas.


### 2026-11-23 (noite)
Tudo no `main`. 2191 testes passam, e o lint e o typecheck estão limpos. Não houve testes ao vivo porque o PC estava a ser
usado.
- **História A II.1 (erro grave que já vinha de antes):** a área da pergunta tinha 62 pt de largura, porque os «(a) (b)
  (c) (d)» do texto contavam como alíneas ao lado. Agora só conta uma etiqueta na linha da própria pergunta. A resposta
  de associação passa a juntar a palavra da tabela: «(a) 3, mortalidade; (b) 2, explosão demográfica…» (B22).
- **B5:** depois de «Mostra a resolução», a pergunta fica a 11 pt enquanto isso ocupar até metade da altura. Antes,
  podia descer a ~7 pt.
- **B14:** uma figura nomeada noutra página aparece por baixo da pergunta. A app encontra-a pela legenda e pela
  «Fonte»: na Geografia 1.1, a Figura 1A da página 4. O teste usa o PDF real; o palco ainda não foi visto ao vivo.
- **P9:** a pista de uma pergunta de leitura mostra as linhas que a pergunta cita («linhas 27 a 38»).
- **P10:** a imagem de cada Alt-clique pelo ecrã passa a ser libertada quando o palco fecha (antes ficava em memória).
- **B6:** a nota de uma marca da lição vai para onde tapa menos palavras.
- **P7:** os rótulos azuis pequenos do palco usam o mesmo azul, mais claro (~5:1 no fundo escuro).
- **A2 (Mac):** o passo das permissões avisa dos pedidos do Porta-chaves e da pasta do PDF.
- **A6:** uma resposta que diz que a pergunta chegou cortada não oferece «Explica-me» e manda capturar a área inteira.
- **Erros:** «Não foi possível contactar o LearnLayer» passa a querer dizer só falta de rede. Uma resposta que demora
  demais e um erro da própria app têm mensagens próprias. Numa build de desenvolvimento, o erro fica em
  `last-error.json`.
- **Testes:** os que leem exames reais usam `EXAMS_DIR` (por defeito `exames/`).
- **Leitor da app:** recebe as mesmas correções do Alt-clique. A «(a)» na linha do «(1)» abre sozinha, e o recorte sobe
  até à matemática da primeira linha. O texto das outras perguntas não muda, para as respostas guardadas continuarem a
  servir.
- **B12 (2.ª parte):** um bloco «fórmula» da pergunta transcrita que é quase todo texto passa a frase normal, com a
  matemática no meio, em vez da serifa pequena do KaTeX.
- **Verificação geral:** passei as 210 perguntas de todos os exames de `exames/` pela leitura do PDF. Não há áreas
  estreitas, vazias ou cortadas numa fórmula, nem perguntas que levem a linha de outra.
- **B11:** duas linhas de resposta seguidas, cheias ou pontilhadas, já ficam fora do recorte numa página feita para o
  teste. O caso do Mac não se reproduz sem a ficha.

Ainda por fazer:
- A1 (preciso de um ⌥-clique de teste no Mac);
- a resolução que falhou ao vivo (com o `last-error.json`, um novo teste mostra a causa);
- B11 (falta a ficha);
- B8, B17 e P6, que são decisões de produto (mudar o prompt do «Ask», juntar «Explain/Explain Better», rótulos na
  pílula).


### 2026-11-23 (fim de tarde) — revisão do Mac às correções da tarde
O PDF «LearnLayer-correcoes-Claude-Windows-2026-11-23» reviu os commits da tarde. Feito, um commit por correção, cada
um com um teste que falhava antes (com os PDFs reais de `exames/` quando dava):
- **B20, erro novo:** um número de linha sozinho («5», «10») já não é o início de outra pergunta, e «1» já não é o
  tronco de «13».
- **C3:**
  - Na MatA 12, os expoentes da fórmula centrada («1», «25») contavam como rodapé e cortavam a área. Agora todo o corpo
    da 12 devolve a 12 inteira (teste com o PDF real, de 0 a 480 pt).
  - Defesa extra: um texto que acaba a anunciar uma fórmula sem a trazer («…é dado por») nunca se resolve. O clique
    diz «Só se vê parte desta pergunta».
- **C2:** a resposta do modelo forte também é comparada com os valores dos próprios passos. Se discordar, nunca fica
  confirmada, nos três caminhos de confirmação.
- **B1:** uma tentativa à espera de uma resposta que falhou passa a «Não consigo verificar esta».
- **P4:** confirmei a regra no servidor (`quotaCode`: um pedido novo que passe o limite é recusado, com 10 % de margem
  para continuações; as respostas da cache não contam). A frase diz agora isso, em vez de «acabou».
- **EDO com matriz 3×3** (testado com uma página feita com a mesma geometria, porque o PDF não está neste PC):
  - a área de uma alínea leva a matemática que sobe da sua linha (a primeira linha da matriz, a seta do vetor), sem
    apanhar a da alínea seguinte;
  - um fragmento solto muito abaixo («−8π») fica de fora;
  - os recortes empilhados mantêm a indentação do PDF, e a (b) fica debaixo do (a).
- **A1:** a hipótese da sombra estava errada (a imagem tem 2× a moldura, sem margem). O `anywhere-debug.json` diz agora,
  em cada clique lido de um PDF, a linha do PDF onde o clique foi posto e a linha do ecrã debaixo dele.
  **Falta um clique de teste no Mac** (`PARA-O-DINIS.md`, 0c).
- **C1:** uma resposta só para a alínea irmã (5.1 quando se pediu a 5.2) nunca aparece como a da clicada. Vai ao
  modelo forte e, se voltar igual, o palco diz que a resposta era de outra alínea.
- **B22:** os hífenes duplos da resposta passam a travessão, e o «Let me try» de um item de associação aceita
  «3 2 3 1» ou «a3 b2 c3 d1».
- **B18:** «Partie» (Francês) conta como parte, por isso não há etiquetas repetidas no Francês nem no Inglês (teste com
  os dois exames).
- **B21:** a última pergunta de uma coluna continua pelas linhas logo abaixo, e o Inglês 1 já leva as opções (6) e (7).
- **B24:** palavras com nota passam a coloridas com a nota ao lado, nunca dentro de uma elipse sobre as opções.
- **B4:** uma linha da resposta com palavras sai na letra do texto, com a matemática composta, nunca toda em itálico.

Não feito (e porquê):
- **B14:** as zonas das legendas noutra página são grandes e não separam a «Figura 1A» da «1B». Mostrá-las seria
  mostrar quase a página inteira, às vezes com a figura errada.
- **B10:** pelo PDF, o enunciado do grupo da MatA 2 sai inteiro com a fórmula. O caso do Mac deve vir do A1.
- **B11:** a ficha de trigonometria não está neste PC.
- **EDO:** corrigido com o PDF verdadeiro (`exames/CDI3-2teste-2025-26.pdf`, fora do git; teste `odeTest.test.ts`). O
  detetor via «1» e «1(b)», nunca «1(a)», porque a (a) está na linha do «(1)». Um clique na (a) abre agora só a (a),
  com a matriz inteira e o parêntese. O «−8π» era o «e^{−sπ}» da pergunta (2), que já fica de fora.
- **B22, a palavra ao lado do número** («(a) 3, mortalidade»): falta ler as opções da tabela.
- **B5, B8, B17, P6, P7, A2:** como na ronda anterior.

Teste ao vivo no Windows (Edge, MatA 2026 p. 10): um Alt-clique em «Determine…», por baixo da fórmula, leu a 12 inteira
pelo PDF. No `anywhere-debug.json`, `click.pageLine` e `click.screenLine` são a mesma linha. O recorte levava ainda o
«13.» e a caixa da 13, o que já está corrigido (e9e2341). A resolução falhou duas vezes com «Não foi possível contactar
o LearnLayer», com o Worker de teste a responder em `/v1/plans`. **Por ver:** porque é que o pedido de resolução falha
(o registo do `tauri dev` não diz nada). O enunciado ficou muito pequeno depois de «Mostra a resolução» (o B5 visto
também no Windows).

### 2026-11-23 (tarde) — relatório do teste no Mac de 23 nov
Tudo no `main` do GitHub. Verificação: 2155 testes de TypeScript passam, lint e typecheck limpos. O Rust não mudou.
O Swift mudou e o CI do macOS compilou-o.

Feito, por ponto do relatório:
- **C2** (g(−1) = 7/2 na resposta, 5/2 nos passos): `ValueAgreement` compara os «g(a) = valor» da resposta, da
  `answerLatex` e dos rótulos do gráfico com o que os passos (fórmulas e frases) calculam. Se não batem, a resposta vai
  ao modelo forte. Verificado com a resposta guardada da MatA 2.3: é apanhada; as outras não.
- **A5 e B1** («Let me try» calado numa lista; Enter antes da resposta):
  - uma lista («pi/6, 5*pi/6») compara-se como conjunto, em qualquer ordem, também em graus;
  - «Tens parte das soluções» quando falta uma;
  - uma tentativa feita antes da resposta fica guardada e é verificada quando a resposta chega;
  - nunca mais sai sem dizer nada.
- **B16 e B9** (escolha múltipla): a letra aceita-se em qualquer disciplina, com a ajuda «Escreve a letra da tua
  opção (A, B, C, D)». Uma letra errada diz «Não é a A…».
- **A1** (o ⌥-clique lê 40–60 pt acima): hipótese do código. A imagem da janela traz margens (a sombra) que a moldura não
  tem, e as linhas lidas nela ficam mais abaixo do que no ecrã. A imagem passa a ser cortada à parte opaca da janela
  (`ScreenGrab.opaqueWindow`). O `anywhere-debug.json` regista agora o tamanho da imagem ao lado da moldura.
  **Falta verificar num Mac.**
- **C3** (pergunta partida na fórmula centrada): sem número à vista, um bloco que acaba a anunciar uma fórmula («…por»,
  «:») junta a fórmula e o texto que se lhe segue. Um bloco por baixo de um assim começa acima. Pelo PDF, a pergunta 12
  já se lia inteira.
- **A4 e B19** (instrução ou referência lidas como pergunta): dizem «Não há aqui uma pergunta. Clica na própria
  pergunta.» e não se envia nada.
- **A6** (Safari): um PDF do disco aberto num browser lê-se pelo ficheiro (`AXURL`).
- **Palco:**
  - B2: sem fórmulas ao tentar sozinho;
  - B3: «Como li a figura» só com figura;
  - B12: «3,0 dm³», não «3, 0dm³»;
  - B15: uma fórmula de palavras quebra linhas;
  - B20: o texto de apoio sem as outras perguntas do grupo;
  - B23: uma linha de sinais com o nome que o passo lhe dá (f′);
  - P2: «Resposta», «Pontos-chave» e «Está certo» na língua da resposta;
  - P3: os pontos-chave com os mesmos círculos amarelos;
  - P8: Page Down e as setas rolam os passos.
- **Outros:**
  - P1: a pílula usa o nome da disciplina do exame;
  - P4: «Plano e uso» diz o que significa ter passado do limite;
  - P5: as setas mudam de página na barra lateral.
- **B13** já estava tratado: quando o palco fecha, o pedido é cancelado.

Não feito (e porquê):
- **B5** (enunciado a ~9 px): as regras do Swift já põem um mínimo de 11 pt e os testes portados mantêm-no. Os 9 px
  devem vir da medida do corpo do recorte. É preciso o `anywhere-debug.json` de um Mac para ver.
- **C1** (5.2 resolvida como 5.1): fica resolvido se a leitura pelo PDF passar a funcionar (A1). Não há verificação que
  reconheça uma escolha múltipla cujas opções não foram lidas.
- **B8** (o «Ask» dá logo a resposta): o prompt `TextHelp` v5 porta-se palavra a palavra e não se mexe.
- **B18** (alíneas repetidas em Francês e Inglês): mexe no `QuestionDetector` e nos testes portados do Mac; fica para
  uma ronda própria.
- **A3** feito: numa pergunta de leitura a espera diz «A ler a passagem…». **A2** (pedidos do Keychain e de Documentos), **B6/B24** (etiquetas da
  lição por cima do texto), **B10, B11, B17, P6, P7, P9, P10**: por fazer.

### 2026-11-23 — ler primeiro (para continuar noutro computador)
- **Onde está o código:** tudo no `main` do GitHub (`Dinnisz/learnlayer-windows`), sem PRs abertos. Para preparar outro
  computador, segue `COMO-COMECAR.txt`. As pastas `referencia-mac/` e `exames/` não estão no git e copiam-se à parte.
- **Verificação ao fechar:**
  - 2131 testes de TypeScript passam;
  - lint, typecheck e `cargo fmt` limpos;
  - `clippy` e `cargo test` correram no Windows.
- **Feito nesta sessão** (o pormenor está em `docs/DECISOES.md`, 2026-11-22 e 2026-11-23):
  - todo o relatório de melhorias do Mac, ronda D (PRs #13 e #14), menos o que está em «Falta» abaixo;
  - teste ao vivo no Windows com Português Q2, MatA 2.2 e FQA 1.3 e 5.1, de que saíram estas correções:
    - gráfico de um fator de f′ desenhado como f;
    - esboço com valores inventados;
    - resposta que contradiz o próprio quadro de variação;
    - contas dos passos refeitas pela app (uma resposta 100 vezes maior era mostrada);
    - «B» dado como errado numa escolha múltipla;
    - texto de apoio largo e com cada linha do exame numa linha;
    - espécies químicas direitas.
- **Custos:** ~1,47 USD estimados no total do projeto (`docs/CUSTOS.md`).
- **Falta** (por ordem):
  1. A pista chega com a resolução inteira (~45 s na MatA 2.2). Mudar exige mudar a ordem dos campos do prompt; é
     preciso decidir.
  2. A figura cortada no recorte de um PDF e as caixas de figura do modelo (ponto 4a/4b do relatório D).
  3. O clique numa alínea na margem de baixo da janela (4c).
  4. O 3D: zoom durante a lição e pose inicial (9b/9c), por ver com 02-3d-en.pdf.
  5. A voz: experimentar outra voz pt-PT e juntar frases por clip (11.1/11.2), o que custa chamadas.
  6. Contraste do texto azul pequeno depois do azul mais escuro (~3,6:1).
  7. Os pontos do Mac que precisam de um Mac (I1–I4 e M2 do relatório de 2026-11-21).

### Mac e Windows (2026-11-21)
- **Decisão do Dinis:** esta app substitui a app Swift. Mac e Windows saem ao mesmo tempo, com um só código.
  O foco agora é pô-la a funcionar bem no Mac sem mudar o Windows.
- **Ramo:** `feat/macos-native` (PR aberto pelo coordenador). Por cima de `feat/macos-platform` (fase 1 do Mac).
- **Já feito no Mac** (`src-tauri/macos-native/`, Swift copiado da app Swift; `src-tauri/src/platform/macos/`):
  ⌥-clique em qualquer app (event tap, Acessibilidade com o mesmo formato do UIA do Windows), palco por cima de
  outra app com Esc, imagem da janela e OCR Vision, o PDF aberto no Pré-visualização, pílula no notch (abre ao passar o
  rato com outra app à frente), tecla Control+Option, polyfills do pdf.js para o WebKit (`ui/reader/engineGaps.ts`).
- **Teste ao vivo:** `docs/RELATORIO-MAC-2026-11-21.md` (capturas em `docs/capturas-mac/`). Funciona: ⌥-clique no
  Pré-visualização e no Safari, pista, resolução, lição da mascote, captura de área, leitor, janela principal,
  onboarding. Falta corrigir, por ordem: M3 (resposta certa marcada errada), M1 (`NSMicrophoneUsageDescription`),
  M2 (servidor de teste na app instalada), M4/M5 (textos e teclas do Windows nas Definições e no onboarding, passo das
  permissões vazio), I1 (palco 1,3–2,0 s contra 0,5–1,0 s na Swift), I2 (fundo quase opaco) e o resto da lista.
- **Feito a 2026-11-21 (sessão do Windows, ramo `fix/windows-live-test`, que inclui `feat/macos-native`):** do
  relatório, já estão corrigidos M1, M3, M4, M5, I5, I6, I7, I8 (em parte), I9, I10, P1, P5 e P6. A tabela está no
  fim de `docs/RELATORIO-MAC-2026-11-21.md`. Falta experimentá-los num Mac. Continuam por fazer I1–I4, I11, M2, P2–P4
  e P7–P10.
- **Teste ao vivo no Mac, parte B (2026-11-21, ramo `fix/mac-live-test`):** `docs/RELATORIO-MAC-2026-11-21-B.md`.
  Corrigidos I1 (palco em ~0,5 s), I3 (o palco é uma `NSPanel` que não ativa a app), I4, M1, M2
  (`scripts/install-local-mac.sh`), escolhas sob a pergunta em voo, frases em LaTeX, menos anéis na lição, exame
  digitalizado (vai a imagem, ℝ/expoentes/ramos certos), tempos da transcrição rápida em `model-timings.jsonl`
  (1.ª palavra 3–4 s, fim 5–8 s). Continuação no mesmo dia: quadro de sinais num passo, `x₀` nas legendas,
  resposta com `^` tipografada, resposta escondida enquanto o modelo forte a verifica, língua do tutor pela pergunta
  (não pelo Mac), «Problema 3.2.9» e itálico matemático no PDF, circuitos grandes sem peças sobrepostas e rótulos do
  lado livre, ⌥-clique a funcionar depois do pedido do Keychain. 3D (MatA 2026 4.1/4.2) e circuito (EO 3.2.9) vistos
  certos ao vivo. Terceira ronda: resposta que é só uma fórmula tipografada, letras dos terminais fora do fio,
  `planMonthlyCredits` com teste, e a solução impressa numa folha de exercícios fica fora da pergunta (ainda não vistos
  ao vivo; vistos certos na quarta ronda). Quarta ronda: resposta `aligned` desenhada (não «begin aligned»), «?» numa
  fórmula de um passo vai ao modelo forte (visto ao vivo, e a fórmula com «?» deixa de ser desenhada), cache das
  figuras com a língua. Quinta ronda: o ⌥-clique sobrevive ao pedido do Keychain de um build novo sem reiniciar (o
  vigia só conta sinais pedidos e não respondidos; visto ao vivo). Falta: I2.
- **Próximo passo:** corrigir o resto do relatório, por esta ordem, num ramo `fix/mac-live-test` a partir de
  `feat/macos-native`. Depois: assinatura Developer ID e notarização (`PARA-O-DINIS.md`, ponto 11), DMG e
  atualizações (o Sparkle da app Swift não serve; usar o atualizador do Tauri).
- **Instalar no Mac para testar:** `npx tauri build --debug --bundles app`, copiar
  `src-tauri/target/debug/bundle/macos/LearnLayer.app` para `~/Applications/LearnLayer Desktop.app`, assinar com
  `codesign --force --deep -s "LearnLayer Local Signing" --identifier si.learnlayer.LearnLayer.Desktop`, e pôr em
  `~/Library/Application Support/LearnLayer Desktop/config.json` o servidor de teste (ver o relatório, M2). As
  permissões ficam presas à assinatura: assinar sempre com a mesma identidade evita pedi-las outra vez.

### Windows

- **Fase atual:** 8 fechada (fases 0–8 feitas; o que falta depende do Dinis: `PARA-O-DINIS.md`)
- **Próximo passo:** testar a app real neste PC (Smart App Control desligado) com `LEARNLAYER_TEST_INPUT=1 npm run tauri dev` e `scripts/desktop-test/` (README). Já verificados: Alt-clique numa página web e num PDF no Brave, Esc, pílula, Capturar uma área, Explicar o texto selecionado, microfone sem pedido do WebView2 (`docs/anywhere-medicao.md`). Circuitos feitos: resolvedor, verificação e esquema 2D (`overlay.html?demo=circuit`). Sólidos feitos: leitura, construtor das malhas, verificação do volume e desenho com three.js (`ui/figures/SolidView.tsx`). Figuras 3D fixas do Mac também (desenhadas como sólidos genéricos). O passo em foco já comanda a figura (resistências juntas e equivalente; parte do sólido realçada; `core/illustrations/figureSteps.ts`). Feitos também: a fatia que percorre o intervalo no passo que escreve o integral do volume (`LatexIntegral`), a montagem peça a peça (`assembleStep`) e o realce das partes de uma figura do espaço (`core/illustrations/spaceSteps.ts`; demonstração em `overlay.html?demo=circuit`). Figuras pré-feitas animadas portadas (`core/illustrations/animated/`, demonstração em `overlay.html?demo=animated`): Cálculo 1 (limites, tangente, Maclaurin, Riemann, revolução, exp/log, por ramos, assíntotas, quadros de sinal e de variação), séries, campo de declives, curvas polar e paramétrica, várias variáveis (curvas de nível, integral duplo, coordenadas cilíndricas e esféricas, campo vetorial, características), algoritmos (4 ordenações, pesquisa binária, lista ligada, pilha e fila, tabela de dispersão), estruturas (árvore de pesquisa, heap, BFS/DFS/Dijkstra, T(n)) as cenas de física (carro com x, v e a; lançamento vertical; plano inclinado), a curva de aquecimento da água, a ótica (lentes, espelhos, refração e ângulo crítico, prisma, dupla fenda, espectro eletromagnético), o eletromagnetismo (linhas de campo e equipotenciais de cargas pontuais traçadas pela app, placas paralelas, campo de um fio, de uma espira e de um solenoide, força de Lorentz, Faraday e Lenz, curvas RC, tensão alternada) e a programação de Batch4 (ciclo sobre um vetor com tabela de traço, árvore de chamadas recursivas, fluxograma com interpretador: soma, fatorial, mdc de Euclides, paridade) e a lógica e filosofia (fórmulas proposicionais lidas e avaliadas pela app, tabela de verdade com o veredicto, mapa de argumentos com validade, contraexemplo e solidez, silogismos categóricos com diagrama de Venn de três círculos, falácias com exemplo, porque falham e contraexemplo, quadrado da oposição, portas lógicas com o sinal nível a nível), e os sliders destas figuras seguem as regras do Mac (`mergingAnimatedParameters`: inteiros arredondados, limites, o modo ou a expressão substituídos), com controlos de passos (anterior, reproduzir, seguinte) e a mascote que respeita a definição «mascote desligada». Batch2 e Batch4 do Mac estão completos, e de Batch3 a física (diagrama de forças, movimento circular, energias, colisões, mola, resistências, roldanas) e a química e biologia (Lewis, perfil energético, titulação, tabela ICE, tendências periódicas, cinética, Punnett). A matemática de Batch3 também: módulo, Bolzano, sucessões, plano de Argand (`analysis.ts`), árvore de probabilidades e diagrama de Venn (`probability.ts`), vetores e planos no espaço e sólidos (`space.ts`). Todas as famílias de figuras pré-feitas do Mac (AnimatedKind e Batch2, 3 e 4) estão portadas. Como portar cada família: ler o ficheiro Swift e o teste correspondente em `LearnLayerTests/`, escrever `core/illustrations/animated/<família>.ts` com `FigureCanvas`, juntar os compiladores e as amostras da galeria em `animated.ts`, os tipos com sliders em `recompiledTypes` de `premadeFigure.ts`, e portar os testes; a galeria verifica limites, sobreposições e movimento de cada amostra, as marcas da lição no palco também (opção, rótulo, citação e caixa, como o Mac; falta vê-las com uma lição real). Feita também a animação de uma linha da resolução a tornar-se a seguinte (`core/explanation/equationMorph.ts` e `core/lesson/morphPacer.ts`, com os testes do Mac; desenho em `ui/components/MorphView.tsx`, demonstração em `overlay.html?demo=morph`): nos passos da pista, um passo à frente transforma-se a partir do anterior, e na lição «Explica-me» a linha muda ao compasso da frase. O aviso «Cuidado» da lição fica dobrado no passo até a frase dele, e a resposta espera que a lição a calcule. As notas dos passos compõem a matemática que trazem no meio das frases (`core/math/noteMath.ts`). O tutor de voz verifica a resposta contra o ecrã (`core/voice/voiceTutorGuard.ts`), mostra a fórmula que tem o símbolo explicado com um anel azul nesse símbolo (`core/voice/voiceFormula.ts`, `ui/voice/VoiceFormulaView.tsx`) e desenha as curvas que pede; sublinha a fórmula quando a resposta a nomeia, não reescreve fórmulas que já estão no ecrã, leva a mascote ao passo pedido por voz e segue o plano da memória para apontar (figura primeiro). A mascote percorre os passos (`MascotGuide`: diz cada um, sublinha os dados, mostra o ponto do passo e a lupa), que é o recurso do «Explica-me» sem lição. As marcas da lição são desenhadas pelo seu tipo: riscado, realce, seta e anel com nota (`StepFocusMarks`), e as palavras citadas com as próprias letras a azul («tint»). O ponto de que um passo fala aparece no recorte (`core/problems/stepFocus.ts`). A lição recebe a figura 3D descrita parte a parte, e uma frase pode realçar, montar ou rodar (num sólido) as suas partes (`core/lesson/lessonFigure.ts`). Falta ver no ecrã, com uma resposta real, o ponto de um passo e a lupa. Feitos também: o `LessonFigurePicker` (a figura só se levanta onde acrescenta algo; num circuito a junção espera pela voz), a mascote que se desloca para junto do dado (`MascotGuide.spot`), perguntar sobre texto selecionado no palco (pílula «Perguntar») e a notação do exame (sen/sin, `core/math/examNotation.ts`). O rascunho do OCR é corrigido e disposto como no Mac (`core/anywhere/localRepair.ts`, `core/anywhere/localTranscriber.ts`: kΩ, índices, fórmulas das opções, parágrafos, grelha de opções). O `VectorFigure` não se porta (o recorte do pdf.js já é vetorial), mas as suas cores sim: o recorte do palco e do explicador mostra a tinta a branco, o papel transparente e as cores na paleta do Mac (`core/pdf/pageInk.ts`), em vez de as inverter. Os anéis e os sublinhados são o traço à mão do Mac (`PenRing`, `HandDrawnUnderline`; `ui/components/HandDrawnMark.tsx`). Todos os palcos têm a esfera do tutor: um clique fala com o tutor (ou para a explicação em curso), e enquanto a voz diz uma marca da fórmula a esfera vai para cima dela. A mascote está viva como no Mac (`core/voice/mascotMotion.ts`): pisca, mostra barras a ouvir e a falar, brilha a pensar, tem halo quando aponta, reage à pista e às respostas certas e erradas, viaja com molas e rasto e arrasta-se para outro canto. A pílula explica também a seleção do leitor. Por decidir: nas etiquetas dos exames, as diferenças que vêm das regras do Mac (procedimento numerado e prefixo de grupo decidido página a página; ver DECISOES e PARA-O-DINIS). Auditoria dos testes do Mac (2026-11-18; ficheiros de `LearnLayerTests/` nunca nomeados no porte, por número de testes): já tratados `NoDuplicateCallsTests` (classificação), `QuestionTranscriptionTests` (markup), `QuestionSupportTextTests`, `VoiceTurnRecoveryTests`, `HighlightMappingTests` (símbolos ditos pelo nome; o `ThinkingFiller` é código morto no Mac), `LessonGraphRingTests` (anel no gráfico), `QuestionReadingLatencyTests` (já em `fastTranscription.test.ts`), `FinalUXFixTests` (interface do Mac), `PermissionMonitorTests` (permissões do macOS), `CostReductionTests` (em `costReduction.test.ts`), `PolishAccessibilityTests` (pt-PT sem brasileirismos, em `core/i18n/europeanPortuguese.test.ts`), `Circuit3DTests` (o circuito 3D do Mac; aqui é um esquema 2D), `AnywherePanelTests` (o event tap do macOS; o hook do Windows tem os seus testes em Rust), `FigureMarksTests` (legendas da figura, parte de texto; e a escolha entre figura e fórmula em `core/voice/speechMarkLayout.ts`: um rótulo que a fórmula escrita não tem vai para a página, um símbolo dela fica só na fórmula; falta vê-lo com uma resposta de voz real); não se aplicam `CostLedgerTests` (só avaliações), `MascotMotionTests`/`HomeWindowTests`/`ExplanationLayoutTests`/`TypesetInkTests`/`MathLabelTests`/`FlowLayoutTests` (interface do Mac), `FormulaReaderTests`/`FormulaCleanupTests` (Pix2Text), `StudyStoreTests` (pacote Study desligado), `EvalInputTests`/`DemoScriptPlanTests`/`FigureRouteReportTests` (avaliação). Tratados também `FigurePacingTests` (`figurePacing.test.ts`), `PartStemReadTests` (casos de texto, em `core/anywhere/partStemRead.test.ts`; as imagens enviadas ao modelo são recortes do pdf.js) e `MascotFigureFocusTests` (`core/voice/mascotFigureFocus.ts`: a mascote vai para a parte da figura da resolução que o passo acrescenta, ampliada no sítio; verificado no browser com uma cena de teste; o caso do `MascotController` é da interface do Mac). `StageLayoutTests`: a coluna da direita já segue a ordem do Mac (Fórmulas, figura, gráfico, ilustração); o palco compacto do Windows depende do modo e não da altura da janela. `AnswerTextLayoutTests` também (`core/problems/answerTextLayout.ts`: a resposta longa em linhas, as alíneas respondidas em palavras escritas por extenso e o resto tipografado). A auditoria está completa: os ficheiros que faltam não se aplicam ao Windows. Feitos também o `modelRegions` do Mac (uma primeira alínea logo abaixo do enunciado começa onde ele acaba) e as regras das marcas de voz na fórmula (`core/voice/speechMarkLayout.ts`): um rótulo da figura vai para a página, um símbolo é anelado, e uma frase ou uma palavra que não é símbolo sublinha a fórmula inteira. Para refazer a lista: `node scripts/mac-test-audit.mjs` (procura o nome de cada ficheiro de teste do Mac no código do porte). Estimativa (2026-11-18): 4 a 6 sessões até a app estar pronta (1–2 de portes, 1–2 de verificação ao vivo com a conta do Dinis, ~1 de testes no Windows real, e a distribuição quando houver assinatura e links). O pedido «visual aid» ao Haiku também (`core/problems/visualAid.ts`). O menu de estudo do explicador está feito (`core/explanation/studyAction.ts`) e verificado no leitor. Feito também: a seleção de texto no leitor (camada de texto do pdf.js, botão «Ask» e Enter; prosa abre o excerto, uma linha de matemática abre o explicador de fórmulas, este último ainda sem PDF de teste com matemática em texto). Falta experimentar com sessão iniciada (voz premium, «Explica-me», tutor por voz): precisa da conta do Dinis.
- **Última atualização:** 2026-11-16
- **Bloqueio que só o Dinis resolve:** nenhum para desenvolver. Para distribuir: assinatura (PARA-O-DINIS ponto 4) e URL e chave das atualizações (ponto 5).

## Ambiente (máquina do Dinis, Windows 11 Home x64)

| Ferramenta | Estado | Como foi instalada |
|---|---|---|
| winget 1.29 | já existia | — |
| WebView2 Evergreen 157 | já existia | — |
| Git 2.56 | instalado | `winget install Git.Git` |
| Node 26.13 LTS (npm 11.20) | instalado | `winget install OpenJS.NodeJS.LTS` |
| Rust 1.100 (rustup, stable-msvc) | instalado | `winget install Rustlang.Rustup` |
| VS 2022 Build Tools 17.14 (C++ x64 + ARM64) | instalado | `winget install Microsoft.VisualStudio.2022.BuildTools` com o workload `VCTools` |

Os instaladores foram lançados com `--accept-source-agreements --accept-package-agreements` (aceitam as licenças dos pacotes em nome do Dinis, que autorizou as instalações).

Nas sessões, o PATH não traz as ferramentas novas: usar `C:\Program Files\nodejs`, `C:\Program Files\Git\cmd` e `%USERPROFILE%\.cargo\bin`.

**Cuidado com as ferramentas desta sessão:** escrever código com barras invertidas pela linha de comandos (Bash/heredoc) perde-as (`\\` → `\`) e os escapes `\uXXXX` viram o próprio carácter. Código com `\` vai sempre pelo Write; `npm run lint` apanha caracteres invisíveis que escapem.

## Estrutura de pastas

```
Learnlayer/
├─ CLAUDE.md               instruções de construção (não alterar)
├─ referencia-mac/         código Swift, backend e capturas — só leitura, fora do git
├─ exames/                 PDFs de teste — fora do git
├─ core/                   TypeScript puro, sem DOM: porte fiel da lógica Swift
│  ├─ account/             AppLogin (PKCE), HomeRoute, AccountModel
│  ├─ ai/                  AIGateway, BackendClient, ModelClient (SSE), PartialJSON, ModelRouting, DiskCache
│  ├─ pdf/                 PageText (texto + caixa de cada carácter), colunas, ordem de leitura, pdf.js → PageText
│  ├─ problems/            QuestionDetector, QuestionPages, RouteDecision, ProblemSolution, ChoiceCheck, SignTable, Passage…
│  ├─ testing/             páginas de teste (CoreText imitado, PDFs reais via pdf.js em Node)
│  ├─ prompts/             prompts e esquemas (swift/*.json gerados do Mac; problemPrompt.ts junta-os)
│  ├─ math/                Expression/Verifier, LatexText
│  ├─ illustrations/       FigureTopic
│  ├─ notch/               NotchMode, NotchAction, NotchLayout
│  ├─ i18n/                leitor das traduções + locales/ (gerados do .xcstrings) + windows/ (texto próprio)
│  ├─ mocks/               Mock*.json do Mac (respostas falsas para desenvolver sem API)
│  └─ platform.ts          o que muda entre sistemas (nome do dispositivo, atalhos)
├─ ui/                     React + Vite, só apresentação
│  ├─ windows/             main (janela principal), pill, reader (leitor de PDF)
│  ├─ reader/              ReaderDocument (pdf.js)
│  ├─ components/          SettingsKit, Sheet, Icon (Segoe Fluent), Mascot
│  ├─ account/             accountStore, demo (?demo=…)
│  └─ native.ts            a única porta para o nativo
├─ src-tauri/              Rust: config, session, api, tray, data_files, platform/ (windows/: pill, credenciais)
├─ scripts/                xcstrings → locales, extração dos prompts Swift, verificação de caracteres invisíveis
├─ docs/                   PROGRESSO, DECISOES, PARA-O-DINIS, CUSTOS, fase-N
└─ .github/workflows/      CI em windows-latest (build + testes, sem segredos)
```

Os testes ficam ao lado do código (`*.test.ts`), portados de `referencia-mac/LearnLayerTests/` com os mesmos casos.

## Plano das fases

| Fase | O quê | Estado |
|---|---|---|
| 0 | Esqueleto: Tauri 2 + React + TS + Vite + Vitest + Rust, lint, CI, traduções (609 chaves, en + pt-PT) | ✅ feito (`cargo test` por verificar: SAC) — `fase-0.md` |
| 1 | Conta e plano: pílula, tray, janela principal, login PKCE e por código, deep link, Credential Manager, `/v1/me`, checkout | ✅ núcleo + interface; nativo escrito, por compilar — `fase-1.md` |
| 2 | Núcleo portado (`core/`) e cliente de IA (SSE, refresh no 401, erros, cache) | ✅ feito; chamada real por verificar — `fase-2.md` |
| 3 | Leitor de PDF (pdf.js) e palco (menu, Hint, Let me try, Solution, Ask, Try a Similar One) | ✅ feito no browser com mocks; explicador de fórmulas passou para a fase 6 — `fase-3.md` |
| 4 | Alt-clique em qualquer app (hook, UIA, PDF por caminho, captura + OCR, transcrição rápida) | ✅ núcleo, palco e nativo escritos; nativo por compilar e medir (SAC) — `fase-4.md` |
| 5 | Voz e mascote (TTS, STT, push-to-talk, «Explica-me») | ✅ feito no browser; voz pt-PT, microfone e latência por verificar — `fase-5.md` |
| 6 | Figuras (templates, 3D, quadros de sinais, diagramas temporais, código) | ✅ feito no browser, salvo 3D e figuras animadas — `fase-6.md` |
| 7 | Onboarding, Memória, Definições completas | ✅ feito no browser; caminho completo com a app compilada por verificar — `fase-7.md` |
| 8 | Distribuição (instalador, assinatura, atualização, sincronização cifrada) | ✅ sincronização cifrada (testada), arranque com o Windows, atualizações, script do instalador e CI; instalador por gerar (SAC) — `fase-8.md` |

## O que ainda falta portar, por fase

- **Fase 3 (feito, salvo):** `QuestionTranscription` (blocos), `QuestionSession` (o coração: cache, escalada, `confirm`), `SolutionReveal`, `StatementQuotes`, `SolveProgress`, `TextHelp`/`SelectionAsk` (builder do prompt v5), `ProblemVariant` (builder), `ExplanationPrompt` (builder v14), mensagens de recusa no palco.
- **Fase 4 (feito, salvo):** ler antecipadamente o PDF à frente antes do primeiro clique; `SelectionSession` (fase 7, com a pílula).
- **Fase 5 (feito, salvo):** STT nativo do Windows; `holdingTheSymbol`, `namingTheFormula` e `VoiceTutorGuard` (com as figuras); gestos da mascote; `SpeechActivity` e os testes de `NotchGlyphTests` que ficaram.
- **Fase 6 (feito):** `IllustrationPrompt` (v22), `ComplexFigure`, templates, figuras pré-feitas e 3D (ver «Próximo passo»).
- **Fase 7 (feito, salvo):** clipes de voz do onboarding com as teclas do Windows (PARA-O-DINIS, ponto 9). `BrainSync*` passou para a fase 8.

## Deteção nos exames de `exames/` (relatório, `EXAM_LABELS=1 npx vitest run scripts/exam-labels.test.ts`)

- Matemática A, FQ A, Geografia A, Filosofia: etiquetas como esperado (5.(AE2018)/5.(AE2023)…).
- Biologia e Geologia, Português, História A, Francês, Inglês: em algumas páginas a numeração mistura «II.1» com «2», «3» (grupos que recomeçam a numeração). Falta comparar com a app Mac nos mesmos PDFs (o texto do pdf.js pode vir por outra ordem que o do PDFKit). Cada página leva no máximo ~20 ms.

## Reparos ao Mac (comportamentos portados tal como estão)

- `DiskCache.store` tira da memória a entrada mais antiga quando passa do limite, mas o `save()` funde com o ficheiro e volta a trazê-la: o ficheiro em disco nunca encolhe. Portado igual (teste em `core/ai/diskCache.test.ts`).
- `QuestionBand.isSuspect` toma por suspeita uma faixa com mais de 70 % da altura da página e procura então um bloco mais pequeno: uma pergunta que ocupa quase a página toda (Matemática A 2026, item 3, com tabela, figura e texto de completar; o enunciado do grupo 1 de Geografia A com duas figuras) fica cortada a meio no caminho do ecrã. Visto no relatório `scripts/screen-labels.test.ts`; portado igual.
- Um clique acima da primeira de várias etiquetas visíveis é tomado pelo cabeçalho do exame e não dá nada (`QuestionLocator.locate`, igual ao Mac). Numa janela com scroll, em que a etiqueta da pergunta clicada ficou acima da borda, isso acontece em 15 de 37 casos (relatório `scripts/screen-labels.test.ts` sobre `scripts/browser-window.mjs`, scroll de 300 px), e 6 dos outros 22 levam alíneas que não são da parte clicada. Para o resolver é preciso saber onde começa a área visível da página (abaixo da barra do browser); fica por fazer.
- Alguns prompts falam do «Mac» e do «SwiftMath» (`QuestionTranscription.instruction`). Ficam iguais: a versão do prompt entra na chave da cache partilhada.

## Riscos do Alt-clique (Fase 4)

1. **Hook lento é removido pelo Windows.** `WH_MOUSE_LL` tem de responder em menos de `LowLevelHooksTimeout` (~300 ms; no Windows 10+ o hook é removido em silêncio após alguns atrasos). O hook corre numa thread própria com o seu message loop, só decide «engolir ou passar» e envia o resto por canal. Um vigia verifica periodicamente que o hook ainda responde e reinstala-o.
2. **O Alt solto ativa a barra de menus.** Depois de engolir o clique, injeta-se `VK_NONAME` (0xFF) antes do Alt subir, para a app de baixo não entrar no modo de menu. A testar em Edge, Chrome, Word, Acrobat.
3. **Engolir o `WM_LBUTTONDOWN` mas não o `UP`** deixa a app de baixo com o botão «preso». Engolem-se os dois (o `UP` correspondente ao `DOWN` engolido).
4. **Apps elevadas (admin).** Um hook de um processo normal não vê cliques em janelas elevadas (UIPI). Não há solução sem elevar a app; fica documentado e a pílula explica.
5. **UI Automation no Chrome/Electron** só acorda quando um cliente UIA pede a árvore; a primeira leitura pode ser lenta ou vazia. Acordar a acessibilidade ao detetar a janela à frente, não no clique.
6. **`TextPattern.RangeFromPoint`** não existe em todos os controlos (Firefox e PDFs do Edge variam). Ordem de recurso: PDF por caminho → UIA → captura + OCR → transcrição na nuvem.
7. **Caminho do PDF aberto.** O Edge e o Acrobat não expõem o caminho de forma uniforme; combina-se título da janela, valor UIA da barra de endereço (`file:///…`) e ficheiros recentes.
8. **DPI por monitor.** Coordenadas do hook são físicas; UIA e captura têm de usar o mesmo espaço. Tudo per-monitor DPI aware v2, testado a 100/125/150/200 %.
9. **Janela do palco sem roubar o foco** mas a aceitar teclado, com o primeiro clique a funcionar logo (`WS_EX_NOACTIVATE` não serve porque precisamos de teclado; ativa-se a janela e devolve-se o foco ao fechar).
10. **Esc global** enquanto o palco está aberto: hook de teclado de baixo nível só ativo nesse período.
11. **Janelas protegidas** (Safe Exam Browser, campos de palavra-passe, bancos): lista de exclusão por processo e verificação `IsPassword` via UIA antes de ler.
12. **`Windows.Media.Ocr` sem pt-PT instalado:** recorre a `en` ou à língua do perfil; a transcrição na nuvem cobre o resto.

## Registo

- 2026-11-22 — Relatório de melhorias para o Claude do Windows (`docs/RELATORIO-MELHORIAS-2026-11-22.pdf`, fonte `.html` ao lado), só relatório e sem gasto de API: cada problema da parte D com o mecanismo do Swift (ficheiro e linha) e o que mudar. Decisões do Dinis: resposta de texto sem caixa, marcador amarelo como o `EvidenceAnswerView`, azuis um ponto mais escuros.
- 2026-11-22 — Teste ao vivo no Mac, parte D, só relatório (`docs/RELATORIO-MAC-2026-11-22-D.md`, app de `main` f1d45e5): «Try a Similar One» dá −0,5 para cos(5π/6) (D1, crítico, também no Swift); texto de apoio do Português com o rodapé contado como linha e números desviados (D2); recorte corta a figura nomeada (D3); alínea errada perto da margem da janela (D4); resposta de texto achatada (D5); asteriscos de Markdown (D6). ⌥-clique no Safari, Esc e pílula funcionam. ~0,35 USD.
- 2026-11-22 — Teste ao vivo no Mac, parte C (`docs/RELATORIO-MAC-2026-11-22-C.md`): PR #8 fundido (fundo escuro verificado), Português Q3 inteiro, legendas e sinais, largura dos passos, um só azul do sistema, recorte sem rodapé, resposta fixa com só os passos a fazer scroll, texto de apoio na coluna da direita, menos círculos. 2076 testes.
- 2026-11-17 — O passo em foco comanda a figura: redução do circuito e parte do sólido (testes do Mac). 808 testes.
- 2026-11-17 — Sólidos fixos do Mac (cone, cilindro, esfera, paraboloide, toro, revoluções, esfera cortada) desenhados pelo construtor genérico. 804 testes.
- 2026-11-17 — Sólidos em 3D com three.js: construtor das malhas do Mac (todas as variantes, com os testes dele) e vista rodável no palco. 801 testes.
- 2026-11-17 — Sólidos: leitura segura das fórmulas e verificação do volume contra a resposta (testes do Mac). 790 testes.
- 2026-11-17 — Circuitos: resolvedor e verificação do Mac (com os testes dele), colocação na grelha do Mac e esquema 2D em SVG no palco. 780 testes.
- 2026-11-17 — Testes na app real: corrigidos o «Pergunta I» do OCR, o texto estragado sem região, a seleção do leitor de PDF do Chromium (copiada, área de transferência reposta), o teclado que ficava na pílula e o pedido do microfone do WebView2. Utilitários em `scripts/desktop-test/`.
- 2026-11-17 — O Dinis desligou o Smart App Control. O instalador do CI instalou-se e a app abriu (janela principal com a introdução, pílula no topo). `cargo fmt` e `cargo test` (22) passam localmente.
- 2026-11-17 — Instalador experimentado neste PC: o Smart App Control bloqueou-o antes de correr. Para abrir a app falta a assinatura ou outro PC.
- 2026-11-17 — Primeira compilação do Rust (no CI). Correções: uma linha de formatação, 9 avisos do clippy, e o manifesto da app embutido pelo linker para os testes arrancarem. CI todo verde (22 testes Rust) e instalador em `dist/`.
- 2026-11-17 — O Dinis tornou o repositório público, o que deixa o CI grátis. Push das notas e nova corrida do CI.
- 2026-11-16 — GitHub CLI instalado (`winget install GitHub.cli`). O Dinis entrou na conta Dinnisz e autorizou o push. Repositório privado `learnlayer-windows` criado e `main` enviado. O primeiro CI não arrancou por falta de faturação no GitHub.
- 2026-11-16 — Depois da fase 8: as ações da pílula passaram a funcionar. «Perguntar sobre este exercício» e as sugestões chegam ao palco, «Silenciar» também. «Capturar uma área» congela o monitor e deixa arrastar um retângulo; «Explicar texto selecionado» lê a app à frente. O texto selecionado abre uma passagem própria (`SelectionSession`). 762 testes.
- 2026-11-16 — Fase 8 fechada: sincronização cifrada da memória no formato do Mac (WebCrypto, testes do Mac e o vetor do RFC 7748), memória fundida entre janelas, «Abrir com o Windows», atualizações com «Reiniciar para atualizar», `scripts/build-installer.ps1` e trabalho do CI. O instalador não sai nesta máquina (o SAC bloqueia a compilação e agora também o `rustfmt`). 759 testes.
- 2026-11-16 — Fase 7 fechada: memória local com o plano pedagógico, páginas Memória e Documentos com dados reais, Definições completas, onboarding de oito ecrãs com a pergunta de exemplo a abrir o palco. 740 testes.
- 2026-11-14 — Pacote extraído; ferramentas instaladas; Fase 0 (esqueleto, traduções, CI) e Fase 1 (conta, plano, pílula, tray, sessão nativa). O SAC bloqueia o `cargo build`.
- 2026-11-14 — Pedido do Dinis (num fork): código do sistema operativo atrás do trait `Platform`; textos, nome do dispositivo e atalhos dependentes da plataforma. Feito.
- 2026-11-15 — Fase 2: núcleo portado (279 testes), prompts e esquemas extraídos do Swift palavra a palavra, cliente SSE, cache em disco.
- 2026-11-15 — Fase 6 fechada (sem 3D nem figuras animadas): templates, renderizador SVG, curva arrastável, quadro de sinais, plano complexo, espaço Oxyz, prompt v22, código com cores VS Code, diagramas temporais, explicador de fórmulas. 684 testes.
- 2026-11-15 — Fase 5 fechada: voz premium ou do sistema, tecla de falar, transcrição na nuvem, tutor por voz, «Explica-me» (lição v14, DeepSeek com o Sonnet por trás), mascote animada. 572 testes.
- 2026-11-15 — Fase 4 fechada: lado nativo escrito (hooks, UIA, captura, OCR, caminho do PDF, janela do palco), pílula com «Ativar Alt-clique». Por compilar e medir: SAC. 506 testes.
- 2026-11-15 — Fase 4 (em curso): núcleo do Alt-clique portado com os testes do Mac (QuestionCropTests, OptionClickFixes, PDFQuestionRead, FastTranscription, Preread); palco por cima do ecrã. 501 testes.
- 2026-11-15 — Fase 3 fechada: TextHelp v5 na pergunta livre, ProblemVariant («Try a Similar One»). 430 testes.
- 2026-11-15 — Fase 3: palco sobre o leitor (`ui/stage/`), verificado no browser com o exam.pdf do Mac.
- 2026-11-15 — Fase 3: SolutionProvider + QuestionSession (núcleo) com testes; 415 testes.
- 2026-11-15 — Fase 3 (em curso): detetor de perguntas com os testes do Mac (páginas sintéticas e `exam.pdf`/`teste-modelo-eo.pdf` via pdf.js), RouteDecision, QuestionPages, leitor pdf.js. 340 testes.

## Próximo (2026-11-19, depois do teste ao vivo)
Ramo `fix/windows-live-test` (PR #3). Feito hoje: créditos em vez de pedidos (patch do Mac), barras de scroll escondidas e arrasto com o rato (`ui/dragScroll.ts`), sublinhado com fade, focos dos passos no recorte certo, menu sempre visível sob uma pergunta alta. Referência: `COMO-FUNCIONA-MAC.md` e `MODELOS-E-PLANOS.md` (enviados pelo Dinis, em Transferências).
Feito em 2026-11-20 (mesmo ramo): pergunta compacta cede só o que a resolução mede (`ui/stage/questionScale.ts`, piso 11 pt); `FitToHeight` do palco com piso 1 / 0,83 (`stageFitFloor`); colunas pelas contas do Mac (`core/problems/explanationLayout.ts`, testes portados); sem figura, fórmulas numa coluna lateral quando a janela tem ≥ 1000 pt; resposta curta no topo da coluna das palavras, longa (> 36) por cima; numa só coluna a figura vai por cima dos passos e o gráfico (260) depois; sublinhados e anel de foco na pergunta tipografada a partir do ecrã (`ui/stage/typesetUnderlines.ts`).

Também em 2026-11-20: coluna lateral do palco nos modos pista, tentar e perguntar (fórmulas, desenho e curva de 280, ≥ 1000 pt); espaço pergunta → trabalho 16/8; passos como o `SolutionOverview` (números de 20 pt, 4 entre passos, passo da lição a azul e os outros a 45 %, ramos e dados citados só no passo aberto); rodapé na ordem do Swift; pergunta compacta só com a resolução e um clique nela alterna para o tamanho de leitura; recorte do ecrã e pergunta tipografada dimensionados como o recorte do PDF (corpo 13 pt / 17 pt); tipografia de exame (STIX Two Text ou serifa, 4 de entrelinha, 6/12, matemática 1,12× e 1,2×); lente no dado da pergunta tipografada; pergunta semelhante desenhada no lugar da original com a cápsula azul e «Original»; pista e «Deixa-me tentar» como o painel do Mac; fórmulas e quadro de sinais encolhem à largura da coluna; sombra e entrada do fundo nos valores do Mac. Verificado no browser com `overlay.html?demo=anywhere` (1366×768, 1000×768, 640×900); a pergunta tipografada (sublinhados, lente, tamanho) só por testes e código, porque a demo com mocks mostra o recorte.

**Porte do Mac em 5701363 (2026-11-20).** A cópia em `referencia-mac/` era de ~5/11 e tinha trabalho local do Mac que não está no GitHub; agora é o `main` do `Dinnisz/LearnLayer` em `5701363` com esse trabalho local juntado (`referencia-mac/REFERENCE_COMMIT`; a cópia antiga em `referencia-mac-2026-11-05/`, fora do git; ver `docs/DECISOES.md`). Portado com os testes do Mac: prompts (resolução v36, transcrição rápida fq5) e 612 textos; caixa de figura (sólido 3D e gráfico, «3D | Gráfico», `FigureBoxSize`, o sólido pedido quando a resolução chega e mostrado uma só vez); grafia da página (`PrintedSpelling`) e rótulo «l)» lido como «1)»; resposta em duas línguas vai ao modelo forte (`SolutionLanguageCheck`); «R∖{0}» nas notas; texto TeX com glifos perdidos lido da imagem e rótulo «6)(3.0)»; texto de apoio das perguntas de leitura (linhas numeradas, verso «v. 14» ou linha «l. 12», notas, página anterior, seguimento com o texto); um verso por linha no excerto; detetor com alíneas além de h), rótulos colados, grelhas em duas colunas, rótulos em linhas próprias e números a meio da linha; área da pergunta no PDF (linha da grelha, grupo inteiro, fim em «FIM»), clique numa grelha, enunciado do grupo com as alíneas por ordem; relações negadas (≠, ∉) e verificação de relações e raízes numa leitura; letra da alínea em itálico na pergunta tipografada («l)» não parece «1)»); cache de resoluções por língua do tutor (a mesma chave que o Mac).

Feito depois (2026-11-20, à tarde): auditoria 3D (`Figure3DAuditTests`: respostas lidas com \text{u.v.}, \dfrac e «u.v.», valor exato a 0,5 %, sólidos fixos verificados pelo volume quando a resposta é um volume, o modelo √x desenha a curva que lhe dão, secções quadradas de pé sobre a base, O como origem nas arestas, retas e planos, arestas com plica, pirâmides pelo vértice); pergunta de volume em 3D recebe sólido 3D ou nada, e um sólido rodado no eixo errado roda no eixo do enunciado; câmara do 3D recua só o necessário (`Figure3DFraming`); números dos eixos fora da curva (0f76bd7, 9574a07, com o teste do Mac); clique na outra página de duas lado a lado e linhas lidas aos bocados (`PDFPlacementTests`). Também: preço pelo modelo que serviu a resposta e estimativa de um stream fechado sem custo (`ServedModel`); «\frac» com uma só barra a sobreviver ao JSON e pergunta posta de lado duas vezes sem terceira leitura paga (transcrição rápida); sem rascunho quando o texto da janela é uma fórmula estragada; cabeçalho `X-LearnLayer-Continuation` na confirmação pelo modelo forte e na lição da mascote (o servidor deixa-as passar 10 % do limite); predefinições Plus 120 e Pro 280 créditos por dia. Não se aplicam ao Windows: `ChoiceKeys` (o palco do Windows toma o teclado ao abrir) e a largura do campo «Perguntar» (já era 720, o `readableMeasure`).

Falta do porte de 5701363 (por ordem de valor):
- Leitura antecipada: a ordem nova e a memória dos PDFs clicados (`PrereadMemory`) estão portadas com os testes; não se liga à interface (ver DECISOES, «O que do porte de 5701363 fica de fora»: o Windows não recebe aviso da janela da frente, e o leitor e o Alt-clique leem o texto do PDF de graça no clique).
- Números de pergunta numa margem (`ocr::lines_with_gutter_labels`, porte de `QuestionRegion.withGutterLabels`): medido em páginas reais dos exames (`scripts/render-page.mjs` e `ocr_on_a_saved_page`). Nas provas de 2026 não há números sozinhos na margem; o que se perdia eram os números dentro da etiqueta cinzenta dos itens obrigatórios («✱ 1.1.»), agora lidos com `ocr::without_fills` e a releitura das etiquetas (ver DECISOES). Relatório de ponta a ponta: `SCREEN_LABELS=<pasta> npx vitest run scripts/screen-labels.test.ts` (as páginas feitas com `scripts/render-page.mjs` e `ocr_on_a_saved_page` com `LEARNLAYER_OCR_JSON=1`): 132 de 132 perguntas das 71 páginas (2–9) encontradas a partir do ecrã, 71 de 71 nas páginas 10–16, e 201 de 201 com as páginas numa janela de browser composta (`scripts/browser-window.mjs`: barra, fundo cinzento, scroll); os cliques no meio de cada pergunta e na sua última linha também a encontram (802 de 802), e nenhum recorte leva a etiqueta de outra pergunta. Falta vê-lo num Alt-clique real num PDF aberto no browser.
- Fora do Windows: Sparkle, DMG, Pix2Text e a leitura local do Mac (Vision), painel de administração e códigos de promoção (backend).

Falta:
1. **Ctrl + Windows não começa a ouvir** no PC do Dinis (clicar na mascote funciona). **Causa provável encontrada em 2026-12-30:** o tao regista o processo para «raw input», e o Windows deixa de chamar o hook de teclado do próprio processo quando uma janela dele está à frente (o palco). Corrigido com `device_event_filter(Always)` em `lib.rs`; falta confirmar com a mão do Dinis no PC. O que se sabia antes: Em 2026-11-20 ainda não havia `%APPDATA%\LearnLayer\talk-debug.jsonl`, mas esse ficheiro só é escrito numa build de desenvolvimento. Agora o Rust regista cada começo e fim em `talk-keys.jsonl`, em qualquer build (só a hora e o estado; PARA-O-DINIS, ponto 0a): sem linhas, o hook não vê a tecla; com linhas, o problema está na interface. O caminho no Rust (`hook.rs`, `talk_key_event`/`update_talk`) e o evento `talk` parecem certos.
2. ✅ Caixa de figura com separadores: feita em 2026-11-20 com a referência nova (abaixo); vista no browser (`overlay.html?demo=anywhere`, 1366×768): «Figura | Gráfico» trocam, a caixa fica abaixo das fórmulas e chega-se a ela com scroll, como no Mac (o painel fica ao seu tamanho). Os sólidos de `?demo=circuit` cabem inteiros na vista 3D com a câmara nova.
3. Focos de blocos de texto na pergunta tipografada: feitos em 2026-11-20 (`Transcriptions.focusedBlock` com teste, `TypesetBlockFocus` no palco: a linha inteira de texto ou a fórmula com folga, como os `spans` do Mac); vistos no browser com `overlay.html?demo=typeset` (a pergunta do circuito resolvida por uma resposta falsa que traz a leitura da imagem e um foco por passo, `core/mocks/DemoTypesetSolution.json`): a linha dos dados com o anel em toda a largura, como os `spans` do Mac, a figura com o anel dentro dela e a opção B, e no passo aberto as palavras citadas sublinhadas na pergunta tipografada (uma citação com LaTeX que não está letra a letra na transcrição não se sublinha, como no Mac); falta só uma transcrição de um modelo real. Resolução numa janela compacta (≤ 420 pt): feita em 2026-11-20 como o `compactSolution` do Mac (passos só com o título até serem abertos, ao lado só a figura até 200 de altura, fórmulas e gráfico de 150 por baixo); vista no browser a 1000×400, e a 1366×768 nada muda.
4. Ver ao vivo, numa pergunta lida do ecrã com transcrição, a lente e o tamanho da pergunta tipografada. Os sublinhados numa pergunta lida como texto já se veem no browser com `overlay.html?demo=sample` (a pergunta de exemplo do onboarding e a sua resolução de exemplo: passar o rato num passo sublinha «from 0 to 20 m/s»).

Lote 1 de analogias revisto em docs/analogias/README.md. Ficam 64 cenas sem guião.

Lote 2 de analogias revisto em docs/analogias/README.md. Ficam 56 cenas sem guião.

Lote 3 de analogias revisto em docs/analogias/README.md. Ficam 48 cenas sem guião.

Lote 4 de analogias revisto em docs/analogias/README.md. Ficam 40 cenas sem guião.

Lote 5 de analogias revisto em docs/analogias/README.md. Ficam 32 cenas sem guião.

Lote 6 de analogias revisto em docs/analogias/README.md. Ficam 24 cenas sem guião.

Lote 7 de analogias revisto em docs/analogias/README.md. Ficam 16 cenas sem guião.

Lote 8 de analogias revisto em docs/analogias/README.md. Ficam 9 cenas sem guião.

Lote 9 de analogias revisto em docs/analogias/README.md. Fica uma cena sem guião.
