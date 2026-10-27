# LearnLayer

App de estudo para macOS. O aluno abre um PDF, clica numa equação e o computador
explica-a com animações por cima do ecrã, como um professor: pergunta primeiro,
dá pistas, e só mostra a resolução completa se o aluno pedir.

## Decisões de produto (não mudar sem perguntar)
- **v1 = leitor de PDF próprio (PDFKit)**, não overlay sobre outras apps.
  Dá coordenadas exatas do texto, sem OCR, sem permissão de Gravação de Ecrã.
  O overlay universal (ScreenCaptureKit + Vision) fica para a v2.
- **Pedagogia: o plano é da app, o texto é do modelo.** Fórmulas para perceber → modo direto
  (explica logo com traços e gráfico). Um exercício começa numa pista; a resolução completa
  fica a um toque, salvo se o aluno disser "mostra tudo".
  Nunca abrir a resolução de um exercício de imediato (evidência: Bastani et al., PNAS 2025).
  Pouco texto e poucos popups: os traços e o gráfico fazem o trabalho.
- **Silêncio por defeito:** nada aparece sem um gesto do aluno. `Esc` fecha tudo.
- **No máximo um elemento de explicação aberto de cada vez.**
- **Único elemento fixo:** a pílula no notch (disciplina, sem números nem selos).
- Interface em **inglês** como língua base (development region `en`).
  Todos os textos visíveis num String Catalog (`Localizable.xcstrings`), nunca
  escritos diretamente no código, para mais tarde acrescentar pt-PT sem refazer nada.

## Estilo visual
- Nativo Apple: SF Pro, materiais do sistema (`.ultraThinMaterial` / NSVisualEffectView),
  cantos arredondados, animações com mola (`.spring`).
- Só branco/preto + **um** acento azul do sistema. Sem néon, sem brilhos, sem HUD.
  Também os sublinhados dos dados de um passo: todos no azul, sem cores por dado
  nem opacidades/tracejados diferentes. O texto citado é o mesmo no enunciado e no
  passo, por isso é ele que faz a ligação, não a cor.
- Exceção única: **blocos de código** (```lang no texto do modelo, ou linhas que são
  claramente um programa) usam as cores de sintaxe do VS Code (Dark+/Light+), só
  dentro do bloco, em SF Mono, com linhas e indentação preservadas (LearnLayer/Code).
- Ao explicar: a página escurece e desfoca ligeiramente; a equação "levanta-se"
  da página e desliza para o lado; os traços aparecem como desenhados à mão;
  as curvas desenham-se progressivamente.
- Respeitar "Reduzir transparência" e "Reduzir movimento" do macOS (fallback: preto opaco, fades).

## Stack
- Swift + SwiftUI, alvo macOS 14+, Apple Silicon.
- PDFKit para o leitor; animações em SwiftUI (Canvas, `trim` em Path para desenhar curvas).
- Matemática: renderizar LaTeX (ex.: SwiftMath) — confirmar a biblioteca antes de adicionar.
- IA: chamadas a um LLM via API; a chave fica no **Keychain**, nunca no código nem no repositório.
- O LLM devolve **JSON de passos** (pergunta, pista, passo, curva a desenhar);
  a app anima esse JSON. O modelo nunca gera código de animação.

## Como trabalhar neste repositório
- Compilar: `xcodebuild -scheme LearnLayer -destination 'platform=macOS' build`
- Avaliações longas (`-evalPapers` com `-solve`, `-evalExam`, `-evalFigures`, `-layoutCheck`): lançar sob `caffeinate -i`, porque a espera pela rede não conta como atividade e o Mac pode adormecer a meio. O total de `-costCap` fica em Application Support/LearnLayer/cost-ledger.json e sobrevive a relançar a app; apagar esse ficheiro repõe-o.
- Antes de mudanças grandes, propor o plano e esperar aprovação.
- Commits pequenos, um por funcionalidade, mensagens em inglês.
- Nomes no código (tipos, variáveis, pastas) em inglês.
- Dados falsos (mock) primeiro; IA só depois de a interação estar validada.

## Roteiro
1. Leitor de PDF: abrir ficheiro, scroll, zoom.
2. Clicar numa equação (zona fixa de teste) → página escurece, equação desliza para a esquerda.
3. Traços à mão (círculo no `a`, sublinhado) + eixos e curva a desenhar-se + carro a acelerar.
4. Bolha de pergunta junto ao cursor; arrastar a curva muda `a`.
5. Pílula no notch.
6. Deteção real de equações no PDF + LLM a gerar o JSON de passos.
7. Memória em rede e mapa visual (perguntas, explicações e conceitos; sem repetição espaçada).
