# Relatório do teste ao vivo no Mac, parte D (22 nov 2026)

Só relatório: nada foi corrigido nesta ronda. App instalada a partir de `main` em `f1d45e5` (com o PR #10), com
`scripts/install-local-mac.sh` (Debug, «LearnLayer Local Signing», servidor de teste). Mac em modo escuro (não mudei
a aparência do sistema). ⌥-cliques sintéticos no Pré-visualização e no Safari.

Perguntas usadas:
- Fichas em inglês (`07-calculus-en.pdf` Q1 e Q2; `02-3d-en.pdf` Q3).
- Matemática A 2026 (Q1, 2.1 e 2.2).
- Português 2026 (Q2, que cita as linhas 11–16 e 23–27).

Capturas em `docs/capturas-mac/D-*.png`. Verifiquei-as com OCR: nenhuma mostra o email, o nome nem a janela do Claude.

Custo desta ronda: ~0,35 USD (estimativa), dentro dos 2 USD autorizados. Ver `docs/CUSTOS.md`.

Cada ponto indica o ficheiro Swift de referência (`LearnLayer/…`) e o ficheiro desta app onde a mudança deve entrar.

## Crítico: matemática errada

### D1. «Try a Similar One» mostra uma resposta errada e recusa a certa
- **Passos:** ⌥-clique em «2. Find the exact value of cos(2π/3)» → «Show the solution» → «Try a Similar One».
  Escrevi `-sqrt(3)/2`, depois `-0.866`, e por fim carreguei em «Show Answer».
- **Esperado:** cos(5π/6) = −√3/2 ≈ −0,866, e as duas respostas aceites.
- **Aconteceu:**
  - Respondeu «Not yet.» às duas respostas.
  - A caixa «Answer» mostra **−0.5** com «Same steps as the solution, with these numbers.» (D-02).
- **Causa:**
  - A resposta guardada tem `expression: "-1/2"`, uma constante sem variáveis.
  - `canPractiseVariant` só verifica que a expressão se lê, por isso a variante «com outros números» avalia sempre −0,5,
    qualquer que seja o ângulo.
  - A app Swift tem o mesmo erro.
- **Referência:**
  - Swift: `Problems/QuestionSession.swift:1700` (`canPractiseVariant`), `Problems/ProblemVariant.swift`.
  - Aqui: `core/problems/questionSession.ts:2199` (`canPractiseVariant`, `tryVariant`).
- **Sugestão:**
  - Só oferecer a variante quando a fórmula tem pelo menos uma variável livre que o enunciado da variante muda.
  - Senão, esconder o botão, ou pedir ao modelo o valor e verificá-lo.
- Ao lado: a dica de formato «A number; 2.5e-3 for 2.5 × 10⁻³» não serve para um valor exato como −√3/2.

## Alto

### D2. Texto de apoio do Português: o rodapé conta como linha, as linhas partem-se em duas e a coluna não começa nas linhas citadas
- **Passos:** Português 2026, ⌥-clique em «2. Na descrição dos ambientes…» (cita as linhas 11–16 e 23–27) →
  «Show the explanation».
- **Esperado:**
  - As linhas do exame uma a uma, com os números do exame.
  - Sem o rodapé da página.
  - De preferência a começar nas linhas citadas.
- **Aconteceu:**
  - A linha «Prova 639.V/1.ª F. • Página 3/ 14» aparece no meio do texto, enquanto a resposta chega (D-08) e na coluna
    «Texto» (D-09).
  - Por causa disso, «Agora, sai, urbanamente…» (linha 19 do exame) tem o número **20**. Tudo o que vem depois fica
    desviado uma linha, incluindo as linhas 23–27 citadas na pergunta.
  - Na coluna da direita, cada linha do exame parte-se em duas («…que soavam / bem menos que os»), o que esconde a
    estrutura do texto.
  - A coluna começa na linha 1, e não nas linhas 11–16.
- **Referência:**
  - Swift: `Problems/Passage.swift`, `Problems/PassagePages.swift` (texto de apoio de páginas seguidas, sem rodapé).
  - Aqui: `core/problems/passage.ts`, `PassageColumn` em `ui/stage/Stage.tsx`, `ui/stage/PassageStage.tsx`.
  - O filtro de rodapé novo (`withoutFooterBelow` em `core/anywhere/pdfQuestionRead.ts`) só trata do recorte, não do
    texto de apoio.

### D3. O recorte corta a figura que a pergunta nomeia
- **Passos:** `02-3d-en.pdf`, ⌥-clique em «3. Find the volume … about the x-axis (Figure 1)».
- **Esperado:** a pergunta com a Figura 1 inteira (a figura está logo abaixo, até à legenda «Figure 1»).
- **Aconteceu:**
  - O recorte acaba ~70 pt dentro da figura: só o eixo y e um pedaço da curva (D-04).
  - O registo diz `hasImage:false`, por isso a figura também não foi enviada ao modelo como imagem.
- **Referência:**
  - Swift: `Anywhere/PDFQuestionRead.swift`.
  - Aqui: `core/anywhere/pdfQuestionRead.ts` (`questionArea`, `namesFigure`, `withoutFooterBelow`, mudados na parte C).
  - Pode ser uma regressão da parte C, ou a figura estava parcialmente fora da janela do Pré-visualização. A legenda
    estava a ~30 pt do fundo do ecrã. Repetir com a figura inteira à vista.

### D4. ⌥-clique numa alínea na margem de baixo da janela abre a alínea anterior
- **Passos:** Matemática A, página 3. Com a linha «2.2. Estude, no intervalo…» na última linha visível da janela
  (a segunda linha cortada pela margem), fiz ⌥-clique nela.
- **Esperado:** 2.2.
- **Aconteceu:** abriu e resolveu a **2.1** (D-06), o que gastou uma resolução que não foi pedida. Com a 2.2 a meio da
  janela, o clique abriu a 2.2 certa (D-07).
- **Referência:**
  - Swift: `Anywhere/PDFQuestionRead.swift`, `Anywhere/QuestionRegion.swift`.
  - Aqui: `core/anywhere/pdfQuestionRead.ts`.

### D5. A resposta de texto do Português perde a estrutura e enche a caixa
- **Passos:** os mesmos de D2.
- **Esperado:** uma resposta curta na caixa, e o desenvolvimento nos pontos-chave e parágrafos por baixo, como em
  `EvidenceAnswerView`.
- **Aconteceu:**
  - A caixa «Answer» tem o texto inteiro, de ~20 linhas (D-09).
  - A lista numerada aparece achatada: «destacam-se: 1. Sensações visuais…» na mesma linha, e depois «2. …» duas vezes
    seguidas.
  - Os pontos-chave ficam abaixo da dobra.
- **Referência:**
  - Swift: `Problems/EvidenceAnswerView.swift`, `Problems/AnswerBodyView.swift`, `Problems/AnswerTextLayout.swift`.
  - Aqui: `EvidenceView` em `ui/stage/Stage.tsx`.

### D6. Asteriscos de Markdown à vista na pergunta transcrita
- **Passos:** ⌥-clique na Q2 do Português com o Pré-visualização a ler por região (`method: region`, transcrição rápida).
- **Aconteceu:**
  - A pergunta tipografada mostra «*Memorial do Convento*» e «*O Ano da Morte de Ricardo Reis*» com os asteriscos.
  - Mostra também «* 2.» (a estrela do item obrigatório lida como asterisco) (D-10).
- **Esperado:** itálico sem asteriscos, como depois de 569aeb5 no Mac («Markdown bold is set bold»), e sem a estrela.
- **Referência:**
  - Swift: `Problems/FastTranscription.swift`.
  - Aqui: `core/problems/fastTranscription.ts` e a tipografia da pergunta.

## Médio

### D7. Círculo trigonométrico: o «cos» fica do lado errado
- **Passos:** cos(2π/3) → «Show the solution» (D-01).
- **Aconteceu:**
  - O rótulo «cos» está sobre o semieixo x **positivo**.
  - Não há segmento de 0 a −1/2 no semieixo negativo.
  - O ponto a 120° e o «sin» estão certos.
- **Esperado:** cos(2π/3) = −1/2 marcado à esquerda da origem. Lido literalmente, o desenho contradiz a resposta.
- **Referência:**
  - Swift: `Illustrations/` (`FigureTopic.swift`, `IllustrationPrompt.swift`).
  - Aqui: `core/illustrations/` (`illustrationTemplate.ts`, `premadeFigure.ts`).

### D8. Marcas da lição: anel retangular no texto da pergunta, não tint
- **Passos:** «Explain It to Me» em cos(2π/3) e na Q3 de volumes (lição em inglês com voz).
- **Aconteceu:** um retângulo azul à volta de «cos(2π/3)» e de «y = x²» no enunciado (D-03, D-13). A parte C passou as
  etiquetas das figuras e as marcas da voz para tint, mas as citações no enunciado continuam em caixa.
- **Referência:**
  - Swift: `Lesson/LessonLayer.swift`, `Lesson/QuestionInkMap.swift`.
  - Aqui: `core/lesson/lessonEvidence.ts` (`inPlaceOp`), `ui/stage/stageInk.ts`.

### D9. Legendas pequenas em serifa por baixo do passo ativo
- **Aconteceu:**
  - Durante a lição, por baixo do passo destacado aparecem «cos(2π/3)» ou «y = x²   x = 0 and x = 2   about the
    x-axis», em azul, pequenos e numa fonte serifada (D-03, D-13).
  - Parecem restos de layout, não sublinhados ligados ao enunciado.
- **Referência:**
  - Swift: `Problems/StatementQuotes.swift`, `SolutionOverview`.
  - Aqui: os dados citados do passo em `ui/stage/Stage.tsx`.
  - Confirmar no Swift se estes dados aparecem como texto por baixo do passo ou só como sublinhados no enunciado.

### D10. A caixa da resposta fica vazia durante a lição
- **Aconteceu:**
  - Ao carregar em «Explain It to Me», a caixa «Answer» fica vazia enquanto a lição corre (D-03, D-13). A resposta só
    volta quando a lição acaba.
  - Isto acontece numa pergunta que já tinha a resolução aberta.
- **Referência:** Swift `Lesson/QuestionSession+Lesson.swift`. Confirmar se o Mac esconde a resposta de propósito.

### D11. Sólido 3D quase de perfil
- **Passos:** Q3 de volumes, «Show the solution» (D-04).
- **Aconteceu:**
  - O sólido aparece quase de perfil, como uma lâmina vertical.
  - Só durante a lição roda para uma vista que se percebe.
  - A resposta (32π/5) está certa.
- **Referência:**
  - Swift: `Explanation/Figure3D.swift`, `Figure3DSteps.swift`.
  - Aqui: a câmara inicial do 3D (`Figure3DFraming`).

### D12. Sem zoom na figura durante a lição
- **Aconteceu:**
  - Nas duas lições a mascote vai para junto da figura, mas a figura não aumenta.
  - No Swift a lupa só aparece quando o recorte não se lê, por isso num PDF isto pode ser o comportamento esperado.
  - Fica como melhoria: aumentar a figura quando a voz fala dela.

### D13. Pista lenta e fórmulas que quase dão a resposta
- **Aconteceu:**
  - «Give me a hint» ficou ~20–30 s em «Thinking…» na primeira vez (a pista vem com a resolução).
  - Ao lado da pista, a coluna «Formulas» já mostra «cos π/3 = 1/2» e «cos(π − θ) = −cos θ», ou seja, os dois passos da
    resolução.
  - O botão «Next» fica longe da pista (x≈905).
- **Esperado:** uma pista não deve abrir a resolução (regra de pedagogia do CLAUDE.md). Esconder as fórmulas no modo
  pista, ou mostrar só a primeira.

### D14. Tipografia
- **Passo 1 da Q3:** na nota, «A(x) = π [» parte-se no fim da linha e «R(x)]² = πx⁴» passa para a linha seguinte (D-04).
  Swift: `Problems/AnswerTextLayout.swift`.
- **Caixa da resposta da 2.2 (D-07):** «f decrescente em ]−∞,0]» e «crescente em [0,3[» saem em itálico, e «mínimo
  relativo f(0) = 4 − e³ em x = 0» sai direito.
- **Quadro de sinais:** o «+» sai a azul e o «−» a cinzento.
- **Recorte da 2.2:** com o enunciado comum (a função por ramos), o recorte é desenhado a ~11 px e lê-se mal (D-07).
  Swift `FitToHeight`; aqui `ui/stage/questionScale.ts`.

### D15. Indicador de volume do macOS durante a lição
- Na lição em inglês apareceu o indicador de volume do sistema, como se o volume tivesse mudado.
- Não consegui reproduzir. Ver se a reprodução da voz mexe no volume.

## Baixo

- **D16. Escolha múltipla:** o círculo à volta de «(D)» sobrepõe-se ao «5» da opção (D-05). Swift
  `Problems/ChoiceCheck.swift`.
- **D17. Passo com palavras em serifa matemática:** «Elementos a permutar: 4 livros não policiais + 1 bloco de
  policiais = 5» sai grande e em fonte matemática (D-05).
- **D18. «Ask»:**
  - A resposta é boa, mas a matemática sai como texto simples (D-12).
  - Falta um ponto final: «= −1/2 This ties back…».
- **D19. Recorte da Q2 em inglês:** leva a linha do espaço de resposta por baixo da pergunta.
- **D20. Variante:** o campo da resposta ocupa a largura toda (~1200 pt) para uma resposta curta.

## O que funcionou

- **⌥-clique no Safari** (PDF aberto no browser):
  - Leu a pergunta em ~1–2 s (`method: block+region`) e mostrou-a tipografada (D-11).
  - Não pediu nenhuma permissão nova: chegaram as que já estavam dadas.
- **Esc** fecha o palco e devolve o teclado à app de baixo (verificado com o Safari à frente).
- **A pílula** fica à volta do notch:
  - Vazia em repouso.
  - Mostra «• Trigonometry», «• Calculus», «• Matemática A» ou «• Português» enquanto há uma pergunta aberta.
- **Respostas certas:**
  - cos(2π/3) = −1/2.
  - Volume 32π/5.
  - Matemática A Q1: (D) 5 × 4! × 4!, circulada.
  - 2.1: não contínua, −9/2 ≠ 1/6.
  - 2.2: decrescente em ]−∞,0], crescente em [0,3[, mínimo 4 − e³. Verifiquei as derivadas à mão.
- **Lição em inglês:** voz e passos em inglês; a lição avança passo a passo e acaba sozinha (~40 s em cos(2π/3)).
- **Quadro de sinais, gráfico da continuidade e caixa da resposta fixa** funcionam.
- **Transcrição rápida:** primeira palavra em 2,6 s e fim em 4,8 s (qwen3.8-flash, Alibaba).

## Não testado

- Física-Química (sem tempo dentro do orçamento).
- Modo claro: não mudei a aparência do sistema.
- A voz ouvida, ou seja, a pronúncia e a sincronia: só vi as marcas.
- Chrome.
- «Explain Better» e «Let me try» na pergunta original: os botões estão lá, mas não lhes carreguei.
