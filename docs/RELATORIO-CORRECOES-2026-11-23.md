# Relatório das correções da revisão de 23 nov (learnlayer-windows)

Responde ao PDF «LearnLayer-correcoes-Claude-Windows-2026-11-23» e ao relatório completo do Mac anexo a ele.

Tudo está no `main` do GitHub, de `1fb4696` a `b14a068` (40 commits, um por correção).

**Verificação no fim:** 2194 testes de TypeScript passam (4 saltados), o lint e o typecheck estão limpos, e o Rust não
mudou. O CI correu sem erros em Windows, macOS e instalador até `a0997a8`; nos envios seguintes não confirmei o fim.

Cada correção leva um teste que falhava antes. Os exames reais ficam em `exames/` (fora do git), ou na pasta que
`EXAMS_DIR` indicar.

**Custo:** um teste ao vivo no Windows, com duas resoluções que falharam, ≤ 0,10 USD (estimativa). O total do
projeto fica em ~1,57 USD.

## 1. B20: o erro novo (prioridade alta) — corrigido

- **O que estava mal:** `ownLines` tomava um número de linha sozinho («5», «10») pelo início da pergunta 5. Também
  tratava «1» como o tronco de «13».
- **O que mudou:** uma pergunta só começa com o número seguido de «.» ou «)» e de texto. Um tronco tem de ser seguido
  de «.» («2» para «2.1»).
- **Teste:** o caso exato do PDF de revisão (`questionSession.test.ts`). (`1fb4696`)

## 2. C3: MatA 2026 n.º 12 — corrigido e visto ao vivo

- **Causa no PDF:** os expoentes da fórmula centrada («1», «25») contavam como rodapé e cortavam a área da pergunta.
  Um rodapé passa a ter de ser a última coisa da área. Teste com o PDF real: todos os pontos do corpo da 12 devolvem
  a 12 inteira. (`5e26b41`)
- **Fim da área:** a área acaba antes de um número de pergunta sozinho na sua linha. A 12 levava o «13.» e a caixa
  «Os dois itens…». (`e9e2341`)
- **Defesa extra:** uma leitura pelo ecrã que acaba a anunciar uma fórmula sem a trazer («…é dado por», «definida
  por») nunca vai ao modelo. O clique diz «Só se vê parte desta pergunta. Desloca a página…». (`6ae5398`)
- **Leitura pelo ecrã:** sem número à vista, um bloco que anuncia uma fórmula junta a fórmula e o texto que vem a
  seguir. (`03ea197`, da ronda anterior)
- **Ao vivo no Windows (Edge, p. 10):** um Alt-clique em «Determine…», por baixo da fórmula, leu a 12 inteira pelo
  PDF, com a fórmula.

## 3. A1: o ⌥-clique abre a pergunta de cima — causa ainda por encontrar

- **A hipótese da sombra estava errada**, como mediu o revisor. O `opaqueWindow` fica, mas não faz nada nesse caso.
- **Depuração:** o `anywhere-debug.json` traz agora, em cada clique lido de um PDF, `outcome.click.pageLine` (a
  linha do PDF onde o clique foi posto) e `outcome.click.screenLine` (a linha lida no ecrã debaixo do clique). Se
  forem diferentes, a passagem do ecrã para o PDF está desviada. (`e03f45f`)
- **No Windows estão certos:** no teste ao vivo, as duas linhas foram a mesma («Determine, recorrendo à
  calculadora…»).
- **Falta:** um ⌥-clique de teste no Mac, com e sem separadores no Pré-visualização (`docs/PARA-O-DINIS.md`, 0c).

## 4. C2: a confirmação podia voltar a mostrar o valor errado — corrigido

- **O que mudou:** os três caminhos de confirmação pelo modelo forte voltam a correr `ValueAgreement`
  (`QuestionSessionRules.valuesDisagree`). Se a resposta ainda discorda dos passos, fica por confirmar e o palco
  mostra «Não consegui verificar todos os passos».
- **Teste:** uma confirmação que devolve a mesma resposta inconsistente. (`18ed296`)

## 5. Pormenores

- **B1:** quando a resolução, ou a sua verificação, falha com uma tentativa à espera, a tentativa passa a «Não
  consigo verificar esta», em vez de ficar em «checking» para sempre. (`c836148`)
- **P4:** confirmei a regra no servidor (`proxy.ts`, `quotaCode`).
  - Um pedido novo que passe o limite é recusado, com 10 % de margem para continuações.
  - As respostas da cache não contam para o limite.
  - A frase passa a dizer «As respostas novas esperam até os créditos voltarem; as guardadas continuam a abrir».
    (`5ace7e2`)

## 6. O exercício de EDO com a matriz 3×3 — corrigido com o PDF verdadeiro

Testado com `exames/CDI3-2teste-2025-26.pdf` (teste `core/anywhere/odeTest.test.ts`).

1. **Matriz cortada:** a área sobe até à matemática que atravessa a sua primeira linha (a primeira linha da matriz,
   numa só passagem), e junta as peças do parêntese grande que tocam nela. A área de cima acaba onde começa essa
   matemática da pergunta seguinte. (`9a82225`, `f516ec2`)
2. **Seta do vetor:** a seta em dx⃗/dt fica no recorte da (b). (`9a82225`)
3. **O «−8π»:** era o «e^{−sπ}» da pergunta (2)(a), cuja fração sobe acima da linha do «(2)». Fica fora da (1). Um
   fragmento curto solto muito abaixo também fica de fora quando não há figura nomeada. (`9a82225`)
4. **A alínea clicada é a pergunta:** o detetor via «1» e «1(b)», nunca «1(a)», porque a (a) está na linha do «(1)».
   Um clique na (a) abre agora só a (a). (`f516ec2`)
5. **Indentação:** os recortes empilhados mantêm a posição que têm no PDF, e a (b) fica debaixo da (a). (`4fee348`)
6. **Leitor de PDF da app:** recebe as mesmas correções, e o texto das outras perguntas não muda (as respostas
   guardadas continuam a servir). (`4d26bb8`)

## 7. Ainda por fazer do relatório de 23 nov

| Ponto | Estado |
|---|---|
| **C1** FQA 5.2 com a resolução da 5.1 | **Corrigido em parte.** Uma resposta só para a alínea irmã nunca aparece como a da clicada: vai ao modelo forte e, se voltar igual, o palco diz que a resposta era de outra alínea (`3e6842b`). Ler a pergunta inteira pelo PDF depende do A1. |
| **B21** Inglês 1 sem as opções (6) e (7) | **Corrigido.** A última pergunta de uma coluna continua pelas linhas logo abaixo (`bb277d5`). Teste com o PDF real. |
| **B22** História II.1 | **Corrigido.** A área tinha 62 pt de largura, porque os «(a) (b) (c) (d)» contavam como alíneas ao lado; um erro que já vinha de antes (`290b296`). «Let me try» aceita «3 2 3 1» ou «a3 b2 c3 d1» (`83b0828`). A resposta mostra «(a) 3, mortalidade; (b) 2, explosão demográfica; …» (`f8001bb`). Teste com o PDF real. |
| **B24** elipse sobre a opção (A) | **Corrigido.** Palavras com nota ficam coloridas, com a nota ao lado, sem elipse (`2156d89`). A nota vai para onde tapa menos palavras (`f407c1a`). |
| **B14** figura noutra página | **Corrigido.** A figura é encontrada pela legenda e pela «Fonte» e aparece por baixo da pergunta (`4bef9e0`, `7517ad8`). Teste com o PDF real (Geografia 1.1 → Figura 1A, p. 4); o palco ainda não foi visto ao vivo. |
| **B18** números repetidos entre partes | **Corrigido.** «Partie» conta como parte (`f1acf43`). Não há etiquetas repetidas no Francês nem no Inglês (teste com os dois exames). |
| **A2** pedidos do macOS sem contexto | O passo das permissões (Mac) avisa antes dos pedidos do Porta-chaves e da pasta do PDF (`0f65aa2`). |
| **A3** «Setting up the equations…» no Português | Feito na ronda anterior: «A ler a passagem…». |
| **B4** palavras da resposta em itálico | **Corrigido.** Uma linha com palavras sai na letra do texto, com a matemática composta (`acf0384`). |
| **B5** enunciado minúsculo | **Corrigido.** Depois de «Mostra a resolução», a pergunta fica a 11 pt enquanto isso ocupar até metade da altura (`7c5aaa3`). Muda um teste portado do Swift (a regra dos 30 %); a razão está em `DECISOES.md`. |
| **B6** etiqueta da lição sobre o texto | **Corrigido.** A colocação da nota passa a conhecer as linhas de texto do recorte (`f407c1a`). |
| **B12** «3, 0dm³» e serifa | **Corrigido.** A vírgula decimal e o espaço antes da unidade ficaram na ronda anterior. Um bloco «fórmula» quase todo de texto passa a frase normal (`3747001`). |
| **A6** pergunta cortada no Safari | **Corrigido.** O PDF do disco num browser lê-se pelo ficheiro (ronda anterior). Uma resposta que diz «enunciado cortado» não oferece «Explica-me» e manda capturar a área inteira (`bf93969`). |
| **P7** azul pequeno com pouco contraste | **Corrigido.** É o mesmo azul, mais claro, só para texto pequeno no palco: ~5:1 (`3ed73dc`). |
| **P9** pista de leitura sem o texto | **Corrigido.** A pista mostra as linhas citadas («linhas 27 a 38») (`7af13fe`). |
| **P10** memória a subir | **Corrigido.** A imagem de cada Alt-clique pelo ecrã ficava em memória para sempre; agora é libertada quando o palco fecha (`fc097ca`). |
| **B11** linhas de resposta no recorte | **Não reproduzido.** Duas linhas finas (cheias ou pontilhadas) já ficam de fora numa página feita para o teste. Falta a ficha verdadeira. |
| **B10** recorte do enunciado do grupo | Pelo PDF, o enunciado da MatA 2 sai inteiro com a fórmula. O caso do Mac deve vir do A1. |
| **B8** «Ask» dá logo a resposta | **Não mudado.** O prompt `TextHelp` v5 é igual ao do Mac e manda a resposta no contexto. Mudar isto é uma decisão do Dinis. |
| **B17, P6** «Explain/Explain Better», ícones sem texto | **Não mudados.** É o que o Mac faz. Mudar é uma decisão do Dinis. |
| **B7, B13, P11** | B13 já estava tratado (quando o palco fecha, o pedido é cancelado). B7 e P11 ficam como estavam. |

## 8. Outras melhorias desta ronda

- **Erros (`bed2fbb`):** «Não foi possível contactar o LearnLayer» passa a querer dizer só falta de rede. Uma resposta
  demorada («O LearnLayer demorou demasiado a responder») e um erro da própria app («Algo correu mal no LearnLayer»)
  têm mensagens próprias.
- **Depuração (`3590e5f`):** numa build de desenvolvimento, uma resolução falhada escreve o erro em
  `last-error.json`.
- **Problema ao vivo por explicar:** no teste ao vivo, a resolução da MatA 12 falhou duas vezes com «Não foi possível
  contactar o LearnLayer», com o Worker de teste a responder. Ainda não se sabe porquê. Com estes dois commits, o
  próximo teste diz a causa.
- **Testes (`07289ee`):** os que leem exames reais usam `EXAMS_DIR`, por isso também correm no Mac.
- **Verificação geral:** passei as 210 perguntas de todos os exames de `exames/` pela leitura do PDF. Não há áreas
  estreitas, vazias, cortadas numa fórmula, nem com a linha de outra pergunta.

## 9. O que falta, e de quem depende

1. **A1:** um ⌥-clique de teste no Mac, e mandar o `anywhere-debug.json` (Dinis ou o Claude do Mac).
2. **A resolução que falhou ao vivo:** repetir o teste numa build de desenvolvimento e ler o `last-error.json`.
3. **B11:** a ficha de trigonometria.
4. **Decisões do Dinis:** B8 (o prompt do «Ask»), B17 («Explain» / «Explain Better»), P6 (rótulos na pílula).
5. **Ver ao vivo:** a figura da outra página (Geografia 1.1) e a (a) da EDO no palco.
