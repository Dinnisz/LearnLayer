# Cérebro de explicação adaptativa: evidência, desenho e plano

> **Estado:** proposta de investigação, sem alterações ao código da app. Escrito a 2026-10-27.
> **Direção de produto que este documento segue (fundador):** sem flashcards, sem revisões de repetição espaçada, sem "app de estudo" à volta. O produto é *clicar ou selecionar uma pergunta → ela é resolvida e explicada*. O cérebro trabalha **em silêncio**: lembra-se do que o utilizador sabe, onde tropeçou e como percebe melhor, e usa isso **apenas para decidir COMO explicar a próxima resposta**. O máximo permitido é um "experimenta uma parecida" opcional no fim.
>
> **Como ler as citações.** Cada fonte tem um estado: ✔ = confirmada por pesquisa nesta sessão (título, autores, revista ou DOI batem); ◐ = confirmada só por fontes secundárias ou com números discordantes entre fontes; ○ = citada de memória, **não verificada** (lista no [Apêndice A](#apêndice-a-estado-de-verificação-das-citações)). Não há nenhuma citação inventada, mas nenhum tamanho de efeito foi lido nas tabelas do artigo original; onde o número vem de um resumo, está dito.

---

## 0. Resumo executivo

1. **A evidência mais forte para o nosso caso não é "memória" nem "revisões", é *ajustar a quantidade de ajuda ao nível de quem aprende*.** O efeito de inversão da perícia (*expertise reversal*) diz que o que ajuda um principiante (passos completos, tudo explicado) atrapalha quem já sabe, por redundância e carga cognitiva extra ([Kalyuga, Ayres, Chandler & Sweller 2003 ✔](https://ro.uow.edu.au/edupapers/136); [Kalyuga 2007 ✔](https://link.springer.com/article/10.1007%2Fs10648-007-9054-3)). Isto justifica o coração do cérebro: **modelo de conhecimento por conceito → plano de explicação**.
2. **Exemplos resolvidos (*worked examples*) com *fading* adaptativo** têm efeito médio em matemática (g ≈ 0,48; [Barbieri et al. 2023 ◐](https://oaks.kent.edu/hcri/meta-analysis-worked-examples-effect-mathematics-performance)) e a literatura propõe retirar passos aos poucos ([Renkl & Atkinson 2003 ◐](https://asu.elsevierpure.com/en/publications/structuring-the-transition-from-example-study-to-problem-solving--2)). Num produto de "uma pergunta de cada vez", o *fading* faz-se **entre encontros com o mesmo conceito**, não dentro de uma sessão.
3. **O risco principal é a dependência.** Um GPT sem salvaguardas melhorou a prática e piorou o exame (‑17 % nas notas do grupo "base"; [Bastani et al., PNAS 2025 ✔](https://papers.ssrn.com/abstract=4895486)); com salvaguardas pedagógicas o dano desapareceu, mas o ganho no exame ficou perto de zero ([resumo Wharton ◐](https://knowledge.wharton.upenn.edu/article/without-guardrails-generative-ai-can-harm-education)). Um tutor com pedagogia estruturada bateu a aula ativa num RCT em Harvard ([Kestin et al., Sci. Reports 2025 ◐](https://scale.stanford.edu/ai/repository/ai-tutoring-outperforms-class-active-learning-rct-introducing-novel-research-based)). **O que decide o resultado é o desenho, não o modelo.**
4. **Sinais implícitos servem, mas são ruidosos e há um viés conhecido:** os alunos sentem que aprendem mais com o que é fluido, e aprendem menos ([Deslauriers et al., PNAS 2019 ✔](https://pubmed.ncbi.nlm.nih.gov/31484770/)); a perceção de benefício com LLM excede o benefício real ([Lehmann et al. 2024-25 ◐](https://arxiv.org/pdf/2409.09047)). Por isso **"gostei"/"não pedi mais" nunca pode ser a única recompensa** do sistema; a verdade de terreno vem de respostas a "experimenta uma parecida" e de testes controlados.
5. **"Estilos de aprendizagem" (visual/auditivo) não têm suporte** ([Pashler et al. ✔](https://digitalcommons.usf.edu/psy_facpub/1765/)). "Como percebe melhor" tem de significar: nível de conhecimento prévio, profundidade/ritmo, voz vs texto *medidos por comportamento*, e exemplos ligados ao que já viu. **Não** rótulos de perfil.
6. **Custo:** o cérebro acrescenta cerca de 250 *tokens* a um pedido que já existe (≈ 0,03–0,08 ¢ por pergunta, com os preços assumidos na §5.4). A decisão adaptativa de **voz** poupa mais do que o cérebro custa: a síntese de voz custa ≈ 1,4 ¢ por explicação de 700 caracteres, 3 a 14 vezes o LLM de texto simples.
7. **Privacidade:** o perfil vive no dispositivo; o servidor guarda, no máximo, um *blob* cifrado e eventos pseudónimos **sem texto de perguntas**. Nada de inferir emoções (proibido em contexto educativo pelo AI Act, art. 5.º, n.º 1, al. f; [FPF ◐](https://fpf.org/blog/red-lines-under-eu-ai-act-unpacking-the-prohibition-of-emotion-recognition-in-the-workplace-and-education-institutions/)).
8. **Recomendação sobre o ecrã "Hoje" e "Disciplinas":** **remover** Hoje, Revisões, Disciplinas, o mapa Cérebro e os "pontos fracos" da navegação. Manter só (a) um histórico simples ("Recentes", que reabre explicações em cache) e (b) uma página "O que a LearnLayer sabe de ti" em Definições › Dados e privacidade (ver, editar, apagar). Detalhe na [§3.7](#37-o-que-fazer-ao-ecrã-hoje-às-disciplinas-e-ao-mapa-cérebro).

### Decisões que preciso que aprovem (o `CLAUDE.md` pede-o)

| # | Decisão | Conflito com o `CLAUDE.md` |
|---|---|---|
| D1 | Remover Hoje / Revisões / Disciplinas / mapa Cérebro do produto | "Único elemento fixo: pílula (disciplina + revisões de hoje)" e roteiro 7 ("repetição espaçada") ficam obsoletos |
| D2 | Pílula do notch só com estado (a escutar / a falar), sem "revisões de hoje" | idem |
| D3 | Manter o **piso pedagógico**: nunca mostrar a resolução *completa* de um exercício de imediato, mesmo em modo de véspera de exame, salvo pedido explícito do aluno ("mostra tudo") | Coerente com o `CLAUDE.md` (Bastani 2025); só precisa de confirmação porque o fundador pediu também "resolução completa" como parâmetro |
| D4 | Enviar eventos pseudónimos para o servidor (A/B, métricas) só com consentimento separado | novo |

---

## 1. Âmbito: o que entra e o que fica de fora

**Entra:** adaptação da explicação (profundidade, comprimento, nº de passos, voz/texto, dica-primeiro/resolução, analogias ligadas ao que o aluno já viu, vocabulário, língua); modelação do aluno a partir de sinais implícitos; contenção da dependência sem fricção; modos "véspera de exame" vs "aprender a longo prazo" **inferidos**, não escolhidos num menu.

**Fica de fora (por decisão do fundador):** repetição espaçada (FSRS/SM‑2), cartões, planeadores, metas diárias, rastos, gamificação, *streaks*. A *prática de recuperação* e o *intercalamento* só entram através do "experimenta uma parecida" opcional (§4.5). Nota: o cérebro usa **uma curva de esquecimento apenas para esbater a confiança** nos dados antigos (§3.4); não agenda nada nem notifica ninguém.

---

## 2. Evidência

### 2.1 Como ordenar

Os tamanhos de efeito abaixo **não são comparáveis entre si** (medidas, populações e controlos diferentes). Por isso a tabela ordena por **adequação ao produto × força da evidência**, não só pelo número. A coluna "g/d" indica o que as fontes dizem e o seu estado.

### 2.2 Tabela principal (ordenada por adequação × força)

| # | Tema | O que a evidência diz | Efeito citado | Fiabilidade | Uso no produto |
|---|---|---|---|---|---|
| 1 | **Inversão da perícia / ajuste ao nível** | Guias e passos que ajudam principiantes prejudicam quem já domina o tema. Recomenda-se diagnosticar o nível (mesmo com um teste curto) e adaptar | Sem um g único; efeito direcional consistente em muitos estudos ([Kalyuga 2007 ✔](https://link.springer.com/article/10.1007%2Fs10648-007-9054-3)); [Kalyuga & Sweller 2004 ○](#apêndice-a-estado-de-verificação-das-citações) e [2005 ✔](https://doi.org/10.1007/bf02504800) propõem avaliação rápida do nível | Alta (teoria forte, muitos estudos de laboratório); poucos RCT em campo com LLM | **Núcleo do cérebro** (§3.5, §4.1) |
| 2 | **Exemplos resolvidos + *fading*** | Para novatos, estudar exemplos resolvidos supera resolver problemas; retirar passos gradualmente (de trás para a frente) leva à resolução autónoma | g ≈ 0,48 em matemática (43 artigos, 55 estudos; [Barbieri 2023 ◐](https://oaks.kent.edu/hcri/meta-analysis-worked-examples-effect-mathematics-performance)); *fading* [Renkl & Atkinson 2003 ◐](https://asu.elsevierpure.com/en/publications/structuring-the-transition-from-example-study-to-problem-solving--2) | Média‑alta (meta‑análise); o efeito do *fading* vem de estudos menores | Estrutura da explicação e da progressão por conceito (§4.2) |
| 3 | **Dilema da assistência** | Dar mais ajuda torna a aprendizagem mais eficiente, mas o uso abusivo de ajuda dá aprendizagem superficial; o ponto ótimo depende do aluno | Revisão de experimentos com *Cognitive Tutors* ([Koedinger & Aleven 2007 ◐](https://doi.org/10.1007/s10648-007-9049-0)); *gaming the system* associa-se a menor aprendizagem ([Baker et al. 2004 ◐](https://hci.rwth-aachen.de/materials/conferences/CHI2004/1p383.pdf)) | Média‑alta | Dica‑primeiro vs resolução; deteção de uso abusivo (§3.3, §4.4) |
| 4 | **Tutoria humana e sistemas tutores inteligentes** | Tutoria passo a passo é quase tão eficaz como tutoria humana | ITS mediana 0,66 DP ([Kulik & Fletcher 2016 ◐](https://www.ida.org/-/media/feature/publications/e/ef/effectiveness-of-intelligent-tutoring-systems/d-4664.ashx)); humano 0,79 vs ITS 0,76 ([VanLehn 2011 ◐](https://synapsesocial.com/papers/W2051339053)); tutoria PreK‑12 0,37 DP no documento de trabalho, 0,288 na versão publicada ([Nickow et al. ◐](https://nssa.stanford.edu/studies/promise-tutoring-prek-12-learning-systematic-review-and-metaanalysis-experimental-evidence)) | Média (efeitos maiores com testes locais que com testes padronizados) | Justifica a ambição; a "2‑sigma" de Bloom é um teto, não uma expectativa |
| 5 | **Tutores de IA: ensaios controlados** | Desenho pedagógico estruturado funciona; assistente sem salvaguardas prejudica a longo prazo | Harvard: mediana 4,5 vs 3,5 no pós‑teste, em menos tempo ([Kestin 2025 ◐](https://scale.stanford.edu/ai/repository/ai-tutoring-outperforms-class-active-learning-rct-introducing-novel-research-based)); Turquia: GPT "base" ‑17 %, GPT "tutor" ≈ controlo no exame ([Bastani 2025 ✔](https://papers.ssrn.com/abstract=4895486)); Nigéria: +0,31 DP compósito, +0,23 só inglês ([De Simone 2025 ✔](https://openknowledge.worldbank.org/entities/publication/15e1ff08-15ae-4f7a-b2a8-d146e6c113ee/full)); dicas ChatGPT ≈ dicas de tutor humano ([Pardos & Bhandari 2024 ✔](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC11125466/)) | Média: poucos estudos, curtos, contextos distintos; 32 % das ajudas do ChatGPT falharam o controlo de qualidade antes da mitigação | Valida a abordagem; obriga a verificação e *guardrails* (§4.4) |
| 6 | **Uso da IA muda o resultado** | Quem pede explicações aprende; quem pede a resolução aprende menos; a perceção de benefício excede a real | [Lehmann et al. ◐](https://arxiv.org/pdf/2409.09047); "preguiça metacognitiva": ChatGPT melhora a nota do ensaio mas não o conhecimento nem a transferência (n = 117; [Fan et al. 2024 ◐](https://arxiv.org/pdf/2412.09315)) | Média‑baixa (amostras pequenas, tarefas únicas) | Detetar padrão "só quero a resposta" e responder com estrutura, não com sermões (§4.4) |
| 7 | **Intercalamento** | Misturar tipos de problema melhora a discriminação e a retenção | g ≈ 0,42 global, ≈ 0,34 em matemática no manuscrito aceite ([Brunmair & Richter 2019 ◐](https://www.psychologie.uni-wuerzburg.de/fileadmin/06020400/2019/Brunmair_Richter_in_press__2019_META-ANALYSIS_OF_INTERLEAVED_LEARNING.pdf)); RCT em 54 turmas, d = 0,83 num teste surpresa um mês depois ([Rohrer et al. 2020 ◐](https://ies.ed.gov/ncee/wwc/Study/88770)) | Média‑alta | **Só** na escolha da pergunta parecida opcional (§4.5) |
| 8 | **Prática de recuperação** | Testar-se > reestudar | g ≈ 0,50 ([Rowland 2014 ◐](https://doi.org/10.1037/a0037559)) | Alta, mas **a maior parte em memória de factos**, não em resolução de problemas | Idem: só através da pergunta parecida opcional |
| 9 | **Autoexplicação** | Induzir o aluno a explicar-se a si próprio ajuda | g = 0,55, 69 efeitos ([Bisra et al. 2018 ◐](https://www.Gwern.net/doc/psychology/spaced-repetition/2018-bisra.pdf)) | Média‑alta; **atenção**: em exemplos resolvidos de matemática, um resumo indica que *prompts* de autoexplicação moderaram o efeito (direção por confirmar no artigo) | Pergunta de verificação opcional, A/B antes de generalizar |
| 10 | **Personalização por contexto/interesse** | Problemas reformulados com interesses do aluno melhoram o desempenho em álgebra; a *profundidade* da personalização deve corresponder ao aluno | [Walkington 2013 ◐](https://edsurge.com/news/2013-11-08-can-interest-based-personalization-deliver-better-learning-outcomes) (n = 145, revista por confirmar); [Walkington & Bernacki, IJAIED 2018‑19 ◐](https://digitalscholarship.unlv.edu/edpsych_fac_articles/205): reduz *gaming* | Média‑baixa (um ITS, álgebra) | Analogias ligadas ao que o aluno já viu **dentro do produto**, nunca a dados pessoais de fora (§4.3) |
| 11 | **Multimédia, modalidade, voz** | Narração + imagem supera texto + imagem; moderadores: ritmo, dinamismo, duração | Narração > texto no ecrã: d ≈ 0,24 (retenção), 0,25 (transferência) em 91 estudos ([Wang, Xie & Li 2016 ◐](https://journal.psych.ac.cn/adps/EN/Y2016/V24/I3/335)); Ginns 2005 (*Learning and Instruction* 15(4), 313‑331; referência confirmada, efeitos não verificados) | Média; efeitos pequenos e condicionados | Voz **adaptativa**, não obrigatória; A/B (§4.6, §6) |
| 12 | **Agentes pedagógicos (mascote)** | Efeito pequeno, maior em mais novos; agentes com texto superaram agentes com voz | 43 estudos, 3088 participantes, efeito pequeno ([Schroeder et al. 2013 ✔](https://rex.libraries.wsu.edu/esploro/outputs/journalArticle/How-Effective-are-Pedagogical-Agents-for/99900601056901842)) | Média | O mascote é marca e presença; **não contar com ele como alavanca pedagógica** |
| 13 | **Falha produtiva** | Resolver antes de receber instrução pode superar o inverso, mas exige conhecimento prévio e problemas desafiantes, não impossíveis | 53 estudos / 166 comparações, em STEM ([Sinha & Kapur 2021 ◐](https://www.weforum.org/stories/2021/09/students-who-productively-fail-learn-more/); DOI 10.3102/00346543211019105 ○) | Média; sem valores verificados | Só para alunos com p(sabe) intermédio e **sem pressão de tempo** (§4.2) |
| 14 | **Sinais de ruído: perceção ≠ aprendizagem** | O que parece fluido é sentido como melhor, aprende-se menos | [Deslauriers 2019 ✔](https://pubmed.ncbi.nlm.nih.gov/31484770/); ilusões de competência: Koriat & Bjork 2005 ○ | Alta (RCT) | **Nunca otimizar para "gostei"** (§3.4, §6) |
| 15 | **Estilos de aprendizagem** | Sem evidência de interação estilo × método | [Pashler et al. ✔](https://digitalcommons.usf.edu/psy_facpub/1765/) | Alta (revisão) | **Proibido** usar como variável do modelo |
| 16 | **Tutor assistido por IA (humano no circuito)** | Guiar tutores humanos aumenta o domínio de tópicos | +4 pp de domínio; +9 pp com tutores pior avaliados; ≈ 20 USD/tutor/ano ([Wang et al. 2024 ◐](https://arxiv.org/abs/2410.03017)) | Média (preregistado, versões com números diferentes) | Mostra que **guiar o *como*** (perguntas em vez de respostas) é o que paga, e que custa pouco |

**Fora desta ronda (ver Apêndice A):** FSRS vs SM‑2 (fora de âmbito), BKT/DKT/IRT em detalhe, hábito e motivação, princípio da voz e da redundância de Mayer, Bloom 1984. Estão citados de memória ou não estão citados.

### 2.3 O que a evidência *não* permite afirmar

- Que o Harvard‑RCT generaliza a exercícios de Cálculo 3 em Portugal: foi uma disciplina (Physical Sciences 2), duas sessões curtas ([Kestin ◐](https://scale.stanford.edu/ai/repository/ai-tutoring-outperforms-class-active-learning-rct-introducing-novel-research-based)).
- Que "personalizar" supera um bom desenho universal: nenhum dos estudos acima compara *explicação adaptada ao perfil* com *boa explicação não adaptada* num cenário de clique único. **Esta é a pergunta que a nossa experimentação tem de responder** (§6).
- Que sinais como "voltou a perguntar" signifiquem confusão. Podem ser também verificação, repetição de exame, ou copiar. Na análise de vídeos, picos de repetição indicam interesse **ou** confusão ([Kim et al. 2014 ✔](https://iis.seas.harvard.edu/papers/kim14video.pdf)).

---

## 3. Desenho do cérebro

### 3.1 Princípio

O cérebro é uma **função**, não um ecrã:

```
(pergunta + contexto da página + estado do aluno)  ──►  Plano de explicação  ──►  Prompt + renderização
```

Tudo o resto (ecrãs, gráficos, notificações) é descartável. O único artefacto visível é o próprio estilo da explicação.

### 3.2 O que se capta

**Regra:** captar o mínimo, a nível de *conceito*, nunca guardar o texto da pergunta fora do dispositivo.

#### A. Do pedido (grátis, vem da resposta do modelo no mesmo pedido)

O `ProblemPrompt` já pede ao modelo um `topic` de 2‑4 palavras. Passa a pedir, **no mesmo JSON** (≈ +60 *tokens* de saída):

```json
"meta": {
  "concepts": ["multivariable-calculus/gradient", "calculus/chain-rule"],
  "prereqs": ["calculus/partial-derivative"],
  "difficulty": 3,            // 1..5, relativa ao nível declarado
  "kind": "exercise",         // exercise | formula | text | code | proof
  "gradedLike": false         // parece um exame/teste com nota?
}
```

Normalização local dos *slugs*: tabela de sinónimos + `NLEmbedding` do sistema (no dispositivo, grátis) para aproximar ao conceito canónico mais próximo; se estiver longe, cria-se um conceito local novo. A taxonomia canónica central (§5.1) cresce pela agregação *k‑anónima* de conceitos novos.

#### B. Do comportamento (passivo, sem pedir nada)

Eventos por pergunta, **agregados no dispositivo**; só se guardam contagens e *buckets*, nunca um registo bruto de cliques:

| Sinal | Como se mede | Leitura provável | Peso |
|---|---|---|---|
| **Voltou a perguntar o mesmo conceito** em ≤ 10 min | mesmo `concept` na janela | não percebeu **ou** verificou | forte (‑) |
| **"Explica mais"** / "mais devagar" (toque ou voz) | evento | profundidade insuficiente para este conceito | forte (‑) → sobe profundidade |
| **"Mostra-me" antes de tentar** (modo guiado) | evento | queria o resultado, não o processo | médio |
| **Repetição** (*replay*) de um passo ou do áudio ≥ 2× | contagem por passo | passo difícil ([Kim 2014 ✔](https://iis.seas.harvard.edu/papers/kim14video.pdf)) | médio (‑) |
| **Tempo por passo** muito curto e sem repetição | *bucket* (<1 s / normal / longo) | já sabia **ou** saltou. Ambíguo | muito fraco; só em conjunto |
| **Interrompeu a voz** (fala por cima, Esc, clique) | evento | demasiado lento/longo | médio |
| **Esc cedo + zero interação** | sessão | resposta suficiente/irrelevante | fraco |
| **Perguntas de seguimento** que o aluno faz (já existem `followUps`) | nº e conceito | lacuna num pré-requisito (o conceito do seguimento é mais básico) | forte para pré‑requisito |
| **Resposta a "experimenta uma parecida"** | certo/errado + tentativas + dica usada | **verdade de terreno** do conhecimento | o mais forte (±) |
| **Resposta à pergunta de verificação** (se existir) | idem | idem | forte |
| **Padrão de uso abusivo** | muitas perguntas seguidas, mesmo conceito, tempo/passo ≈ 0, só vai ao resultado | dependência / *gaming* ([Baker 2004 ◐](https://hci.rwth-aachen.de/materials/conferences/CHI2004/1p383.pdf)) | ativa a contenção (§4.4) |
| **Tipo de fonte** | exame/ficha/texto/código; PDF de exame completo aberto | contexto "véspera" (§4.7) | contexto |
| **Língua** da pergunta vs. da interface | deteção | língua da explicação | contexto |

**Não se mede:** voz, cara, ritmo de escrita, nada que infira **emoções** ou estados afetivos (§7.3). "Frustração" é um *rótulo para nós*, nunca um estado inferido nem guardado; guardamos "re-pergunta" e "repetições", que são comportamentos observáveis.

#### C. Explícito (mínimo, uma vez, opcional)

- **Onboarding (um ecrã):** ano/curso e língua preferida ("10.º ano, Matemática A", "Eng. Informática, 2.º ano"). Serve como *prior*, não é definitivo. Se o onboarding atual já o pede, não se acrescenta nada.
- **Instruções permanentes em linguagem natural**, ditas ou escritas quando surgem: "explica-me mais devagar", "só a resposta", "usa exemplos de programação". Guardam-se como **texto curto e legível (≤ 200 caracteres cada, no máximo 8)** na página "O que a LearnLayer sabe de ti" (§3.7). Sem menus.
- **Nada mais.** Sem *thumbs up*, sem inquéritos, sem "como correu?".

### 3.3 Anti‑ruído: o que o sistema aprende *com cuidado*

1. **Ambiguidade de "re-pergunta".** Peso inicial moderado; é recalibrado com a verdade de terreno (as respostas às perguntas parecidas): se os alunos que re-perguntam depois acertam na parecida, re-pergunta ≈ verificação, não lacuna.
2. **Viés de fluência.** Nenhuma recompensa depende de satisfação ou de "não pediu mais" sozinhos ([Deslauriers ✔](https://pubmed.ncbi.nlm.nih.gov/31484770/)).
3. **Contexto antes de perfil.** Um mesmo aluno é "veloz" numa pergunta de revisão e "lento" numa nova. Os parâmetros de estilo são condicionados por *estado do conceito* e por *tipo de pergunta* (§3.4).

### 3.4 Modelo do aluno (três camadas)

**Camada 1: Conhecimento por conceito.** Para cada conceito *c*, uma crença Beta(α, β) de "consegue fazê-lo sem ajuda", mais um instante da última evidência.

- **Porquê assim e não DKT:** com poucos dados por utilizador, modelos logísticos/Bayesianos simples igualam ou superam redes neuronais ([Wilson et al. 2016 ✔](https://arxiv.org/pdf/1604.02336); [Gervet et al. ✔](https://jedm.educationaldatamining.org/index.php/JEDM/article/download/451/123)). BKT clássico (Corbett & Anderson 1995 ○) é o precedente do estado "sabe / não sabe"; usamos a variante contínua, sem *slip/guess* por conceito (dados insuficientes).
- **Atualização (valores iniciais a calibrar, não evidência):**

| Evento | Δ |
|---|---|
| Pergunta parecida certa à 1.ª sem dica | α += 1,0 |
| Pergunta parecida errada | β += 1,0 |
| Resposta certa à verificação / ao passo guiado | α += 0,8 |
| Re‑pergunta ≤ 10 min | β += 0,5 |
| ≥ 2 repetições de um passo do conceito | β += 0,3 |
| "Explica mais" | β += 0,5 |
| Pergunta de maior dificuldade do mesmo conceito sem re‑pergunta em 7 dias | α += 0,2 |
| Passos vistos depressa, sem repetição | α += 0,05 |

- **Dificuldade da pergunta:** erro/sucesso pesam mais contra a dificuldade (estilo Elo/IRT de 1 parâmetro, com `difficulty` vindo do modelo). O *prior* inicial vem do ano/curso e da média dos pré‑requisitos; evidência num conceito difunde‑se para os pré‑requisitos com desconto (se resolveu gradientes, provavelmente sabe derivadas parciais).
- **Esquecimento:** α e β decaem em direção ao *prior* com meia‑vida inicial de ~45 dias, que **aumenta** a cada sucesso confirmado. Pode usar‑se a forma da curva de esquecimento do FSRS só para isto (§1). Isto não agenda revisões.
- **Estados derivados** (do valor esperado *p* e da incerteza *u*): `new` (sem dados ou p < 0,35), `learning`, `fluent` (p > 0,75 e *u* baixa), `rusty` (era fluente, a confiança decaiu).

**Camada 2: Parâmetros de estilo.** Vetor pequeno e interpretável, por utilizador **e** condicionado a `{estado do conceito, tipo}`:

`depth (1‑5)`, `pace`, `voicePreference`, `hintTolerance`, `analogyHelpfulness`, `expandRate` (com que frequência abre passos colapsados).

Estimativa: **bandido contextual de Thompson** sobre um conjunto discreto e pequeno de *planos* (4‑8 por estado), com **encolhimento para a média da população** (*prior* hierárquico), porque cada utilizador tem poucas observações. Precedente: bandidos para escolher atividades em tutores ([Clement et al. 2015 ✔](https://jedm.educationaldatamining.org/index.php/JEDM/article/view/111), com 400 crianças).

> **Recompensa (composta, nunca "gostei"):** `+1` se a pergunta parecida seguinte (se feita) é acertada sem dica; `+0,3` se o conceito não é re‑perguntado em 24 h **e** o padrão de uso abusivo não se ativa; `−0,5` se "explica mais" nos 2 min seguintes; **penalização de custo** se o plano gastou muitos *tokens* ou voz sem melhoria. Os pesos são hiperparâmetros a validar nas experiências (§6).

**Camada 3: Contexto estável.** Língua, nível de vocabulário (ano/curso), lista curta dos **últimos 20 conceitos explicados com título curto** (a âncora das analogias "como viste ontem com o gradiente"), instruções permanentes (≤ 8). Sem texto de perguntas, sem nomes, sem emails.

### 3.5 Da camada de estado ao "Plano de explicação"

Saída do cérebro, `ExplanationPlan`, um JSON de ≈ 120‑250 *tokens* injetado no pedido (substitui o bloco atual "What the student studied recently" do `ExplanationPrompt`):

```json
{
  "mode": "guided",                 // direct | guided
  "depth": 2,                       // 1 conciso … 5 completo
  "maxSteps": 4,
  "collapseRoutineSteps": true,     // passos de rotina ficam fechados (tap para abrir)
  "hintFirst": true,
  "revealFinalResult": "on_tap",    // inline | on_tap
  "checkQuestion": false,
  "channel": "text",                // voice | text | both
  "voiceBudgetChars": 0,
  "language": "pt-PT",
  "vocab": "university-STEM",
  "assume": ["partial-derivative: fluent", "chain-rule: learning"],
  "anchors": ["gradient (3 days ago)"],
  "standing": ["slower pace"],
  "offerSimilar": true
}
```

O LLM **nunca decide o plano**; recebe-o e preenche o JSON de passos já existente. A app **valida** a saída (nº de passos ≤ `maxSteps`, ausência de resultado final em `hintFirst` até ao toque, comprimento por passo) e, se falhar, pede uma regeneração barata (modelo mais rápido) ou corta. Isto mantém a regra do `CLAUDE.md`: o modelo devolve JSON de passos e a app anima.

### 3.6 O que o aluno nunca vê

Nenhum gráfico de progresso, nenhuma percentagem de "domínio", nenhuma lista de pontos fracos. A única *superfície* é a própria explicação (mais curta, mais longa, com mais ou menos passos abertos) e a página de transparência (§3.7).

### 3.7 O que fazer ao ecrã "Hoje", às Disciplinas e ao mapa Cérebro

Estado atual (código): `HomeRoute` tem `today, topics, brain, reviews`; `StudyStore` guarda `ReviewCard`s com data de vencimento e a pílula mostra revisões de hoje; `ExplanationPrompt` injeta o "último resultado de cada revisão".

| Elemento | Recomendação | Porquê |
|---|---|---|
| **Hoje** (`TodayOverviewView`) | **Remover** | Existe para contar revisões e a contagem decrescente do exame; é "app de estudo" e contradiz "silêncio por defeito" |
| **Revisões** (`ReviewView`, `ReviewCard`, `ReviewPanelController`) | **Remover** | Fora de âmbito pela direção do fundador |
| **Disciplinas / Topics** (`FoldersScreen`) | **Remover da navegação** | Pastas e miniaturas são organização de estudo. A "disciplina" fica como **etiqueta interna** para o encaminhamento de modelos (já existe `Area` no *backend*) |
| **Mapa Cérebro** (`BrainGraphView`) | **Remover da versão de produção**; manter o código num ramo/etiqueta. Opcional: ferramenta só em *builds* de depuração para inspecionar o modelo | É decoração: contradiz "o cérebro é invisível". 40 nós de dados falsos não validam nada |
| **WeakSpots** | **Remover** | Expõe o modelo como uma lista de "falhas"; o utilizador não pediu e pode desmotivar |
| **Pílula do notch** | **Só estado** (a escutar, a falar, a pensar); sem "revisões de hoje" | D2 |
| **"Recentes"** (novo, simples) | **Acrescentar**: lista pesquisável das últimas explicações; abrir = ler da cache (`ExplanationCache`), custo zero | Reaceder a uma resposta não é "estudar"; evita pagar duas vezes |
| **"O que a LearnLayer sabe de ti"** (novo, em Definições › Dados e privacidade) | **Acrescentar**: nível por disciplina em palavras ("a ir bem em derivadas", "mais a aprender em integrais múltiplos"), preferências inferidas ("prefere respostas curtas"), instruções permanentes; cada linha editável/apagável; botões **Esquecer tudo** e **Exportar** | Transparência RGPD (arts. 13.º, 15.º, 17.º, 20.º) e confiança; o único "ecrã do cérebro" |

**Migração:** ler `study.json` uma vez, converter os `topic`s dos cartões em conceitos "vistos" (com *p* neutro) e apagar os cartões. Marcar o *flag* `onboardingDone` para não repetir.

---

## 4. Método de ensino: como a explicação se adapta

### 4.1 Regras por estado do conceito (hipóteses fundadas na evidência da §2; todas testáveis)

| Estado do conceito | Estrutura | Ajuda | Voz/texto | Verificação |
|---|---|---|---|---|
| **`new`** | Exemplo resolvido **completo**, números concretos, símbolos definidos (o campo `symbols` já existe), âncora num conceito conhecido | Passos todos abertos. Em exercícios: pergunta inicial + **uma** dica + "Mostra‑me" (regra do `CLAUDE.md`) | Voz por defeito se o aluno a usa; curta (só o *porquê*, não ler o que está no ecrã) | Nenhuma |
| **`learning`** | Exemplo com **o último passo em falta** (*backward fading*, [Renkl & Atkinson ◐](https://asu.elsevierpure.com/en/publications/structuring-the-transition-from-example-study-to-problem-solving--2)); resultado final a pedido | `hintFirst` ligado | Segundo a preferência medida | Opcional: 1 pergunta de verificação por toque (ver §4.5) |
| **`fluent`** | **Comprimida** ([inversão da perícia ✔](https://link.springer.com/article/10.1007%2Fs10648-007-9054-3)): ideia‑chave → passo não rotineiro → resultado. Passos de rotina **colapsados**, não apagados | Dica opcional | Texto; voz só se pedida | Nenhuma |
| **`rusty`** | Uma linha a relembrar a regra + passos completos só do que se esqueceu | Como `learning` | Segundo preferência | Nenhuma |

**Princípio "colapsar, não omitir":** em `fluent`, um passo de rotina fica fechado mas **abre com um toque**; assim um erro de estimativa custa um toque, não uma má explicação. A taxa de abertura (`expandRate`) é um sinal valioso e barato.

### 4.2 *Fading* entre encontros

Para o mesmo conceito, em encontros sucessivos (qualquer pergunta que o toque):

1. 1.º encontro: exemplo completo.
2. 2.º: último passo coberto até ao toque (completar).
3. 3.º: dois últimos passos cobertos, ou dica‑primeiro.
4. 4.º+: ideia‑chave e resultado; resto colapsado.

O *fading* **recua** (volta ao passo anterior) se a pergunta parecida for falhada ou houver re‑pergunta, e **não avança** durante o modo de véspera (§4.7). Para alunos com conhecimento prévio intermédio e sem pressão de tempo, pode testar‑se "falha produtiva" (tentar primeiro, [Sinha & Kapur ◐](https://www.weforum.org/stories/2021/09/students-who-productively-fail-learn-more/)) como braço experimental, **não** como padrão.

### 4.3 Analogias, exemplos e vocabulário

- **Âncoras internas:** reutilizar conceitos que o aluno viu no produto ("o mesmo truque da cadeia que viste na pergunta de ontem"). Reutiliza o princípio de contextos pessoalmente relevantes ([Walkington ◐](https://edsurge.com/news/2013-11-08-can-interest-based-personalization-deliver-better-learning-outcomes)) sem recolher interesses pessoais externos. Profundidade ajustada ao aluno ([Walkington & Bernacki ◐](https://digitalscholarship.unlv.edu/edpsych_fac_articles/205)).
- **Medir se ajudam:** `analogyHelpfulness` = diferença na taxa de re‑pergunta/`expandRate` com e sem analogia, por conceito. Se não ajuda, o cérebro deixa de gastar *tokens* nelas.
- **Vocabulário:** nível pelo ano/curso e pelo estado (`fluent` não precisa de definições). **Língua:** a da pergunta, salvo instrução permanente.
- **Proibido:** adaptar por "estilo visual/auditivo" ([Pashler ✔](https://digitalcommons.usf.edu/psy_facpub/1765/)).

### 4.4 Evitar dependência sem fricção

Objetivo: nunca bloquear, nunca moralizar; mudar **a forma** da ajuda.

| Tática | Efeito | Fricção |
|---|---|---|
| **Piso pedagógico (D3):** em exercícios, a resolução completa só aparece depois de pergunta → ≤ 1 dica → "Mostra‑me" (um toque), salvo pedido explícito ("mostra tudo") | Evita o padrão que prejudicou no PNAS 2025 ([✔](https://papers.ssrn.com/abstract=4895486)) | Um toque, só em exercícios, não em fórmulas/textos |
| **Resultado final a pedido** em `learning`/`fluent` | O aluno vê o caminho antes do número | Um toque |
| **Respostas verificadas:** o modelo recebe a resolução correta e a app verifica (já existe `Verifier`, `ChoiceCheck`) antes de mostrar | Em Bastani, o "GPT Tutor" tinha a solução do professor; Pardos: 32 % de ajudas falharam o controlo ([✔](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC11125466/)) | Nenhuma |
| **Deteção de uso abusivo** (§3.2‑B): mais estrutura (dica‑primeiro, passo coberto), **sem aviso** | Interrompe o ciclo "copiar resposta" ([Lehmann ◐](https://arxiv.org/pdf/2409.09047)) | Nenhuma visível |
| **"Experimenta uma parecida"** (apenas se o cérebro achar útil, no máximo 1 em cada 5 explicações) | Recuperação + verdade de terreno | Opcional, ignorar não custa |
| **Nunca** frases moralistas, *streaks*, avisos de "estás a depender demasiado" | — | — |

**Exceção justificada: véspera de exame.** O piso mantém‑se, mas com `maxSteps` menor e o "Mostra‑me" já sugerido na 1.ª dica; o aluno sob pressão de tempo não é obrigado a esperar mais do que um toque.

### 4.5 Pergunta parecida e pergunta de verificação

- **Pergunta parecida (opcional, no fim):** gerada com a mesma estrutura de conceito mas outros números. Escolha: 70 % mesmo conceito com dificuldade ajustada a *p* (alvo ≈ 70‑80 % de probabilidade de acertar); 30 % **intercalada** com um conceito recente semelhante, para treinar a discriminação ([Brunmair ◐](https://www.psychologie.uni-wuerzburg.de/fileadmin/06020400/2019/Brunmair_Richter_in_press__2019_META-ANALYSIS_OF_INTERLEAVED_LEARNING.pdf), [Rohrer ◐](https://ies.ed.gov/ncee/wwc/Study/88770)). Resposta por toque (múltipla escolha) ou voz. Sem pontos, sem "streak".
- **Randomização para medir:** ver §6.2, em que 10 % das ofertas são atribuídas aleatoriamente, mesmo contra a previsão do modelo, para evitar viés de seleção.
- **Verificação durante a explicação:** no máximo **uma**, só em `learning` e modo guiado, por toque. Opcional, nunca bloqueia. A autoexplicação tem g = 0,55 ([Bisra ◐](https://www.Gwern.net/doc/psychology/spaced-repetition/2018-bisra.pdf)), mas a evidência em exemplos resolvidos de matemática é mista: A/B antes de generalizar.

### 4.6 Voz, ritmo e comprimento

- **Voz como canal adaptativo.** Ligada por defeito em `new` se o aluno a usa; desligada em `fluent`. A narração + imagem tem vantagem pequena sobre texto + imagem e é moderada pelo ritmo ([Wang et al. 2016 ◐](https://journal.psych.ac.cn/adps/EN/Y2016/V24/I3/335)); logo, **testar**, não assumir.
- **Não ler o que está no ecrã** (princípio de redundância, ○ por verificar): a voz diz o *porquê*, o ecrã mostra o *quê* (traços, fórmulas).
- **Ritmo:** velocidade −10 % depois de ≥ 2 repetições do mesmo trecho; frases mais curtas se o aluno interrompe a voz ≥ 2 vezes na semana. Controlo do aluno > automatismo (instrução permanente "mais devagar").
- **Comprimento:** vídeos curtos e informais retêm mais ([Guo, Kim & Rubin 2014 ✔](https://dspace.mit.edu/handle/1721.1/90413)). Alvo inicial: ≤ 90 s de voz por explicação, ≤ 60 s em `fluent`. **Custo:** voz ≈ 20‑40 USD por milhão de caracteres (`pricing.ts` do PR #44); cortar caracteres é cortar custo.

### 4.7 Dois modos, inferidos e reversíveis

| | **Véspera de exame** ("cramming") | **Aprender a longo prazo** |
|---|---|---|
| **Sinais** | PDF de exame/ficha aberto; muitas perguntas seguidas (>8 em 40 min); data de exame próxima se o utilizador a definiu nas Definições; instrução "só a resposta" | Perguntas espaçadas, de vários tipos, em dias distintos |
| **Plano** | `maxSteps` menor, ideia‑chave + resultado, dica‑primeiro mas "Mostra‑me" já sugerido, sem pergunta de verificação, sem *fading* a avançar | Estrutura completa conforme estado, *fading* entre encontros, pergunta parecida oferecida (≤ 1 em 5) |
| **Honestidade** | Cramming é útil a curto prazo e pior a longo prazo. Não impedimos; não fingimos que é ensino | — |

**Reversibilidade sem menu:** uma instrução falada ("explica-me melhor", "só a resposta") muda o modo na hora e fica como instrução permanente se repetida.

---

## 5. Armazenamento, sincronização e custo

### 5.1 Divisão dispositivo / servidor

| Dado | Onde vive | Porquê |
|---|---|---|
| Estados Beta por conceito, parâmetros de estilo, instruções, últimos conceitos | **Dispositivo** (SwiftData/SQLite em Application Support; **fonte de verdade**) | Privacidade, zero latência, zero custo |
| Eventos agregados (≤ 90 dias) | Dispositivo | Para recalcular o modelo |
| **Cópia entre dispositivos** do perfil | **Servidor, cifrada de ponta a ponta** (`learner_profile_blob`, 2‑10 KB) com chave no Keychain (partilhada via Keychain do iCloud). O servidor não consegue ler | Mac + outro dispositivo sem criar um perfil legível no servidor |
| **Eventos pseudónimos** (planos usados + contagens, sem texto) | Servidor, **só com consentimento** | A/B, calibração e melhoria do produto |
| Taxonomia de conceitos (referência) | Servidor, pública (sem dados pessoais) | Normalização e pré‑requisitos |
| Faturação e consumo | Já existe (`usage_ledger`) | Obrigação legal e custos |

O *backend* (PR #44: Cloudflare Workers + Neon, *drizzle*, `users`, `devices`, `sessions`, `subscriptions`, `usage_ledger`) já tem a base. As tabelas abaixo são **novas migrações**, seguindo o estilo de `0001_init.sql`.

### 5.2 Esquema Postgres (proposta)

```sql
-- 0002_brain.sql
-- Nada aqui guarda texto de perguntas, respostas ou ficheiros.

-- Referência pública: taxonomia canónica de conceitos.
CREATE TABLE concepts (
  id text PRIMARY KEY,                  -- 'multivariable-calculus/gradient'
  area text NOT NULL,                   -- 'math' | 'physicsChemistry' | ... (igual a routing.ts)
  parent_id text REFERENCES concepts (id),
  name_en text NOT NULL,
  name_pt text,
  status text NOT NULL DEFAULT 'curated', -- 'curated' | 'candidate'
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE concept_prereqs (
  concept_id text NOT NULL REFERENCES concepts (id),
  prereq_id  text NOT NULL REFERENCES concepts (id),
  PRIMARY KEY (concept_id, prereq_id)
);

CREATE TABLE concept_aliases (
  alias text PRIMARY KEY,               -- 'regra da cadeia', 'chain rule'
  concept_id text NOT NULL REFERENCES concepts (id)
);

-- Cópia cifrada do perfil (o servidor nunca vê o conteúdo).
CREATE TABLE learner_profile_blob (
  user_id uuid PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
  schema_version integer NOT NULL,
  ciphertext bytea NOT NULL,            -- AES-GCM; chave só nos dispositivos
  updated_at timestamptz NOT NULL DEFAULT now(),
  updated_by_device uuid REFERENCES devices (id)
);

-- Consentimentos, por finalidade e versão do texto.
CREATE TABLE consents (
  user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  purpose text NOT NULL,                -- 'profile_sync' | 'product_analytics' | 'experiments'
  granted boolean NOT NULL,
  text_version text NOT NULL,
  decided_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, purpose, decided_at)
);

-- Eventos pseudónimos (só com 'product_analytics'). pseudo_id roda a cada 90 dias
-- e NÃO é users.id; a tabela de correspondência não existe no servidor.
CREATE TABLE explain_events (
  id uuid PRIMARY KEY,
  pseudo_id uuid NOT NULL,
  request_id text,                      -- liga ao usage_ledger só para custo agregado
  area text NOT NULL,
  concept_id text REFERENCES concepts (id),
  kind text NOT NULL,                   -- exercise | formula | text | code | proof
  concept_state text NOT NULL,          -- new | learning | fluent | rusty
  plan jsonb NOT NULL,                  -- o ExplanationPlan (sem âncoras com texto)
  arm text,                             -- braço da experiência
  signals jsonb NOT NULL,               -- só contagens e buckets
  followup_offered boolean NOT NULL DEFAULT false,
  followup_correct boolean,             -- verdade de terreno quando existe
  created_at timestamptz NOT NULL DEFAULT now()
) PARTITION BY RANGE (created_at);      -- partições mensais; expiram aos 180 dias

CREATE INDEX explain_events_concept ON explain_events (concept_id, created_at);
CREATE INDEX explain_events_arm ON explain_events (arm, created_at);

CREATE TABLE experiments (
  key text PRIMARY KEY,
  arms jsonb NOT NULL,                  -- {"control":0.4,"rules":0.3,"bandit":0.3}
  holdout_pct numeric NOT NULL DEFAULT 10,
  started_at timestamptz NOT NULL DEFAULT now(),
  ended_at timestamptz
);
-- A atribuição é determinística: hash(pseudo_id || experiment_key). Não há tabela de atribuições.
```

**Notas:**
- `ON DELETE CASCADE` em `users` garante apagamento do perfil e dos consentimentos. `explain_events` não está ligada a `users`; apaga‑se rodando/descartando o `pseudo_id` e deixando expirar (RGPD: retenção limitada, §7).
- Candidatos a conceito (`status='candidate'`) só passam a `curated` com ≥ *k* utilizadores distintos (*k* ≥ 20) e revisão manual.
- `pgvector` (Neon suporta) só se a normalização por embeddings no servidor vier a justificar‑se; no início fica no dispositivo.

### 5.3 Fluxo de um pedido

1. Clique → a app lê o estado local, calcula o `ExplanationPlan` (determinístico, <5 ms).
2. Pedido ao *backend* (como hoje) com o plano no *prompt*. **Sem identificadores do aluno** no corpo enviado ao modelo.
3. Resposta em JSON de passos + `meta`. A app valida contra o plano, anima, regista sinais localmente.
4. Atualização do modelo no dispositivo (sem LLM). Opcional: evento pseudónimo para o servidor. Sincroniza o *blob* cifrado ao fim de uma sessão ou 1×/dia.

### 5.4 Custo por utilizador

**Pressupostos (a confirmar antes de decidir):** preços de lista aproximados por milhão de *tokens*: Haiku 1 USD entrada / 5 USD saída; Sonnet 3 / 15; Gemini Flash 0,3 / 2,5; voz 20 USD por milhão de caracteres (`pricing.ts` do PR #44). Custo de referência por pergunta (do `docs/plano-v2.md`): 0,1‑0,5 ¢ só texto; 1,4‑3 ¢ com figura. Uso: 200 perguntas/mês num utilizador ativo.

| Componente | Cálculo | Custo |
|---|---|---|
| Plano injetado no *prompt* | ≈ 250 *tokens* × 1 USD/M (Haiku) = 0,025 ¢; × 3 USD/M (Sonnet) = 0,075 ¢ | **0,03‑0,08 ¢ por pergunta** (≈ 5‑25 % do custo de texto) |
| `meta` extra na resposta | ≈ 60 *tokens* × 5 USD/M = 0,03 ¢ | ≈ 0,03 ¢ |
| Atualização do modelo | no dispositivo | 0 |
| (Fase 4) destilação de notas por LLM | 1 chamada Haiku (2 k entrada + 400 saída ≈ 0,4 ¢) por 20 perguntas | ≈ 0,02 ¢ por pergunta |
| Armazenamento Neon | 200 eventos × ≈ 400 B ≈ 80 KB/mês; *blob* ≤ 10 KB | desprezável (<0,001 USD/mês) |
| **Total do cérebro** | 200 × (0,03‑0,08 + 0,03 [+ 0,02]) ¢ | **≈ 0,1‑0,3 USD/mês por utilizador ativo** |
| **Poupança em voz** | Hoje: 200 × 700 car. × 20 USD/M = 2,80 USD. Com voz em ~50 % das explicações e 450 car.: 100 × 450 × 20 USD/M = 0,90 USD | **≈ −1,9 USD/mês** |

O cérebro **paga‑se a si próprio** se a política de voz for aplicada. Contra 20 EUR/mês, o custo marginal é < 1 %. A estimativa de voz assume ElevenLabs Flash/Turbo; o preço de modelos "premium" é o dobro.

---

## 6. Métricas e testes A/B

### 6.1 O que é "ganho de aprendizagem" aqui

Não temos exame. Temos três famílias de medidas, da mais forte para a mais fraca:

1. **Verdade de terreno:** acerto na pergunta parecida (sem dica, 1.ª tentativa), após 0 min, 1 dia, 7 dias.
2. **Independência ao longo do tempo:** para um mesmo conceito, queda da razão (dicas + "Mostra‑me") / perguntas; subida de `fluent` confirmado por acertos.
3. **Proxies comportamentais:** re‑pergunta em 24 h, "explica mais", `expandRate`, tempo até ao fecho, repetições.

Mais, para **dano**: índice de uso abusivo (perguntas só‑resultado), queda de acerto nas parecidas **depois** de semanas de uso (o sinal do PNAS: bons números durante, maus depois).

### 6.2 Desenho experimental

| Braço | Descrição |
|---|---|
| **A: sem memória** | Plano por defeito da população (a mesma boa explicação para todos) |
| **B: regras** | Cérebro com regras da §4.1‑4.2, sem *bandit* |
| **C: regras + bandido** | B + estimativa de estilo |
| **H: *holdout* 10 %** | Permanente em A, para medir o efeito de longo prazo |

- **Unidade de randomização:** utilizador (hash determinístico do `pseudo_id`).
- **Ofertas de pergunta parecida:** 10 % atribuídas ao acaso, para estimar o efeito causal sem viés de seleção (quem aceita é quem já sabe mais). Análise com intenção de tratar.
- **Dimensão da amostra (ex.):** diferença de 5 pontos percentuais num desfecho binário com base 50 %, 80 % de potência, α = 0,05 ⇒ ≈ 1 570 utilizadores **por braço** (2 × (1,96+0,84)² × 0,25 / 0,05²). Em fase inicial, com poucos utilizadores: **cruzado intra‑utilizador** (planos alternados em conceitos comparáveis), análise Bayesiana sequencial e **estudo piloto** com uma turma/universidade (n ≈ 60, pré/pós‑teste num tópico de Cálculo 3, desenho cruzado como o de Harvard, [Kestin ◐](https://scale.stanford.edu/ai/repository/ai-tutoring-outperforms-class-active-learning-rct-introducing-novel-research-based)).
- **Testes de uma variável (cada um com a sua hipótese):**
  1. voz+traços vs texto+traços (§4.6);
  2. comprimento (60 s vs 90 s vs 120 s);
  3. *fading* entre encontros vs. sem *fading*;
  4. colapsar passos de rotina em `fluent` vs mostrar tudo;
  5. analogias internas vs. sem;
  6. verificação por toque vs. nada;
  7. resultado final a pedido vs inline, em `learning`.

### 6.3 *Guardrails* (parar a experiência se)

- Acerto nas parecidas **pior** que no controlo em > 3 pontos com IC 95 %;
- subida do índice de uso abusivo;
- custo/utilizador > +15 %;
- >2 % de explicações a falhar a validação do plano.

### 6.4 Avaliação *offline* do modelo do aluno

Previsão da re‑pergunta e da resposta à parecida: *log‑loss*, Brier e curva de calibração, contra *baselines* (taxa global; só dificuldade). Se o modelo não bate *baselines* simples, o cérebro não está a ver nada útil e as regras ficam só com o nível declarado.

### 6.5 Métrica a evitar como objetivo

Satisfação (estrelas, NPS, tempo de uso) pode **subir** quando a aprendizagem desce ([Deslauriers ✔](https://pubmed.ncbi.nlm.nih.gov/31484770/); [Lehmann ◐](https://arxiv.org/pdf/2409.09047)). Acompanha‑se como *guardrail* de produto, não como alvo de otimização.

---

## 7. Privacidade e RGPD

### 7.1 Princípios aplicados

| Princípio / artigo | Medida |
|---|---|
| Minimização (art. 5.º, n.º 1, al. c) | Só *slugs* de conceito e contagens. **Nunca** texto de perguntas, imagens, nomes, nem o conteúdo das respostas do aluno, fora do dispositivo |
| Limitação da conservação (art. 5.º, n.º 1, al. e) | Eventos brutos no dispositivo 90 dias; `explain_events` 180 dias, depois agregados anónimos. Perfil: até apagar a conta ou "Esquecer tudo" |
| Proteção desde a conceção (art. 25.º) | Perfil no dispositivo, cópia cifrada E2E; `pseudo_id` rotativo; análise desligada por defeito |
| Transparência e direitos (arts. 13.º‑22.º) | Página "O que a LearnLayer sabe de ti": ver, corrigir, apagar, exportar |
| Base legal | Perfil local para executar o serviço (art. 6.º, n.º 1, al. b), porque a personalização é a funcionalidade; **análise e experiências: consentimento separado** (al. a), revogável |
| Menores (art. 8.º) | Em Portugal, 13 anos é a idade de consentimento digital (art. 16.º da Lei 58/2019, só confirmado por fontes secundárias e a Deliberação 2019/494 da CNPD tem de ser consultada; [Legiscope ◐](https://www.legiscope.com/blog/lei-58-2019-execucao-rgpd.html)). Abaixo de 13: consentimento parental e **análise desligada**. Entre 13 e 18: linguagem simples e sem perfil publicitário |
| AIPD (art. 35.º) | **Fazer uma antes do lançamento**: tratamento sistemático de dados de menores com perfis |
| Subcontratantes (art. 28.º) | Cloudflare, Neon, OpenRouter e fornecedores de modelos, voz, pagamentos: DPA, locais de tratamento, cláusulas contratuais-tipo/DPF. Pedir a OpenRouter/fornecedores **sem retenção nem treino com dados** (opção de encaminhamento por política de dados; **a confirmar a sintaxe e a garantia por fornecedor**) |

### 7.2 Dados na pergunta

O texto selecionado pode conter dados pessoais (nome numa ficha, e‑mail em código). O pedido ao modelo é necessário para o serviço, mas **não se guarda no servidor** e o cérebro só extrai `concepts`. Registar no AIPD e na política de privacidade.

### 7.3 AI Act (verificar com advogado)

- **Proibido:** inferir emoções em contexto educativo (art. 5.º, n.º 1, al. f; em vigor desde 2 de fevereiro de 2025, [FPF ◐](https://fpf.org/blog/red-lines-under-eu-ai-act-unpacking-the-prohibition-of-emotion-recognition-in-the-workplace-and-education-institutions/)). Por isso o desenho **só usa comportamento observável** e nunca "frustração", "tédio" ou análise de voz/cara/escrita.
- **Alto risco?** O anexo III prevê sistemas de IA "destinados a avaliar resultados de aprendizagem, nomeadamente quando usados para orientar o processo de aprendizagem" (fonte secundária, [regulations.ai ◐](https://regulations.ai/use-cases/education)). Um modelo que estima o domínio para decidir a explicação pode cair aqui. **Pergunta para jurídico:** o cérebro, sem notas nem decisões sobre o aluno, é "avaliação de resultados de aprendizagem"? Prazos de aplicação: não confirmados (uma fonte aponta dezembro de 2027; verificar no texto oficial).
- **Mitigação já no desenho:** nenhuma decisão automática com efeitos jurídicos (art. 22.º RGPD); transparência visível; correção pelo utilizador.

### 7.4 Segurança

- Chave do *blob* no Keychain (nunca no repositório, `CLAUDE.md`).
- Sem chaves nem segredos neste documento ou na migração. Segredos do *backend* continuam em `.dev.vars`/Wrangler secrets.

---

## 8. Plano de implementação por fases

Cada fase deixa a app a funcionar e tem um critério de saída medível. Nenhuma toca na animação ou na voz sem motivo.

### Fase 0: Limpeza e instrumentação (1‑2 semanas)
- Após D1/D2: retirar Hoje, Revisões, Disciplinas, WeakSpots e mapa Cérebro da navegação e do notch; migrar `study.json`; apagar lógica de vencimento.
- `LearnerStore` local (SwiftData/SQLite): estados Beta por conceito, eventos agregados.
- Pedir `meta` (`concepts`, `prereqs`, `difficulty`, `kind`, `gradedLike`) no JSON atual; normalizar *slugs* com `NLEmbedding`.
- Registar os sinais da §3.2‑B (sem mudar comportamento).
- **Saída:** 100 % dos pedidos devolvem `meta` válido; testes unitários da atualização Beta; a app não perde funcionalidades de explicação.

### Fase 1: Cérebro por regras (2‑3 semanas)
- `ExplanationPlanner` determinístico (§3.5, §4.1) + validação de saída (§3.5).
- Colapso de passos de rotina; resultado final a pedido; `hintFirst`; política de voz/texto/comprimento.
- Deteção de uso abusivo e do modo "véspera".
- Página "O que a LearnLayer sabe de ti" + "Recentes" + instruções permanentes por voz.
- **Saída:** em testes internos com 30‑50 perguntas reais (o conjunto do `plano-v2`), o plano reduz *tokens*/caracteres de voz ≥ 20 % sem subir "explica mais" > 5 pontos; zero resolução completa imediata em exercícios.

### Fase 2: Sincronização e experimentação (2‑3 semanas)
- Migração `0002_brain.sql`; `learner_profile_blob` cifrado; consentimentos; `explain_events` pseudónimos; atribuição determinística.
- AIPD concluída; texto de consentimento em pt‑PT e EN.
- **Saída:** apagar conta apaga o perfil; sem texto de perguntas nos registos (auditoria automática por *grep* e teste); painel de experiências com A/B/H.

### Fase 3: "Experimenta uma parecida" + calibração (3‑4 semanas)
- Gerador de pergunta parecida (mesmo modelo, uma chamada, verificada), com intercalamento 30 %.
- Verdade de terreno alimenta o modelo; calibração dos pesos da tabela §3.4.
- **Saída:** estimativa de calibração (Brier) melhor que *baseline*; 10 % de ofertas aleatórias a funcionar.

### Fase 4: Bandido e experiências de conteúdo (contínuo)
- Thompson contextual com *prior* hierárquico; testes 1‑7 da §6.2; estudo piloto universitário.
- (Opcional) destilação de notas por LLM; taxonomia multi‑área; mercado EN.
- **Saída:** pelo menos um braço superior ao controlo no desfecho de verdade de terreno, sem violar os *guardrails* (§6.3).

---

## 9. Riscos e perguntas em aberto

| Risco | Mitigação |
|---|---|
| O sinal implícito é demasiado ruidoso para personalizar bem | A Fase 3 mede-o; se não bater *baselines*, ficamos com o nível declarado + `expandRate` |
| O cérebro fixa o aluno num nível baixo (profecia autorrealizável) | Exploração no *bandit* + *fading* reversível + página para corrigir |
| Colapsar passos esconde algo de que o aluno precisa | "Colapsar, não omitir" (um toque abre); `expandRate` alto reduz o colapso |
| Alucinação em explicações | Verificação já existente; autoconsistência reduziu falhas de 32 % para ≈ 0 % em álgebra no estudo de Pardos ([✔](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC11125466/)) |
| O piso pedagógico irrita quem tem pressa | Um toque no máximo; pedido explícito ultrapassa-o; medir cancelamentos |
| Conflito com decisões atuais do `CLAUDE.md` | D1‑D4 antes de começar; atualizar o `CLAUDE.md` depois |
| A taxonomia de conceitos fragmenta-se | Curadoria + limiar *k* + aliases |
| Classificação como IA de alto risco | Parecer jurídico antes da Fase 2 |

**Perguntas abertas para o fundador:** (1) o onboarding atual já recolhe ano/curso? (2) aceitam o consentimento separado para análise (D4)? (3) queremos "Recentes" no produto ou nem isso? (4) o modo "véspera" deve poder ser forçado por voz ("estou em época de exames")?

---

## Apêndice A: Estado de verificação das citações

**✔ confirmadas nesta sessão (título, autores, revista/DOI):**
Kalyuga, Ayres, Chandler & Sweller 2003, *The expertise reversal effect*, Educational Psychologist 38(1) 23‑31 ([UOW](https://ro.uow.edu.au/edupapers/136)); Kalyuga 2007, *Educ. Psychol. Review* ([DOI 10.1007/s10648-007-9054-3](https://link.springer.com/article/10.1007%2Fs10648-007-9054-3)); Kalyuga & Sweller 2005, *Rapid dynamic assessment of expertise…*, ETR&D ([DOI 10.1007/BF02504800](https://doi.org/10.1007/bf02504800)); Bastani et al. 2025, PNAS 122(26) ([SSRN](https://papers.ssrn.com/abstract=4895486), [IDEAS](https://ideas.repec.org/a/nas/journl/v122y2025pe2422633122.html)); Deslauriers et al. 2019, PNAS 116(39) ([PubMed](https://pubmed.ncbi.nlm.nih.gov/31484770/)); Pashler, McDaniel, Rohrer & Bjork, PSPI 9(3) ([USF](https://digitalcommons.usf.edu/psy_facpub/1765/)); Pardos & Bhandari 2024, PLOS ONE ([DOI 10.1371/journal.pone.0304013](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC11125466/)); De Simone et al. 2025, World Bank WP 11125 ([link](https://openknowledge.worldbank.org/entities/publication/15e1ff08-15ae-4f7a-b2a8-d146e6c113ee/full)); Schroeder, Adesope & Gilbert 2013, JECR 49(1) ([DOI 10.2190/EC.49.1.a](https://rex.libraries.wsu.edu/esploro/outputs/journalArticle/How-Effective-are-Pedagogical-Agents-for/99900601056901842)); Wilson et al. 2016 ([arXiv](https://arxiv.org/pdf/1604.02336)); Gervet et al., JEDM ([link](https://jedm.educationaldatamining.org/index.php/JEDM/article/download/451/123)); Clement, Roy, Oudeyer & Lopes 2015, JEDM 7(2) ([link](https://jedm.educationaldatamining.org/index.php/JEDM/article/view/111)); Guo, Kim & Rubin 2014, L@S ([DOI 10.1145/2556325.2566239](https://dspace.mit.edu/handle/1721.1/90413)); Kim et al. 2014, L@S ([DOI 10.1145/2556325.2566237](https://iis.seas.harvard.edu/papers/kim14video.pdf)).

**◐ confirmadas por fontes secundárias ou com números discordantes:**
Kestin et al. 2025, Sci. Reports 15, 17458 (resumo; tamanho de efeito não lido); Barbieri et al. 2023, *Educ. Psychol. Review* 35(1) 11 (g = 0,48 em resumos; outro texto dá 18 percentis, um *poster* anterior g = 0,43); Renkl & Atkinson 2003, *Educ. Psychologist* 38(1) 15‑22 (os resultados dão 1‑22); Koedinger & Aleven 2007, *Educ. Psychol. Review* 19(3) 239‑264; Baker, Corbett, Koedinger & Wagner 2004, CHI; Aleven et al. 2006, IJAIED 16, 101‑128 (citação confirmada, conteúdo não); Kulik & Fletcher 2016, *Rev. Educ. Research* 86(1) (mediana 0,66); VanLehn 2011, *Educ. Psychologist* (os resumos discordam entre si nas diferenças entre granularidades; usei só 0,79/0,76); Nickow, Oreopoulos & Quan (0,37 no WP, 0,288 na versão publicada de 2023); Wang, Ribeiro, Robinson, Loeb & Demszky 2024, *Tutor CoPilot* (número de tutores e mensagens varia entre versões); Lehmann, Cornelius & Sting (arXiv 2409.09047, v2 de 2025); Fan et al. 2024 (BJET online, arXiv 2412.09315); Bisra et al. 2018, *Educ. Psychol. Review* 30(3) 703‑725 (g = 0,55); Rowland 2014, Psychol. Bulletin 140(6) 1432‑1463 (g ≈ 0,50 de fonte secundária); Brunmair & Richter 2019 (valores do manuscrito aceite; a versão final pode diferir); Rohrer, Dedrick, Hartwig & Cheung 2020, JEP 112(1) 40‑52 (d = 0,83 em resumos e WWC); Sinha & Kapur 2021 (só imprensa); Walkington 2013 (revista por confirmar; resultado por resumo EdSurge) e Walkington & Bernacki, IJAIED 29, 58‑88 (ano indexado 2018); Wang, Xie & Li 2016, *Advances in Psychological Science* (d ≈ 0,24/0,25) e Ginns 2005, *Learn. & Instruction* 15(4) 313‑331 (efeitos não verificados); Lei 58/2019 art. 16.º; AI Act art. 5.º/anexo III (comentários, não o texto legal).

**○ citadas de memória, a verificar antes de qualquer uso externo:**
Kalyuga & Sweller 2004, *Measuring knowledge to optimize cognitive load factors during instruction*, JEP 96, 558‑568 (a pesquisa confirmou a referência bibliográfica, não o DOI); Corbett & Anderson 1995 (BKT); Piech et al. 2015 (DKT); Koriat & Bjork 2005; Bjork & Bjork (dificuldades desejáveis); Bloom 1984 (2‑sigma) e a crítica de von Hippel; Mayer (princípios de voz, redundância, segmentação, personalização); Adesope & Nesbit 2012; FSRS (Ye et al.) e SM‑2; hábito e motivação (não pesquisados; fora do âmbito pelo produto); Sinha & Kapur DOI.

**Antes de citar este documento fora da equipa:** ler o artigo original de cada ◐ para os números, e pesquisar os ○ que se mantiverem na argumentação.

## Apêndice B: Ligações ao código existente (só leitura; sem alterações)

- `LearnLayer/AI/ExplanationPrompt.swift`: bloco "What the student studied recently" é substituído pelo `ExplanationPlan`.
- `LearnLayer/Problems/ProblemPrompt.swift`: já pede `topic` e `followUps`; acrescentar `meta`.
- `LearnLayer/Study/StudyStore.swift`, `ReviewCard.swift`, `TodayOverviewView.swift`, `WeakSpotsView.swift`: a retirar (D1).
- `LearnLayer/App/HomeRoute.swift`: `today, topics, brain, reviews` a retirar; acrescentar "Recentes".
- `LearnLayer/Brain/*`: protótipo (PR #37) a arquivar.
- `LearnLayer/Problems/ModelRouting.swift` e `backend/src/routing.ts` (PR #44): o encaminhamento por área mantém‑se; o plano acrescenta `depth`/`channel`, que podem influenciar o modelo escolhido (p. ex. `fluent` em matemática pode ir para um modelo mais barato).
- `backend/src/pricing.ts` (PR #44): reservas por chamada (Sonnet 0,04 USD, Gemini 0,02, Haiku 0,003) e preço de voz (20/40 USD por milhão de caracteres) usados na §5.4.
