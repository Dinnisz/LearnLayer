# Relatório do teste ao vivo no Mac, parte B (2026-11-21)

Ramo `fix/mac-live-test`, a partir de `origin/main`. App instalada com `scripts/install-local-mac.sh` (Debug,
`~/Applications/LearnLayer Desktop.app`, «LearnLayer Local Signing», `--identifier si.learnlayer.LearnLayer.Desktop`,
`config.json` com o servidor de teste). Testado com ⌥-cliques sintéticos (CGEvent) no Pré-visualização, em exames
reais (MatA 2026, CDI) e numa versão só em imagem de três páginas da MatA (para a transcrição rápida).
Capturas em `docs/capturas-mac/B-*.png`. Nenhuma mostra o email nem dados pessoais.

Verificação: `npm test` (2050 testes), `npm run lint`, `npm run typecheck`, `cargo fmt --check`,
`cargo clippy --all-targets -D warnings` e `cargo test` passam. Nenhum teste foi enfraquecido. Os prompts não mudaram.

## Corrigido (antes → depois)

| # | Antes | Depois | Commit |
|---|---|---|---|
| I3 | Abrir o palco, clicar nele ou carregar numa tecla tornava a LearnLayer a app ativa, e a barra de menus do Pré-visualização desaparecia | O palco é uma `NSPanel` que não ativa a app (`_setPreventsActivation:`); o Pré-visualização continua ativo ao abrir, ao clicar, ao escrever e no Esc (B-01) | 654296d, 645e956 |
| I4 | O primeiro clique no palco ou na pílula perdia-se | `accept_first_mouse`: um clique abre a pista | 654296d |
| M1 | Sem texto do microfone e do reconhecimento de fala no Info.plist | Textos acrescentados | d461313 |
| M2 | A app instalada ia ao site de produção | `scripts/install-local-mac.sh` compila, assina, instala, escreve o `config.json` do servidor de teste e fecha a app Swift (os dois ⌥-cliques respondiam) | aea92f8 |
| Palco | As escolhas apareciam por baixo da pergunta enquanto ela voava (B-02) | As escolhas só aparecem quando a pergunta pousa (B-06) | 8fedc38 |
| Resposta | Frase escrita em LaTeX mostrada como letras em itálico | As palavras vão para `\text{}` e ficam direitas; também uma frase curta com matemática (`I é falsa: f′ só muda…`) | f1886f6, d83adda |
| Figura | A leitura da figura mostrava LaTeX cru (B-05) | O LaTeX passa a texto legível | 77d7410 |
| Lição | Muitos anéis à volta de valores sozinhos | Um valor sozinho numa pergunta legível fica com as letras a azul (B-04); o anel com nota mantém-se | d9ee754 |
| Transcrição | Num exame digitalizado, o texto do Live Text do Pré-visualização («e2x-x», «domínio R») ia ao modelo como texto e o palco mostrava-o partido (B-08) | Matemática colada pelo OCR conta como achatada: vai a imagem, e o palco mostra a imagem até chegar a transcrição | c64af00 |
| Transcrição | Uma fórmula em bloco embrulhada em `$…$` era posta de lado (`untypesetMath`) e a pergunta ficava sem fórmula | Os delimitadores à volta do bloco inteiro saem; a fórmula desenha-se | 7eabe09 |
| Fórmulas | Funções por ramos (`cases`) com frações pequenas | Em bloco usa `dcases`: frações em tamanho normal (B-07) | ef96633 |
| Fórmulas | Legenda com uma seta pendurada («f″ > 0 ⇒» / «concavidade para cima») | Uma frase a que a fórmula chega por uma seta ou relação fica na fórmula | 610f23f |
| Plano | Sem limite vindo do servidor, mostrava os 30 créditos do plano grátis | Mostra a mesma situação com a quantidade do plano atual | 74c1e37 |

ℝ, expoentes e frações na transcrição rápida do exame digitalizado: vistos certos ao vivo (B-07).

## Medido

**Palco (I1):** abre em ~0,5 s depois do ⌥-clique (antes 1,3–2,0 s). A imagem da janela e o texto da
Acessibilidade são lidos ao mesmo tempo, e cada tempo fica no log (5780d9a).

**Transcrição rápida** (registo novo em `~/Library/Application Support/LearnLayer Desktop/model-timings.jsonl`, 1eb1f38):
pedido → primeira palavra → fim, com o modelo e o fornecedor que serviram. O modelo foi qwen3.8-flash servido pela
Alibaba, com uma imagem de 36 KB.

| Tentativa | 1.ª palavra | Fim |
|---|---|---|
| 1 | 4,4 s | 7,5 s |
| 2 | 3,8 s | 8,1 s |
| 3 | 3,2 s | 5,8 s |
| 4 | 3,1 s | 5,0 s |
| 5 | 4,2 s | 5,6 s |

Do ⌥-clique à pergunta tipografada no palco: ~11 s no exame digitalizado. A primeira resposta foi posta de lado
(`dropsFormula`) e a segunda ficou. O log diz agora porque uma resposta foi posta de lado: o nome da verificação, os
comandos que não se desenham e o erro do KaTeX, sem o texto da pergunta (0f5865c, 8d460d4, ee451b7).

**Lição:** destaque no cartão e letras a azul. Não vi anéis.

**Q14 (gráfico, quadro de sinais):** matemática certa. O quadro de sinais está na coluna Fórmulas e a resposta está
direita (B-03).

## Descobertas

- **Keychain em builds locais:** cada build novo pede outra vez a palavra-passe da sessão. Com um certificado que não
  é da Apple, o «Permitir sempre» fica preso ao `cdhash` desse build. Com Developer ID isto não acontece (ver DECISOES).
- **Build instalado durante o pedido do Keychain:** o ⌥-clique só voltou a funcionar depois de reiniciar a app.

## Falta

1. **Decidido (Dinis, 2026-11-21):** a cor `second` das figuras, laranja no Swift (`IllustrationView.swift:511`), passa a branco a 60 %, com os traços tracejados (`ui/figures/IllustrationView.tsx`).
   Proposta: branco a 60 %, tracejado (DECISOES).
2. ✅ Quadro de sinais achatado num passo (Q14, passo 2): ver «Continuação».
3. ✅ Índice `x0` numa legenda: ver «Continuação».
4. ✅ ⌥-clique inativo depois do pedido do Keychain: ver «Continuação».
5. ✅ 3D e circuito testados ao vivo: ver «Continuação».
6. I2 (fundo quase opaco): não mexi nesta parte.
7. A correção do PlanPane não tem teste.

## Custo

~0,15 USD (estimativa; a app mostra créditos):
- 1 resolução + verificação
- 1 lição com voz
- a resolução da Q14
- ~5 transcrições rápidas

Total do projeto ~0,50 USD (`docs/CUSTOS.md`).

## Continuação (2026-11-21, à tarde)

Depois do «continua» do Dinis: os pontos 2–5 de «Falta», mais o que apareceu ao testar 3D e um circuito ao vivo.
Verificação: `npm test` (2056 testes), lint, typecheck, `cargo fmt --check`, `cargo clippy --all-targets -D warnings`,
`cargo test` e `swift build` do `macos-native` passam. Os prompts não mudaram.

| Antes | Depois | Commit |
|---|---|---|
| Um passo com um quadro de sinais (`array` com `\hline`) mostrava-o numa linha: o `normalized()` do Mac tirava o ambiente e o KaTeX falhava | Uma fórmula que é um `array` inteiro mantém-no; cada linha é limpa à parte | 3ac8e6a |
| Legenda da coluna Fórmulas com `x_0` | `x₀` | cd450a5 |
| MatA 2026 4.2: resposta com circunflexos crus, `(x-3)^2+y^2+z^2=45` (B-09) | Uma resposta em LaTeX sem comandos mas com `^` é tipografada (B-11) | f3b8a88 |
| MatA 4.2: a primeira resposta, errada (`…=25`), ficou à vista ~40 s até o modelo forte a corrigir | A resposta espera pela verificação (diferente do Mac; DECISOES) | d36e358 |
| EO 3.2.9: «Problema 3.2.9» lido como «3»; ia o texto do grupo inteiro e a app resolveu o 3.1.3 (V = 12,5 V); `𝑅1` em itálico matemático partido ao meio | O rótulo leva o número com pontos; as letras fora do plano básico mantêm as duas metades | 77d2112 |
| EO 3.2.9: no esquema, V1 por cima de R2 (o circuito tem demasiados nós para a procura) | Nós que um fio liga são postos como um só; nenhuma peça sobre outra | 45d6350 |
| Rótulo de R1 por cima de V2 | Um componente vertical com outro logo à direita põe o rótulo do lado livre (B-12) | cf5d897 |
| Num Mac em inglês, cada resposta em português era tida por «língua misturada» e ia outra vez ao modelo forte | A língua do tutor segue a pergunta | 3cde7f2 |
| ⌥-clique morto depois do pedido do Keychain: o pedido prende a thread principal, e o vigia do event tap julgava-o parado e retirava-o | O vigia ignora uma pausa sua mais longa que o limite (a thread esteve presa, não o tap) | 32ec5df |

**Visto ao vivo:**
- MatA 2026 4.1: (B) x + 3y − 33 = 0, com o plano em 3D; sem escalada.
- MatA 2026 4.2: (x − 3)² + y² + z² = 45, com a esfera em 3D.
- EO 3.2.9: i1 = 60 mA, i2 = 50 mA, V_AB = 9 V, igual à solução impressa na folha (B-10, B-12).
- ⌥-clique a funcionar sem reiniciar, ~20 s depois do pedido do Keychain.

**Falta:**
1. ✅ O recorte da pergunta EO 3.2.9 incluía a caixa impressa «Solução do problema»: ver «Terceira ronda».
2. A legenda em inglês da figura do circuito ficou na cache, feita antes da correção da língua.
3. ✅ Resposta simples («x + 3y - 33 = 0») em itálico com hífen: ver «Terceira ronda».
4. ✅ Letras A e B dos terminais sobre o fio: ver «Terceira ronda».
5. I2 continua por fazer. ✅ O PlanPane já tem teste.

## Terceira ronda (2026-11-21, à noite)

Depois de outro «continua». Verificação: `npm test` (2061 testes), lint, typecheck, `cargo fmt --check`, clippy e
`cargo test` passam. Os prompts não mudaram. Nenhum dos quatro pontos foi visto ao vivo: pedia um build novo e outra
palavra-passe do Keychain. Foram verificados por testes e, no ponto da solução, no PDF real.

| Antes | Depois | Commit |
|---|---|---|
| Resposta simples «x + 3y - 33 = 0» escrita como texto, em itálico e com hífen | Uma resposta que é só uma fórmula (letras, números, operadores e uma relação, sem palavras nem rótulo «(B)») é tipografada | bd043cf |
| A letra de um terminal ia sempre para a esquerda, em cima do fio que saía do nó para a esquerda | Vai para o primeiro lado livre de fios: esquerda, cima, direita ou baixo (no 3.2.9: A em cima, B à direita) | 2a4396c |
| O PlanPane escolhia os créditos do plano sem teste; sem a lista de planos, o Plus mostrava os 30 do grátis | `planMonthlyCredits` com testes; sem a lista, o valor por defeito do plano | f18c55c |
| No EO 3.2.9, a «Solução do problema 3.2.9» impressa por baixo (i1 = 60 mA…) ia no recorte e no texto enviado ao modelo: dava a resposta ao aluno antes de ele tentar | A pergunta acaba antes de um título de solução impresso («Solução», «Resolução», «Solution»). No PDF real, o 3.2.9 acaba agora nas letras «A B» da figura | 458e4b5 |

**Custo:** 0 USD (sem chamadas a modelos). Total do projeto ~0,65 USD.

**Custo:** ~0,15 USD (estimativa). Total do projeto ~0,65 USD.

## Quarta ronda (2026-11-21, à noite)

Build novo instalado; o Dinis escreveu a palavra-passe do Keychain. ⌥-clique no EO 3.2.9 ao vivo:
- O recorte acaba na figura, sem a caixa «Solução do problema» (B-13).
- O A fica em cima e o B à direita, fora do fio.
- A legenda veio em português («Circuito de Corrente Contínua»).
- Os valores estão certos.

Apareceram dois problemas novos (B-14), corrigidos:

| Antes | Depois | Commit |
|---|---|---|
| Resposta `\begin{aligned}…` mostrada como «begin aligned a. i₁ = 60 mA… end aligned»: o `uprightProse` punha o nome do ambiente em `\text{}` e o KaTeX falhava | Os nomes de ambientes (e as colunas de um `array`) ficam como estão | 4d4ce4f |
| Passo 2 com `\frac{6 - (-?)}{50}`: um «?» onde devia estar um valor, e contas que não davam o resultado escrito | Um «?» na matemática de um passo ou da resposta manda a resolução ao modelo forte (`PlaceholderMath`) | 76c4284 |
| Legenda da figura em inglês guardada na cache para uma pergunta em português | A chave da cache das figuras leva a língua | de3e01f |

As duas correções ainda não foram vistas ao vivo: precisam de outro build e de outra palavra-passe do Keychain.
Verificação: `npm test` (2066), lint, typecheck, `cargo fmt --check`, clippy e `cargo test` passam.

**Custo:** 1 resolução nova do 3.2.9 e 1 figura, ~0,03 USD (estimativa). Total do projeto ~0,68 USD.

## Quinta ronda (2026-11-21, noite)

Builds novos instalados e ⌥-clique ao vivo no EO 3.2.9:
- O «?» do passo 2 mandou a resolução ao modelo forte: «A verificar o resultado…» e resposta à espera.
- A resolução do modelo forte está certa e coerente (B-15): (5 + 4 − 6)/50 = 0,06 A, a resposta tipografada e a legenda em português.
- Enquanto esperava, o passo com o «?» continuava à vista (B-16). Corrigido: uma fórmula com «?» nunca é desenhada (e6be00b).

**⌥-clique morto depois do pedido do Keychain** (visto outra vez, e só um reinício o trazia de volta):

| Tentativa | Resultado | Commit |
|---|---|---|
| As teclas num campo de palavra-passe deixam de contar como timeouts; o motivo de cada remoção fica em `tap-health.jsonl` | Removido na mesma; o registo dizia «unresponsive» 8 s depois de o pedido abrir | 59aa57a |
| O primeiro sinal conta a partir do arranque do vigia | Removido na mesma, 5 s depois de o pedido abrir | 5d9690c |
| O tap só é dado como parado se não responder a um sinal pedido há mais de 3 s | **Funciona**: nenhuma remoção, e o ⌥-clique abriu o palco 9 s depois de o pedido fechar, sem reiniciar (B-17) | 99dfc0c |

Ainda não visto ao vivo: a resposta `aligned` desenhada. A resolução que a trazia foi substituída pela do modelo forte; está coberta por teste.
Verificação: `npm test` (2066), lint, typecheck, `cargo fmt --check`, clippy e `cargo test` passam. Os prompts não mudaram.

**Custo:** 1 resolução pelo modelo forte e 1 figura, ~0,04 USD (estimativa). Total do projeto ~0,72 USD.
