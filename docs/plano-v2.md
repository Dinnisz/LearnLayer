# LearnLayer em qualquer app: plano (decisão do conselho, 2.ª ronda)

Cinco conselheiros responderam de forma independente e depois cinco revisores avaliaram as respostas às cegas. Quatro dos cinco revisores escolheram como melhor a proposta da "escada de leitura por clique" (a do Executor). Os cinco apontaram como mais fraca a da IA totalmente local (a do Expansionista). Abaixo está a síntese.

## Onde concordaram

- **Nada corre antes do clique.** Só fica à escuta do ⌥+clique, sem ler o ecrã nem chamar modelos. Antes do clique o custo é zero.
- **Primeiro a Acessibilidade, a captura só quando faz falta.** O texto lido pela Acessibilidade é exato e grátis. Só se tira uma "fotografia" de uma zona quando não há texto ou quando a pergunta tem figura.
- **As figuras precisam de pixels.** Nas perguntas com circuito ou diagrama, a app tem de capturar só essa zona, uma vez. Isto tem de ser dito com clareza.
- **Os modelos ficam como estão:** o Haiku resolve e o Sonnet lê as figuras. Só se troca depois de testar com muitas perguntas. Três perguntas não chegam para decidir.
- **Modelos locais, para já não.** Os Foundation Models da Apple não veem imagens e exigem o macOS 26. Um Qwen-VL local gasta cerca de 5 GB de RAM, demora 8 a 15 s por imagem e é pior.

## Onde discordaram

- O **Contrário** queria a captura sempre e a Acessibilidade só como ajuda. O argumento é que a Acessibilidade falha precisamente onde mais precisas:
  - no Preview, o PDF aparece como um bloco;
  - no MathJax, as fórmulas vêm "faladas" ("x ao quadrado mais…");
  - no Chrome, a árvore de Acessibilidade está desligada por defeito;
  - nos slides, o texto é desenhado num canvas.

  A maioria manteve a Acessibilidade primeiro, com captura automática quando falha. **Decide-se pela taxa de acerto medida na fase 1, não por opinião.**
- O **Expansionista** queria correr todos os métodos em paralelo e usar o Gemini Flash primeiro. Os revisores rejeitaram as duas coisas: multiplica o custo, e não há dados que as justifiquem.

## O que só a revisão apanhou

- **O clique:** um ⌥+clique normal também chega à app por baixo, abrindo links ou selecionando texto. A app tem de o **consumir**. Haverá também um atalho de teclado como alternativa.
- **Nunca falhar em silêncio:** aparece "A ler…", e se a leitura falhar a app passa sozinha ao método seguinte.
- **"Isto é o que li":** a app mostra o texto lido antes de resolver, e podes corrigi-lo. É isto que evita uma resolução errada com toda a confiança.
- **Permissões, uma de cada vez:** a de Acessibilidade é pedida no primeiro uso. A de Gravação de Ecrã só aparece na primeira pergunta com figura, com a explicação nesse momento.
- **Integridade académica:** a app não lê nada no Safe Exam Browser nem em campos seguros. Usá-la em quizzes com nota é um risco para ti.
- **Medir antes de decidir:** um conjunto de 30 a 50 perguntas reais para comparar os métodos de leitura e os modelos (acerto, custo por resposta certa, quantas vezes sobe ao Sonnet).
- **Cache pelo texto da pergunta:** clicar de novo na mesma pergunta não custa nada, e o cartão de revisão é reconhecido.
- **Reduzir o custo das imagens:** recortar e reduzir a captura antes de a enviar, e guardar em cache a parte fixa das instruções ao modelo.

## Como funciona cada clique

1. **⌥+clique** numa pergunta de qualquer app. O clique é consumido e aparece "A ler…".
2. A **Acessibilidade** lê o elemento debaixo do rato, alarga a leitura até à pergunta inteira e devolve o texto e a posição exata. No Chrome, a app liga a árvore de Acessibilidade.
3. A seguir, há três casos:
   - **Há texto e não há figura:** o Haiku resolve (0,1 a 0,5 ¢).
   - **Há texto e figura:** a app captura essa zona uma vez, o Sonnet lê a figura e o Haiku resolve (1,4 a 3 ¢).
   - **Não há texto** (Preview, slides): a app captura a zona e o Vision lê o texto no Mac, de graça. Se houver matemática ou uma figura, segue para o Sonnet.
4. Aparece "Isto é o que li" e, depois, o mesmo palco de agora por cima dessa app: resolução, desenhos, perguntas semelhantes e revisões.
5. Se as verificações da app falharem, a resolução sobe ao Sonnet. Este mecanismo já existe.

## Fases

1. **⌥+clique, leitura pela Acessibilidade e o palco por cima da app** (só perguntas de texto). Medir a taxa de acerto no Safari com o Moodle, no Chrome, no Preview e no Word.
2. **Captura de uma zona com o Vision** como alternativa, mais o caminho das figuras e o "Isto é o que li".
3. **Extensão para Safari/Chrome**, só se o Moodle e o MathJax falharem pela Acessibilidade. Dá o HTML e o MathML exatos.
4. **Teste de 30 a 50 perguntas** para ver se um modelo mais barato (por exemplo, o Gemini Flash) aguenta, com subida ao Sonnet quando falhar.
5. **Servidor e cache partilhada**, quando fores vender.

## Primeira coisa a fazer

A fase 1, com a medição da taxa de acerto. Precisa de autorizares a LearnLayer em Definições do Sistema › Privacidade e Segurança › Acessibilidade.
