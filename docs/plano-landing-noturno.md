# Plano noturno: landing page do LearnLayer

Escrito a 22/10/2026 para o **Grok Bot** executar sozinho durante a noite. Nada disto foi executado ainda.

**Objetivo de manhã:** uma landing page profissional, ao nível da cluely.com, que mostra o produto real (capturas de ecrã inteiro da app a funcionar no Mac) e que não parece feita por IA. Fica num ramo próprio, com relatório, sem publicar nada.

---

## 0. Ponto de partida (o que já existe)

- A landing é um site **Astro** (pt-PT em `/`, EN em `/en/`) na pasta `landing/`. A versão mais recente está no commit `0a6c1ad`, no ramo `origin/cursor/landing-redesign-finish-68f8` ("Finish LearnLayer landing v2"). O ramo `claude/landing-v2-wip` tem a versão anterior, com o layout partido.
- Referências já escritas, que o Grok Bot lê antes de começar: `landing/CLUELY_REFERENCE.md`, `landing/COUNCIL_VERDICT.md`, `landing/PRICING_VERDICT.md`, `landing/SKILLS_USED.md`, `CLAUDE.md`.
- **O problema principal da v2:** os "visuais do produto" são fragmentos HTML desenhados à mão (`data-ui`) que imitam a app. É exatamente o que o Dinis não quer. Esta noite substituem-se por **capturas reais**.
- O Mac do Dinis está no ramo `test/final` com alterações por guardar (`Localizable.xcstrings`, `AGENTS.md`). **Não se mexe nesse ramo nem nessa pasta de trabalho.**

## 1. Papéis

| Quem | Faz | Não faz |
|---|---|---|
| **Grok Bot** (orquestrador) | Corre o ciclo, distribui tarefas, avalia cada versão com honestidade, controla orçamento e horas, escreve o diário, decide quando parar | Não escreve ele próprio o código grande; não aprova o seu próprio trabalho sem o 2.º juiz |
| **Claude** (Claude Code no Mac) | Tarefas de alto nível: direção de arte, estrutura e ordem das secções, texto (copy) pt-PT e EN, lista de capturas a fazer, escolha de quais imagens usar, revisão de cada iteração, refactors grandes do Astro | Tarefas mecânicas pequenas |
| **Conselho** (`llm-council`, via Claude) | Só em dúvidas reais: duas direções de hero, cortar ou manter uma secção, quando o Grok e o Claude discordam na avaliação. **Máximo 3 conselhos por noite** | Decisões triviais |
| **Cursor** (`cursor-agent` em modo headless, no Mac) | Tarefas simples e bem delimitadas: trocar uma imagem, ajustar espaçamentos, corrigir overflow num breakpoint, otimizar imagens, traduzir strings, corrigir um build | Decisões de design |
| **OpenRouter** | Modelos auxiliares: o 2.º juiz (um modelo com visão, diferente do que escreveu), geração de imagem quando inevitável, e as chamadas da própria app durante as capturas | Gerar imagens da interface da app |

**Se o limite de uso do Claude acabar:** o Grok Bot muda para o Claude com créditos (chave da API da Anthropic ou créditos da cloud), regista a hora da troca no diário e continua. Se também não houver créditos, passa as tarefas de alto nível ao conselho via OpenRouter só para decisões, e ao Cursor para execução, e reduz o ritmo (só correções, sem redesenhos).

## 2. Orçamento (paragem automática)

Duas chaves OpenRouter separadas, **cada uma com limite de crédito definido no painel da OpenRouter**. O limite na chave é a travagem real: mesmo que o contador falhe, a OpenRouter recusa o pedido.

| Chave | Limite | Para quê |
|---|---|---|
| `LL_NIGHT_GEN` | **3,00 $** | Imagens geradas, 2.º juiz, texto auxiliar, conselho via OpenRouter se for preciso |
| `LL_NIGHT_APP` | **1,00 $** | A chave que a app LearnLayer usa nas Definições durante as capturas |

Regras:
- Contador em `landing/.night/budget.json`, atualizado depois de cada chamada com o custo real (campo `usage.cost` da resposta ou `GET /api/v1/generation?id=…`). Verificação extra a cada iteração com `GET /api/v1/key` (mostra o gasto da chave).
- A app corre sempre com `-costCap 1.0` (o total fica em `~/Library/Application Support/LearnLayer/cost-ledger.json`).
- Aos **80 %** de cada orçamento, o Grok Bot só gasta no que já está planeado. Aos **100 %**, pára de gerar e de capturar e continua só com código e avaliação local (screenshots do site com Playwright não custam nada).
- Antes de cada geração de imagem, ver o preço por imagem em `/api/v1/models` e escolher o modelo mais barato que passe num teste de qualidade. Máximo 2 tentativas por imagem.
- A chave do Dinis de uso normal da app é trocada pela `LL_NIGHT_APP` à noite e reposta de manhã (fica escrito no relatório).

## 3. Capturas da app (o coração da página)

### O que capturar
Lista final decidida pelo Claude na iteração 1, a partir das funcionalidades reais. Ponto de partida:
1. **Hero:** ecrã inteiro, Safari com um exame nacional aberto (Matemática A 2026), ⌥+clique numa pergunta e o palco da LearnLayer por cima, com a resolução a desenhar-se. Versão em vídeo curto (6 a 10 s, em loop).
2. Pista e "Let me try" numa pergunta de Matemática (pedagogia: não dá logo a resposta).
3. Quadro de sinais verificado pela app.
4. Figura interativa (plano complexo ou vista 3D) a mexer: vídeo curto.
5. Português: texto sublinhado a amarelo e key points (vídeo curto).
6. Física e Química com figura.
7. Pílula no notch com revisões de hoje.
8. Revisões e pontos fracos.

### Como capturar
- **No Mac normal, não no leitor de PDF da app.** Os exames estão abertos no **Safari** (ou na Pré-visualização) e a app é ativada com **⌥+clique** (modo Anywhere). Para automatizar o clique, usar `Tools/AnywhereProbe/` ou `cliclick` (instalar no arranque).
- **Ecrã inteiro** com `screencapture -x` (imagem) e `screencapture -v` ou `ffmpeg -f avfoundation` (vídeo). Vídeos exportados em **MP4/WebM** curtos e leves; GIF só se for mesmo preciso.
- A app **não é recompilada durante a noite** (cada build com assinatura local pode fazer o macOS esquecer as permissões). Faz-se um build Release no arranque, com o Dinis acordado, e usa-se esse.
- Se uma captura sair com erro, resposta errada ou carregamento a meio, deita-se fora. **Nunca se mostra uma resposta errada na landing.** O Claude confirma a resposta com a chave de correção (`.eval/items.json`).
- Primeiro tenta-se a cache da app (respostas já resolvidas não custam nada). Só se paga por perguntas novas.

### Uniformidade entre imagens (fixar uma vez, no arranque)
- Mesmo ecrã e resolução (captura a 2x), **modo claro**, mesmo papel de parede neutro (um tom liso azul-cinza que combine com o `--stage` da página).
- Secretária limpa: ícones escondidos (`defaults write com.apple.finder CreateDesktop false`), Dock escondida, barra de menus só com o essencial, **Não incomodar** ligado, sem notificações.
- Mesma janela do Safari, mesmo tamanho e posição, mesmo zoom do PDF, mesma hora no relógio se possível.
- Na página, todas as capturas recebem o **mesmo tratamento**: o mesmo raio de canto, a mesma sombra suave, o mesmo palco de fundo. Recortes só em proporções fixas (16:10 para ecrã inteiro, 4:3 para detalhes).
- **Proibido:** widgets ou mockups desenhados em HTML/CSS a imitar a app, molduras de MacBook falsas, imagens geradas que mostrem a interface.

### Imagens e vídeos gerados por IA
Só quando não há captura possível (por exemplo, o fundo do hero ou uma textura). O Claude justifica cada uma no diário. Estilo fotográfico e sóbrio, coerente com o céu que já existe (`public/img/sky-*.jpg`). Nada de pessoas inventadas, logótipos de escolas ou testemunhos.

## 4. Ciclo de cada iteração

```
1. Planear    Claude lê a última avaliação e escolhe as 3 a 5 mudanças com mais impacto
2. Executar   Claude faz as grandes; Cursor faz as pequenas (uma tarefa por chamada)
3. Construir  npm run build (tem de passar; se falhar, Cursor corrige, no máximo 2 tentativas)
4. Fotografar Playwright tira a página inteira a 1440, 1024 e 390 px, pt e EN
5. Avaliar    Grok Bot e um 2.º juiz (modelo com visão da OpenRouter) avaliam às cegas,
              lado a lado com capturas da cluely.com, com a rubrica abaixo
6. Guardar    commit no ramo, tag night-iter-N, entrada no diário
7. Decidir    continuar, recuar para a última iteração melhor, ou parar
```

Se uma iteração tiver nota pior do que a anterior, faz-se **rollback** para a melhor tag e tenta-se outra abordagem. Duas descidas seguidas na mesma ideia: abandona-se essa ideia e regista-se porquê.

## 5. Rubrica (cada critério de 1 a 10)

| # | Critério | O que conta como 9+ |
|---|---|---|
| 1 | Mostra o produto real | Cada secção tem uma captura ou vídeo real; percebe-se o que a app faz sem ler texto |
| 2 | Não parece IA | Sem gradientes roxos, sem ícones genéricos em cartões, sem emojis, sem frases ocas ("Unlock your potential"), sem números ou testemunhos inventados, sem secções simétricas repetidas |
| 3 | Uniformidade visual | Todas as imagens parecem tiradas no mesmo dia, no mesmo Mac, com o mesmo tratamento |
| 4 | Tipografia e espaçamento | Ao nível da Cluely: hierarquia clara, ritmo largo entre secções, nada cortado em nenhum tamanho |
| 5 | Texto | pt-PT natural (não brasileiro, não traduzido à letra), frases curtas e concretas; EN igualmente natural |
| 6 | Hero | Em 5 segundos percebe-se "tutor que funciona dentro do teu PDF e mostra passo a passo"; ação visível |
| 7 | Mobile | 390 px sem overflow, imagens legíveis, botões ≥ 44 px |
| 8 | Desempenho | Lighthouse ≥ 90 em desempenho e acessibilidade; imagens em AVIF/WebP, vídeos leves com poster |
| 9 | Coerência com o produto | Respeita o estilo da app (branco/preto + um azul), regras do `COUNCIL_VERDICT.md` (nada de palavras técnicas como tokens ou OpenRouter na página) |

Cada juiz responde também, sem rodeios: **"Se visses esta página sem contexto, dirias que foi feita por IA? Porquê?"**

### Quando parar
O Grok Bot só pára quando **todas** estas condições se cumprem em duas iterações seguidas:
- os dois juízes dão **≥ 8,5 em todos os critérios** e **≥ 9 nos critérios 1, 2 e 3**;
- os dois respondem "não" à pergunta da IA;
- o build passa e não há overflow em nenhum dos 6 screenshots.

Paragens forçadas (o que vier primeiro): **07:30**, os dois orçamentos esgotados e mais de 2 iterações sem melhoria, ou 3 builds seguidos falhados sem correção. Em qualquer caso, a versão final é a **melhor tag**, não a última.

## 6. Diário, checkpoints e segurança

- Tudo num ramo novo `landing/noturno`, criado a partir de `origin/cursor/landing-redesign-finish-68f8`, numa **worktree separada** (`git worktree add /tmp/ll-landing-night landing/noturno`). A pasta principal do Dinis e o `main` não são tocados.
- **Diário** em `landing/.night/log.md`: hora, quem fez o quê, custo, notas dos juízes, decisões e porquê. Capturas de cada iteração em `landing/.night/iter-N/`.
- Push do ramo para o GitHub a cada iteração aprovada (cópia de segurança). **Sem merge, sem publicar o site, sem mexer em DNS ou Cloudflare.**
- Nunca escrever chaves em ficheiros do repositório: ficam em variáveis de ambiente ou no Porta-chaves.
- `caffeinate -dims` durante toda a noite; Mac ligado à corrente.

## 7. Checklist de arranque (o Grok Bot pede tudo isto ANTES de o Dinis ir dormir)

O Grok Bot mostra esta lista, espera que cada linha fique verde e faz um **ensaio de 10 minutos** (uma captura, uma imagem de teste barata, uma chamada ao Cursor, uma ao Claude, um build) antes de dizer "podes ir dormir".

**Permissões do macOS** (Definições do Sistema → Privacidade e segurança):
- [ ] **Gravação de ecrã e áudio do sistema** para: a app do Terminal/processo onde o Grok Bot corre, e a LearnLayer.
- [ ] **Acessibilidade** para: o Terminal/processo do Grok Bot (para simular ⌥+clique), `cliclick` se for usado, e a LearnLayer.
- [ ] **Automação** (controlar o Safari e o System Events) para o processo do Grok Bot.
- [ ] Bateria: impedir suspensão com o ecrã desligado, Mac ligado à corrente.
- [ ] Não incomodar ligado até às 08:00.

**Chaves e contas:**
- [ ] `LL_NIGHT_GEN` (OpenRouter, limite 3 $) e `LL_NIGHT_APP` (OpenRouter, limite 1 $) criadas e com saldo.
- [ ] `LL_NIGHT_APP` colada nas Definições da LearnLayer.
- [ ] Claude Code com sessão iniciada e a funcionar; **chave de reserva** (créditos Claude) disponível para quando o limite acabar.
- [ ] Cursor: `cursor-agent` instalado e com sessão iniciada (ou `CURSOR_API_KEY`).
- [ ] GitHub: permissão de push para `Dinnisz/LearnLayer` a partir do Mac.

**Ambiente:**
- [ ] Node 20+, `npm install` em `landing/` feito, Playwright a funcionar.
- [ ] Build Release da LearnLayer feito e aberto, Anywhere a funcionar com ⌥+clique no Safari.
- [ ] Exames abertos no Safari (`/mnt/project-files/exames/`, cópia local no Mac).
- [ ] Papel de parede, Dock, ícones e modo claro preparados para a uniformidade.

**Decisões já tomadas (o Grok Bot não pergunta isto à noite):** pode criar ramos, commits, tags e fazer push do ramo `landing/noturno`; pode instalar ferramentas de linha de comando (`cliclick`, `ffmpeg`); **não** pode fazer merge, publicar, apagar ramos, nem gastar fora das duas chaves.

## 8. O que o Dinis encontra de manhã

1. **Ramo `landing/noturno`** com a melhor versão (tag `night-best`) e um PR em rascunho para rever.
2. **`landing/.night/RELATORIO.md`**, uma página: antes/depois do hero, notas finais dos juízes por critério, gasto real (X $ de 3 $, Y $ de 1 $), o que ficou por fazer e porquê.
3. **Galeria** `landing/.night/final/`: screenshots da página a 1440 e 390 px, pt e EN, e todas as capturas e vídeos usados, em tamanho original.
4. **Comando para ver no browser:** `cd landing && npm run dev`.
5. Lembrete: repor a chave OpenRouter normal nas Definições da LearnLayer e voltar a mostrar a Dock e os ícones.

## 9. Riscos conhecidos

- **"Grok Bot" não existe neste repositório.** Este plano assume que é um agente que corre no Mac com acesso ao terminal, ao ecrã e às ferramentas acima. Se não conseguir simular ⌥+clique ou gravar o ecrã, as capturas têm de ser feitas antes de o Dinis dormir (são poucas e o resto da noite é só design).
- Respostas da IA na app podem sair erradas numa captura: a verificação com `.eval/items.json` resolve isso, e na dúvida escolhe-se outra pergunta.
- Juízes de IA tendem a ser simpáticos: por isso há dois juízes de famílias diferentes, comparação lado a lado com a Cluely e a pergunta direta "parece IA?".
- Direitos: os exames do IAVE são públicos, mas na landing mostra-se só o necessário da página e sem logótipos em destaque.
