# Custos de API

Teto do projeto: **3,00 USD**. Cada chamada real ao Worker de teste fica aqui. Os testes automáticos nunca chamam a API paga.

| Data | Fase | O quê | Modelo | Custo (USD) | Total acumulado |
|---|---|---|---|---|---|
| — | — | (nenhuma chamada real até agora) | — | 0,00 | 0,00 |
| 2026-11-19 | teste ao vivo, parte 2 | 2 resoluções (MatA 2.2, FQA 1.3), com transcrição rápida | rota do servidor (Haiku com raciocínio / Gemini Flash) | ~0,04 (estimativa) | ~0,04 |
| 2026-11-19 | teste ao vivo, parte 2 | 1 lição «Explica-me» com voz | DeepSeek v4.1 flash + ElevenLabs turbo | ~0,06 (estimativa) | ~0,10 |
| 2026-11-19 | teste ao vivo, parte 2 | 2–3 turnos de voz ao clicar na mascote | Haiku + ElevenLabs | ~0,05 (estimativa) | ~0,15 |
| 2026-11-21 | teste das correções do relatório do Mac | 1 resolução (física, pergunta numa página web), aberta duas vezes (a segunda veio da cache) | rota do servidor (Haiku com raciocínio) | ~0,01 (estimativa) | ~0,16 |
| 2026-11-21 | teste visual no PC (até 1 EUR autorizado) | 1 resolução (MatA 2.3, depois da cache) e 2 lições «Explica-me» com voz | Haiku com raciocínio; DeepSeek v4.1 flash + ElevenLabs turbo | ~0,14 (estimativa) | ~0,30 |
| 2026-11-21 | teste da transcrição (exame em imagem) | 2 resoluções (MatA 2.1 e 2.2) e 1 transcrição rápida | Haiku com raciocínio; qwen3.8-flash | ~0,05 (estimativa) | ~0,35 |
| 2026-11-21 | teste ao vivo no Mac, parte B | 1 resolução com verificação, resolução da Q14, 1 lição «Explica-me» com voz, ~5 transcrições rápidas (exame em imagem) | Haiku com raciocínio; DeepSeek v4.1 flash + ElevenLabs turbo; qwen3.8-flash | ~0,15 (estimativa) | ~0,50 |
| 2026-11-21 | teste ao vivo no Mac, parte B (continuação) | ~3 resoluções com verificação (MatA 4.1, 4.2; EO 3.2.9, duas vezes), 2 figuras, algumas re-resoluções pelo modelo forte antes da correção da língua | Haiku com raciocínio; modelo forte de verificação; Gemini Flash (figuras) | ~0,15 (estimativa) | ~0,65 |
| 2026-11-21 | teste ao vivo no Mac, parte B (quarta ronda) | 1 resolução do EO 3.2.9 (texto novo, sem a solução impressa) e 1 figura | Haiku com raciocínio; Gemini Flash (figura) | ~0,03 (estimativa) | ~0,68 |
| 2026-11-21 | teste ao vivo no Mac, parte B (quinta ronda) | 1 resolução do EO 3.2.9 pelo modelo forte (o «?» num passo) e 1 figura | modelo forte de verificação; Gemini Flash (figura) | ~0,04 (estimativa) | ~0,72 |
| 2026-11-21/22 | teste ao vivo no Mac, parte C | ~4 resoluções (MatA Q14, FQ 2.1, Português Q3 duas vezes, a segunda com verificação pelo modelo forte) e transcrições rápidas; nenhuma lição nem voz | Haiku com raciocínio; modelo forte de verificação; qwen3.8-flash | ~0,10 (estimativa) | ~0,82 |
| 2026-11-22 | teste ao vivo no Mac, parte D (só relatório) | ~7 resoluções (cos(2π/3) com pista, volume 3D, MatA Q1, 2.1, 2.2 com verificação pelo modelo forte, Português Q2, inglês Q1 sem resolver), 2 lições «Explica-me» em inglês com voz, 1 pergunta semelhante, 1 «Ask», 1 figura, 2–3 transcrições rápidas | Haiku com raciocínio; modelo forte de verificação; DeepSeek v4.1 flash + voz; Gemini Flash (figura); qwen3.8-flash | ~0,35 (estimativa) | ~1,17 |
| 2026-11-23 | teste no PC (até 1 EUR autorizado) | 4 resoluções (Português Q2, MatA 2.2, FQA 1.3 e 5.1), 2 confirmações pelo modelo forte (MatA 2.2, FQA 5.1), 1 lição «Explica-me» com voz | rota do servidor; Sonnet nas confirmações; DeepSeek + voz | ~0,30 (estimativa) | ~1,47 |

Nota (2026-11-20): a app não guarda um registo local do custo de cada chamada (o `cost-ledger.json` do Mac é das avaliações de debug, que não foram portadas). Os valores da parte 2 são estimativas a partir dos preços da OpenRouter e do tamanho das respostas; o valor exato está no uso da conta de teste («Plano e uso», `/v1/me`, `monthlyCostUsdMicros`). Abaixo do teto de 0,50 USD dado para a parte 2.
| 2026-11-23 (fim de tarde) | Windows, `tauri dev`, Worker de teste: MatA 2026 n.º 12 por Alt-clique no Edge. A leitura pelo PDF trouxe a pergunta inteira. A resolução falhou duas vezes com «Não foi possível contactar o LearnLayer», com o Worker a responder em `/v1/plans`. | 2 pedidos de resolução que falharam | ≤ 0,10 USD (estimativa; não chegou resposta; o valor exato está no uso da conta de teste) |

| 2026-11-24 (fim de tarde) | Windows, `tauri dev`, Worker de teste: Matemática sem figura ao Haiku (ramo `feat/math-without-figure-haiku`), com a cache limpa só para estas perguntas. Custos exatos de `model-timings.jsonl`, que agora regista cada resolução. Detalhe abaixo. | 4 resoluções pelo Haiku com raciocínio, 2 verificações pelo Sonnet e 1 verificação que falhou | **0,107 USD** (0,0104 do Haiku + 0,0962 do Sonnet; a verificação que falhou não reportou custo) |
| 2026-12-22 | Analogias 3D | Cerca de 25 lições reais pelo Worker de teste, para ver as cenas com respostas do modelo | DeepSeek (e tentativas no Sonnet, recusadas) | não medido (estimativa: alguns cêntimos) | por somar |
| 2026-12-22 | Analogias 3D, 90 cenas | Aulas reais com e sem resolução, perguntas novas, voz de 54 frases e repetição com o guião v18 | DeepSeek, Haiku, Sonnet, Gemini TTS | ~0,93 (estimativa) | por somar |
| 2026-12-24 | Mudar a resolução (PR 121) | Direto à OpenRouter, com as regras do Worker copiadas de `backend/src/routing.ts` (o Dinis autorizou, porque o Worker de teste recusava tudo com 1102): 4 resoluções, cerca de 40 decisões do Haiku, 9 resoluções novas e 7 passos reescritos | Haiku, Gemini, 3 vezes o Sonnet | 0,138 (medido) | por somar |
| 2026-12-24 | Analogias 3D, quando aparecem | 12 resoluções e 12 lições reais pelo Worker de teste, sem voz | Gemini Flash e outros da rota; DeepSeek nas lições | 0,055 nas resoluções (medido); lições não medidas (estimativa: alguns cêntimos) | por somar |
| 2026-12-30 | Transcrições na app aberta, com páginas em imagem | 1 resolução (Filosofia 714, 3) e 15 pedidos de leitura rápida (7 com resposta, 8 desistências aos 6 s) pelo Worker de teste | Gemini Flash na resolução; Haiku na leitura rápida | 0,0115 na resolução (medido); leituras não medidas (estimativa: até 0,04) | ~1,73 |
| 2026-12-31 | Segunda ronda na app aberta: tamanho da prévia e as correções do dia 30 | 26 pedidos de leitura rápida (21 com resposta, 5 desistências) pelo Worker de teste | Haiku | não medido (estimativa: até 0,07) | ~1,80 |
| 2026-12-31 | Confirmação do GCSE 5, SAT 3 e SAT 1 na app aberta | cerca de 3 leituras rápidas, duas delas com desistência | Haiku | não medido (estimativa: até 0,01) | ~1,81 |

**Teste de 2026-11-24 em detalhe** (os tempos contam desde o pedido; «resposta» é a primeira palavra da resposta):

| Pergunta | Modelo servido | Custo | 1.ª palavra | Resposta | Fim | Certa? | 2.ª verificação |
|---|---|---|---|---|---|---|---|
| CDI3 2(a), Laplace inversa | claude-haiku-5.5 | 0,0031 | 9,5 s | 9,6 s | 15,6 s | sim, H_π(t)(1 − cos 2t)/4 | sim: falso alarme de `StepAlgebra` (leu g(t−π) como g·(t−π), já corrigido), Sonnet 0,0594 |
| CDI3 1(b), sistema de EDO | claude-haiku-5.5 | 0,0026 | 15,9 s | 16,0 s | 23,1 s | sim, não existe solução não nula | não |
| MatA 2026, 11 (complexos) | claude-haiku-5.5 | 0,0021 | 11,8 s | 11,8 s | 17,9 s | **não**: leu 2e^{i(−5π/6)} como 2e^{i5π/6}, w = 1 | sim (`StepAlgebra`). A 1.ª tentativa do Sonnet falhou; a 2.ª deu a resposta certa (0,0368) |
| MatA 2026, 9 (AE2023), bissecção | claude-haiku-5.5 | 0,0026 | 18,0 s | 18,1 s | 23,5 s | sim, x ≈ 1,35 | não |

### 2026-12-31 · Verificação da 0.1.5 na app aberta

Geografia 1.3 (0,0144 USD) e a alínea b) do problema 5 de circuitos (0,0129 USD), as duas com o Gemini, e três leituras rápidas que não registam o custo (até 0,01 USD). Depois das correções, a alínea b) outra vez, agora resolvida como b) (0,0139 USD, mais uma leitura rápida). Nos últimos testes antes de publicar, 10 perguntas, só a leitura rápida (menos de 0,02 USD). Depois da correção repeti 3, também só com a leitura rápida (menos de 0,01 USD, dentro da mesma estimativa). Total até 0,08 USD.

### 2027-01-01 · Pergunta do bilhete na app aberta

Uma resolução com o Gemini (0,0107 USD) e uma leitura rápida que não regista o custo.

Dois exercícios de uma folha em inglês («Solve the equation.»), resolvidos com o Haiku (0,0023 e 0,0010 USD): as duas respostas vieram em inglês.

**Total estimado do projeto: ~1,90 USD**, dentro do limite de 3 USD.
