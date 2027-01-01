# Decisões

Cada entrada: data, dúvida, escolha, porquê.

## 2026-11-14 — `.claude/settings.json` do pacote não foi extraído
- **Dúvida:** o zip trazia um `settings.json` que dá permissão automática a `powershell:*`, `winget install`, `npm`, `cargo`, `git`.
- **Escolha:** ficou de fora; o Dinis foi avisado e pode pedi-lo.
- **Porquê:** alargar as permissões do agente a partir de um ficheiro descarregado deve ser uma escolha explícita do Dinis.

## 2026-11-14 — Um só `package.json` na raiz
- **Dúvida:** workspaces npm (`core`, `ui`) ou um pacote único?
- **Escolha:** um pacote único na raiz; `core/` e `ui/` são pastas, com a regra de lint «`core/` não importa de `ui/` nem do DOM» (tsconfig próprio sem `lib: dom`).
- **Porquê:** menos peças no CI e no Tauri; a separação que interessa (core sem DOM) é garantida pelo compilador.

## 2026-11-14 — Leitura dos ficheiros-chave por fase
- **Dúvida:** a secção 10 manda ler logo `QuestionSession.swift`, `QuestionOverlay.swift`, `AnywhereController.swift`, etc. (mais de 6 000 linhas).
- **Escolha:** no arranque li os de conta, gateway, pílula e janela principal (Fases 0–1) e a estrutura dos restantes; os grandes são lidos por inteiro no início da fase que os porta.
- **Porquê:** o contexto da sessão é resumido ao longo do trabalho; ler um ficheiro muito antes de o portar obriga a relê-lo.

## 2026-11-14 — Smart App Control: não contornar
- **Dúvida:** o SAC bloqueia os build scripts do Rust (erro 4551). Tentar contorná-lo (WSL, toolchains alternativas, desligar o SAC)?
- **Escolha:** não. Fica registado em `PARA-O-DINIS.md` (ponto 1) com as opções; continuo com `core/` e `ui/`, que não dependem do nativo. O Rust que for escrito entretanto fica marcado «não compilado».
- **Porquê:** é uma proteção de segurança da máquina, e desligá-la é irreversível. A decisão é do Dinis.

## 2026-11-14 — A sessão vive no lado nativo
- **Dúvida:** onde ficam os tokens e quem faz o refresh? A app tem várias janelas (principal, pílula, palco), cada uma com o seu contexto JavaScript.
- **Escolha:** tokens no Credential Manager, lidos e renovados em Rust (`session.rs`), atrás de um `Mutex` assíncrono; as janelas pedem `session_access_token(force)`. O `BackendClient` em TypeScript faz as restantes chamadas com esse token.
- **Porquê:** o refresh token é rotativo; dois refreshes em paralelo, vindos de duas janelas, gastavam o mesmo token e terminavam a sessão. Só o processo nativo consegue serializar entre janelas (é o papel do `actor SessionCoordinator` no Mac).

## 2026-11-14 — Marca «ref 2026-11-04» nos portes
- **Dúvida:** o CLAUDE.md pede `// Port of … @ <commit da referência>`, mas a cópia em `referencia-mac/` não traz git.
- **Escolha:** `@ ref 2026-11-04`, a data do «Estado dos ramos» em `referencia-mac/CLAUDE.md` (main em `7ec708c` mais o ramo `feat/local-first` instalado).
- **Porquê:** é a identificação mais precisa que a cópia permite.

## 2026-11-14 — Ícones: nomes SF Symbols no código, glifos Segoe Fluent no ecrã
- **Dúvida:** o código portado refere símbolos da Apple (`folder`, `gearshape`…).
- **Escolha:** `core/` mantém os nomes do Mac (os testes portados comparam-nos); `ui/components/Icon.tsx` traduz cada nome para um glifo Segoe Fluent Icons (com Segoe MDL2 Assets como recurso no Windows 10).
- **Porquê:** paridade com os testes do Mac e aparência nativa no Windows (CLAUDE.md §7).

## 2026-11-14 — Textos que dizem «Mac»
- **Dúvida:** várias chaves do `.xcstrings` dizem «this Mac», «⌥-click», «every Mac».
- **Escolha:** as chaves ficam iguais (regra 10: mesmas chaves). O valor mostrado no Windows vem de uma camada de substituição (`ui/locales/windows-overrides.*.json`) que troca «Mac» por «computer/computador» e «⌥-click» por «Alt-click/Alt-clique», como o CLAUDE.md indica («That sign-in link didn’t match this computer.», «Alt-click in any app»).
- **Porquê:** mantém a paridade de chaves com o Mac sem mostrar texto errado no Windows.

## 2026-11-14 — Código do sistema operativo atrás de um trait `Platform` (pedido do Dinis)
- **Dúvida:** esta app vai mais tarde substituir também a versão Mac. Onde fica o código que só existe no Windows?
- **Escolha:** todo o código específico do Windows (hook do rato, UI Automation, OCR, acrílico, pílula no topo, instalador) fica em `src-tauri/src/platform/windows/`, atrás do trait `Platform` de `src-tauri/src/platform/mod.rs`. No frontend, `ui/native.ts` é a única porta para o nativo. A interface React, o palco, a matemática, a mascote, a API e os prompts não dependem de nada do Windows. Nada é implementado para o Mac agora: `platform::current()` só tem o ramo Windows.
- **Porquê:** um porte para o Mac passa a ser acrescentar `platform/macos/`, sem tocar no resto.
- **Por fazer:** mover para `platform/windows/` o `CredentialManager` (`session.rs`), `data_dir`/`COMPUTERNAME` (`config.rs`); tornar a tabela de textos do Windows (`core/i18n/windows/`), o prefixo «Windows ·» de `deviceNameFor` e o «Ctrl+» da barra lateral dependentes da plataforma.

## 2026-11-15 — `QuestionDetector` passa para a Fase 3
- **Dúvida:** o CLAUDE.md põe o `QuestionDetector` no núcleo da Fase 2, mas no Mac ele lê uma `PDFPage` (texto, caixas de cada carácter, seleções, colunas).
- **Escolha:** porta-se na Fase 3, junto com o leitor pdf.js, contra uma interface de página pura (`core/pdf/page.ts`: texto, caixa de cada carácter, caixa da página) que o pdf.js preenche e que os testes constroem à mão como o Mac faz com `Self.page(...)`. As partes que só leem texto (`QuestionLabels`, `TextNormalizer`, `ChoiceCheck`) já estão portadas.
- **Porquê:** portar agora obrigava a inventar a geometria do pdf.js antes de a ter; os testes de `QuestionDetectorTests` só fazem sentido com páginas reais (`Tools/TestPDFs/`).

## 2026-11-15 — Caracteres invisíveis no código
- **Dúvida:** as ferramentas de escrita desta sessão transformam escapes como ` ` no próprio carácter; num regex, um separador de linha literal parte o código, e um espaço não separável é invisível na revisão.
- **Escolha:** `scripts/escape-invisible.mjs` escreve esses caracteres como escapes; `npm run lint` corre-o com `--check`.
- **Porquê:** o código tem de dizer o que faz à vista; o CI apanha qualquer recaída.

## 2026-11-15 — Prompts extraídos do Swift por um programa, não reescritos à mão
- **Dúvida:** a secção 6 manda portar os prompts palavra a palavra; são milhares de linhas com interpolações, escapes e LaTeX, e as ferramentas desta sessão alteram barras invertidas.
- **Escolha:** `scripts/extract-prompts.mjs` lê os literais e os dicionários de esquema do Swift e grava-os em `core/prompts/swift/` (no git). O TypeScript só junta os pedaços. Um teste re-extrai e compara sempre que `referencia-mac/` existe.
- **Porquê:** é a única forma de garantir «palavra a palavra» e a mesma chave de cache que o Mac. As duas linhas Swift que o avaliador não lê (`var graph = …` e o `if` que o segue) estão escritas como exceções explicadas no próprio gerador.

## 2026-11-15 — Funções dos prompts entram na fase de cada funcionalidade
- **Dúvida:** a Fase 2 pede «os prompts e esquemas»; vários prompts (`VoiceTutorPrompt`, `MascotLessonPrompt`, `IllustrationPrompt`, `ExplanationPlanner`…) têm funções que montam o pedido a partir de tipos que ainda não existem.
- **Escolha:** todos os textos e esquemas ficam extraídos já; as funções que os montam entram com a funcionalidade (lista em `PROGRESSO.md`).
- **Porquê:** portar a montagem sem os tipos obrigava a inventá-los e a reescrevê-los depois.

## 2026-11-15 — KaTeX: comandos que o renderizador do Mac aceita e o KaTeX não
- **Dúvida:** o `LatexText.normalized` do Mac escreve `\decimalcomma`, `\sen`, `\tg` (SwiftMath).
- **Escolha:** o `normalized` fica igual (mesmos testes); a interface define estes comandos como macros do KaTeX.
- **Porquê:** mantém o núcleo idêntico ao Mac e o texto bem desenhado no Windows.

## 2026-11-15 — Explicador de fórmulas soltas passa para a fase 6
- **Dúvida:** a secção 3.3 põe o explicador de fórmulas soltas (clicar numa equação → «Explain it / Show the graph / Let me try», `ExplanationPrompt` v14) no leitor da fase 3, mas metade dele é o gráfico com parâmetro arrastável e as curvas que se desenham, que são da fase 6.
- **Escolha:** a fase 3 fica com as perguntas de exame (detetor, palco, pista, tentar, resolução, pergunta livre, variante). O explicador de fórmulas (deteção de equações `EquationDetector`, prompt v14, menu e curva) entra na fase 6, com os gráficos.
- **Porquê:** sem os gráficos, o explicador ficaria com um terço do comportamento do Mac; assim chega completo e testado de uma vez.

## 2026-11-15 — Alt-clique num PDF: a pergunta mostra-se como a própria página
- **Dúvida:** no Mac, uma pergunta lida do PDF aberto noutra app é tipografada a partir do texto do PDF e as figuras são redesenhadas a partir dos traços da página (`VectorPage`); quando o texto perdeu a forma das fórmulas, o modelo lê a imagem (transcrição rápida) e o PDF é lido antecipadamente para isso (`DocumentPreread`, com teto de gasto).
- **Escolha:** no Windows, uma pergunta encontrada no PDF por caminho abre o mesmo palco do leitor da fase 3: o recorte da página desenhado pelo pdf.js (nunca do ecrã). O texto do PDF continua a ir para o modelo como no Mac. A leitura antecipada (`core/anywhere/preread.ts`) faz o plano do Mac (`PrereadPlan`, os mesmos testes) mas lê só o texto das páginas e as perguntas, de graça; o passo pago fica como gancho, com o mesmo teto. O redesenho das figuras a partir dos traços entra na fase 6.
- **Porquê:** o recorte do pdf.js é exato e sem custo, e é o que o leitor já mostra. Uma leitura paga antecipada só servia para tipografar texto que o recorte já mostra bem.

## 2026-11-15 — Sem leitor local de fórmulas no Windows
- **Dúvida:** o Mac lê a imagem da pergunta primeiro com um modelo local de fórmulas (`LocalQuestionReader`, Pix2Text em CoreML) e só depois pergunta à nuvem.
- **Escolha:** no Windows, o OCR local (`Windows.Media.Ocr`) dá só as linhas de texto: servem para encontrar a região da pergunta, o rascunho enquanto se espera e a verificação dos números. A leitura em LaTeX é sempre a transcrição rápida da nuvem (`core/problems/fastTranscription.ts`).
- **Porquê:** não há um modelo de fórmulas equivalente no Windows sem descarregar e correr um modelo próprio. Fica como melhoria possível.

## 2026-11-15 — Teste da confirmação tornado determinístico
- **Dúvida:** o teste «does not confirm an answer whose check fails» verificava `isConfirmed` no momento em que a resposta ficava pronta. A confirmação pelo modelo forte corre logo a seguir, por isso o teste dependia do tempo e falhou depois de a transcrição rápida acrescentar um passo assíncrono.
- **Escolha:** o teste espera pela confirmação e verifica que a resposta com a verificação falhada foi refeita pelo modelo forte (duas resoluções, `solvedByStrongerModel`), e que a resposta certa ficou confirmada sem segunda chamada.
- **Porquê:** verifica o mesmo comportamento, sem depender do tempo, e verifica mais do que antes.

## 2026-11-15 — Alt-clique no Windows: escolhas do lado nativo
- **Tecla que impede o menu do Alt:** `0xE8` (não atribuída), a que o AutoHotkey usa para o mesmo fim. O CLAUDE.md sugere `VK_NONAME`/`0xFF` «por exemplo»; o `VK_NONAME` (0xFC) é usado por alguns controladores de teclado.
- **Imagem da janela:** `PrintWindow` com `PW_RENDERFULLCONTENT` (a janela desenha-se a si própria). Assim o palco, que pode já estar visível com «Reading…», nunca aparece na imagem. Se sair em branco, copia-se do ecrã (`BitBlt`).
- **Caminho do PDF:** primeiro a barra de endereço do Edge e do Chrome (`file:///…pdf`, pela UI Automation); depois o nome no título da janela, procurado em Transferências, Ambiente de trabalho, Documentos e OneDrive (até 2 níveis). Ler os atalhos de «Recentes» exigia mais COM (`IShellLinkW`), e a procura nas pastas habituais cobre o caso comum.
- **Divisão do trabalho:** o Rust só recolhe (texto do documento e índice do ponto, bloco de elementos e vizinhos, linhas do OCR, píxeis). Escolher a pergunta (`questionRange`, alargamento aos vizinhos, `QuestionLocator`, `readClick`) é TypeScript em `core/anywhere/`, porque aí tem os testes do Mac e corre sem o Rust compilado.
- **Texto selecionado:** um Alt-clique em texto selecionado abre-o como pergunta (com «Ask about this exercise» e a resolução). O Mac abre aí uma sessão própria de explicação de passagem (`SelectionSession`), que entra com a pílula e o «Explicar texto selecionado» (fase 7).
- **Apps protegidas:** nada é lido no Safe Exam Browser, no Respondus LockDown Browser nem em gestores de palavras-passe (KeePass, KeePassXC, 1Password, Bitwarden), nem em campos de palavra-passe (`IsPassword` da UI Automation). Não há uma forma geral de reconhecer apps de banco no Windows: ficam cobertas pelo campo de palavra-passe.

## 2026-11-15 — Voz no Windows: o que fala e o que ouve
- **Voz do sistema:** a interface fala com a Web Speech API do WebView2, que usa as vozes do Windows. Em pt-PT escolhe-se uma voz de Portugal pela regra do Mac (`SystemVoicePlan`: «Joana» se existir, senão qualquer pt-PT, por exemplo «Microsoft Helia»). Nunca uma brasileira. Sem voz pt-PT instalada, a resposta aparece escrita durante o tempo de a ler, e a lição avança ao ritmo de leitura. Não se usa o `SpeechSynthesizer` nativo porque a Web Speech dá as mesmas vozes e as posições das palavras (para acender as marcas) sem Rust.
- **Voz premium:** igual ao Mac. Em pt-PT, com a voz premium ligada (por defeito) e sessão iniciada, fala a «Joana» da ElevenLabs (Flash v2.5) pelo `/v1/audio/speech`, frase a frase, cada frase comprada uma vez por arranque. Com a voz premium desligada, nada é faturado. As frases de abertura e o onboarding são os clipes gravados do Mac (`ui/public/clips/`), por isso não custam nada.
- **Ouvir (STT):** primeiro só o caminho 2 da secção 4.5. Grava-se o microfone enquanto a tecla está premida (WAV 16 kHz mono) e pede-se a transcrição a `google/gemini-3.8-flash` com `input_audio`. O prompt é do Windows: o Mac transcreve no próprio Mac e não tem nenhum. O caminho 1 (`Windows.Media.SpeechRecognition`) precisa do pacote de fala pt-PT e da permissão de reconhecimento de voz; fica para depois de medir os dois (PARA-O-DINIS, ponto 8).
- **Tecla de falar:** Ctrl+Win no hook de teclado. O Win é engolido enquanto o Ctrl está premido, para o menu Iniciar não abrir. Há também a tecla Copilot (Win+Shift+F23) e o Ctrl direito, como no CLAUDE.md. A escolha nas Definições entra na fase 7 (comando `talk_key_set` já existe).
- **O que ficou mais simples do que no Mac (por agora):**
  - A resposta falada porta a leitura do JSON, a abertura, as marcas e as continuações. Falta o que depende das figuras: a fórmula que contém o símbolo explicado (`holdingTheSymbol`, `namingTheFormula`), as verificações do `VoiceTutorGuard` e os gráficos da resposta. Entram na fase 6.
  - A lição desenha passo aceso, citações sublinhadas ou circuladas, opções, conta, verificação e frase final. A lupa, os chips que voam e a figura 3D (`LessonLayer`, `LessonGeometry`) entram com as figuras.
  - A mascote respira, cresce com a voz e brilha quando fala. Olhar e apontar (`MascotMotion`) fica para depois. *(Feito depois; ver `docs/PROGRESSO.md`.)*

## 2026-11-15 — Figuras no Windows (fase 6)
- **Desenho:** o renderizador do Mac (`IllustrationRenderer`) foi portado sem DOM: produz uma lista de desenho (caminhos e caixas de texto em pontos) que a interface desenha em SVG. A colocação dos rótulos é a do Mac, com o texto medido pelo canvas (Segoe UI Variable). Nos testes mede-se com 0,5 em por carácter (média do Segoe UI); com 0,56 em o rótulo de g(0) da figura de Bolzano não cabia a 170 px.
- **Gráfico arrastável:** enquanto o aluno arrasta, o valor do parâmetro fica no próprio gráfico e só passa à sessão ao largar. Assim só o gráfico se redesenha (cerca de 1–2 ms por movimento, medido no browser), em vez de todo o palco (até 8 ms). O Mac grava-o na sessão a cada movimento.
- **Figuras pré-feitas:** portadas as que assentam nos templates (functionGraph, inclinedPlane, simpleCircuit, triangle, motionGraph, vectors, sineCosine, integralArea, parabola, circle, unitCircle, projectile, wave, lens, statsChart). As animadas (`FigureCanvas`: Ruffini, orbitais, passos de equação e os lotes 2–4 de cálculo, física, química, lógica e algoritmos) e as 3D (SceneKit: sólidos, circuitos 3D) ainda não: `compile` devolve nulo, o fornecedor pede outra vez com um template, e uma figura que não se pode desenhar não aparece. O prompt v22 continua igual ao do Mac, com todos os tipos.
- **Explicador de fórmulas:** o Mac mostra hoje o menu de estudo em português (Gráfico, Zeros, Monotonia…, `EquationStudyAction`). No Windows o menu é o que o CLAUDE.md descreve (Explicar / Mostrar o gráfico / Deixa-me tentar / Resolver passo a passo), com a mesma sessão e o mesmo prompt v14. O bloco do plano pedagógico que a Memória acrescenta ao prompt entra com a Memória (fase 7). O pdf.js não diz em que tipo de letra está cada glifo, por isso a regra «tipo de letra matemático» do detetor de equações fica de fora; ficam as regras do texto.
- **Diagramas temporais:** a página é desenhada pelo pdf.js numa imagem cinzenta; o resto é o detetor e o simulador do Mac.
- **Ainda por portar (registado em PROGRESSO.md):** ~~as figuras 3D, as figuras pré-feitas animadas, as marcas da lição, o pedido «visual aid» e o menu de estudo~~ — todos feitos em 2026-11-17/18 (o «visual aid» em `core/problems/visualAid.ts`, prompt v1 palavra a palavra, ligado à sessão como no Mac). Fica a animação de transformação da equação (`EquationMorph.swift`).

## 2026-11-16 — Onboarding, Memória e Definições (fase 7)
- **Onboarding sem o ecrã das permissões:** no Windows não há as três permissões do Mac (Acessibilidade, Gravação do ecrã, Monitorização de entrada). O microfone é pedido no seu próprio ecrã. O caminho do Windows tem oito ecrãs; o fluxo, o armazenamento e os testes são os do Mac (que correm no caminho «macos»), mais testes do caminho Windows. Os eventos de reinício ficam portados, mas o Windows nunca os usa.
- **Onde aparece:** num cartão por cima da janela principal, que abre ao arrancar. No Mac é uma janela própria. O resultado é o mesmo e não é preciso uma janela nova.
- **Quem já é aluno:** quem já tem perguntas na memória ou uma sessão iniciada não vê o cartão sozinho (no Mac: dados de estudo ou chave da API).
- **Clipes de voz:** os clipes «talk» e «tryIt» do Mac falam de Control + Option e do ⌥. No Windows esses dois passos mostram o texto sem voz. Os outros clipes tocam como no Mac. Novos clipes: PARA-O-DINIS, ponto 9.
- **Pergunta de exemplo:** é uma pergunta «do ecrã» (etiqueta «Q»), igual a uma lida pelo Alt-clique, e abre o mesmo palco. Com as respostas falsas, o `MockSolution.json` do Mac (I.1–I.3) nunca tem a parte «Q» e o palco ficava em «A ler…». Por isso as perguntas do ecrã têm o seu próprio mock (`SampleQuestionSolution.json`, a resolução certa do carro). O `mockSolution` passou a receber o pedido.
- **Ecrã do plano:** os preços e limites vêm de `/v1/plans`, como na página «Plano e uso». O Mac usa aqui `PlanDefaults`.
- **Documentos:** o `FoldersScreen` do Mac é um protótipo com dados de exemplo. No Windows, a página lista os PDFs onde o aluno fez perguntas (da memória) e abre o leitor. O leitor abre ficheiros pelo browser e não sabe o caminho deles, por isso não há «abrir outra vez este PDF».
- **Plurais:** «%lld questions», «%lld documents» e «%lld questions asked» não têm plural no catálogo do Mac, por isso saía «1 questions asked». As traduções do Windows dão-lhes plural em en e pt-PT.
- **Memória:** as datas dos nós são segundos Unix, como no Mac. As crenças e os hábitos usam a data de referência do Swift (2001), como o `BeliefStore` do Mac, para a memória sincronizada ser a mesma.

## 2026-11-16 — Distribuição (fase 8)
- **Cifra da memória com a WebCrypto:** AES-GCM, X25519 e HKDF-SHA256 existem na WebCrypto do WebView2 e do Node. A sincronização é TypeScript em `core/` e corre com os testes do Mac sem o Rust compilado. A chave X25519 de cada computador guarda-se como os 32 bytes privados (o `rawRepresentation` do CryptoKit). A WebCrypto lê-a em PKCS #8 com um cabeçalho fixo de 16 bytes.
- **Onde ficam as chaves:** no Gestor de Credenciais, pelos dois comandos `memory_secret_read` e `memory_secret_write`. Estes só aceitam nomes `device.*` e `memory.*` e guardam-nos como `memory-sync.<nome>`, por isso a página nunca chega aos tokens da sessão. No browser de desenvolvimento ficam no localStorage.
- **Várias janelas:** o Mac tem uma só `MemoryStore` para a app toda. No Windows cada janela tem a sua. Por isso a gravação funde primeiro o que está no disco, com a mesma regra da sincronização (vence a mudança mais recente; as eliminações são marcas). Apagar a memória substitui sem fundir. Uma janela que ainda tenha as perguntas antigas em memória pode voltar a gravá-las; fecha-se esse caso quando o leitor e o palco forem reabertos.
- **Sem rede:** um pedido sem resposta conta como «sem rede» (`OfflineFailure`). O Mac distingue-o pelo `URLError`.
- **Abrir com o Windows:** o plugin `autostart` do Tauri escreve na chave `Run` do utilizador, com `--autostart`. Com esse argumento a janela principal não se abre. Para isso a janela começa escondida (`visible: false`) e o arranque normal mostra-a.
- **Atualizações:** o plugin só se regista quando a build traz o `tauri.updater.conf.json`, porque a configuração dele exige a chave pública. A atualização é descarregada em segundo plano e instalada com um clique («Reiniciar para atualizar»), nunca sozinha: o instalador fecha a app e o aluno pode estar a meio de uma pergunta. Está ligado o `requireSignedVersion`, que impede que um `latest.json` falso faça a app voltar a uma versão antiga.
- **Assinatura:** o `signCommand` do Tauri chama o `trusted-signing-cli` só quando há as variáveis do Azure. O ficheiro de configuração temporário é escrito sem BOM, porque o Tauri não o leria com BOM.
- **O plugin `process` foi retirado:** reiniciar é o `app.restart()` do próprio Tauri.

## 2026-11-16 — Ações da pílula e texto selecionado
- **Encontrado ao rever:** os comandos da pílula («Perguntar sobre este exercício», as perguntas sugeridas, silenciar, parar a fala, «Capturar uma área», «Explicar texto selecionado») não chegavam a nenhuma janela. A pílula também nunca sabia que havia um exercício aberto. Agora o palco publica o exercício aberto (com as perguntas sugeridas e a disciplina) e responde aos comandos.
- **Silenciar:** como o `SpeechActivity.toggleMute` do Mac, liga e desliga Definições › Geral › Voz. A frase que está a ser dita acaba; as seguintes aparecem escritas.
- **Capturar uma área:** o Mac usa o `screencapture -i` do sistema. No Windows o lado nativo congela o monitor do ponteiro (`BitBlt`) e o palco mostra-o com uma cruz para arrastar o retângulo. Não se usou o recorte do sistema (`ms-screenclip:`), porque esse deixa a imagem na área de transferência do aluno e é preciso adivinhar quando acabou. O recorte vai ao modelo como imagem, com o OCR do Windows feito só nesse recorte, como no Mac. Com o Alt-clique ligado, «Capturar o ecrã» faz o mesmo (no Mac esse botão volta a ligar o Alt-clique, que aí já está ligado).
- **Explicar texto selecionado:** a seleção da app que está à frente é lida pela UI Automation (a pílula nunca fica com o teclado), e nada é lido nos browsers de exame. Sem seleção, aparece «Select some text first.».
- **Texto selecionado como passagem:** esta entrada substitui a de 2026-11-15 sobre o texto selecionado. Um Alt-clique em texto selecionado, ou «Explicar texto selecionado», abre agora uma passagem própria, como a `SelectionSession` do Mac: explica-o, o que pede, ou uma pista, num só pedido TextHelp v5.
  - O gráfico que o TextHelp pode trazer aparece por baixo da resposta («Gráfico»), com o parâmetro para arrastar, como no Mac.
  - O contexto à volta da seleção vai vazio, porque a UI Automation não o dá como o `AccessibilityReader` do Mac.
  - A seleção no leitor de PDF da própria app ainda não acende a ação da pílula (`hasReaderSelection`). **Feito em 2026-11-18:** o leitor publica que tem texto selecionado, e a pílula explica essa seleção (o leitor responde ao comando com o mesmo pedido do botão «Ask»).

## 2026-11-17 — Primeiros testes na app real (Alt-clique, pílula)
- **Cliques de teste:** o hook ignora eventos injetados, de propósito, para não reagir a programas que simulam cliques. Para testar sem pessoa, uma build de **desenvolvimento** lançada com `LEARNLAYER_TEST_INPUT=1` aceita-os. A release nunca lê esta variável (`cfg!(debug_assertions)`).
- **Registo de diagnóstico:** uma build de desenvolvimento escreve a última leitura em `%APPDATA%\LearnLayer\anywhere-debug.json` (texto lido, linhas do OCR, decisão). A release não escreve nada (`import.meta.env.DEV`).
- **OCR do Windows e «Pergunta 1»:** o `Windows.Media.Ocr` leu «Pergunta 1» como «Pergunta I» numa página em Times. Sem o título, a regra do cabeçalho do exame recusava a pergunta. Os títulos com palavra («Pergunta», «Questão», «Exercício»…) aceitam agora «I», «l» ou «|» como 1. O padrão do Mac é igual exceto nisto (o Vision lê bem).
- **Texto estragado sem região:** se a UI Automation devolve texto estragado (fórmulas um símbolo por linha) e não se encontra região, recorta-se a imagem onde a UI Automation diz que o texto está, para o modelo a ler. Não se recorta quando esse sítio é a janela quase toda.
- **Seleção que a UI Automation não dá:** o leitor de PDF do Chromium (Edge, Chrome, Brave) tem seleção mas não a expõe. A app copia-a com Ctrl+C na app da frente, lê a área de transferência e repõe o texto que lá estava. Não o faz se a área de transferência tiver uma imagem ou ficheiros, que se perderiam. O Mac lê sempre pela acessibilidade.
- **A pílula e o teclado:** clicar na pílula pode dar-lhe o teclado. Antes de ler a seleção, a app devolve o teclado à primeira janela visível com título abaixo das do LearnLayer.

## 2026-11-17 — Circuitos
- **Resolvedor e verificação:** portados do Mac (`Circuit3DSolve.swift`) com os testes dele. Um circuito desenhado tem de ter, entre os terminais, a resistência que a resposta dá (e a tensão de Thévenin, se a resposta a tiver). Se a diferença for só de escala (kΩ escritos como ohms), corrige-se; se a fonte estiver virada, vira-se; senão o fornecedor pede outra vez com uma nota, e a sessão não mostra o circuito.
- **Desenho:** o Mac monta uma placa 3D (SceneKit). No Windows desenha-se o mesmo traçado (a colocação na grelha do Mac, `CircuitPlacement` e `CircuitLayout`, com os testes dele) como esquema 2D em SVG, com os símbolos dos enunciados portugueses (resistência em retângulo IEC, pilha com placa longa no +, condensador, bobina, lâmpada, interruptor, fonte de corrente). Os terminais ficam a azul. Ficam de fora a corrente animada (pontos ao longo dos fios), as cores das bandas e as junções de resistências da lição, que dependem da placa 3D.
- Demonstração: `overlay.html?demo=circuit` no browser.

## 2026-11-17 — Sólidos em 3D
- **Portado do Mac:** a leitura segura das fórmulas (`SafeFormula`), o sólido genérico (premade `solid3d`: revolução, superfície, paramétrica, sólido limitado, secções), o construtor das malhas (`GenericSolidBuilder`) e a verificação do volume contra a resposta (`SolidCheck`), com os testes do Mac. Como no Mac, um sólido que não se pode desenhar honestamente (atravessa o eixo, topo abaixo da base, pouco definido) não é aceite, e um sólido cujo volume não é o da resposta é pedido outra vez e depois não aparece.
- **Desenho:** com three.js (0.186) em vez do SceneKit, a partir das mesmas malhas. O exterior é branco translúcido, o buraco e as paredes mais ténues, e a região, a secção e as curvas no único azul. Roda devagar sozinho até o aluno o arrastar; com o movimento reduzido fica parado.
- **Ainda não:** as figuras 3D fixas (`solid_cone` e as outras de `Figure3D.swift`), a montagem passo a passo e o realce das partes pela mascote (`Figure3DSteps`, `GenericFigure3DController`), e a fatia que percorre o intervalo. *(Feito depois; ver `docs/PROGRESSO.md`.)*
- Demonstração: `overlay.html?demo=circuit` mostra também três sólidos.

## 2026-11-17 — O passo comanda o sólido: integral, fatia e montagem
- **Portado do Mac:** `LatexIntegral` (o integral que um passo escreve em LaTeX, lido e calculado pela app pela regra de Simpson), o plano dos passos de um sólido (o passo cujo integral dá o volume do sólido desenhado, a menos de 0,5 %, manda a fatia percorrer [a, b], só em revoluções e secções), `playSweep` (uma fatia exata depois da outra em 1,8 s, a última fica, o sólido enche-se por trás; com movimento reduzido, três fatias paradas) e `apply` do `GenericFigure3DController` (`assembleStep` mostra as primeiras partes pela ordem de montagem; o realce aceita os sinónimos e várias partes; as outras ficam a 30 %). `stepFigureHooks` também está portado para a lição da mascote.
- **Dúvida:** no Mac os ganchos do passo (`stepFigureHooks`) só servem à mascote que percorre os passos, e um realce deduzido só aparece no passo em que muda. **Escolha:** num passo clicado pelo aluno, o realce do cartão (`figureHighlight`) vem primeiro e senão usa-se o plano desse passo mesmo que seja igual ao do anterior. **Porquê:** quem clica no passo 3 quer ver o que ele faz à figura, não a figura sem realce só porque o passo 2 fazia o mesmo.

## 2026-11-17 — Figuras pré-feitas animadas e seleção no leitor
- **Portado do Mac, com os testes:** a base das figuras animadas (`FigureCanvas`, `PremadeFrame`, `Anim`, `LabelBoard`), as 10 de Cálculo 1, as séries e curvas (4) e as cenas de física (3, com a viagem da mascote que se transforma no objeto). O renderizador já animava com `t` e `duration`, por isso o porte é só lógica. As figuras que o Mac oferece e o Windows ainda não desenha continuam a devolver `null`: o fornecedor pede um template e uma figura que não se pode desenhar nunca aparece.
- **Ainda não:** os passos discretos (`stepPlayback`) não têm controlos na interface; as figuras repetem em ciclo, como as outras animadas. A preferência «mascote desligada» não chega às cenas de física (a mascote aparece sempre na viagem). *(Feito depois; ver `docs/PROGRESSO.md`.)*
- **Seleção no leitor:** camada de texto do pdf.js (CSS adaptado de `pdf_viewer.css`), botão «Ask» junto ao fim da seleção e Enter, como o `AskButton` do Mac. Uma linha de matemática abre o explicador de fórmulas com o contexto «o aluno selecionou este passo…» do Mac; prosa abre o painel do excerto. Um arrasto sobre uma etiqueta de pergunta seleciona texto e não abre a pergunta (`isPlainClick`).

## 2026-11-17 — Mais figuras animadas
- **Portado do Mac, com os testes:** várias variáveis, algoritmos e estruturas de dados, curva de aquecimento, ótica (Batch 2), programação (ciclo, recursão, fluxograma com interpretador), lógica (fórmulas, tabela de verdade), mapa de argumentos e silogismos (Batch 4), os controlos de passos (`IllustrationStepControls`) e as regras dos sliders (`mergingParameters`, `adjustingBatch4`, `mergeBatch4Parameter`).
- **Dúvida:** o teste genérico «params inválidos voltam para trás» do Mac só percorre `AnimatedKind`. **Escolha:** o porte usa a mesma lista explícita. **Porquê:** as famílias Batch têm valores por defeito para todos os parâmetros (a ótica, por exemplo), por isso o teste não se lhes aplica no Mac.
- **Feito depois:** a matemática de Batch 3 (todas as famílias pré-feitas do Mac estão portadas).

## 2026-11-17 — Arredondamento dos números nas figuras e tempos dos testes
- **Dúvida:** `formatG`/`formatF` (porte do `String(format:)`) usavam `toFixed`/`toExponential`, que num empate exato (1086,5 com 4 algarismos) arredondam para cima; o C do Mac arredonda para o par («1086»). Apareceu ao portar as tendências periódicas. **Escolha:** os empates exatos (vistos na expansão decimal exata do double) vão para o algarismo par, como no C; o resto não muda. **Porquê:** os rótulos e as chaves de cache têm de ser iguais aos do Mac. Testes novos em `core/math/printf.test.ts`.
- **Dúvida:** com o conjunto completo de testes em paralelo, este PC passa os 5 s por teste em testes que sozinhos demoram 1 a 2 s. **Escolha:** `testTimeout` de 20 s no `vitest.config.ts` (só tempo, nenhuma verificação muda); os testes de tempo do circuito mantêm o limite de 100 ms do Mac, medido na mais rápida de três execuções.
- **Feito:** portas lógicas, eletromagnetismo de Batch 2 (linhas de campo e equipotenciais traçadas pela app, placas, fio, espira, solenoide, Lorentz, Faraday-Lenz, RC, CA), a física de Batch 3 (diagrama de forças, movimento circular, energias, colisões, mola, resistências, roldanas) e a química e biologia de Batch 3 (Lewis, perfil energético, titulação, tabela ICE, tendências periódicas, cinética, Punnett), cada uma com os testes do Mac. As verificações de cena dos testes (`AnimatedFigureCheck`) estão em `core/illustrations/animated/sceneCheck.ts`.

## 2026-11-18 — Ruffini: um só sinal de menos
- **Dúvida:** no Mac, `formatCoeff` (PremadeFigureKinds.swift) escreve um coeficiente negativo não inteiro com dois sinais («−−0,5»), porque o `TemplateWords.number` já põe o «−». **Escolha:** o porte escreve o sinal uma vez («−0,5»). **Porquê:** nunca mostrar matemática errada. Vale a pena corrigir também no Mac.
- **Portado:** diagrama de orbitais, regra de Ruffini e passos de uma equação (`core/illustrations/animated/kinds.ts`), que faltavam. **Feito depois:** as marcas da lição «Explica-me» no palco seguem agora a ordem do Mac (`LessonGeometry.region`): a opção, um rótulo da figura procurado no texto da página, a citação e, por fim, uma caixa do modelo validada (`core/lesson/lessonGeometry.ts`). Falta vê-las com uma lição real (precisa da conta).

## 2026-11-18 — Menu de estudo do explicador
- **Dúvida:** o Mac mostra sempre o menu de estudo em português (Gráfico, Zeros, Máximos e mínimos / monotonia, Derivada, Integral / área, Domínio e assíntotas, Quadro de sinal e, numa equação, Resolver); o CLAUDE.md descreve o menu Explicar / Mostrar o gráfico / Deixa-me tentar / Resolver passo a passo, que o Windows tinha. **Escolha:** um clique que se lê como função ou equação (`ParsedStandaloneMath`) mostra o menu de estudo do Mac, com a nota ao modelo (`promptAddendum`), a tarefa na chave da cache e a figura que a app constrói (`ExplanationFigure`); qualquer outra fórmula (v = d/t, E = mc²) mostra o menu do CLAUDE.md. **Porquê:** o código Swift manda, e para uma fórmula de física «Zeros» ou «Domínio e assíntotas» não fazem sentido. Os títulos são chaves em inglês com tradução pt-PT («Graph» já existia no catálogo do Mac, «Gráfico»). Código em `core/explanation/studyAction.ts`. Verificado no leitor com um PDF de teste: o menu aparece e «Gráfico» desenha a função.
- **Dúvida:** uma função lida do PDF vem com produtos implícitos («x^2-4x+3»); as figuras trocam a variável pelo nome, e o «x» de «4x» fica por trocar, por isso a figura não se desenhava (no Mac também). **Escolha:** a figura local do menu escreve os produtos de forma explícita (`explicitProducts`: «4x» → «4*x», sem tocar em «log10(x)» nem em «1e5»). Vale a pena corrigir também no Mac.

## 2026-11-18 — Uma linha da resolução a tornar-se a seguinte
- **Portado do Mac, com os testes:** `EquationMorph` (peças, chave, diff, leitura do passo, plano, linhas alinhadas, tempos) e `MorphPacer` (as linhas de um bloco ao compasso da voz). O desenho (`ui/components/MorphView.tsx`) segue o `EquationMorphView`: cada peça é composta à parte pelo KaTeX e colocada pelo espaçamento da linha.
- **Dúvida:** o Mac acerta cada peça na tinta da linha composta (`Ink.locate`, lendo os píxeis). **Escolha:** aqui não; as peças ficam onde o espaçamento as põe. **Porquê:** no browser não há imagem da fórmula para ler sem desenhá-la num canvas; medido em `?demo=morph`, as peças acabam no mesmo retângulo que a linha final (diferença ≤ 0,6 px), e no último fotograma a linha composta toma o lugar delas.
- **Feito como no Mac:** com a voz ligada, a linha espera até 2 s que a voz se ouça e acerta o ritmo das linhas de um bloco pelo que a voz já disse (`LessonPlayer.voiceProgressed`, a partir do `onProgress` do `speak`; o início da voz é a primeira palavra ouvida). Sem voz, começa logo e o ritmo vem da velocidade de fala (`MorphPacer.speakingSeconds`).
- **Não portado:** os testes do Mac que leem píxeis (`Laid`, `Ink`) e a parte de `theRunPacesItsMorph…` com a duração da voz conhecida antes de tocar (aqui não há clips medidos); os da `LessonRun` estão em `ui/lesson/lessonPlayer.test.ts`; o caso `a = 5 + k − k + 2 → a = 7` faz crossfade, também no Mac (confiança 3/9 < 0,34).
- **Corrigido pelo caminho:** medir uma fórmula antes de as fontes do KaTeX chegarem dá larguras erradas; a medição repete-se quando chegam (`document.fonts.ready`). Uma fórmula em linha tem como caixa só a altura da linha; mede-se pela união das `.katex-base`.

## 2026-11-18 — O aviso «Cuidado» e a resposta que espera pela lição
- **Portado do Mac (`LessonRun`, `PitfallTag`, `showsFinalAnswer`), com os testes:** o aviso de uma lição é conhecido desde o início e fica dobrado no seu passo («Cuidado»), abre-se só enquanto a frase dele é dita, e um toque abre-o ou dobra-o; enquanto a lição corre, a caixa da resposta espera até a lição chegar à linha da resposta e a transformação dela acabar (ou até ao fecho).
- **Dúvida:** o CLAUDE.md pede só um acento azul, mas o `PitfallTag` do Mac usa um âmbar («a única cor quente do tema: um erro a evitar, não uma resposta errada»). **Escolha:** âmbar, como o Mac. **Porquê:** quando o texto e o código Swift discordam, manda o código Swift; com Alto Contraste o Windows troca as cores.

## 2026-11-18 — Matemática dentro das notas dos passos
- **Portado do Mac (`NoteMath`, `NoteText`, `formulaRepeats`), com os testes de `NoteTextTests` e os casos de `LayoutFixTests`/`LiveRunFixTests`:** numa nota como «f' < 0 em ]−∞, 0[», as fórmulas são compostas pelo KaTeX no meio das palavras; as marcas «$…$» nunca aparecem; uma fórmula de passo que só repete a frase da nota, ou só a letra de uma opção, não é desenhada.
- **Não portado:** `NoteLayout` (o Mac dispõe palavras e fórmulas linha a linha à mão, porque o SwiftUI não junta texto e imagens numa linha); no browser o texto em linha faz isso sozinho. Os testes de `NoteLayout` ficam por isso de fora.

## 2026-11-18 — O guarda das respostas do tutor de voz
- **Portado do Mac (`VoiceTutorGuard`), com os testes de `MascotCouncilFixTests` e `OptionFiguresAndAngleGuardTests`:** uma curva de uma função que os passos nunca usam não é desenhada; relações geométricas, ângulos que mudam de vértice e autocorreções que nada no ecrã sustenta ficam registados na consola (o Mac regista-os no log, sem os mostrar).
- **Dúvida:** o ICU aceita `(?i:…)` dentro de uma expressão; o JavaScript só nas versões mais recentes. **Escolha:** os nomes dos ângulos e as palavras são escritos com as duas caixas (`[aA][lL]…`). **Porquê:** o mesmo comportamento sem depender da versão do WebView2.
- **Ainda não:** `holdingTheSymbol` e `namingTheFormula` (dependem de `VoiceCheckPlan`). *(Feito depois; ver `docs/PROGRESSO.md`.)*

## 2026-11-18 — A fórmula da resposta do tutor de voz e o anel no símbolo
- **Portado do Mac (`VoiceCheckPlan.presentedFormula`/`contextFormula`/`writtenEquations`/`inlineEquation`, `VoiceTutorReply.holdingTheSymbol`), com os testes de `VoiceFlowTests` e `VoiceTutorTests`:** a resposta é desenhada sobre a sua própria fórmula, senão sobre uma equação da pergunta, senão sobre a equação do enunciado que tem o símbolo explicado («o que significa a letra a» mostra x(t) = x₀ + v₀t + ½at²). A fórmula aparece quando a primeira marca acende.
- **Dúvida:** o Mac põe o anel medindo a tinta da fórmula composta (`FormulaTerms`, `TypesetInk`, `PenRing`, ~2000 linhas). **Escolha:** o KaTeX desenha cada símbolo no seu próprio elemento; o anel vai à volta do elemento cujo texto é o símbolo (o primeiro, como o `atomIndex` do Mac), e o símbolo fica azul. Se não for encontrado, não se marca nada. A pergunta «esta fórmula tem este símbolo?» lê o LaTeX (`holdsSymbol`). **Porquê:** o mesmo resultado no ecrã sem ler píxeis.
- **Feito também:** a curva que o tutor pede (`plot`) aparece quando é dita, desenhada pela app (`FunctionPlot.make`); uma que não se desenha fica de fora.
- **Feito também:** `namingTheFormula`: quando o aluno pergunta por uma fórmula e a resposta diz «fórmula», essa palavra sublinha-a. «Já sublinhada» é uma marca de fórmula, ou de uma equação inteira, que já acende numa palavra (o Mac lê-o dos traços que desenha). No ecrã, uma fórmula inteira dita fica sublinhada e um símbolo leva o anel; quando o KaTeX junta letras num só elemento («ma»), a letra é separada para levar o anel.

## 2026-11-18 — As marcas da lição pelo seu tipo
- **Portado do Mac (`LessonLayer`, `StrikeOut`):** cada marca de uma frase da lição é desenhada pelo seu tipo: «crossOut» escurece a parte e passa-lhe uma linha branca por cima (uma linha só, nunca uma cruz, para continuar legível); «highlight» enche as palavras de azul com uma borda azul; «circle» e «zoom» fazem o anel; o resto sublinha. Antes, aqui, o riscado era um anel e o realce um sublinhado.
- **Feito depois:** a seta e o anel com nota da lição, desenhados como o ponto de um passo (`StepFocusMarks`, com a etiqueta podendo descer 60 px abaixo do recorte, como no Mac).
- **Feito depois:** a regra do Mac para marcar no lugar (`LessonEvidence.inPlaceOp`, com os testes de `MascotLessonTests`): num PDF (sempre legível), as palavras citadas ficam com as próprias letras a azul («tint»); um valor isolado, uma parte da figura ou um anel com nota levam o anel. O «tint» copia a tinta do recorte para uma camada por cima e recolora-a (`source-atop`) na cor que o `invert` do recorte torna no azul; com Alto Contraste não se mostra. As marcas do tutor de voz mantêm o seu verbo, como no Mac.

## 2026-11-18 — O ponto de que um passo fala, no recorte
- **Portado do Mac (`StepFocusGeometry`, `FocusArrow`, a colocação de `StepFocusMarks`), com os testes de `StepExplanationTests`:** quando um passo traz `focus` (uma caixa normalizada no recorte), aparece lá um anel ou uma seta que se desenha, e a nota curta numa etiqueta, do lado onde estorva menos e dentro do recorte.
- **Dúvida:** no Mac isto aparece para o passo que a mascote explica quando se clica nela (`guideStep`, ainda não portado), com uma lupa. **Escolha:** aqui aparece para o passo cujos dados se sublinham (aberto, a chegar ou com o rato por cima), sem lupa (o ramo do Mac sem lupa, o de «Reduzir movimento»). **Porquê:** o guia da mascote não existe no Windows, e o ponto é útil no passo que o aluno está a ler. *(Feito depois; ver `docs/PROGRESSO.md`.)*
- **Falta ver no ecrã** com uma resposta real que traga `focus` (nenhum mock a tem).

## 2026-11-18 — A mascote percorre os passos
- **Portado do Mac (`MascotGuide`, `QuestionSession.mascotClicked`/`stopGuide`/`guideSteps`/`mascotFocusStep`/`spokenStepText`/`narratedStep`), com os testes de `MascotClickGuideTests`:** a mascote percorre os passos um a um (na resolução, do passo aberto ao último; depois de uma pista, o passo a que se chegou). Diz cada passo («Repara em «v0 = 12 m/s». Dados. Os dados.»), sublinha os dados dele e mostra o ponto de que fala. A figura é desenhada até esse passo. Escolher um passo, ou carregar outra vez, para-a.
- **Dúvida:** no Windows, quando o «Explica-me» não conseguia fazer uma lição, tocava uma lição montada a partir dos passos (`lessonFromWork`). **Escolha:** passa a fazer o que o Mac faz nesse caso (`readSteps`): a mascote percorre os passos. A lição montada a partir dos passos continua a ser a lição de demonstração com mocks. **Porquê:** é o comportamento do Mac, e sublinha os dados de cada passo, que a lição montada não fazia.
- Com isto, o ponto de um passo (`StepFocusMarks`) aparece também para o passo em que a mascote está, como no Mac.

## 2026-11-18 — A lupa no dado do passo
- **Portado do Mac (`QuoteLoupe`, com `StepFocusGeometry.lens`/`zoomAnchor`):** enquanto a mascote percorre os passos, o dado do passo (o seu ponto no recorte, ampliado até 2,4×, senão o primeiro dado sublinhado, a 1,7×) aparece numa lente sobre o recorte, com um fundo escuro que esconde a tinta por baixo. A etiqueta do ponto fica fora da lente e o anel não se desenha. Não aparece com «Reduzir movimento».
- **Diferença:** a lente fica dentro do recorte (o Mac deixa-a ocupar o palco inteiro, menos 12 pt de margem).
- **Falta ver no ecrã:** a lente só aparece com o guia, e no modo de demonstração o «Explica-me» toca a lição falsa.

## 2026-11-18 — O tutor de voz não reescreve o que já está no ecrã
- **Portado do Mac (`VoiceCanvasPlan.isOnScreen`/`formulas`/`screenKey`, `QuestionSession.onScreenText`), com os testes de `MascotClickGuideTests`:** uma fórmula que já se lê no ecrã (no enunciado, nos passos à vista ou na resposta), em qualquer notação (frações ou barra, `\cdot`/×/*, índices Unicode ou `_`, vírgula ou ponto decimal, os dois lados do `=` trocados), não é escrita outra vez; as marcas ficam na pergunta. Um símbolo de um ou dois caracteres só conta como palavra inteira.
- **Feito também (`QuestionSession.focusStepForVoice`):** quando o aluno pede um passo por voz («explica o ponto 2»), a mascote, os sublinhados, o ponto do passo e a figura vão para esse passo até ao turno seguinte, como no Mac.

## 2026-11-18 — A lição e a figura 3D
- **Portado do Mac (`Figure3DSpec.lessonDescription`, `LessonFigure3D`):** o pedido da lição leva a figura 3D do palco descrita parte a parte (circuito, sólido ou figura no espaço), e uma frase marcada `on: "figure3d"` realça a parte que nomeia e mostra as primeiras partes montadas enquanto é dita, por cima do que o passo aberto pedia.
- **Feito também:** a rotação (`yaw`) num sólido: roda suavemente para o ângulo pedido e deixa de girar sozinho.
- **Feito também (`LessonFigurePicker`, com os testes de `LessonFigure3DTests`):** a figura só se levanta onde mostra algo novo: primeiro a mudança que o passo faz (a redução do circuito lida pela app), depois uma parte nomeada, cada uma uma vez. Num circuito, as resistências novas acendem com o bloco anterior ainda junto, e a junção acontece aos 40 % da frase (pelo progresso da voz, ou por um temporizador).
- **Ainda não:** a rotação nas figuras no espaço (o Mac só levanta a figura onde ela acrescenta algo, e também a partir dos passos que reduzem o circuito). *(Feito depois; ver `docs/PROGRESSO.md`.)*

## 2026-11-18 — Perguntar sobre texto selecionado no palco
- **Portado do Mac (`SelectableText`, `SelectionAskButton`, `SelectionAsk.helpRequest`, `QuestionSession.ask(about:)`), com os testes de `SelectionAskRequestTests`:** as palavras do passo aberto, a pista, as respostas escritas para o aluno e a pergunta tipografada podem ser selecionadas; aparece «Perguntar» no fim da seleção e a resposta vem como pergunta de seguimento «Sobre «…»», com a seleção como passagem. Os outros passos continuam texto simples, para um clique os abrir.
- **Ainda não:** o Mac manda a seleção ao tutor de voz quando há uma conversa por voz aberta (`SelectionAskRoute`); aqui vai sempre por escrito.
- **Feito também (`MascotGuide.spot`):** enquanto a mascote percorre os passos, desloca-se para junto do dado do passo (ao nível dele, para lá da margem do recorte, sem tapar palavras) e salta de um dado para o seguinte; com «Reduzir movimento» fica no seu lugar. Falta ver no ecrã com uma lição sem resposta do modelo (o recurso do «Explica-me»).

## 2026-11-18 — A notação do exame (sen, sin)
- **Portado do Mac (`ExamNotation`), com o teste de `LayoutFixTests`:** nos passos, nos ramos, nas transformações e na resposta, `\sin` passa a `\sen` (e «sin» a «sen» nas notas, sem tocar «sinal») quando o tutor fala português, e o contrário em inglês; um programa nas notas fica como foi escrito.

## 2026-11-18 — O rascunho do OCR corrigido por regra
- **Portado do Mac (`LocalTranscriptionRepair` / `Repair`, `LocalTranscriber.Context` e `Cell.label`), com o teste de `LocalTranscriberTests`:** o rascunho que o palco mostra enquanto o modelo lê a imagem (a leitura do próprio Windows) passa pelas regras do Mac: letras cirílicas parecidas, o selo do item, numerais romanos, «kQ», «kD» e afins como kΩ (e «kg» só numa pergunta de circuitos), equações de um circuito («R1 = 4 kQ» → R₁ = 4 kΩ) e fórmulas de uma opção como matemática, composta no ecrã.
- **Feito também (a disposição do `LocalTranscriber`, com os testes de `LocalTranscriberTests`):** o rascunho é refeito a partir de onde estão as linhas: as que se continuam juntam-se num parágrafo, cada opção de uma escolha múltipla fica na sua linha (também numa grelha lida coluna a coluna) e uma letra mal lida («(0)») continua a sequência.
- **Diferença:** sem figuras recortadas da tinta nem fórmulas lidas pelo Pix2Text (não existem no Windows); as linhas são os itens, como no Mac quando não há fórmulas.

## 2026-11-18 — Duas peças do Mac que não se portam
- **`VectorFigure`:** no Mac redesenha a figura do PDF a partir dos seus traços, quando a pergunta é mostrada tipografada a partir de uma imagem. No Windows, quando o Alt-clique encontra o ficheiro do PDF, o palco mostra o recorte pelo pdf.js (vetorial, nítido, sem placa branca), por isso não há imagem a substituir.
- **As cores do `VectorFigure`, sim (2026-11-18):** o recorte do pdf.js aparecia invertido (`filter: invert(1)`), o que trocava as cores: um fio vermelho saía ciano e uma curva azul laranja. Agora os pixels do recorte passam pelas regras do Mac (`core/pdf/pageInk.ts`, porte de `VectorFigure.paint` e `Theme.tint`, com os testes de cor de `VectorFigureTests`): papel transparente, tinta escura branca, cores saturadas no tom mais próximo da paleta (vermelho, laranja, verde, azul, roxo). Num pixel não se sabe se a tinta era um traço ou um preenchimento, nem de que tamanho: aplica-se a regra do traço, e um cinzento entre a tinta e o papel desce de meia tinta (traço cinzento) até ao tom leve de um preenchimento claro. Uma área grande preenchida a escuro ou a cor sai cheia (no Mac sai só tingida). Com Alto Contraste, a tinta é a cor do texto do sistema. Custa cerca de 18 ms por 2 milhões de pixels, depois de o palco abrir.
- **`SelectionAskRoute`:** no Mac uma seleção vai ao tutor de voz quando há uma conversa por voz aberta (escuta contínua no computador). No Windows o tutor é de carregar para falar, sem conversa contínua; a seleção vai sempre por escrito, que é o ramo do Mac sem conversa.

## 2026-11-18 — O Markdown do modelo na pergunta tipografada
- **Portado do Mac (`RenderedQuestion.markup`), com os testes de `QuestionTranscriptionTests`:** na pergunta que o modelo transcreve, `**…**` passa a negrito e uma tabela escrita com `|` passa a linhas de células alinhadas, sem traços nem barras; um `**` dentro de `$…$` é matemática. As tabulações do AppKit (`tabStops`) dão lugar a uma grelha em CSS.

## 2026-11-18 — A lição anela um ponto do gráfico
- **Portado do Mac (`LessonRun.graphRing`, `pictureMarks`):** uma frase da lição com `on: "graph"` e um ponto anela esse ponto no gráfico ao lado (nas coordenadas do próprio gráfico) e não marca nada na pergunta. Falta ver no ecrã com uma lição real.

## 2026-11-18 — As marcas do tutor de voz nas legendas da figura
- **Portado do Mac (a parte de texto de `FigureLabels`), com os testes de `FigureMarksTests`:** uma marca do tutor de voz procura o termo como a página o escreve (H+ → H⁺, SO42- → SO₄²⁻, (B) → B), e uma legenda isolada numa linha curta ganha às mesmas letras dentro de uma palavra ou do texto corrido. As palavras ditas antes de uma marca («o ponto B», «o ângulo alfa») ficam reconhecidas (`saidAboutTheFigure`).
- **Ainda não:** decidir entre a figura e a fórmula (`SpeechMarkLayout.namesSomethingElse`, `isPointInsideAName`); aqui a marca procura sempre primeiro na pergunta. *(Feito depois; ver `docs/PROGRESSO.md`.)*
- **Feito depois (2026-11-18):** a escolha entre figura e fórmula (`core/voice/speechMarkLayout.ts`, com os casos do Mac). Quando a legenda escreve uma fórmula, uma marca num símbolo dela fica só na fórmula. Um rótulo que ela não tem, ou que é dito depois de «ponto», «ângulo», etc., vai para a página e não anela uma letra parecida na fórmula. Falta ver com uma resposta de voz real.

## 2026-11-18 — Etiquetas dos exames comparadas com as regras do Mac
- **Dúvida:** o relatório (`EXAM_LABELS=1 npx vitest run scripts/exam-labels.test.ts --silent=false`) mostra, em Biologia, História e Português, itens de um grupo com e sem prefixo («II.1 … 2 3»). Na Biologia, os passos numerados do procedimento (p. 11, «1. Marcaram-se…» a «6.») também saem como itens II.2 a II.6.
- **Escolha:** não mudar. O porte segue o `QuestionDetector.swift` linha a linha. A lista numerada só é descartada quando as etiquetas se repetem na mesma página (`withoutRepeatedLabels`), e a decisão de numerar por grupo (`numberingRestarts`) é tomada página a página. As duas coisas vêm do Mac.
- **Porquê:** quando o Swift e o Windows discordam, manda o Swift. A melhoria (procurar as etiquetas repetidas e o recomeço da numeração no documento todo, não só na página) fica escrita em `PARA-O-DINIS.md`, para fazer nas duas apps ao mesmo tempo.

## 2026-11-18 — Os traços à mão do Mac (PenRing, HandDrawnShapes)
- **Feito:** os anéis e os sublinhados da lição, do explicador de fórmulas, do tutor de voz (anel no símbolo, sublinhado da fórmula), do ponto de um passo, da opção certa e do ponto do gráfico deixaram de ser bordas CSS (elipse perfeita a crescer) e passaram ao traço do Mac: o laço `PenRing.points`, que oscila e passa um pouco do ponto onde começou, e o sublinhado curvo `HandDrawnUnderline`, que passa 2 pt de cada ponta, desenhados ao longo do seu comprimento em 0,6 s (só um fade com «Mostrar animações» desligado). Componente `ui/components/HandDrawnMark.tsx`; geometria em `core/explanation/handDrawn.ts`, com os casos do Mac (`ringBox` de uma citação, o anel à volta de um símbolo).
- Na fórmula do tutor de voz, o anel e o sublinhado têm a mesma forma mas aparecem inteiros, num fade de 0,25 s, 0,2 s depois da palavra (`MarkStroke` de `VoiceCanvas`: «never traced by a pen»).
- O anel da lição à volta de uma citação usa `LessonEvidence.ringBox` (passa 4 pt de cada ponta, sem cortar letras); o do tutor de voz usa `PenRing.ring` à volta da caixa do símbolo no KaTeX (o Mac mede a tinta do símbolo; aqui a caixa substitui-a, como o Mac faz quando não tem a tinta).
- **Igual ao Mac, sem mudança:** os dados de um passo continuam sublinhados com uma linha reta (a cápsula de `StatementUnderlines`), agora com a mesma espessura (2,5 pt).
- **Não portado:** `PenRing.split`/`spread` (afastar os símbolos vizinhos para o anel caber), que mede a tinta tipografada do Mac.

## 2026-11-18 — O tutor em todos os palcos (VoiceMascotExerciseOverlay)
- **Feito:** como no Mac, todos os palcos têm a esfera (com a mascote ligada em Definições): pequena no canto, a respirar. Um clique para uma explicação em curso («Explica-me» ou a mascote a percorrer os passos); senão fala com o tutor. Só a ação «Explica-me» começa a lição. Enquanto o tutor fala, a esfera brilha com o nível da voz; enquanto diz uma marca da fórmula, vai para cima dela, centrada e acima da fórmula e do traço (`OrbAim`, `VoiceCanvasPlan.perch`, `VoiceMascot.perch`; `core/voice/voicePerch.ts`), e a marca falada ganha a outros sítios (o dado do passo, a parte da figura). Com «Mostrar animações» desligado fica onde está.
- **Diferença:** no Mac o clique abre uma conversa contínua (ouve até o aluno se calar, e um segundo clique termina a conversa). No Windows o tutor é de carregar para falar, sem conversa contínua: o primeiro clique começa a ouvir («Diz-me» por cima da esfera), o segundo envia o que foi dito, e um clique enquanto o tutor responde interrompe-o.
- **Arrastar:** a esfera arrasta-se para outro canto do palco (`MascotCorner.nearest`), que fica guardado; o clique que termina o arrasto não fala com o tutor.
- **Viagem:** a esfera segue o seu destino por duas molas (`MascotChaser`, `SmoothPoint`), devagar de propósito (mais de um segundo a atravessar a página) e mais devagar ainda a voltar para o canto (`MascotHome`), com um rasto curto que se apaga; com «Mostrar animações» desligado está logo lá.
- **Não portado:** o recuo para fora da Dock (`MascotScreenClearance`; não há Dock no Windows).

## 2026-11-18 — A mascote viva (VoiceMascotView, MascotMotion)
- **Feito:** a mascote animada deixou de só respirar e brilhar. É o desenho do Mac sobre o corpo da imagem de referência (esfera em gradiente, `capturas/marketing/blue-mascot.png`). Em repouso flutua e fica mais pequena; o tamanho segue a voz sem saltos (molas críticas, `SmoothValue`); pisca os olhos a cada 4,6 s; a ouvir mostra um equalizador e a falar barras de voz no lugar dos olhos; a pensar (o tutor ou a resolução a ser calculada) brilha com quatro pontos à volta e olha para cima; quando aponta (o dado do passo, a parte da figura, a marca dita) tem um halo e um pequeno aceno; numa pista acende-se uma lâmpada, uma resposta certa em «Deixa-me tentar» deixa-a verde com um salto e confetti, uma errada laranja com um abanão (1,35 s, como `MascotController.flash`). Com «Mostrar animações» desligado desenha uma só pose. Núcleo em `core/voice/mascotMotion.ts` com os casos de `MascotMotionTests` que tratam da esfera.
- No palco a mascote ocupa 70 px, para o corpo ter o tamanho do do Mac (84 pt de lado, corpo a 0,7 da metade); as contas de onde vai (ao lado de um dado, por cima de uma marca, sobre a figura) usam esse lado.
- **Diferenças:** sem o anel branco do Mac (a imagem de referência não o tem) e sem as formas de caneta e de seta, que o Mac já não usa (o corpo é sempre a esfera).

## 2026-11-18 — «Com voz este mês» (VoiceMeter)
- **Feito:** a página IA e utilização mostra quantas explicações a voz premium leu este mês, como o Mac (`VoiceMeter`, contado por mês em UTC e guardado um ano; `core/voice/voiceMeter.ts` com o teste de `CostSavingsTests`). Conta-se uma por explicação dita com a voz premium, quando a primeira frase chega.
- **Diferença:** o Mac mostra também quanto a voz custou, do registo local de uso (`UsageLog`) que só existe com a chave de desenvolvimento. Aqui o servidor é que conta o custo, e só se mostra o número.

## 2026-11-18 — Uma só mascote nas cenas de física (MascotStart, figureHoldsBody)
- **Feito:** a esfera de uma cena de física (carro, lançamento, plano inclinado) parte agora de onde a esfera do palco repousa, levada para as unidades da cena e mantida dentro da imagem (`MascotStart.world`, `core/illustrations/mascotStart.ts`, com os casos de `FinalUXFixTests`), e não de um canto fixo. Enquanto a esfera da cena está em viagem, a do palco esconde-se (0,35 s), para haver sempre um só corpo; com várias figuras, fica escondida enquanto alguma o tiver.

## 2026-11-19 — Numeração dos exames decidida no documento todo (diferente do Mac)
- **Dúvida:** na Biologia e Geologia, na História A e no Português de 2026, uns itens de um grupo saíam com o prefixo e outros sem ele («II.1», «2», «3»), e os passos numerados do procedimento da Biologia (p. 11) contavam como itens. No Mac acontece o mesmo, porque `numberingRestarts` e `withoutRepeatedLabels` só olham para uma página.
- **Escolha:** no Windows, (1) a decisão de numerar por grupo é tomada sobre o documento todo; (2) o grupo de uma página é o do último título de qualquer página anterior, não só da anterior (a História tem o título sozinho numa página, os documentos na seguinte e os itens depois); (3) uma lista 1, 2, … n seguida, no mesmo grupo, de um «1.» é uma lista do enunciado e sai (`withoutNumberedLists`); (4) grupos cuja numeração continua a do grupo anterior («Parte A» 1–3, «Parte B» 4–6) ficam sem prefixo.
- **Resultado:** Biologia I.1–I.20, II.1–II.3, III.1–III.5; História I.1–IV.5; Português 1–7, II.1–II.7, III.1–III.2; Inglês com B.1–B.6. Os outros exames de `exames/`, os 17 PDFs de `Tools/TestPDFs/` e os PDFs de exemplo do Mac ficam iguais. Testes em `core/problems/examNumbering.test.ts`.
- **Porquê:** a Tauri vai ser a base única, e a regra antiga dava etiquetas diferentes para itens do mesmo grupo. O Mac deve receber a mesma mudança (PARA-O-DINIS).


## 2026-11-19 — Uma pergunta alta deixa o menu no ecrã (teste na app real)
- **Bug:** no leitor, a 100 % num ecrã de 1440 px, o item 3 de Matemática A (tabela, figura e um texto para completar) era levantado tão alto que as opções 3 e 4 do menu ficavam fora do ecrã. O tamanho da pergunta tinha um piso de 11 pt que passava por cima do limite de altura (45 % do palco).
- **Correção:** como o Mac (`QuestionStage`, fase de leitura): o tamanho é o menor entre o das letras, o que cabe na largura e o que cabe em 45 % da altura, sem piso. O piso do Mac só existe na fase compacta, para dar lugar ao trabalho por baixo, que o palco do Windows não mede.
- **Consequência:** uma pergunta muito longa fica pequena (no item 3, cerca de 12 px de letra a 100 %), como no Mac. Captura: `capturas-windows/09-leitor-pergunta-alta-100pc.png`.

## 2026-11-19 — Limites em créditos (custo de API), como no Mac desde o PR #125

- **Dúvida:** a referência do Mac usada no porte (2026-11-04) ainda contava pedidos (8/30, 35/350, 100/1000). O servidor passou a contar o **custo real de API** em janelas de dia, semana e mês (1 crédito = 0,01 $), e os campos `dailyLimit`/`monthlyLimit` de `/v1/me` ficaram só como restos: `dailyLimit` é agora o teto escondido contra abusos (2000), por isso «Pedidos hoje 3 / 2000» já não dizia nada.
- **Escolha:** `/v1/me` lê também `usage.daily`, `usage.weekly` e `usage.monthly` (`UsageWindow`); `/v1/plans` lê os `*CreditLimit`. «Plano e uso» mostra uma só barra, a janela mais perto de acabar (`nearestWindow`, como `PlanSettingsTab.swift`); «IA e uso» mostra os créditos de hoje, da semana e do mês; o aviso e as mensagens de `402` nomeiam a janela (`quota_daily`, `quota_weekly`, `quota_monthly`). `PlanDefaults` passa a créditos (Grátis 10/dia, 30/mês; Plus 120/dia, 250/semana, 700/mês; Pro 280/dia, 560/semana, 1600/mês; em 2026-11-20 subiram de 70 e 160 por dia para os valores do Mac em 5701363 e do `config.ts` do backend). Os textos novos estão em `core/i18n/windows/added.*.json` até o catálogo ser gerado outra vez a partir do Mac.
- **Porquê:** é o que o servidor impõe; um servidor antigo sem janelas continua a funcionar com os campos de pedidos.

## 2026-11-20 — Layout do palco pelas contas do Mac

- **Dúvida:** o `COMO-FUNCIONA-MAC.md` (enviado pelo Dinis) descreve uma caixa de figura com separadores («3D»/«Figure» | «Graph», `figureIsBoxed`, `FigureBoxSize`) que não existe na cópia de referência do Swift (`QuestionOverlay.swift` só tem `SideColumnItem.order`: fórmulas → figura → gráfico → ilustração). E o palco do Windows não tem uma coluna lateral fora da coluna da pergunta.
- **Escolha:** manda o Swift da referência: sem caixa com separadores; a ordem da coluna direita já era a do `SideColumnItem.order`, e o gráfico passa a 260 pt como no Swift. As colunas da resolução seguem `ExplanationLayout.make` (porte com os testes). Sem figura, a coluna lateral do palco (≥ 1000 pt, `min(440, 34 %)`) é feita dentro do painel da resolução: o trabalho à esquerda (até 720) e as fórmulas encostadas à direita. A resposta curta encabeça a coluna das palavras (`answerIsAbove`).
- **Porquê:** a regra do projeto é que o código Swift manda; a coluna lateral dentro do painel dá o mesmo resultado à vista sem refazer a geometria do palco. Fica em `docs/PROGRESSO.md` para quando a referência tiver a caixa.

## 2026-11-20 — Referência do Mac atualizada para 5701363, com o trabalho local que não está no GitHub

- **Dúvida:** `referencia-mac/` era de ~5/11 (o ficheiro mais próximo no histórico do `Dinnisz/LearnLayer` é de 8eb69fd) e 25 ficheiros tinham alterações que não existem em nenhum ramo do GitHub (por exemplo `TextHelp` v5 e `VoiceTutorPrompt` v24, quando o `main` tem v4 e v23, e a resposta a dúvidas com a resolução no ecrã). O `main` tem duas semanas de trabalho a mais (caixa de figura, prompt v36, texto de apoio, grelhas, relações negadas…).
- **Escolha:** a referência é o `main` em 5701363; nos 25 ficheiros, junção a três vias (cópia local, versão de origem no histórico, `main`). Onde a junção apagava código do `main` porque a cópia local era só mais antiga (`TextNormalizer`, `VectorFigure`, `TranscriptionRenderer`, `IllustrationProvider`, `SolutionProvider`, `refersToText`), fica o `main`. Ficam do trabalho local: `TextHelp` v5, `VoiceTutorPrompt` v24, `StepRequest`, `SelectionAsk` e `FollowUpAnswer`. A cópia antiga está em `referencia-mac-2026-11-05/` (fora do git); o commit está em `referencia-mac/REFERENCE_COMMIT`.
- **Porquê:** o Swift manda, e o `main` é o que o Mac publica; o trabalho local é mais recente nesses ficheiros e não tem versão no GitHub para comparar. O Dinis deve enviar esse trabalho para o GitHub (PARA-O-DINIS).

## 2026-11-20 — Corte entre linhas de uma grelha e verificações de relações

- **Dúvida:** `PDFQuestionRead.gridRowBand` corta entre duas linhas de uma grelha de fórmulas pela linha de píxeis com menos tinta (`inkCut`), desenhando a página. O `core/` não tem imagem da página. As verificações `lostRelation` e `isMinorRelationShortfall` aplicam-se no Mac à transcrição de uma pergunta do PDF, que o Windows ainda não tem (o leitor mostra o recorte do PDF).
- **Escolha:** o corte fica a meio, que é o recurso do próprio Mac quando não consegue desenhar. As verificações estão portadas com os testes do Mac e ficam prontas para o caminho do PDF com transcrição.
- **Porquê:** os testes do Mac para as grelhas passam com o meio; desenhar a página no `core/` puxaria o pdf.js para o núcleo.

## 2026-11-20 — Teclas do menu por cima de outra app (`ChoiceKeys`)

- **Dúvida:** o Mac passou a escolher a opção do menu com as teclas 1–9 mesmo com o foco noutra app (`ChoiceKeys`, com um monitor global de teclas), porque o painel do palco do Mac não toma o teclado.
- **Escolha:** não se porta. No Windows o palco toma o teclado quando abre (`overlay.rs`, `set_interactive` chama `set_focus`) e devolve-o ao fechar; as teclas 1–4 e o Enter chegam à página do palco, e o Esc é intercetado pelo hook seja qual for o foco.
- **Porquê:** intercetar algarismos globalmente roubaria teclas à app de baixo sem necessidade; se o Windows recusar o foco (bloqueio do primeiro plano), o rato no palco continua a funcionar e o Esc fecha.

## 2026-11-20 — Câmara do 3D no Windows

- **Dúvida:** o Mac põe a câmara a 10 unidades, de frente, e afasta-a só quanto preciso para a figura caber em qualquer volta (`Figure3DFraming`, vista com proporção 1,25). O Windows tem a câmara a (0, 1,6, 9), um pouco acima, e figuras escaladas para 4 unidades.
- **Escolha:** a mesma conta (24 voltas de 15°, 8 % de folga, campo de 35°), sobre os pontos da própria figura (até 2000) em vez dos cantos da caixa de cada peça (num sólido redondo esses cantos ficam muito fora dele e a figura saía pequena; visto no browser), com a distância de base do Windows (√(1,6² + 9²)), a inclinação da câmara somada à da figura e a proporção da própria vista; recalculada quando o aluno inclina a figura.
- **Porquê:** a vista do Windows tem a proporção que a coluna lhe dá, não a do palco do Mac; com a base do Windows nada muda numa figura que já cabia.

## 2026-11-20 — O que do porte de 5701363 fica de fora

- **Dúvida:** parte das mudanças do Mac em 5701363 depende de peças que o Windows não tem.
- **Escolha:** ficam de fora, com a razão: `hasLostScripts`, `hasRootIndex` e `textIsFlattened` (o Windows mostra sempre o recorte do PDF no caminho do Alt-clique num PDF, e o modelo lê as imagens; não há pergunta tipografada a partir do PDF para estas verificações protegerem); `FormulaReader`, `FormulaConfidence`, `FormulaCleanup`, `LocalQuestionReader` e o avanço da leitura local (Pix2Text e Vision do Mac); `VectorFigure` (figuras redesenhadas a partir dos traços do PDF); a leitura antecipada ao trazer um PDF para a frente (o Windows não recebe aviso da janela da frente; depois do primeiro clique o PDF fica em memória, `lastPDF`); o `UsageLog` (o servidor guarda o gasto); `StageScale` nas fontes (o palco do Windows faz zoom à coluna inteira); `ChoiceKeys` (ver acima).
- **Porquê:** portá-las sem as peças de que dependem seria código sem efeito; quando o Windows tiver um caminho de transcrição do PDF, as verificações de relações já portadas (`lostRelation`, `isMinorRelationShortfall`) são o ponto de partida.

## 2026-11-20 — Números de item numa etiqueta cinzenta (OCR do Windows)

- **Dúvida:** nas provas de 2026 os itens obrigatórios têm o número numa etiqueta cinzenta com asterisco («✱ 1.1.»). Medido em 9 páginas de 8 provas (`scripts/render-page.mjs` e o teste `ocr_on_a_saved_page`, que só corre quando pedido), o OCR do Windows deixa cair o número com a etiqueta, e o texto da linha começa logo em «O átomo…». A releitura da margem do Mac (`withGutterLabels`) não ajuda: só se ativa com um número sozinho numa linha e só aceita «1.», não «1.1.». Sem a etiqueta, um clique no 1.1 é tomado pelo enunciado do 1, com o 1.1 lá dentro (`core/anywhere/pillLabels.test.ts`, com as linhas reais da página).
- **Escolha:** antes do OCR, as manchas claras e lisas do tamanho de uma etiqueta (faixas de pelo menos 12 píxeis da mesma cor clara, juntas com as das linhas vizinhas, até 80 × 400 píxeis) passam a branco por dentro, só nos píxeis claros (`ocr::without_fills`). Um fundo de página ou um painel tingido maior do que isso fica como está.
- **Porquê:** o Vision do Mac lê estas etiquetas; o OCR do Windows não. Clarear a página toda também recupera os números, mas estraga o resto (vírgulas lidas como pontos, «oito» lido «cito», notas de rodapé cinzentas perdidas); clarear só dentro das etiquetas recupera «3.», «6.», «7.», «1.1.», «4.1.», «1.2.», «1.4.», «2.1.», «✱ 6.», «✱ 1.», «✱ 2.» e deixa o resto do texto igual, salvo uma linha em que o motor agrupou a matemática de outra maneira e perdeu «x = 3» (o rascunho local não é de confiança na matemática; o modelo lê a imagem). Custa cerca de 6 ms por página de 1,1 MP em release.
- **Depois, no mesmo dia:** um relatório de ponta a ponta (`scripts/screen-labels.test.ts`: 71 páginas de 9 provas desenhadas com `scripts/render-page.mjs`, lidas pelo OCR do Windows no teste `ocr_on_a_saved_page` com `LEARNLAYER_OCR_JSON=1`, e um clique em cada pergunta que o detetor encontra no texto do PDF) começou em 89 de 132 contando só a etiqueta exata, ou cerca de 105 descontando o grupo («I.1» no PDF é «1.» no ecrã, que não sabe o grupo). Acabou em 132 de 132 com quatro acertos no OCR: (1) uma etiqueta curta («✱ 2.») que o motor larga mesmo em branco é lida outra vez com as primeiras palavras da sua linha, porque sozinha numa imagem o motor não lê nada (`with_fill_labels`); (2) «✱ 2.3» e «. Num recipiente…» na mesma linha devolvem o ponto ao número (`with_label_dots`); (3) uma etiqueta com gradiente ou atravessada por texto denso («5.(AE2018)») é seguida linha a linha pela cor da linha anterior, atravessando até 24 linhas sem faixa; o fundo quase branco (≥ 245) é página; (4) «✱ l.» no início de uma linha é «✱ 1.». Nas páginas 10–16 das mesmas provas apareceu um quinto caso: algarismos finos («✱ 7.1.») lidos só como os seus pontos («. . Quando…»); uma etiqueta onde começa uma linha sem número de item também é relida, e o que a primeira leitura fez dela sai (71 de 71 nessas páginas). A 2,0× apareceram mais dois: o «1» da etiqueta lido como «I» maiúsculo («✱ I. Releia…»), que passa a 1 a seguir à marca de uma etiqueta ou por cima das alíneas «1.1.», «1.2.»; e uma linha mal lida que tapava a etiqueta, que agora perde o número mal lido e começa depois da etiqueta (senão ficavam dois números na mesma linha, como numa tabela). Fica de fora um «I.» sem marca nem alíneas por baixo (Inglês, parte B, a 2,0×): pode ser um romano. O contorno da etiqueta é uma mancha à parte: um número já lido nela não se lê duas vezes (dois números na mesma linha seriam tomados por uma tabela). Custo medido: a leitura de uma página passa de 90–175 ms para 100–225 ms.

## 2026-11-20 — Um número sozinho só é rodapé se não tiver texto por baixo

- **Dúvida:** no caminho do ecrã, quando a faixa da pergunta não encontra o rodapé, o `locate` do Mac toma por rodapé qualquer linha que pareça um número de página abaixo do clique. O OCR do Windows lê o denominador de «θ ∈ ]0, π/6[» como uma linha «6»: o item 10 da Matemática A ficava só com a primeira linha (e o mesmo nos itens 2, 8 e 9 da mesma prova).
- **Escolha:** uma linha destas só é rodapé quando não há texto por baixo dela (`core/anywhere/fractionFooter.test.ts`, com as linhas reais da página).
- **Porquê:** um rodapé está no fundo da página; um número com texto por baixo é parte da página. O relatório de ponta a ponta passou de 7 recortes que deixavam linhas de fora para 3, e os 3 que restam são o «FIM» (que não é da pergunta) e duas perguntas maiores do que 70 % da página (ver PROGRESSO, reparos ao Mac).

## 2026-11-20 — Letra pequena no ecrã: sem segunda leitura ampliada

- **Dúvida:** com as páginas desenhadas a 1,0× (página com ~600 px de largura, linhas com ~10 px), o relatório de ponta a ponta encontra 92 de 132 perguntas, contra 132 de 132 a 1,5×. Ler outra vez a janela inteira ampliada 2× quando a linha mediana tem menos de 13 px?
- **Escolha:** não.
- **Porquê:** medido, sobe só para 100 de 132, com perguntas novas que deixam de ser encontradas: ampliar uma imagem já desenhada pequena não devolve o detalhe, e o OCR passa a custar 4 vezes mais. Num portátil com escala de 125 % e o PDF à largura da janela, a página fica a 1,5× ou mais; a letra tão pequena é um caso raro (duas páginas lado a lado num ecrã pequeno).

## 2026-11-20 — Uma pergunta entre duas etiquetas lidas nunca é «grande demais»

- **Dúvida:** o `locate` do Mac desconfia de uma faixa com mais de 70 % da altura da janela (`QuestionBand.isSuspect`) e procura então um bloco mais pequeno. Numa janela de browser com 1000 px de altura e a página a 1,5×, o enunciado do grupo 4 da Geografia A 2026, com a Figura 4, vai de «4.» a «4.1.» e passa dos 70 %: um clique nele dava só o primeiro parágrafo, sem a figura.
- **Escolha:** quando a faixa começa numa etiqueta e acaba na etiqueta seguinte, as duas lidas, só se desconfia de uma faixa fina demais (`core/anywhere/longQuestion.test.ts`). Uma faixa que vai até ao fim da página continua a ser posta em causa, como no Mac.
- **Porquê:** a regra existe para uma etiqueta que falhou ou para tinta que nunca se interrompe; com as duas pontas lidas, o maior risco é apanhar a mais, não cortar. Num relatório com 142 janelas de browser compostas (`scripts/browser-window.mjs`: barra de ferramentas, fundo cinzento, página com scroll de 0 e 300 px), as 201 perguntas visíveis são todas encontradas e o recorte do grupo 4 passa a levar a figura; nas páginas inteiras nada muda.

## 2026-11-20 — O rodapé de um exame lido pelo OCR

- **Dúvida:** o OCR do Windows lê a barra de «Página 4/ 13» como «,'» ou como um 1 («Página 71 15») e às vezes parte o rodapé em duas linhas («Prova 635/1 .a» e «F. • Página 4,' 13»). Sem rodapé, uma pergunta que vai até ao fundo da página (Matemática A, itens 3 e 13) era tomada por suspeita e cortada.
- **Escolha:** o padrão do rodapé aceita qualquer destes separadores entre os dois números, e uma linha que começa «Prova» seguida do código de 3 algarismos da prova é rodapé. Uma faixa que vai da sua etiqueta até ao rodapé lido é de confiança, como entre duas etiquetas (`core/anywhere/ocrFooter.test.ts`).
- **Porquê:** com isto os dois itens passam a sair inteiros; o enunciado do grupo 1 de Geografia A também, depois de duas coisas: «Prova» sozinha (o OCR só leu essa palavra da primeira metade do rodapé) também é rodapé, e a última pergunta de uma página com o rodapé lido vai até ele, sem parar no intervalo entre as duas figuras (o recorte encolhe depois até à última tinta). Nas páginas inteiras já não há recortes curtos; ficam dois em janelas cuja página continua abaixo da borda, sem rodapé à vista, onde vale a regra do Mac.

## 2026-11-20 — Uma pergunta que continua abaixo da borda da janela

- **Dúvida:** numa janela que mostra menos do que a página, uma pergunta sem etiqueta seguinte nem rodapé à vista acabava no primeiro intervalo largo (entre duas figuras), mesmo com a página a continuar abaixo da borda.
- **Escolha:** se a tinta da página chega às últimas duas linhas da janela (texto ou desenho cortados pela borda, não um fundo ou uma barra que pintam a linha toda: `InkMap.reachesBottom`), a pergunta vai até à borda e a faixa é de confiança, como entre duas etiquetas.
- **Porquê:** o aluno vê o que está na janela; cortar a meio do que se vê deixava de fora uma figura. Com isto, nas 142 janelas compostas já não há recortes que deixem linhas da pergunta de fora (`core/anywhere/longQuestion.test.ts`).

## 2026-11-21 — Mac e Windows no mesmo código (fase 1 do Mac)

- **Dúvida:** o Dinis quer que esta base sirva um dia para Mac e Windows. O ⌥-clique, o OCR e o notch no Mac são refazer o que a app Swift já faz.
- **Escolha:** fase 1 agora: `src-tauri/src/platform/macos/` com as Chaves (Keychain), a pasta de dados, o nome do Mac e uma pílula simples; o ⌥-clique, a captura de área, o OCR e a tecla de falar respondem que ainda não existem no Mac, e a app continua. `tauri.macos.conf.json` gera um `.app` e um `.dmg`. O CI compila e testa o Rust também em `macos-latest`. A fase 2 (paridade) fica para quando o Dinis decidir se esta app substitui a Swift.
- **Porquê:** o código já estava preparado (`Platform`, `core/platform.ts`), por isso é pouco código e não mexe no Windows. Para nunca tocar na app Swift instalada no mesmo Mac, esta build usa outra pasta (`~/Library/Application Support/LearnLayer Desktop`), outros itens das Chaves (`LearnLayerDesktop.*`) e outro identificador (`si.learnlayer.LearnLayer.Desktop`). A pílula do Mac não é transparente: a transparência no macOS pede a API privada do Tauri, que obrigaria a mudar as funcionalidades do Tauri também no Windows.

## 2026-11-21 — Esta app substitui a app Swift; Mac e Windows lançados juntos

- **Dúvida:** manter a app Swift no Mac e esta só no Windows, ou uma só app para os dois.
- **Escolha (do Dinis):** uma só app para os dois, lançada ao mesmo tempo. O Mac é o foco até funcionar tão bem como
  a Swift.
- **Porquê:** uma só manutenção e nenhuma diferença entre versões. O código do sistema reaproveita a app Swift
  (copiado para `src-tauri/macos-native/`), por isso o ⌥-clique, o OCR e o notch comportam-se como antes.

## 2026-11-21 — Fase 2 do Mac: o código nativo da app Swift através do swift-rs

- **Escolha:** um pacote Swift (`src-tauri/macos-native/`) compilado e ligado pelo swift-rs no `build.rs`, só no
  macOS. Funções `@_cdecl` com tipos C; o texto passa como JSON (`strdup`) e as imagens como BGRA, ambos libertados com
  `ll_free`. O Rust (`platform/macos/native.rs`) só embrulha. A Acessibilidade devolve o mesmo formato que o UIA do
  Windows (`longText`/`block`/`focus`), e a decisão de qual é a pergunta continua no TypeScript
  (`core/anywhere/uiaQuestion.ts`). Assim, os dois sistemas usam a mesma lógica.
- **Janelas transparentes:** passou a usar-se a funcionalidade `macos-private-api` do Tauri. `macOSPrivateApi: true`
  está no `tauri.conf.json` comum (commit 0b296b6), porque o `tauri-build` do Windows exige que a configuração
  coincida com as funcionalidades do Tauri; no Windows não muda nada. Isto substitui a pílula opaca da fase 1.
- **Pílula no notch:** a janela fica ao nível da barra de menus, centrada no notch (`NotchPill.swift`, porte do
  `NotchPillController`). Um `WKWebView` só vê o rato na janela principal ativa, por isso uma tracking area sempre
  ativa envia `ll-pill-hover` à página. `Platform::pill_notch` devolve `None` no Windows, que fica igual.
- **pdf.js 6 no WebKit:** `Map.getOrInsertComputed`, `Math.sumPrecise` e outros métodos recentes não existem no
  Safari do macOS 15. São definidos só quando faltam (`ui/reader/engineGaps.ts`), também no worker. Sem isto, o PDF não
  abria e as fontes do LaTeX caíam para as do sistema.
- **Permissões:** a app pede a Acessibilidade (o diálogo do sistema) e depois a Gravação de Ecrã, como a app Swift.
  Um binário de desenvolvimento lançado de um terminal herda as permissões desse terminal; o teste real é com o `.app`.

## 2026-11-21 — Correções do relatório do Mac no código comum

- **Unidades em «Let me try».** Uma resposta com unidade («25 m») era comparada como 25·m. Agora a unidade final só sai quando a resposta esperada não tem esse nome, por isso «2 m» contra `m*g` continua a contar o m. O Swift tem o mesmo defeito; não é paridade, é corrigir a regra «nunca dizer errado a uma resposta certa».
- **Língua da resposta.** Com «igual ao sistema», a língua da pergunta decide: conto palavras comuns de português e de inglês, e uma diferença de duas vezes basta. Uma escolha explícita nas Definições manda sempre. Porquê: um exame português num computador em inglês era explicado em inglês (I9). A língua entra na chave da cache como antes.
- **Pergunta do ecrã enquanto o modelo lê.** Mostra-se o recorte da imagem, e não o rascunho do OCR. O rascunho perde expoentes («m/s²» passa a «m/s»), e mostrar matemática errada é proibido. Sem imagem, continua o rascunho ou as barras.
- **Campo da resposta.** Passa a usar a fonte do palco com algarismos tabulares, em vez da mono do Mac (P6): destoava do resto.
- **Traduções.** As frases que a app acrescentou ao catálogo (`windows/added.*`) passam a valer nos dois sistemas. O Mac tem a sua tabela (`macos/*`) para as que falam de Windows. Os plurais ficam em `shared/*`.

## 2026-11-21 — Teste visual no PC: o que mudou

- **Scroll só na resolução (pedido do Dinis).** A pergunta fica fixa em cima, e só o trabalho por baixo dela (`.stage-work`) desce, sem barras. O botão redondo «Mais abaixo» avisa quando há mais conteúdo. Como no Mac, quando falta espaço são os passos que fazem scroll.
- **Fórmulas e figura paradas (pedido do Dinis, feito pela sessão do painel lateral).** A coluna da direita da resolução fica fora do scroll: `FixedSide` deixa um espaço vazio na grelha, para os passos manterem a largura, e desenha as Fórmulas e a figura num `aside.stage-fixed-side` no canto superior direito do palco. Entrou no commit 4f6295b, junto com o scroll.
- **Clique logo acima de uma etiqueta.** Um Alt-clique no meio espaço entre linhas acima de «2.2.» abria a 2.1. Agora pertence à etiqueta de baixo (`PDFQuestionReading.question`, teste com o exame de Matemática A).
- **Matemática na pista e na resposta escrita.** Passou a compor-se como nas notas dos passos (`NoteText`). O Mac mostra-a como texto; aqui é melhoria visual.
- **Sinais ASCII.** «<=», «>=», «!=» e «*» passam a ≤, ≥, ≠ e · nas fórmulas, nas notas e nas etiquetas do anel de foco.
- **Fórmula com frase no fim.** Na coluna Fórmulas, a frase final («pelo Teorema de …») passa a legenda por baixo, na fonte da interface.
- **Lição.** A caixa da Resposta fica no sítio, esbatida e vazia, enquanto a lição a calcula: já não há buraco nem salto. A linha que se transforma na seguinte fica encostada à esquerda.
- **Por fazer.** O primeiro Alt-clique num PDF ainda demora 1 a 4 s, porque o pdf.js lê todas as páginas antes de o palco abrir.

## 2026-11-21 — Teste ao vivo no Mac, parte B (`fix/mac-live-test`)

- **Palco como painel que não ativa a app.** A janela que o Tauri cria passa a `StagePanel` (uma `NSPanel`), com a mesma técnica do tauri-nspanel. O teclado vai para o painel com `makeKeyAndOrderFront` e o `WKWebView` como first responder, por isso a app de baixo fica com a barra de menus (I3). Pôr o bit `.nonactivatingPanel` depois de a janela existir não chega ao window server: um clique continuava a ativar o LearnLayer. Por isso chama-se também `_setPreventsActivation:` do AppKit, só se existir (`responds(to:)`). É API privada, como a `macos-private-api` que já usamos para a transparência.
- **Primeiro clique.** `accept_first_mouse(true)` no palco e na pílula. O clique numa janela inativa já não se perde (I4).
- **Menos anéis na lição (pedido do Dinis).** Um valor sozinho («5%», «x», «f(x)») numa pergunta legível fica com as letras a azul (`tint`), em vez de um anel. O anel fica para partes de figuras, para recortes pouco legíveis e para um anel com nota. O Swift anelava o valor. É uma mudança de produto pedida pelo Dinis, não de paridade.
- **Frase dentro de LaTeX.** Na resposta, as palavras de uma frase escrita como fórmula («A função f não é contínua em x = 3») passam a `\text{…}` (`core/math/proseInLatex.ts`). Uma palavra de uma só letra continua matemática. Os nomes de funções (sin, lim, ln…) nunca mudam. Regra local, sem mudar o prompt.
- **Por decidir (Dinis): laranja nos gráficos.** A cor `second` das figuras é laranja (`rgb(255,158,64)`), tal como no Swift (`IllustrationView.swift:511`). Num gráfico de limites laterais, o ramo da direita e a etiqueta «lim x→3⁺» ficam a laranja. Isto choca com a regra «só um azul». Não mudei, porque é igual nas duas apps e mexe em todas as figuras. Proposta: `second` passa a branco a 60 % e tracejado.
- **Keychain em builds locais.** Cada build novo assinado com «LearnLayer Local Signing» volta a pedir a palavra-passe para `LearnLayerDesktop.Session`. O porta-chaves de sessão guarda a autorização pelo `cdhash` quando o certificado não é da Apple. Com o Developer ID (lançamento), a autorização fica ligada à equipa e não volta a pedir depois de uma atualização. Só afeta os testes locais.

## 2026-11-21 — Segunda cor das figuras
- **Dúvida:** a cor `second` das figuras era laranja, como na app Swift, o que dá uma segunda cor de acento.
- **Escolha (Dinis):** branco a 60 %, com os traços da cor `second` tracejados (`ui/figures/IllustrationView.tsx`). Um traço tracejado não é desenhado à mão.
- **Porquê:** a regra de um só acento azul (CLAUDE.md, 2.8).

## 2026-11-21 — Teste ao vivo no Mac, parte B (continuação)

- **Resposta escondida enquanto é verificada (diferente do Mac).** Enquanto o modelo forte confirma a resposta («Checking the result…»), a caixa da Resposta fica esbatida e vazia, como durante a lição. No Mac a primeira resposta fica à vista com «Double-checking this answer…». Na MatA 2026 4.2, a primeira resposta, «(x − 2)² + y² + z² = 25», esteve 40 s no ecrã antes de a verificação a trocar pela certa, «(x − 3)² + y² + z² = 45». Regra: nunca mostrar matemática errada. Os passos continuam visíveis.
- **Língua do tutor por pergunta, também nas figuras, na notação e na verificação.** Com as Definições a seguir o sistema, a língua passa a ser a da pergunta em todo o lado. Antes era só na resolução (I9). O teste de «resposta em duas línguas» comparava a resposta com a língua do sistema (inglês no Mac do Dinis). Assim, toda a resposta em português contava como misturada e ia ao modelo forte: mais 40 s e mais custo em cada pergunta. Os títulos das figuras também vinham em inglês.
- **«Problema 3.2.9» é um rótulo inteiro.** O rótulo «Problema N» passa a aceitar a numeração com pontos das folhas de exercícios. Antes era lido como «3», e todos os problemas do capítulo 3 formavam um grupo. O modelo recebia o capítulo inteiro e resolvia outro problema.
- **Letras em itálico matemático (𝑅, 𝑉, 𝑖).** São dois carateres UTF-16 e só o primeiro tem caixa. A leitura por caixas (`selectionIn` e as seleções por retângulo) passa a guardar as duas metades (`characterAt`).
- **Circuitos com cantos desenhados como nós.** Quando o circuito tem mais nós do que a procura aceita (6), os nós ligados só por um fio contam como um só nó para a disposição. Um fio é um curto-circuito, por isso o circuito é o mesmo. Abaixo de 6 nós, a disposição fica exatamente como estava.
- **Tabela de sinais num passo.** O KaTeX precisa de `\begin{array}`, que a limpeza do Mac tira (o SwiftMath monta a tabela a partir de «&»). Uma fórmula que é só uma tabela mantém o ambiente. As células continuam a ser limpas.
- **Solução impressa numa folha de exercícios** (2026-11-21, terceira ronda): a pergunta acaba antes de um título «Solução», «Resolução» ou «Solution» impresso por baixo dela. No EO 3.2.9 a resposta ia no recorte e no texto enviado ao modelo. O Mac não tinha esta regra.
- **Cache das figuras com a língua** (quarta ronda): a chave da figura leva a língua da legenda. Uma resposta só com números é igual em todas as línguas, e a legenda em inglês ficava para uma pergunta em português. A chave do Mac não tem a língua, mas esta cache é só da app; cada figura é pedida outra vez uma vez.
- **«?» numa fórmula de um passo** (quarta ronda): é um valor que o modelo deixou por escrever, e a resolução vai ao modelo forte. No EO 3.2.9 um passo trazia `\frac{6 - (-?)}{50}`, e as contas desse passo nem davam o resultado que ele escrevia. Os prompts não mudaram.
- **Vigia do ⌥-clique** (quinta ronda): o tap só é dado como parado se não responder a um sinal que o vigia lhe pediu, passados mais de 3 s. Antes contava a idade do último sinal. Se a thread principal ficasse presa (o pedido do Keychain no arranque de um build novo), o vigia não pedia nada durante esse tempo, e a primeira verificação a seguir tirava o tap. O Swift do Mac tem a regra antiga. A desativação por «user input» (teclas num campo de palavra-passe) também deixa de contar para o limite de timeouts. As razões ficam em `tap-health.jsonl`.
- **Fórmula de um passo com «?»** (quinta ronda): nunca é desenhada, nem enquanto o modelo forte a refaz.

## 2026-11-22 — Teste ao vivo no Mac, parte C, e lista do Dinis

- **Um só azul.** O acento é o azul do sistema (`NSColor.controlAccentColor`/systemBlue): #007AFF no modo claro, #0A84FF no escuro, em `ui/styles/base.css` (`--accent`, `--accent-dark`). O palco, a pílula, as figuras e o onboarding são sempre escuros e usam `--accent-dark`. O «blue» que o modelo pede numa figura também é este azul (antes `rgb(77,140,255)`, como no Swift). `scripts/accent.test.ts` falha com qualquer outro azul na interface (as cores do corpo da mascote ficam de fora).
- **Só os passos fazem scroll.** A caixa da resposta fica fixa no topo do trabalho (`position: sticky`), com fundo quase opaco para que um passo por baixo não se leia através dela. No Mac a resposta faz scroll com os passos; é uma escolha do Dinis.
- **Texto de apoio na coluna da direita.** Numa resposta de texto com citações encontradas letra a letra, o texto inteiro (as linhas numeradas, uma por linha) fica onde iriam as fórmulas e a figura, com as citações sublinhadas a azul e o número do ponto-chave. Numa janela estreita fica como no Mac (os pedaços à volta das citações).
- **Menos círculos.** Uma etiqueta impressa numa figura e as marcas da voz sobre palavras da pergunta ficam com as letras a azul (tint). O Swift anelava-as. Círculo só para uma parte do desenho sem letras, a opção certa e um valor num recorte que não se lê.
- **Recorte sem rodapé.** A área da pergunta nunca leva o número da página nem o rodapé da prova. Sem figura nomeada no texto («Figura», «gráfico», «tabela», «representado», «referencial»…), acaba na última linha. Com figura nomeada, guarda o espaço, porque a camada de texto não vê desenhos.
- **Espaços a preencher.** «(a) .» e «(a) (b)» sem texto a seguir não são opções; um «(1) …» abaixo de uma pergunta numerada nunca a acaba.


## 2026-11-22 — Relatório de melhorias do Mac (ronda D): o que foi feito no Windows

Ramo `fix/melhorias-2026-11-22`, a partir do `main` em f1d45e5.
- **1 (crítico) Pergunta semelhante.** Uma resposta escrita como constante («-1/2») não tem números para mudar: todas as variantes recebiam esse valor e a resposta certa era dada como errada. Agora o botão só aparece quando a fórmula tem uma variável (ou a alínea é uma equação diferencial). O aluno pode escrever valores exatos: «-sqrt(3)/2», «−√3/2», «π». O `answerExpression` próprio da variante (opção 2 do relatório) mudava o prompt e fica por decidir.
- **3 Barra de perguntar.** A zona do trabalho tem a altura do conteúdo (`flex: 0 1 auto`). O campo vem logo a seguir ao último passo e só chega ao fundo quando o trabalho enche a altura.
- **5 Asteriscos.** Na pergunta tipografada, `*…*` e `_…_` entre palavras passam a itálico; uma estrela antes do número de um item («* 2.», «✱ 2.») desaparece; «____» continua visível.
- **7 Círculo trigonométrico.** O cosseno é desenhado no eixo x, com o rótulo a meio do segmento e do lado do sinal. O seno também fica a meio do seu segmento. O Swift tinha o mesmo erro.
- **2.5 Rodapé no texto de apoio.** O rodapé («Prova 639…») já não conta como linha, e a numeração seguinte deixou de ficar desviada uma linha. A regra do rodapé está em `core/pdf/pageFurniture.ts`.
- **6 Azuis (decisão do Dinis).** Um só azul, um ponto mais escuro: #0066DD em claro e #0A74E0 em escuro. As figuras 3D e a tinta da página usam o mesmo valor. Falta rever o contraste do texto azul pequeno, que desce para cerca de 3,6:1.
- **8 Lição.** No enunciado do grupo, palavras e expressões ficam a azul (tint) em vez de levarem um anel. Um número ou uma letra sozinhos mantêm o verbo do modelo. É uma diferença do Swift, por decisão do Dinis.
- **10 Pista.** Uma pista sozinha não mostra a coluna Fórmulas, porque as fórmulas eram os passos da resolução. Aparecem com o primeiro passo aberto. O «Next» fica junto aos pontos dos passos.
- **11.3 Voz.** Os sinais que sobram numa frase (≥, →, √, ∞, ², ′) são ditos por palavras, em pt-PT ou em inglês, antes do pedido de áudio.
- **2 Respostas de texto (em parte).** As citações levam um marcador amarelo (exceção ao azul único, decisão do Dinis: --marker 38 %, com varrimento e sem animação com «Reduzir movimento»). Os números dos pontos-chave são círculos amarelos com o algarismo a preto. Uma lista numerada dentro de um parágrafo fica com uma linha por item. A resposta de texto deixou de ter caixa: os parágrafos aparecem no fim, sob o rótulo «Resposta», como no Swift.
- **12** O anel da opção certa usa a caixa da própria letra e já não toca na resposta ao lado. O campo da variante tem 360 px de largura. Numa nota, numa pista ou num parágrafo, cada fórmula fica inteira numa linha. Um passo que é uma frase em `\text{…}` sai na fonte do texto.
- **Por fazer deste relatório:**
  - 2: os pedaços à volta das citações na coluna da direita e os números de linha;
  - 4: figura cortada no recorte do PDF e caixas de figura do modelo;
  - 4c: clique numa alínea na margem de baixo;
  - 9b e 9c: zoom e pose inicial do 3D, por ver ao vivo;
  - 10: pista antes da resolução inteira (ordem do esquema);
  - 11.1, 11.2 e 11.4: experimentar vozes e juntar frases, o que custa chamadas;
  - 12: recorte com o enunciado comum a ~11 px, linha do espaço de resposta, pontuação no «Ask».

## 2026-11-22 — Ronda D, segunda parte (ramo `fix/melhorias-2026-11-22-b`)

- **2.3 Varrimento.** O marcador corre sobre cada citação, uma de cada vez, ao ritmo de leitura, como no `EvidenceAnswerView.swift` (79–107): começa aos 0,4 s; cada citação demora entre 0,6 e 1,6 s (0,018 s por carácter), com 0,25 s de pausa e 0,55 s para o ponto-chave. Uma citação partida em várias linhas é marcada linha a linha (`core/problems/markerSweep.ts`). Com «Reduzir movimento» fica logo marcada.
- **2.4 Apontar um ponto-chave.** A citação desse ponto fica com o marcador mais forte (70 %), no texto e na coluna (`data-point` e `:has()` em CSS, sem estado em React).
- **12 Linha do espaço de resposta.** Por baixo da última linha de uma pergunta, traços finos e largos sem outra tinta à volta são as linhas para a resposta: a pergunta acaba antes deles e não são figura (`InkMap.answerRulesTop`, com teste).

## 2026-11-23 — Teste no PC e correções (direto no `main`)

- **Gráfico errado ao lado de uma pista (matemática errada).** Sem gráfico do modelo, a app desenhava a primeira linha do quadro de sinais que não fosse uma derivada. Na MatA 2026 2.2 essa linha era o fator «e^(3−x) − 1», desenhado como se fosse f. Agora o gráfico só sai da linha de variação ou de uma linha com o nome de uma função («f», «f(x)»). O Swift tem o mesmo erro (`VisualAid.tableExpression`).
- **Resposta que contradiz o próprio quadro.** «Crescente até 2, máximo em 2» ao lado de um quadro que desce e depois sobe (mínimo em 0). A resposta deixa de ser confirmada e passa ao modelo forte (`VariationAgreement`). Verificado ao vivo: aparece «A verificar esta resposta outra vez…» e chega a resposta certa.
- **Texto de apoio.** A coluna abre nas linhas citadas. Ocupa o espaço até à borda da janela (até 720 px) e ajusta o tamanho da letra para cada linha do exame caber numa linha (no mínimo 12 px; abaixo disso parte com recuo).
- **Instruções para outro computador** em `COMO-COMECAR.txt`.
- **Medido ao vivo:** o primeiro Alt-clique num PDF já decide em 0,4 s (antes 4 s). A pista da MatA 2.2 continua a demorar ~45 s, porque o campo `hint` vem no fim da resposta do modelo; mudar isso é mudar a ordem do prompt.
- **Esboço com valores inventados.** Quando o texto do PDF vem achatado, a app desenhava o esboço genérico do Mac («f(0) ≈ 6») em vez de f. Agora lê f da pergunta transcrita pelo modelo antes de recorrer ao esboço, e a função do enunciado não passa pelo filtro de sinal de um passo (`questionSession.graph`, com teste).
- **«Deixa-me tentar» numa escolha múltipla.** «B» era lido como uma variável numa fórmula e dado como errado, sendo a resposta certa (FQA 2026 1.3). Agora a letra de uma opção («B», «(b)») é comparada com a letra da resposta, através do `ChoiceCheck`, como pede o CLAUDE.md. Tem teste e foi verificado ao vivo. A letra da opção na caixa da resposta também passa a sair direita, e não em itálico de variável.

## 2026-11-23 (tarde) — Relatório do teste no Mac (direto no `main`)

- **C2 Valores da resposta contra os passos.** Uma resposta, a sua `answerLatex` ou um rótulo do gráfico que diz «g(a) = valor» diferente do que um passo calcula para o mesmo g(a) deixa de ser confirmada. Passa ao modelo forte, como as outras verificações. Só se comparam funções num número e lados que são números. Uma cadeia acaba no primeiro lado com palavras («f(0) = 4 − e³ em x = 0» não é f(0) = 0).
- **A5 Respostas em lista.** `answer.expression` com vírgulas, «;» ou «ou» é um conjunto. A tentativa parte-se da mesma maneira: uma vírgula entre algarismos é decimal, a não ser que só a leitura sem decimais dê o número certo de valores. Os graus («30°») leem-se em radianos. Faltar uma solução dá «Tens parte das soluções», que é diferente de errado.
- **A5 Nunca calado.** `canTry` é falso quando a resposta esperada não se lê. Se mesmo assim chega uma tentativa, a resposta é «Não consigo verificar esta; compara com a resolução».
- **B16 Escolha múltipla em todas as disciplinas.** Uma parte com opções e uma só letra certa aceita a letra, também sem expressão.
- **A1 Sombra na imagem da janela (hipótese, sem Mac para confirmar).** Se a imagem tem margens que a moldura não tem, as linhas lidas nela ficam abaixo do sítio onde estão no ecrã. Isso dá exatamente um clique lido acima, com uma diferença que muda de janela para janela. A imagem passa a ser cortada às linhas e colunas com píxeis opacos (alfa ≥ 200; uma sombra nunca é tão opaca). Uma imagem sem margens fica como estava.
- **B5 não mudado.** Pôr um mínimo de 13 pt no enunciado obrigava a mudar três testes portados do Swift (mínimo de 11 pt, 30 % da altura). O relatório fala em ~9 px, abaixo desse mínimo, por isso a causa deve estar na medida do corpo de letra do recorte, não na regra. Fica por ver com o `anywhere-debug.json` de um Mac.
- **P2 Rótulos na língua da resposta.** «Resposta», «Pontos-chave» e as mensagens de «Deixa-me tentar» usam a língua em que a resposta é escrita (`TutorLanguage.forQuestion`), não a da interface. O resto da interface não muda.
- **B12 Quantidades decimais.** Antes do KaTeX, uma vírgula entre algarismos passa a `{,}` só quando depois vem uma unidade ou «× 10». Um intervalo «]0,3[» e um par «(1,2)» ficam como estão. Uma unidade de duas letras ou mais colada ao número leva um espaço fino.

## 2026-11-23 (fim de tarde) — Revisão do Mac às correções da tarde

- **Rodapé só no fim.** Uma linha que parece um rodapé (um número sozinho) só conta como rodapé se não tiver texto por baixo, dentro da área. Os expoentes de uma fórmula centrada («1», «25») cortavam a MatA 12.
- **Meia pergunta não se resolve.** Uma leitura pelo ecrã cujo texto acaba em «dado/definido/given … por/by», sem figura no recorte, não vai ao modelo. É a defesa pedida contra «assumir o esquema habitual».
- **Matemática alta na linha da etiqueta.** A área de uma pergunta sobe até às linhas curtas, à direita da etiqueta, que atravessam o seu topo (no máximo 0,35 da altura de uma etiqueta acima). É uma só passagem, sem subir em cadeia: a seta da (b) não pode puxar a matriz da (a). A área de cima acaba onde começa essa matemática da pergunta seguinte.
- **Fragmento solto.** Sem figura nomeada, até duas linhas com ≤ 8 caracteres, abaixo de um espaço de mais de 2,5 linhas, ficam fora da área.
- **Continuação de coluna.** A última pergunta de uma coluna desce pelas linhas logo abaixo (cada uma a menos de 1,8 linhas da anterior) até a uma etiqueta, um cabeçalho de parte ou um rodapé.
- **A1.** O `opaqueWindow` fica (não faz nada quando não há margem). A causa ainda não se sabe: o `anywhere-debug.json` passa a trazer `click.pageLine` e `click.screenLine` para a ver.
- **Anel com nota.** Só à volta de um valor sozinho. Palavras com nota ficam coloridas e a nota aparece ao lado, sem anel. Muda o `LessonEvidence.inPlaceOp` portado do Swift, por causa do B24.

## 2026-11-23 (noite) — Menos botões na resolução (conselho pedido pelo Dinis)

Pedido do Dinis depois do relatório do Mac (B8, B17): a resolução tinha botões a mais, já com a mascote. Escolha:
- **Dois ou três de cada vez, um nome por ideia.** Em «Dica»: «Mais ajuda» (passo seguinte; no fim, a resolução toda) e «Deixa-me tentar». Em «Deixa-me tentar»: «Dica» e «Mostra a resolução». Com a resolução à vista: «Explica-me» por baixo da resposta, e no rodapé «Não percebi» e «Tentar um parecido». A «Dica» e o «Deixa-me tentar» saem quando a resposta já está à vista.
- **«Não percebi» substitui «Explain» e «Explain Better».** Faz o mesmo que o «Explica melhor» fazia (`solveWithStrongerModel`): primeiro um modelo barato, só no segundo toque o forte. Também no explicador de fórmulas.
- **«Mostra a resolução» em todas as disciplinas** (deixa de haver «Mostra a explicação»).
- **Desenhar, gráfico e formas de onda** passam a ícones pequenos no fim da linha, com o nome ao passar o rato e para o leitor de ecrã.
- **«Deixa-me tentar» só aparece no rodapé onde a app consegue verificar** (`offersTry`). No menu 1–4 fica, para as teclas não mudarem.
- **«Tentar um parecido»** aparece com a resolução à vista ou depois de uma resposta certa.
- **B8.** Enquanto o aluno não viu a resolução nem a resposta, o contexto do «Pergunta sobre este exercício» leva uma instrução para não dar a resposta (`TextHelpContext.withheldAnswer`). É um acrescento do Windows e não um literal do Swift. O prompt v5 fica igual.
- O Blue continua a ser um atalho e a reagir. Nenhuma ação fica só dentro da mascote.

## 2026-11-24 — Prompt do Windows (ramo `fix/2026-11-24-prompt`)

- **1. Grupo sem enunciado próprio.** O grupo não tem enunciado próprio quando o número do grupo e o rótulo da primeira alínea começam a mesma linha («(1) (a) …»). Nesse caso, o palco não mostra nada por cima da alínea clicada: nem o «(1)», nem a (a). O texto da (a) continua a ir ao modelo, porque a (b) usa a matriz A. Vale para o Alt-clique e para o leitor da app. Teste com o PDF real da EDO.
- **2. Razões da confirmação.** Cada razão que manda a resposta ao modelo forte tem agora um nome, guardado em `confirmReasons` (sem texto do aluno). A causa provável do «quase sempre»: um `check` ilegível contava como «repete a própria fórmula» (`AnswerAudit.restatesItself`), por isso uma resposta que é uma matriz, uma função ou texto escalava sempre. Agora essa razão só conta quando a resposta tem um valor que se possa testar (`answer.expression` legível).
- **3. Caixa da resposta a confirmar.** Enquanto o modelo forte confirma, a primeira resposta aparece esbatida com «A verificar esta resposta outra vez…» por baixo, como o `SolutionAnswer` do Mac. É uma exceção pedida à regra «nunca mostrar matemática que pode estar errada»: a resposta fica marcada como não verificada enquanto espera.
- **2. Contagem.** As 11 respostas gravadas neste PC (MatA 2.1–2.3, FQA 1.3 e 5.1, Português Q2, Física, mais o mock) passaram pelas regras sem chamar nenhum modelo. A confirmação só dispara com razões reais: um quadro de sinais que não bate (2), o valor de g(−1) da MatA 2.3 (1) e um `check` que falha (1). Nenhuma escalava pela regra antiga do «repete a fórmula». As respostas de EDO, onde se via o problema, estão no Mac: as builds de desenvolvimento escrevem cada confirmação, com as razões, em `confirm-reasons.jsonl` para as ver aí.
- **2. Confirmação lenta.** Se o modelo forte demorar mais de 20 s, a linha passa a «Não consegui verificar todos os passos. Confirma-a.», com a primeira resposta à vista.
- **3. Dock (Mac).** Há um método novo no trait `Platform`, `stage_insets`, que no Windows não devolve nada. No Mac usa a diferença entre a área do palco e a `work_area` do monitor (o `visibleFrame` do macOS), por isso não é preciso Swift novo. O palco usa essas margens no padding (`--safe-*`), e a mascote calcula o seu canto dentro da área livre. As margens leem-se de novo sempre que um palco abre ou a janela muda de tamanho. Por testar num Mac, com o Dock em baixo e à direita, e com ocultação automática.
- **4. «Explica-me».** O botão segue a língua da resposta, como o rótulo «Resposta» (regra P2). Numa matriz (`pmatrix` e afins), as frações passam a `\dfrac` e as linhas ganham `\[4pt]`.
- **5. Rodapé.** Com a resolução à vista, o «Não percebi» fica sempre na linha. Aparece desativado, com a razão ao passar o rato, enquanto a resposta é confirmada e depois de o modelo forte responder. Assim a linha nunca fica vazia. O resto da tabela do prompt já batia com o código do PR #16; falta vê-lo ao vivo e tirar as capturas.

## 2026-11-24 — Verificação a mais na MatA 2026 2.2 (teste do Dinis com a app instalada)

- **O que se viu.** Na 2.2, a Resposta mostrava a definição de f, com «A verificar esta resposta outra vez…». Passei pelas regras as 5 respostas gravadas da 2.2: 2 iam para o modelo forte sem razão.
- **Quadro de sinais com «n.d.» no extremo 3.** O 3 está excluído de ]−∞, 3[ e é onde f muda de ramo. A app comparava esse «n.d.» com f′(3) = 0 e dava erro. Agora um «n.d.» no primeiro ou no último ponto do quadro marca um extremo excluído e não é comparado. No meio do quadro continua a ser verificado.
- **Quadro deslocado.** O modelo não pôs a célula de −∞ e acrescentou uma para lá do 3. Agora o quadro é realinhado, mas só se todos os sinais baterem depois de o mover.
- **Check de derivada com os lados trocados.** Passa se a relação se verificar ao contrário. É uma decisão do Windows (o `Verifier` do Mac não o faz): o check é interno, nunca é mostrado, e a relação é a mesma. Se falhar nos dois sentidos, continua a falhar.
- **A parte «2» mostrada como Resposta da 2.2.** Uma parte com o número do grupo («2», num grupo com 2.1, 2.2 e 2.3) é o enunciado, não a resposta de um item. Já não aparece como Resposta, nem durante o streaming. Se o modelo só devolver essa parte, a resposta vai ao modelo forte em vez de mostrar a definição de f.
- **Resultado.** As 5 respostas gravadas da 2.2 passam todas sem o modelo forte.

## 2026-11-24 (tarde) — «A verificar esta resposta outra vez…» quase sempre (EDO com Laplace)

- **Causa.** As duas verificações novas do Windows, `StepAlgebra` (2026-11-24) e `StepArithmetic` (2026-11-23), refazem as contas de cada passo. Davam alarmes falsos em respostas certas, e cada alarme manda a resposta ao modelo forte. A app Swift não as tem: lá só há 6 razões (check que falha, figura/resposta inutilizável, leitura rápida fraca, `AnswerAudit`, quadro de sinais, figura que contradiz a resposta). No Windows há 13.
- **Medição, sem chamar a API.** Passei pelas duas verificações as respostas gravadas neste Mac. Antes: 58 de 615 (cópia antiga do Mac), 29 de 163 (cache atual do Mac) e 2 de 43 (cache da app Tauri, incluindo a EDO 1(a) de ontem). Todas eram certas. Depois: 0 nos três ficheiros.
- **O que dava alarmes falsos.** `\bigl( … \bigr)` lido como uma variável «bigl» (a EDO: «−λ·(−λ(1−λ)) = λ²(1−λ)», que está certo). Um valor posto no lugar de um nome definido noutro passo («π R² = π x²», «500 r … = 500 (1 + j/100) …»). Uma aproximação («≈») ou desigualdade tratada como igualdade. Graus, a unidade imaginária `i`, `\cos 2t` sem parênteses, `\overline` (lógica), `\to`. Nas contas: letras lidas como unidades («½ a t²» como «½» em «at²», «0 \text{ou} x»), «−4A = 1» como −4 amperes, «30\,240» partido em dois, e arredondamentos ao último algarismo («≈ −0,001», «≈ 3»).
- **Regras novas.** Só se comparam lados com as mesmas letras. «≈», desigualdades e setas partem a cadeia. Uma unidade só conta se cada palavra for uma unidade conhecida e houver um espaço entre o número e ela. Um valor escrito com d casas decimais aceita meia unidade da última. Os erros que motivaram as verificações (o sinal perdido na EDO, a resposta 100 vezes maior na FQA 5.1) continuam a ser apanhados, com testes.
- **Modelos.** Estão certos. A primeira resposta de Matemática, ou de uma disciplina desconhecida («Differential equations»), vai ao Haiku 5.5 com 2000 tokens de raciocínio, com os cabeçalhos de rota (o servidor escolhe o mesmo). Física, Química, Biologia, leitura e figuras vão ao Gemini 3.8 Flash. A confirmação vai sem cabeçalhos de rota, por isso o servidor aceita o modelo pedido: Sonnet 5.5, ou o Gemini quando há figura e a primeira resposta não foi dele.
- **O que fica por ver.** A primeira resposta da EDO de hoje foi substituída pela do Sonnet na cache, por isso não se vê a razão exata dela. A build instalada é de release e não escreve `confirm-reasons.jsonl`. As razões que restam nas caches são poucas e parecem reais: `checks` que só repetem a fórmula (2 de 43), um valor que não bate com os passos (1) e uma resposta noutra língua (1).
- **Segunda causa, vista na captura da EDO.** A pergunta está em português, mas os passos vieram em inglês, com «Resposta» e «Explica-me» em português. A língua do prompt era decidida pelo texto do pedido, que inclui uma nota da app em inglês («Only part 2(b) is asked. The statement and the other parts are context…»). Num grupo curto, essa nota inclina a contagem de palavras para o inglês. Assim, o prompt pedia inglês, mas o palco lia só a pergunta, esperava português e mandava cada resposta ao modelo forte por «language mismatch». O Sonnet recebia o mesmo pedido em inglês e respondia outra vez em inglês. Agora a língua é decidida pelo texto da pergunta, sem as notas que a app acrescenta (`TutorLanguage.ownText`). As respostas em inglês guardadas para estas perguntas deixam de ser usadas, porque a chave da cache inclui a língua.

## 2026-11-24 — Matemática sem figura vai ao Haiku, mesmo com imagem (pedido `PROMPT-MATEMATICA-SEM-FIGURA-HAIKU.md`)

- **Dúvida.** Uma pergunta de Matemática cujo texto do PDF se estraga (por exemplo «e−sπ s(s2 + 4)» na Laplace 2(a) do CDI3) vai com o recorte em imagem, para o modelo ler s². Até aqui, qualquer imagem mandava a pergunta ao Gemini (cerca de 8 vezes mais caro do que o Haiku), com `X-LearnLayer-Figure: 1`.
- **Escolha.** Separei «tem figura» de «vai com imagem». Só a figura manda a pergunta ao Gemini. Uma pergunta tem figura quando:
  - o texto nomeia uma figura, gráfico, tabela ou documento (`references`, `unnumberedKinds`, `mentionsFigure`);
  - vão páginas de material com ela (`sendsMaterial`);
  - ou há tinta que não é texto na área da própria pergunta.

  A tinta procura-se com o `InkMap.figures` de `questionRegion.ts`, na região renderizada a 1 px por ponto, sem as linhas de texto. Procura-se só na área da pergunta (grupo, enunciado e linhas próprias), não na região inteira enviada. Assim o item 11 da MatA 2026 não herda a Figura 5 do item 10, que está na mesma página.
- **Caminho do ecrã.** Há figura se `region.hasFigure` o disser ou se o texto nomear uma. A captura de área (`CaptureArea`) fica como estava: a imagem conta como figura.
- **Encaminhamento.** O `X-LearnLayer-Figure` segue o `hasFigure`. Com `Figure: 0` e `Area: math`, o Worker escolhe o Haiku com raciocínio, e a imagem vai anexada. O `escalationModel`, o «Explain better», a Física e Química, a Biologia e as disciplinas de texto não mudam. Quem não indicar `hasFigure` (testes, captura de área) mantém o comportamento antigo.
- **Cache.** A chave da resolução não inclui o modelo. Escolhi **aceitar a resposta antiga**: uma resposta do Gemini guardada para a mesma pergunta continua a aparecer, sem pagar outra vez. Uma resposta do Gemini a uma pergunta de Matemática não é pior do que a do Haiku, e trocar a chave obrigava a pagar de novo cada pergunta já vista. As chaves não mudam, por isso a cache partilhada futura continua compatível.
- **Relógio.** Cada resolução em streaming escreve uma linha em `model-timings.jsonl`, sem o texto da pergunta. A linha tem:
  - o modelo pedido e o servido, e o fornecedor;
  - se tem figura e quantas imagens foram;
  - o tempo até à primeira palavra, até à primeira palavra da resposta e até ao fim;
  - o custo.
- **Diferente da app Swift.** No Mac, qualquer imagem manda a pergunta ao Gemini.
- **Teste ao vivo e opção desligada.** Fiz o teste com 4 perguntas pelo Haiku (custos e tempos em `docs/CUSTOS.md`):
  - certas: a Laplace 2(a) do CDI3, a EDO 1(b) do CDI3 e a bissecção da MatA 9 (AE2023);
  - errada: a MatA 11, porque o Haiku leu «2e^{i(−5π/6)}» como «2e^{i5π/6}» pela imagem.

  A app detetou o erro e o Sonnet corrigiu-o. O Gemini também se enganou neste mesmo sinal no teste da madrugada de 24 de novembro, mas o pedido é claro: se o Haiku ler mal uma fórmula pela imagem, a mudança fica atrás de uma opção desligada. Por isso:
  - a opção é `learnLayerRouteByFigure` = «1» no `localStorage` (`ModelRouting.figureRoutingKey`), sem interface;
  - desligada, que é a predefinição, qualquer imagem continua a mandar a pergunta ao Gemini, como antes;
  - a deteção de figura, o registo de tempos e as outras correções ficam sempre ativos.

  O Dinis decide se a liga.
- **Falsos alarmes encontrados no teste e corrigidos:**
  - `StepAlgebra` lia uma função aplicada («g(t−π)», «H_π(t)») como um produto. Agora uma letra que só aparece com argumento é uma função, e esse lado não é comparado.
  - O espaçamento das matrizes (`\[4pt]`) era lido como um intervalo «]-1, …[» pela limpeza do LaTeX, e um vetor coluna da EDO saía em texto simples. Agora o espaçamento entra depois da limpeza.
- **Resultado nos exames reais.** Na MatA 2026, os itens 1, 5, 9, 11 e 15 iam com imagem e sem figura, e passam ao Haiku. Os itens com figura (2, 3, 4, 6, 8, 10, 12, 13 AE2023 e 14) ficam no Gemini. No CDI3 nenhum item tem figura, e todos passam ao Haiku. A tabela completa está no PR.

## 2026-11-24 (noite) — Frases de carregamento, falsos alarmes e transcrição (pedido do Dinis: «testa e melhora»)

- **Frases de carregamento.** Uma pergunta respondida por palavras passa a ter as suas frases: «A ler o texto…», «A procurar no texto…», «A escrever a resposta…» e «A confirmar as citações…». Conta como tal uma pergunta de Português, línguas, Filosofia ou História, uma pergunta sobre um texto, ou uma pergunta sem matemática no enunciado quando a disciplina não se sabe. Números soltos (versos, anos) não são matemática. Biologia e Geologia: «A relacionar os dados…» em vez de «A montar as equações…». Os textos novos estão em `core/i18n/windows/added.*.json`.
- **`StepAlgebra`.** Só compara dois lados com as mesmas variáveis. «z² = (e^{iθ})²» substitui uma definição de outro passo, e com valores ao acaso nunca dá igual. Isto mandou uma resposta certa da MatA 10 ao Sonnet.
- **Transcrição rápida.** Um expoente de dois ou mais algarismos que o OCR leu colado a uma letra («i37») tem de estar na transcrição. A MatA 11 apareceu com «i³», e a verificação dos números deixou passar porque faltava só um número em sete. Nesse caso mostra-se o recorte da imagem.
- **Citações a amarelo.** Ficam como estão: é a exceção ao azul decidida a 22 de novembro, igual à app Swift.

## 2026-11-27 — Jacobiano e campo vetorial 3D (esboços do Gemini)

- **Dúvida:** os esboços do Gemini (`jacobiano.html`, `campo-vetorial-3d.html`) são HTML autónomos com three.js por CDN e uma câmara que roda sozinha.
- **Escolha:** reescritos como figuras nativas da app (`core/illustrations/animated/jacobian.ts`, `field3D.ts`), no canvas 2D com projeção que o Stokes e o Gauss já usam; sem CDN nem HTML externo. A câmara não roda sozinha: a vista é um parâmetro (`view`) que só a mascote move, como os outros.
- **Porquê:** o mesmo traço, os mesmos rótulos sem sobreposição e os mesmos testes da galeria que as outras figuras; a regra do Dinis de só a mascote mexer nas figuras.

## 2026-11-27 — «Explica-me» v15 (pedido do Dinis: explicações mais longas, com analogias e figuras em destaque)

- **Dúvida:** o `CLAUDE.md` pede os prompts portados palavra a palavra, com a versão do Mac (a lição é a v14). Mas o Dinis queixa-se de que as lições da app Tauri são curtas, com poucas marcas e sem analogias.
- **Escolha:** um prompt novo, a **v15** (`core/lesson/mascotLessonPromptV15.ts`), escrito para o Windows. A v14 fica intacta em `MascotLessonPromptV14`, para comparar. Mudanças: 6 a 10 frases (era 3 a 6), uma frase `analogy` obrigatória e exata, quase sempre duas marcas por frase, o `term` do passo, a figura 3D em 3 a 5 frases e rodada com `yaw`, e os mesmos modelos (DeepSeek, com o Sonnet de recurso). `maxTokens` passa a 8000.
- **Porquê:** o pedido do Dinis é explícito e o Mac deixa de ser a referência (a app Tauri substitui a Swift). A versão nova muda a chave da cache das lições, por isso nenhuma lição v14 guardada aparece com a interface nova. A cache partilhada futura só junta lições com a mesma versão, por isso a lição do Mac e a do Windows deixam de coincidir. Não há problema, porque o Mac vai ser substituído.
- **Por verificar ao vivo:** a v15 ainda não foi pedida ao modelo real. Os testes usam a lição falsa (`core/lesson/readSteps.ts`), que também acende termos e sobe a figura. A primeira lição real deve confirmar que o DeepSeek respeita as 6 a 10 frases e a analogia.

## 2026-11-28 — Voz portuguesa no ElevenLabs v4 Turbo

- **Dúvida:** a app Swift pedia sempre o Flash v2.5 para a Joana (pt-PT), e o Dinis acha a voz portuguesa fraca.
- **Escolha:** a app pede o `elevenlabs/eleven-v4-turbo`, sem `language_code` (o v4 recusa-o). O servidor (`enforceModel`) dá-o aos planos Plus e Pro. No Grátis responde com o Flash v2.5, e aí sem o código de língua.
- **Porquê:** é a melhor voz que o backend já permite, sem mexer nele. O custo por carácter é maior nos planos pagos, que têm limite de custo mensal próprio. Se o Dinis preferir o Flash, basta voltar a `SpeechPrice.flashModel` em `ui/voice/speaker.ts`.

## 2026-11-30 — Pílula do Windows: margem, clique e «Esconder durante 1 hora» (recomendação do conselho)

- **Dúvida:** no Windows a pílula ficava ao centro do topo e abria só ao passar o rato, o que a abre por acidente e não funciona em ecrã tátil.
- **Escolha:** só no Windows (o Mac fica no notch, com hover): abre com um clique, um toque ou o rato parado em cima 0,6 s (`core/notch/pillGesture.ts`); fica por defeito em baixo à direita, encostada à área de trabalho (acima da barra de tarefas), e abre para cima; arrasta-se pela barra ao longo da margem de baixo ou de cima de qualquer monitor, e o sítio fica em `%APPDATA%\LearnLayer\pill.json`; um monitor que desapareceu devolve-a ao sítio por defeito (`platform/windows/pill.rs`, `pill_geometry.rs`). «Esconder durante 1 hora» está na pílula aberta e no menu da bandeja (que também a mostra outra vez), e dura mesmo depois de reiniciar a app. Em repouso, sem exercício nem tutor, a pílula é translúcida; com contexto fica preta.
- **Porquê:** é a recomendação do conselho. Só as margens de cima e de baixo, porque a pílula é horizontal e numa margem lateral teria de rodar. O Alto Contraste mantém-na preta.
- **Por verificar numa janela Windows real:** o arrasto com a janela a mexer-se debaixo do ponteiro, o toque num ecrã tátil, monitores com escalas diferentes e o desligar de um monitor.

## 2026-12-01 — Pílula do Windows ao centro do topo; introdução sozinha e passos verificados

- **Dúvida:** o Dinis pediu que a pílula do Windows comece em cima ao centro (inverte só o sítio por defeito da decisão de 2026-11-30), e que a introdução não deixe passar passos que não foram feitos.
- **Escolha:**
  - A pílula começa ao centro do topo da área de trabalho do monitor principal (`DEFAULT_SPOT` em `pill_geometry.rs`) e abre para baixo. Arrastar, o sítio guardado em `pill.json` e «Esconder durante 1 hora» ficam iguais; quem já a arrastou para outro sítio continua com esse sítio. O Mac não muda.
  - Enquanto a introdução está aberta, a janela principal mostra só o cartão sobre um fundo liso, sem a barra lateral nem o painel por trás (`HomeWindow`).
  - Passo «diz olá»: as teclas sozinhas já não chegam. O microfone fica aberto nesse ecrã (só o nível, nada é gravado nem enviado) e o olá conta quando houve voz acima do ruído da sala durante pelo menos 0,18 s com as teclas premidas (`core/onboarding/speechCheck.ts`). Se não houve, diz «Não ouvi nada…»; se o microfone está desligado, diz isso. Quando corre bem, as teclas e o estado ficam verdes, com um visto.
  - Passo «Experimenta numa pergunta»: só Alt-clique (⌥-clique no Mac) abre a pergunta de exemplo; um clique simples diz para manter o Alt premido. Depois de feito fica verde.
  - Passo «Escolhe o plano»: Plus e Pro são botões que abrem o checkout no site (de Plus para Pro, a página da conta), como nas Definições. O plano atual fica destacado.
- **Porquê:** é o que o Dinis pediu. A verificação da fala é local para não gastar créditos nem exigir conta nesse passo; um olá não é distinguido de outra palavra, mas o silêncio já não passa.

## 2026-12-01 — Introdução só com o cartão; ⌥-clique na pergunta de exemplo no Mac

- **Dúvida:** no Mac a introdução aparecia numa janela grande com barra de título e fundo escuro, com o resto do ecrã à volta; e o ⌥-clique na pergunta de exemplo abria o palco real sobre o ecrã, com texto de outra app que estava por trás, em vez de abrir a pergunta de exemplo.
- **Escolha:**
  - A janela principal é transparente (`tauri.conf.json`) e, enquanto a introdução está aberta, fica só com o cartão: 520 × 620, sem barra de título, moldura, sombra nem fundo, centrada, arrastável pelo topo do cartão (`main_window_shape` em `lib.rs`). Quando a pergunta de exemplo abre, a janela cresce para o tamanho normal com o palco opaco; quando fecha, volta ao cartão; no fim da introdução volta a ser a janela normal. Igual no Windows e no Mac.
  - O ⌥-clique na pergunta de exemplo abre o fluxo real (o palco com «O que queres fazer?» e a resolução passo a passo) sobre a pergunta de exemplo, dentro da janela da introdução, e o passo fica verde.
  - No Mac, o tap via só a lista de janelas no ecrã e uma janela transparente de outra app (que deixa passar os cliques) à frente fazia-o pensar que o clique não era na janela do LearnLayer. Agora pergunta primeiro ao servidor de janelas qual a janela que o clique atinge (`OwnWindowHit.hitWindow`). E, se mesmo assim o tap ficar com um ⌥-clique na janela do LearnLayer em primeiro plano, entrega-o à janela (`hand_to_main_window`) em vez de capturar o que está por trás.
- **Porquê:** é o que o Dinis pediu: ver só o cartão preto, e o ⌥-clique da introdução a explicar a pergunta de exemplo.

## 2026-12-04 — Limite semanal fixo (um quarto do mês) e limite diário

- **Dúvida:** a conta Pro (1600 créditos/mês) mostrava «109 of 560 credits used this week». O Dinis queria 400 (1600 / 4) e suspeitava que os 560 vinham dos créditos não usados da semana anterior.
- **Causa:** não havia acumulação. Os 560 eram o valor configurado no backend (`PRO_WEEKLY_COST_MICROS = 5600000` no `wrangler.toml` e em `loadConfig`, 35 % do mês; Plus tinha 250 de 700, 36 %). A semana é uma janela fixa de segunda a segunda (00:00 UTC) e o consumo da semana é só o que foi gasto nela.
- **Escolha:**
  - Backend (repositório LearnLayer, `backend/src/config.ts`): cada plano define só o mês. A semana passa a ser um quarto do mês arredondado ao crédito (`weeklyShare`): Pro 400, Plus 175, Grátis 8 (antes o Grátis não tinha semana). O dia passa a ser 40 % da semana (`DAILY_SHARE_OF_WEEK`, `dailyShare`): Pro 160, Plus 70, Grátis 3 (antes 280, 120 e 10, que deixavam gastar quase a semana toda num dia). Os valores fixos de dia e semana saíram do `wrangler.toml`; as variáveis `*_WEEKLY_COST_MICROS`, `*_DAILY_COST_MICROS` e `DAILY_SHARE_OF_WEEK` continuam a poder fixá-los.
  - App: `PlanDefaults` com os mesmos números. «Plano e uso» mostra duas barras, hoje e esta semana, cada uma com a hora de reposição no relógio do aluno, o uso do mês numa linha e a regra («cada semana tem um quarto dos créditos do mês; o que não usares não passa para a seguinte; num dia podes usar até N»). Quando o dia ou a semana acabam, aparece por baixo uma linha com a hora a que voltam. As mensagens dos `402 quota_daily` e `quota_weekly` no palco dizem também a hora local.
- **Porquê:** é a regra que o Dinis pediu (semana fixa, sem acumular). 40 % deixa um dia forte de estudo (Pro: 160 créditos) mas obriga a pelo menos três dias para gastar a semana. Para mudar: `DAILY_SHARE_OF_WEEK` no `wrangler.toml` (por exemplo `"0.5"`), e acertar `PlanDefaults` aqui e no Mac.

## 2026-12-11: vozes do tutor no Gemini TTS

- **Dúvida:** que vozes juntar (UK masculina e feminina, EUA masculina, PT-PT masculina) e com que voz substituir a Joana (ElevenLabs) em pt-PT.
- **Escolha:** o Dinis ouviu amostras de ElevenLabs, Gemini, Qwen, AssemblyAI e Microsoft pelo OpenRouter e escolheu as do `google/gemini-3.8-flash-tts`: Achernar (pt-PT, feminina, por defeito), Charon (pt-PT, masculina), Leda (UK, feminina, por defeito em inglês), Charon (UK, masculina) e Orus (EUA, masculina). Catálogo em `app/core/voice/tutorVoices.ts`; escolha em Definições › Geral, por língua, quando a voz premium está ligada. O sotaque vai no campo `instructions` (o Gemini não tem vozes com sotaque fixo); a resposta é PCM 24 kHz, embrulhado em WAV na app.
- **Porquê:** ~$0,014 por minuto de fala contra ~$0,04 do ElevenLabs Flash e ~$0,08 do v4, e soou natural ao Dinis. Com a voz premium ligada e sessão iniciada, o inglês passa a ser dito pelo Gemini (antes era o Kokoro local, grátis); sem ela continua o Kokoro ou a voz do sistema.
- **Backend:** `google/gemini-3.8-flash-tts` passa a estar em `speechModels` de todos os planos, o proxy deixa passar `instructions`, e a estimativa de custo do Gemini é 20 micros por carácter (a resposta de áudio não traz custo). Precisa de deploy do Worker para funcionar; até lá o servidor troca o modelo pelo ElevenLabs e a app recebe MP3 que não toca como PCM (cai na voz do sistema).
- **Falta:** as frases de abertura gravadas (`OpenerClips`) e os clips do onboarding continuam na voz da Joana.

## 2026-12-11: Kokoro como voz inglesa mais barata e contagem das vozes ao custo real

- **Dúvida:** o Dinis pediu a voz Kokoro feminina dos EUA nas vozes inglesas, com uma etiqueta a dizer que é a mais económica em créditos, e que a contagem de créditos seguisse o custo real das vozes.
- **Escolha:** `hexgrad/kokoro-82m` (voz `af_heart`, a mesma que a app já usa sem rede) pela OpenRouter, como «Kokoro (female, US) · Most economical». Fica permitida em todos os planos (`backend/src/config.ts`). A resposta vem em MP3 e toca como chega. O backend conta o que cada linha custa (`estimateSpeechMicros`), porque a resposta de áudio não traz o custo. O Kokoro conta 1 micro por carácter ($0,99 por milhão na DeepInfra, $4 na Together). O Gemini passou de 20 para 16: medi 14,6 numa linha de 270 caracteres com 17,5 s. O ElevenLabs fica como estava.
- **Porquê:** o Kokoro custa cerca de 15 vezes menos do que o Gemini. A contagem antiga cobrava o Gemini um terço acima do custo.
- **Falta:** fazer deploy do Worker. Até lá, o servidor de produção não aceita o Kokoro nem o Gemini.

## 2026-12-12: «Voz e mascote» nas Definições e quatro temas da janela

- **Dúvida:** o Dinis pediu um menu mais bonito, organizado e fácil: as vozes com os planetas reativos da landing, nomes e uma amostra para ouvir; a mascote vista em cada cor em vez de bolinhas; e quatro versões de tema (uma ao estilo do Hermes Agent, azul e branco, e três à minha escolha), com três capturas de cada.
- **Escolha:**
  - Página nova **Voz e mascote** (`tutor` em `core/account/homeRoute.ts`, `learnlayer://settings/tutor`, Ctrl+4) com o que estava espalhado em Geral: voz, voz premium, vozes por língua, mascote, cor e tecla de falar. As seis vozes são os planetas da landing (`ui/voice/voiceOrb.ts` copiado de `landing/src/scripts/voiceOrb.ts`), com as amostras gravadas da landing (`ui/public/voices/*.mp3`): ouvir uma amostra não gasta nada. A voz do computador é a sétima escolha (planeta cinzento, «Grátis») e substitui o interruptor «Voz premium»: escolher um planeta liga a premium, escolher a do computador desliga-a. A mascote aparece num pequeno palco e fala ao ritmo da amostra que estiver a tocar; as cinco cores são cinco mascotes.
  - **Geral** começa por **Aspeto** (Clássico, Hermes, Céu, Meia-noite, Caderno), depois um cartão que abre Voz e mascote, Idioma, Pedir ajuda (Alt-clique, arranque) e Como usar em cartões com as teclas.
  - A pedido do Dinis (2026-12-12), a secção **Estudo** (disciplina predefinida e data do exame) saiu de Geral: por agora não faz sentido. Uma disciplina já escolhida continua a ser lida pelo palco (`Stage.tsx`).
  - A pedido do Dinis (2026-12-12), uma instalação nova abre com o tema **Céu** (`defaultAppTheme` em `ui/styles/themes.ts`) até o aluno escolher outro.
  - **Conta** sem sessão: um cartão com a mascote, o que se ganha ao entrar e os dois caminhos (browser primeiro).
  - Os temas vestem só a janela principal (`ui/styles/themes.ts` e `themes.css`, `data-theme` no `<html>`). O palco, a pílula e o leitor ficam como estão. «Clássico» é a janela como estava.
- **Regra do azul único:** os temas trazem os seus azuis. Ficam escritos só em `ui/styles/themes.css`, ao lado dos tokens do acento, e `scripts/accent.test.ts` passou a aceitar esse ficheiro como definição e as cores dos planetas (`ui/voice/voiceGallery.ts`) como as cores do corpo da mascote: não são acento.
- **Fontes:** Hermes usa Oswald se existir, senão Bahnschrift (vem com o Windows) e Cascadia Mono; Caderno usa Sitka e Ink Free (vêm com o Windows), com Georgia e cursiva genérica no Mac. Céu pede Inter e cai na Segoe UI.
- **Falta:** o Dinis escolher o tema (capturas em `Documents\LearnLayer-temas\`); depois decidir se os outros ficam como opção em Aspeto ou saem. No Mac não foi visto ao vivo.

## 2026-12-19: respostas escritas com LaTeX e linhas organizadas; voz sem frases gravadas

- **Respostas escritas** (Pergunta sobre este exercício, texto selecionado): o prompt do TextHelp (versão 6, mudança só desta app) deixa de pedir «maths in Unicode, never LaTeX» e pede LaTeX entre `$…$` na frase e `$$…$$` numa linha sozinha, frases curtas, listas com «- » e nada de Markdown além disso. O palco desenha cada item com `AnswerText` (`core/problems/answerLayout.ts`): frases com a matemática tipografada, fórmulas à parte centradas, listas como listas. As respostas antigas em Unicode continuam legíveis.
- **Voz:** as frases de abertura gravadas («Vamos ao ponto 2») deixaram de tocar: foram gravadas com a voz antiga (Joana) e cada resposta começava numa voz diferente da escolhida. A abertura do próprio modelo é dita primeiro, na voz escolhida.

## 2026-12-20 · Metáforas 3D

- As tabelas geradas de locales têm exatamente 614 entradas e são substituídas pelo conversor. As novas chaves metaphor.* ficam em i18n/windows/added.en.json e added.pt-PT.json, lidas por ambas as plataformas. Preserva-se o teste das 614 entradas.
- A pasta explicacoes-3d não apareceu nas pastas do projeto nem em Downloads. O modelo visual é o SolidCanvas com a paleta e as opacidades da secção 9.
- A verificação usa uma cópia dos ficheiros do ramo e os exames locais. O ficheiro alheio zzprobe.test.ts fica intacto no diretório original.

### 2026-12-20 · Limites físicos da primeira série

O corte fica no regresso comum. Abrir só um ramo paralelo deixa os restantes a conduzir (OpenStax University Physics 2, 10.2). No modelo de filas determinístico, a igualdade entre chegada e capacidade não implica crescimento ilimitado. A ocupação e a lei de Little são relações distintas (MIT 2.810). No modo RC não se apresenta um caudal em m³/s.

### 2026-12-20 · Entrega da biblioteca de metáforas

- **Escolha e custo.** O catálogo e os adereços pesavam no arranque. A lição importa a seleção quando é pedida e prepara a vista quando há candidatas. Os textos do catálogo passaram de `added.*.json` para `windows/metaphors.*.json`, carregados nas duas plataformas com a seleção. As chaves gerais ficam em `added`. A v15 mantém-se para comparação.
- **Correspondência com o exercício.** Os perfis de Cálculo são predefinidos. Um ponto isolado não identifica uma curva. Se não se conseguir confirmar o perfil ou faltarem entradas, a cena fica sem leituras numéricas. O índice de conceitos mede a possibilidade de usar a analogia. Os dados são verificados à parte.
- **Apresentação.** Segue-se a última indicação do Dinis sobre a ampliação. A metáfora partilha a camada da figura e desvanece no centro. O texto fica por baixo e só três rótulos aparecem no palco. O mapa completo fica acessível ao leitor de ecrã. O fundo do restaurante fica escuro em Alto Contraste para se distinguirem as pernas das figuras brancas.
- **Recursos gráficos.** Um alvo de renderização pertence a um contexto. Guardamos os píxeis filtrados do ambiente para os reutilizar entre contextos e libertamos o alvo. O realce de contorno é calculado no material para evitar uma segunda chamada por peça. O poster usa os objetos no estado final para preservar os pontos de referência.
- **Revisão.** A versão 6 do catálogo corrige os limites do conta-quilómetros e da lupa. Os sinais de módulo tinham dividido as frases durante a preparação das fichas. Os testes verificam o texto nas duas línguas e a existência de cada ação de limite.

### 2026-12-21 · Lições de cinco planos

Uso as perguntas de cobertura, completadas com dados explícitos do catálogo quando o texto é apenas um tópico. Para o decaimento e o efeito fotoelétrico uso a ficha geral. São exemplos de treino adaptados, sem atribuir a exames oficiais os dados que acrescentei. Testo numa cópia da app sem o ficheiro pessoal zzprobe.test.ts. A comparação de tamanhos usa a mesma base 33e0301 e gzip de nível 9 dos lotes anteriores. A coautoria identifica o assistente que fez estes commits.

O contador binário fica fora da seleção. Rodar quatro discos simétricos sem mostrar algarismos não permite reconhecer a mudança de estado de cada bit. Uma futura ação pode usar patilhas com duas posições e mostrar a passagem para a casa seguinte. Mantive as poses existentes e o estilo calmo comum.

As caixas encaixadas representam apenas a primeira figura AAA. A métrica segue a divisão confirmada na resolução. Quando a geometria fixa não comporta o exemplo, como um tabuleiro de Galton com outro número de filas, a lição dispensa a figura. O CSS do painel de comparação acompanha a reprodução de desenvolvimento para preservar o orçamento da versão distribuída.

### 2026-12-24 · Mudar a resolução por voz ou por escrito

- **Pedido do Dinis:** com a resolução no ecrã, dizer ou escrever «resolve sem derivadas», «faz o passo 3 de outra maneira», «explica melhor o passo 2» ou «volta à anterior» muda a resolução. As três opções num ecrã por cima ficam para depois.
- **Na dúvida, explica e não muda.** Só as palavras que podem pedir uma mudança (`ChangeRequests.mayAsk`) custam uma chamada ao Haiku, que distingue a mudança da dúvida. «Não percebi o passo 2» continua a ir para a mascote, sem essa chamada. Se a chamada falhar, conta como dúvida.
- **Nada muda sem verificação.** O modelo não recebe a resposta já encontrada. A resolução nova passa as verificações de uma primeira resposta e tem de dar o mesmo resultado que a anterior, se esta estava confirmada. Se não passar, tenta o modelo forte e, se falhar outra vez, fica a que estava. Quando a app não sabe comparar os resultados (respostas em palavras, equações diferenciais), contam só as verificações.
- **Um passo reescrito acaba no mesmo resultado.** Se não acabar, um pedido de outro método refaz a resolução a partir desse passo; um pedido de mais detalhe deixa o passo como estava.
- **Antes de ver a resolução não há mudanças,** para não revelar a resposta. As mudanças não ficam guardadas: ao reabrir a pergunta aparece a resolução original.
- **Prompts:** o `ProblemPrompt` não muda (nem a versão, nem a cache). O pedido vai numa nota a seguir ao enunciado (`alternativeNote`), que `TutorLanguage.ownText` ignora.

### 2026-12-24 · Quando é que a app termina a sessão

- **Dúvida:** o Mac (e esta app, até hoje) terminava a sessão com qualquer falha ao renovar o token. No teste de 2026-12-24 o servidor respondeu 503 durante uns minutos e o Dinis ficou sem sessão iniciada.
- **Escolha:** só um 401 de `/v1/auth/refresh` termina a sessão. Sem resposta, com outro erro ou com uma resposta ilegível, os tokens ficam e a chamada seguinte tenta outra vez (as que chegam nos 5 segundos a seguir recebem o mesmo resultado, para não ficarem em fila). O aluno vê «Não foi possível contactar o LearnLayer», não o pedido para entrar.
- **O que fica:** se o servidor trocar os tokens e a resposta se perder pelo caminho, o token antigo já foi gasto e o servidor recusa-o. Aí o aluno tem mesmo de entrar outra vez; só se resolve no backend.

### 2026-12-25 · Passar do Plus para o Pro

- **Dúvida:** o site mandava mudar de plano em «Gerir subscrição», mas a documentação do portal da Paddle só fala em cartão, faturas e cancelar. Quem tinha o Plus não tinha por onde passar a Pro.
- **Escolha:** a página da conta tem o botão «Passar a Pro». O primeiro clique pede à Paddle o valor exato e não cobra nada. O segundo confirma e troca o preço na subscrição que já existe (`POST /v1/billing/upgrade`), com o mesmo intervalo e a mesma moeda. A Paddle desconta o que falta do Plus e cobra a diferença na hora.
- **Nunca duas cobranças:** não se cria outra subscrição. O estado lê-se na Paddle antes de cobrar, e se já for Pro não se cobra. O servidor recusa um valor acima do que o aluno viu. Se o pagamento falhar, fica no Plus.
- **Subscrição já cancelada:** pode passar a Pro, mas continua cancelada. A página diz até quando fica o Pro.
- **Fora disto:** Plus oferecido (não há subscrição), pagamento em atraso (primeiro atualiza o cartão) e passar do Pro para o Plus (ainda não há botão).
- **Chave da Paddle:** `PADDLE_API_KEY` precisa de ler e escrever subscrições (`subscription.read` e `subscription.write`).

### 2026-12-29 · Windows pela Microsoft Store

- **Dúvida:** sem assinatura, o SmartScreen avisa. O Azure Artifact Signing não aceita particulares em Portugal.
- **Escolha:** pacote MSIX na Microsoft Store, com conta de particular (decisão do Dinis). O instalador do site continua como está.
- **Arranque com o Windows:** o registo de um pacote é virtual, por isso o plugin de arranque não funciona lá. O pacote declara uma tarefa de arranque, desligada por defeito, e a mesma opção das Definições muda-a (`platform/windows/package.rs`). Se o aluno a desligar no Gestor de Tarefas, só a pode voltar a ligar aí.
- **Falta verificação:** instalar e usar o pacote num Windows real (Alt-clique, voz, entrada na conta).

### 2026-12-30 · Reportar uma explicação errada

- **Dúvida:** a Microsoft Store (política 11.16) exige que uma app com conteúdo gerado por IA tenha forma de o denunciar. Para onde vão as denúncias?
- **Escolha (pedido do Dinis):** «Reportar um problema» abre um menu para escolher o que está errado e escrever mais. O report vai para o servidor (`POST /v1/reports`) e aparece no separador «Reports» do admin, com o enunciado, a resolução completa, a disciplina, a versão, o sistema e o email da conta. Substitui a primeira versão, que abria um email.
- **Privacidade:** só sai o que o aluno envia, e o menu diz o que vai. Vai texto, sem a imagem da página. É apagado com a conta e entra na exportação dos dados. A política de privacidade diz isto em pt e en.
- **Sem servidor ou sem sessão:** a app diz que não conseguiu enviar e mostra ola@getlearnlayer.com. O texto escrito não se perde.
- **Ordem no lançamento:** a migração `0010_explanation_reports.sql` antes do deploy do Worker (a exportação da conta lê a tabela), e o deploy antes da app nova.

### 2026-12-30 · Erro 500 quando a base de dados está a acordar
- **Dúvida:** no teste no Windows, o primeiro pedido deu 500 às 02:23:03 UTC. A Neon arrancou a base de dados às 02:23:02, depois de a ter adormecido às 02:22:31. A causa é a mais provável, mas os registos do Worker não foram vistos.
- **Escolha:** o servidor repete até duas vezes (200 e 800 ms) as leituras que falham por causa da ligação (`backend/src/db/retry.ts`). As escritas nunca se repetem, porque podem ter passado. Cada pedido com sessão começa por ler a conta, por isso a base de dados já está acordada quando chega a uma escrita.
- **Alternativa posta de parte:** não deixar a base de dados adormecer, que gasta as horas do plano grátis da Neon.
- **Como confirmar:** o registo `db.retry` nos logs do Worker traz o código do erro.

### 2026-12-30 · Que texto vai com uma pergunta de leitura
- **Dúvida:** a pergunta «as estâncias transcritas» chegava ao modelo sem o poema. Enviar tudo o que está antes da pergunta mandava também perguntas que não interessam.
- **Escolha:** vai só o texto apresentado por «Leia…», «Texto B», «Read…» ou «Lisez…», até à primeira pergunta. Um grupo novo depois do texto, ou uma pergunta que traz o seu próprio texto, não o recebe.
- **Medido:** nos 9 exames nacionais de 2026, as perguntas de Francês e de Inglês sobre um texto da página anterior passaram a recebê-lo, e as de Filosofia, Biologia e FQA deixaram de receber perguntas alheias.

### 2026-12-30 · Instruções da lição, versão 19
- **Dúvida:** a mascote riscou «f_x(1, 1) = −2», que está certo, e disse que um erro «dá um plano que falha o ponto», o que é falso.
- **Escolha:** duas frases novas nas instruções, e a app troca o risco por um aviso quando ele vem com o passo, o erro e a razão. A versão nova impede que lições antigas guardadas sejam reutilizadas.

### 2026-12-30 · Numeração do SAT, do ENEM e de testes sem ponto
- **Dúvida:** a app não reconhecia «QUESTÃO 91» em maiúsculas, «1.3 [0,5val]» nem o número sozinho por cima da pergunta (SAT). Aceitar qualquer número sem ponto podia estragar provas que já se leem bem.
- **Escolha (pedido do Dinis):** os dois primeiros formatos contam sempre, por serem muito específicos. O número sozinho só conta numa prova sem outra numeração, com quatro ou mais desses números, encostados à margem da coluna, em sequência e com texto por baixo.
- **Medido** (`scripts/click-audit.test.ts`, perguntas que abrem inteiras e com uma linha a mais no máximo): SAT 11 de 0 para 80 em 91, SAT 4 de 1 para 65 em 90, ENEM 2024 de 0 para 62 em 90, ENEM 2025 de 0 para 62 em 91. As 203 perguntas dos exames nacionais ficaram iguais; nas fichas só mudou o teste de Mecânica de 2021, que era o alvo.
- **Fica de fora:** «12 Here is…» (GCSE), porque se confunde com os títulos numerados de apontamentos (resolvido na entrada seguinte).

### 2026-12-30 · Números do GCSE, partes das provas AP e perguntas cortadas
- **Dúvida:** como ler «12 Here is…» e «Part A» sem os confundir com títulos de apontamentos e com as partes de um exame.
- **Escolha:** o número sem marca só conta numa prova com pelo menos cinco cotações «[3 marks]», sem outra numeração, encostado à margem e em sequência desde o 1. «Part A» só é parte de uma pergunta numa prova onde «Part A» aparece pelo menos duas vezes; num exame com secções aparece uma.
- **Também:** símbolos perdidos no texto do PDF mandam a imagem; um expoente com ponto final já não acaba a pergunta; as opções que são desenhos vão até ao fim da última fila; os traços e as linhas de pontos não contam para a margem do SAT.
- **Medido:** SAT 4 de 65 para 80 em 90; GCSE Matemática de 13 para 19 em 27, e nas que sobram falta quase sempre só a linha «Answer»; as quatro provas AP passam a abrir cada parte com o enunciado. Nos exames nacionais as 203 perguntas ficaram; mudaram só Filosofia 714 (3) e Geografia 719 (5), que passaram a levar a imagem, e a FQ 715 (7.3), que deixou de ser cortada.
- **Fica de fora:** PDF digitalizados sem texto, que só se leem pela imagem.

### 2026-12-30 · Páginas que só se leem pela imagem, testadas na app aberta
- **Dúvida:** o que mudar depois do teste ao vivo com sete páginas em imagem, sem piorar o recorte das outras.
- **Escolha:**
  - Numa página com duas colunas de texto, só conta a coluna do clique. Um número sozinho por cima do texto só é número de pergunta nessas páginas e quando não há outra numeração.
  - Uma página digitalizada é sempre transcrita da imagem, mesmo que o leitor de PDF exponha texto: esse texto também foi lido da imagem (o Pré-visualização leu «]−∞, 3[» como «1-o0, 3l»).
  - «9.(AE2023)» é reconhecido com o parêntese ou a estrela mal lidos. «0.45.» deixa de ser uma alínea.
  - A leitura rápida já não é abandonada aos 6 s. A partir daí pede-se também a outro fornecedor, fica a primeira que chegar, e o limite passa a 20 s. O recorte está no ecrã entretanto. Diferença em relação ao Mac, que desistia e recomeçava. Custo: no pior caso são dois pedidos ao mesmo tempo, em vez de dois seguidos.
  - A caixa de uma figura dada pelo modelo cresce até à figura inteira encontrada na imagem.
  - «→» nunca parte uma linha da resposta, e «⇒» também não numa fórmula de lógica.
- **Medido sem gastar:** 1893 cliques simulados em 82 imagens de ecrã. Mudaram só as páginas em duas colunas (SAT e a página 4 do ENEM 2025); nas de exames nacionais, fichas, GCSE e ICSE a região ficou igual.
- **Por confirmar:** estas correções não foram vistas na app aberta. O caso «9.(AE…)» não se repetiu fora dela, por isso a causa é a mais provável, não uma certeza.

### 2026-12-31 · Leituras incompletas e fim das perguntas, testados na app aberta

- **Dúvida:** o que fazer com os erros vistos na app aberta depois do pull request 144: as duas alternativas do item 9 ainda abriam juntas, várias leituras rápidas vinham vazias, uma leitura perdeu o integral («…o valor do integral», sem mais nada), as potências apareciam como «12x^3», e com pouco zoom a pergunta 3 do SAT trazia a 4.
- **Escolha:**
  - Uma etiqueta cinzenta é reconhecida com um carácter a mais no fim («9.(AE2023)]»): é a ponta da etiqueta, lida como letra. Era esta a causa do item 9, repetida fora da app em 12 tamanhos.
  - Uma leitura vazia ou ilegível é pedida mais uma vez, dentro do mesmo limite de tempo.
  - Uma leitura só com texto é recusada (`missesFormula`) quando o computador leu no recorte uma linha de matemática que não aparece nela. Pede-se outra vez e, se falhar, fica o recorte. O computador lê mal as fórmulas, por isso só conta uma linha sem quase nada em comum.
  - Uma fórmula que o modelo devolve vazia continua a deixar o recorte no ecrã: está certo, só não está tipografado.
  - «V_[ab]» e «12x^3» no meio do texto passam a matemática. Não se mexe onde há comandos LaTeX fora de `$`.
  - Várias fórmulas numa linha, cada uma no seu `$`, são uma linha de texto e não uma fórmula.
  - Numa página em colunas, se o número da pergunta seguinte não foi lido, a pergunta acaba depois das quatro opções. Só com as quatro lidas: na 18 do SAT 4 a última opção não foi lida, e cortar ali podia perdê-la.
- **Medido sem gastar:** 1893 cliques simulados. Mudaram 24, todos no SAT 4: a 15 deixa de trazer a 16, um clique na 16 (cujo número não foi lido) já não abre a 15, e o recorte da 11 cresce 9 pontos.

### 2026-12-31 · Tamanho da pergunta enquanto a IA lê a imagem

- **Dúvida:** o Dinis viu perguntas maiores do que deviam enquanto o modelo lê a imagem.
- **Causa:** o recorte era ampliado como se a letra da página tivesse sempre 13 pt no ecrã (valor da app Swift). Com o PDF ampliado a letra tem 20 a 30 pt, o recorte aparecia com letra de 26 a 39 pt, e encolhia de repente para 17 pt quando a leitura chegava.
- **Escolha:** o tamanho da letra mede-se nas linhas lidas no recorte (altura da linha a dividir por 1,17, medido em oito provas a dois tamanhos: 1,03 a 1,38). O recorte e a leitura ficam ambos perto dos 17 pt. Sem linhas lidas, continuam os 13 pt. Diferença em relação ao Mac.
- **Troca:** o texto novo aparece com um fade e a altura desliza em 240 ms, para o menu não saltar. Com as animações reduzidas, só o fade.

### 2026-12-31 · Recorte sem a barra da janela, e potências escritas com «³»

- **Dúvida:** numa página ampliada, a pergunta 5 do GCSE abria com a barra de ferramentas da Pré-visualização. E a leitura certa da pergunta 3 do SAT era recusada.
- **Escolha:** ao subir à procura do início de uma pergunta sem número reconhecido, o recorte para numa linha toda preenchida de uma margem da página à outra: é a barra da janela. Uma tabela ou uma barra cinzenta impressa deixam margem, por isso não contam. Nos números de uma leitura, «³» e «₂» contam como `^{3}` e `_{2}`.
- **Medido sem gastar:** 1893 cliques simulados. Mudaram 214, todos em recortes que chegavam ao topo da janela. Três passaram a abrir, nenhum deixou de abrir, o fundo ficou igual em todos e nenhum perdeu texto.

### 2026-12-31 · Perguntas do SAT em imagem sem número lido

- **Dúvida:** a pergunta 1 do SAT (com gráfico) abria com a 2 e com a margem escura da janela. Os números, brancos sobre preto, não são lidos, e a Pré-visualização dá a coluna inteira num só bloco.
- **Escolha:** numa página de duas colunas sem números lidos, cada lista de opções de A a D completa, seguida de um espaço de mais de três linhas, acaba uma pergunta. O recorte e o texto enviado ficam só com a pergunta clicada, e o recorte nunca passa da margem da página. O rodapé procura-se na coluna inteira, e por cima de um número solto não se procura figura.
- **Limite:** uma pergunta sem opções logo antes de outra com opções continua dependente do espaço em branco entre as duas.
- **Medido sem gastar:** 2647 cliques das coleções anteriores: mudaram 38 e nenhum perdeu texto da pergunta. Em 2225 cliques novos em seis páginas do SAT, com quatro zooms, as perguntas que abriam juntas passaram a abrir separadas.

### 2026-12-31 · A alínea clicada, quando a pergunta é lida da imagem

- **Dúvida:** o Dinis perguntou se a IA recebe o sítio do clique quando seguem várias alíneas ou opções. Recebia o nome da alínea («Only part b) is asked»), mas numa pergunta lida da imagem a app não sabia qual era e pedia todas.
- **Escolha:** a alínea sai da posição das linhas na imagem: a última que começa à altura do clique ou acima. À IA vai o nome da alínea, sem coordenadas, porque o recorte muda de tamanho e um nome não se confunde. Um clique no enunciado comum continua a pedir todas.
- **Não contam como alíneas:** as opções «a) b) c) d)» de uma escolha múltipla, e as letras de «Associe…» e «Complete o texto…», que são uma só pergunta.

### 2026-12-31 · Tamanho e lugar da pergunta no palco, medidos nos exames

- **Dúvida:** o Dinis pediu para ver onde ficam as coisas nos exames dele que não precisam de modelo. Enunciado, mapa e pergunta iam numa só coluna, presos a 45 % da altura: 36 das 203 perguntas dos nove exames nacionais de 2026 abriam com letra abaixo de 12 pt (Geografia 7.1 a 6,9 pt), com metade do ecrã vazia, e na 1.3 as opções do menu saíam da janela.
- **Escolha:** quando uma coluna deixa a letra pequena ou ocupa mais de metade da altura, a pergunta clicada e o menu ficam à esquerda e o enunciado e as figuras à direita (`QuestionSplit`). Com a resolução aberta, a pergunta fica a 14 pt com o enunciado pequeno ao lado. Um enunciado sozinho pode ocupar a altura que o menu deixa. Numa janela estreita fica uma coluna, e as figuras cedem o lugar ao menu ou ao campo da resposta.
- **Imagens:** fotografias, mapas e o espetro sobre fundo preto mantêm as cores da página (`pagePhotos`); o que é tinta sobre papel branco continua a passar a branco. Decide a parte de papel da imagem (menos de 40 %, ou menos de 60 % com muitas cores), medida nas imagens dos exames.
- **Tabelas de opções:** «(1) Portimão…» deixou de acabar a pergunta 12.1. Nos 55 PDFs, 17 de 1157 perguntas recuperaram as opções e nenhuma perdeu texto.
- **Na resolução:** o Dinis pediu que as figuras à direita não atrapalhem. O enunciado e as figuras vão para a coluna da direita, por baixo das fórmulas e do gráfico, ou ocupam-na quando a resolução não tem nada seu ali (`QuestionSplit.compact`, `besideWork`). Os passos e o campo de pergunta acabam antes delas. Em 89 resoluções com gráfico (1470 × 956) e 63 com fórmulas (1366 × 768), medidas com uma resposta de teste, nada ficou tapado.
- **Janelas pequenas:** o menu passa para o lado da pergunta e o enunciado fica por baixo dos dois (`QuestionSplit.over`). Em 1024 × 700 ficam 11 das 203 perguntas abaixo de 12 pt (a menor a 9,5 pt), por causa da altura do mapa ou do texto.
- **Pé do recorte** (`withSquareFoot`): sai a ponta da etiqueta seguinte (Geografia 1.3) e a tabela vai até ao traço que a fecha (Biologia 7).
- **Imagens em branco:** o pdf.js não tinha os descodificadores de JPEG 2000 e JBIG2 (uma imagem do exame de Francês, o ENEM 2024). Seguem os dois em JavaScript, em `/pdfjs/`, porque a CSP da app não deixa correr WebAssembly.
- **Visto na app aberta (2026-12-31):** «Saldo natural» e «Saldo migratório» da figura 1A de Geografia saíam no mesmo azul. Quando duas cores da página caem no mesmo tom da paleta, cada uma fica com o seu grau, mais escuro ou mais claro (`PageInk.shades`). A fonte de uma figura vai inteira quando ocupa duas ou três linhas (`sourceEnd`).
- **Alínea clicada:** o clique em b) de uma página digitalizada foi resolvido como a), por duas razões. O leitor do Mac leu «b)» como «•)» naquele zoom, e o Pré-visualização dá as alíneas numa só linha. Agora conta primeiro o texto que a app de baixo dá debaixo do rato, quando é uma alínea só (`lonePartLetter`). Uma letra mal lida deduz-se das vizinhas (`partLetters`), e as letras são procuradas também a meio da linha (`inlineParts`).
- **Pergunta a tremer:** a 1470 × 956, uma pergunta escrita a partir de uma imagem mudava de tamanho sem parar (0,954 e 0,941). O WebKit parte as linhas de forma um pouco diferente em cada ampliação, e a ampliação dependia da altura medida. Fica a maior medida de cada disposição (`largestSize`). Medido no WebKit, fotograma a fotograma, em oito tamanhos de janela: nenhuma mudança depois de assentar.
- **Só a alínea clicada no ecrã:** numa pergunta escrita a partir de uma imagem, o ecrã mostra o enunciado, as figuras, os dados e a alínea clicada, sem as outras (`Transcriptions.onlyPart`), como já acontecia nos PDFs com texto. O modelo continua a receber a pergunta inteira. Se as alíneas não se distinguirem, aparece tudo.
- **Alínea no recorte da página:** quando a leitura da IA é recusada e não há figura, o recorte mostra só o enunciado e a alínea clicada (`partStrips`). Se as linhas não o disserem com clareza, aparece tudo.
- **Figura no sítio certo:** a IA dá às vezes as alturas noutra escala. Com uma só figura na leitura e na tinta, na mesma coluna, vale a tinta. O nome de um eixo, escrito ao alto, junta-se sempre ao gráfico, e a figura já não apanha palavras de baixo da pergunta. Comparado antes e depois em 3603 cliques de 21 provas: nenhum recorte mudou.

## 2027-01-01: Leitura de páginas web e língua da resposta
- **Dúvida:** numa folha com dois exercícios, no Safari, a app leu os dois como uma só pergunta e respondeu «x = 4 e x = 3», com o passo «Isolar o termo em x», numa página em inglês.
- **Causa da leitura:** o bloco à volta do clique era escrito numa só linha. Sem linhas, os números das perguntas deixavam de contar, e perdiam-se os expoentes («10 23 mol −1») e as frações («x 2 − 1 x + 2»). Em 14 páginas de teste, 20 de 44 cliques liam a pergunta certa.
- **Escolha:** no Mac, uma página web é lida peça a peça (`WebPageReader.swift`), com o lugar e o tipo de cada uma, e a pergunta decide-se em `core/anywhere/webPage.ts`. Vai do seu número ao seguinte. Sem números, é o parágrafo clicado com as suas opções, fórmula, tabela ou figura. As fórmulas de KaTeX e MathJax vêm da árvore da página, escritas em linha. Em 21 páginas, 65 de 65 cliques certos (`fixtures/web-pages`).
- **Imagem só quando é precisa:** com o texto da página, a imagem só segue com um desenho, ou com um somatório, um integral, uma matriz ou um expoente comprido. O que o aluno escreveu nos campos não é lido.
- **Windows:** continua com o leitor de blocos. Só mudou o texto de introdução, que já não leva as perguntas de baixo.
- **Causa do português:** o pedido dizia «Write every text in English» no início das instruções, e o Haiku não cumpriu. Há 14 respostas destas registadas desde 2026-11-26, 13 do Haiku. A app detetou-o e substituiu a resposta 12 s depois.
- **Escolha:** o pedido repete a língua no fim (`answerLanguageReminder`). O texto do `ProblemPrompt` fica igual. Falta medir com chamadas reais se o Haiku passa a cumprir.

## 2027-01-01: Dados de uma folha numa frase, e tabelas de números no fim da pergunta
- **Dúvida:** numa ficha de Economia («The venue has 10 seats.», depois «Name:» e «1. The table shows…»), o enunciado mostrado não tinha a frase dos lugares e a tabela vinha cortada. A resposta, 160 €, estava certa, mas não se podia confirmar pelo que se via.
- **Causas:** a frase não tem nenhuma das palavras que marcam dados («considera», «=», «a figura»). Nas linhas da tabela só com números, «40 | 40» passava por número de página e a pergunta acabava ali. `\euro` não existe no KaTeX e a fórmula saía em texto simples.
- **Escolha:** uma frase com um verbo e um valor por cima da primeira pergunta é enunciado (`isDataSentence`), sem o título nem a linha do nome. Ficam de fora as frases sobre a própria prova (páginas, pontos, minutos, grupos). Vale para o texto do PDF e para a imagem. Um número com outro número ao lado, na mesma linha, é célula de tabela, não número de página. O KaTeX conhece `\euro`, `\EUR` e `\texteuro`.
- **Porquê também na imagem:** um PDF gravado de novo pelo macOS pode perder do texto as letras a negrito («1.», o título), e a app lê então a imagem.
- **Comparado antes e depois em 21 provas:** 796 perguntas e 2220 cliques na imagem, 16 recortes mudaram um ponto na altura e um clique num canto da margem deixou de dar leitura; os outros textos ficaram iguais.
- **Visto na app aberta (2027-01-01):** enunciado completo e resposta 160. O recorte trazia a moldura escura da janela do Pré-visualização, branca no ecrã da pergunta: o recorte fica agora dentro da página (`pageBottom`). «160 euro» na caixa da resposta passa a «160 €».
- **Safari verdadeiro:** 65 de 65 leituras certas nas 21 páginas de teste, num separador, sem cliques.
- **Chrome verdadeiro:** 55 de 65 certas à primeira, 65 de 65 depois. O Chrome dá as letras das fórmulas noutro alfabeto («𝑦»), achata na borda da janela o que está fora do ecrã (perdiam-se as opções) e põe a estrela de pergunta obrigatória numa caixa à parte. As peças que ele deu ficam em `fixtures/web-pages/readings-chrome.json`.
- **Texto do aluno:** o leitor de blocos, o recurso quando a página não dá peças, lia o que o aluno escreveu num campo de resposta. Numa página web já não lê campos de texto.
