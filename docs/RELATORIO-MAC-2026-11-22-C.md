# Relatório do teste ao vivo no Mac, parte C (21–22 nov 2026)

Ramo `fix/mac-live-test-2`, a partir de `origin/main` (com os PR #6, #7 e #8). App instalada com
`scripts/install-local-mac.sh` (Debug, «LearnLayer Local Signing», servidor de teste). ⌥-cliques sintéticos no
Pré-visualização, em exames reais: Matemática A 2026 (Q14, tabela de sinais), FQ 2026 (2.1, escolha múltipla) e
Português 2026 (Q3, texto com tabela de opções). Capturas em `docs/capturas-mac/C-*.png`; nenhuma mostra o email,
o nome nem a janela do Claude.

Verificação: `npm test` (2076 testes), `npm run lint`, `npm run typecheck`, `cargo fmt --check`,
`cargo clippy --all-targets -D warnings`, `cargo test`, `swift build`. Nenhum teste foi enfraquecido. Os prompts não
mudaram.

## Corrigido (antes → depois)

| # | Antes | Depois | Commit |
|---|---|---|---|
| I2 | Fundo do palco cinzento claro (C-01) | PR #8 (fundido): material escuro e véu de 45 %; medido 173 → 106 de cinzento na mesma página, a página por trás continua visível, escurecida e desfocada (C-03) | #8 |
| Português Q3 | O recorte e o texto paravam no cabeçalho «(a) (b)» da tabela; as palavras da última opção iam para o enunciado | Pergunta inteira, com a tabela (C-03). Os espaços a preencher «(a) .» não contam como opções; «(1) …» por baixo da pergunta 3 nunca a acaba | 06b952c |
| Legenda | «é extremo» sozinho por baixo da fórmula (C-01) | Uma fórmula que já é uma frase («f′ muda de sinal em c ⇒ f(c) é extremo») fica inteira | 29affb3 |
| FQ 2.1 | «(C) − 3» (lido como subtração) | «(C) −3» | efe82d4 |
| Passos | As notas dos passos com ~1100 px de largura (C-04) | No máximo 720, a medida de leitura (C-05) | 80851a0 |
| Texto de apoio | Enquanto a resposta chegava, o texto a 19 px partia cada linha do exame em duas (C-04) | 15 pt e 22 de entrelinha, como o `StreamingAnswerView` do Mac; os 19 px ficam só para um excerto selecionado | 78d3635 |
| Azul | Vários azuis: `#0a84ff` e `#007aff` escritos em 15 ficheiros, o azul das figuras `rgb(77,140,255)` | Um só azul do sistema em tokens (`--accent`: #007AFF claro / #0A84FF escuro; `--accent-dark` para superfícies sempre escuras: palco, pílula, figuras, onboarding). `scripts/accent.test.ts` falha se aparecer outro azul | ccbc024 |
| Recorte | A última pergunta de uma página ia até ao número da página («4») com um grande espaço em branco | Nunca leva rodapés (número da página, «Prova … Página 4/12»); sem figura nomeada, acaba na última linha do texto | 241620e |
| Resposta | A caixa da resposta desaparecia com o scroll dos passos | Fica fixa no topo; só os passos passam por baixo dela (C-06) | 649c302 |
| Português | Só os pedaços do texto à volta das citações | O texto inteiro na coluna da direita, com as citações sublinhadas a azul e o número do ponto-chave; os parágrafos da resposta mostram os pontos em que se apoiam | 3b922d4 |
| Marcas | Etiquetas de figuras e marcas da voz desenhadas como círculos | Ficam com as letras a azul no sítio (tint). Círculo só para uma parte do desenho sem letras, a opção certa e valores num recorte ilegível | 6f3da6b |

## O que fica fixo e o que faz scroll no palco

- **Fixo:** a pergunta (o recorte levantado da página, ou a pergunta tipografada), em cima à esquerda.
- **Fixo:** a coluna da direita (fórmulas, figura, gráfico, ou o texto de apoio numa resposta de texto). Tem scroll
  próprio só se for mais alta do que a janela.
- **Fixo:** a caixa da resposta, no topo da zona do trabalho (`position: sticky`). Os passos passam por baixo dela.
- **Fixo:** o rodapé, com o campo «Ask about this exercise…», «Hint» e «Let me try».
- **Faz scroll:** só os passos da resolução (e, numa resposta de texto, os pontos-chave e os parágrafos), entre a
  resposta e o rodapé. A seta «More below» aparece quando há mais passos por baixo.
- Numa janela baixa (≤ 420 pt) o trabalho pode encolher até 0,83 antes de fazer scroll, como o `FitToHeight` do Mac.

## Vozes ElevenLabs: o que pode causar pronúncia ou velocidade estranhas (só código, nada gasto)

O corpo do pedido é igual ao do `OpenRouterSpeech.swift`: `model` `elevenlabs/eleven-flash-v2.5`, voz «Joana»
(`nJ5NFqyKb8kn9JBPmo6i`), `response_format: mp3`, `provider.options.elevenlabs.language_code: "pt"`, sem
`voice_settings` (nem `speed`). Causas prováveis, por ordem:

1. **Português sem região.** O ElevenLabs só aceita `pt`, sem distinguir pt-PT de pt-BR. O sotaque vem da voz
   (Joana é europeia). O modelo flash v2.5 puxa às vezes para a pronúncia brasileira em palavras soltas.
2. **Uma frase por pedido.** `NarrationSentences.split` corta o texto em frases e cada frase é um clip
   independente. A entoação recomeça em cada frase e há pequenos saltos de ritmo entre clips. O Mac faz o mesmo por
   segmentos.
3. **Matemática apagada antes de falar.** `SpokenText.sanitize` (igual ao Swift) tira tudo entre `$…$`, `\(…\)`, `$$…$$`
   e os carateres `_ ^ { } | \`. «o valor de $x^2$» fica «o valor de», e `x^2` fora de `$` fica «x 2». Símbolos Unicode
   (≥, →, √, ∞, ′) passam crus e o ElevenLabs lê-os mal ou salta-os. Só fica bem se o prompt pedir a fala sem
   matemática escrita.
4. **Velocidade.** Não se envia `speed`; o flash v2.5 usa 1,0. Os modelos v4 recusam `speed` (400). A reprodução usa
   um `<audio>` a velocidade 1 ligado a um `AudioContext` só para medir o nível; não muda o ritmo.
5. **Língua do clip fixa.** `clip()` escolhe sempre a voz para `pt-PT`, mas só é chamado quando a língua do tutor é
   português (em inglês fala a voz do sistema), por isso não troca de língua.

## O que ficou por fazer

- Testar a lição «Explica-me» em inglês ao vivo (pergunta e lição em inglês): sem exame em inglês no Mac e sem
  mudar as Definições.
- O Mac estava em modo escuro durante o teste. Não mudei a aparência do sistema, por isso o modo claro só ficou
  verificado pelo código do #8.
- A plica na tabela de sinais da coluna da direita parece uma barra («f/(x)»), um glifo da fonte em itálico.
- Zoom nas figuras durante a lição: já estava portado (`mascotFigureFocus`, a lente no dado da pergunta). O Swift só
  usa a lupa da lição quando o recorte não se lê, por isso num PDF não aparece.
- A janela mostra os primeiros 22 versos do texto de apoio enquanto a resposta chega, como o Mac. Numa pergunta
  sobre as linhas 27–38 seria melhor começar nelas.
