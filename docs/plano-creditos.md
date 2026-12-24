# Plano: créditos por custo de API (EUR + USD)

> **Atualização (2026-12-23):** o Plus passou a **23 / 230** (EUR e USD). O Pro mantém-se. As contas abaixo usam os preços antigos.

> **Atualização (2026-12-05):** o Plus anual ficou a **€190 / $190** (19000 cêntimos), igual aos preços ativos na Paddle. Onde abaixo se fala em €192 é a proposta antiga.


Estado: **proposta, à espera de aprovação.** Nada foi implementado.
Data: 7 nov 2026. Ramo previsto: `feat/credits`.

## 1. Decisões

| Decisão | Valor |
|---|---|
| Unidade | **1 crédito = $0,01 de custo real de API** (10 000 USD micros) |
| O que se cobra | O custo real de cada chamada, como já está no `usage_ledger`. Chamadas falhadas não contam (já é assim). |
| Janelas | Mês, semana e dia, como no Claude. Bloqueia a primeira janela que se esgotar. |
| Faturação por defeito | **Anual**, com 20% de desconto, a mostrar o preço mensal equivalente |
| Impostos | **Por fora**: o preço mostrado não inclui IVA nem sales tax, que se somam no checkout (como no Claude) |
| Moedas | EUR na zona euro, USD no resto do mundo (inclui EUA) |
| Mostrar créditos | Nunca na pílula do notch. Nas Definições, só uma barra: a janela mais perto de acabar, com a hora de reposição. |

## 2. Planos e limites

| | Free | Plus | Pro |
|---|---|---|---|
| Créditos / mês | 30 | **700** | **1600** |
| Créditos / semana | — | 250 | 560 |
| Créditos / dia | 10 | 120 | 280 |
| Custo de API máximo / mês | $0,30 | $7 | $16 |
| `monthlyCostLimitUsdMicros` | 300_000 | 7_000_000 | 16_000_000 |
| `weeklyCostLimitUsdMicros` | — | 2_500_000 | 5_600_000 |
| `dailyCostLimitUsdMicros` | 100_000 | 1_200_000 | 2_800_000 |
| Modelos | Haiku, Gemini, DeepSeek | + Sonnet | + Sonnet |
| Voz | Flash | Turbo + Flash | Turbo + Flash |

Quanto rende (com base nos logs: explicação típica de matemática ≈ 0,5–2 créditos; pesada com figuras, Sonnet, voz ou 3D ≈ 8–15):

- Free: 15–30 explicações de matemática por mês.
- Plus: 350–700 típicas, ou 45–85 pesadas.
- Pro: 800–1600 típicas, ou 100–200 pesadas.

A semana vale cerca de ⅓ do mês: uma semana de exames cabe, um mês inteiro numa semana não.
O dia trava loops e abusos, e um aluno normal não chega lá.

## 3. Preços

### Tabela

| | EUR mensal | EUR anual | USD mensal | USD anual |
|---|---|---|---|---|
| Free | €0 | €0 | $0 | $0 |
| Plus | €20 | **€192** (= €16/mês) | $20 | **$192** (= $16/mês) |
| Pro | €50 | **€480** (= €40/mês) | $50 | **$480** (= $40/mês) |

Todos **sem impostos**. Exemplo em Portugal (23%): Plus anual = €192 + €44,16 = €236,16.
Nos EUA, o sales tax depende do estado (muitos não cobram em SaaS), e a Paddle trata disso.

Mudança face ao atual: Plus anual de €190 para €192. O Pro anual já está nos €480.

### Margem no pior caso (aluno gasta o limite todo)

Taxa da Paddle de 5% + 0,50. Câmbio €1 ≈ $1,08. Valores aproximados.

| | USD: receita/mês | API máx. | Peso | EUR: receita/mês | Peso |
|---|---|---|---|---|---|
| Plus mensal | $18,50 | $7 | 38% | ~$20,0 | 35% |
| Plus anual | $15,16 | $7 | 46% | ~$16,4 | 43% |
| Pro mensal | $47,00 | $16 | 34% | ~$50,8 | 32% |
| Pro anual | $37,96 | $16 | 42% | ~$41,0 | 39% |

O pior caso é o Plus anual em USD (46%). O uso normal deve ficar muito abaixo do limite, mas **isto ainda não está medido** (ver a secção 9).

### Riscos

- **Mostrar preços sem IVA na UE.** A Diretiva 98/6/CE (em Portugal, o DL 138/90) pede o preço final aos consumidores. A Anthropic e a OpenAI mostram sem IVA, mas uma empresa portuguesa está mais exposta. Para mitigar: "IVA não incluído" sempre visível ao lado do preço, e o total com IVA mostrado antes de pagar. **Confirmar com um contabilista ou com o suporte da Paddle antes de passar a live.**
- **Câmbio.** Os limites estão em USD e parte da receita em EUR. Se o euro cair 10%, perde-se cerca de 4 pontos de margem. Rever os preços se o euro descer abaixo de $1,00.

## 4. Backend (`backend/`)

### 4.1 `src/config.ts`
- Trocar `currency: "EUR"` e `monthlyPriceCents` / `yearlyPriceCents` por preços por moeda:
  `prices: { EUR: { month: 2000, year: 19200 }, USD: { month: 2000, year: 19200 } }`.
- Trocar `dailyRequestLimit` / `monthlyRequestLimit` por `dailyCostLimitUsdMicros`, `weeklyCostLimitUsdMicros` e `monthlyCostLimitUsdMicros` (valores da secção 2). Free sem limite semanal = `null`.
- Manter um teto alto de pedidos como rede contra abusos (`dailyRequestBackstop`: 300 Free, 2000 pagos). Não aparece na interface.
- `spendKillMicros`: de $50 para **$150** por mês. Alerta (`alert`) aos 60%.
- Todas as variáveis com nomes `*_COST_MICROS` no `Env`, para se poderem afinar sem deploy de código.

### 4.2 `src/db/postgres.ts`, `memory.ts`, `repo.ts`: `reserveUsage`
- Na mesma query: somar o custo de hoje (`dayStart`), desta semana (`weekStart`, segunda-feira 00:00 UTC) e deste mês.
- Ordem dos códigos: `quota_daily` → `quota_weekly` → `quota_monthly`. Desaparece o `quota_cost` como código separado: todos passam a ser de custo.
- **Não cortar a meio de uma explicação.** A app manda `x-learnlayer-continuation: 1` nas chamadas que fazem parte de uma explicação já começada (resolução depois da pista, mascote, voz). Essas chamadas passam até **110%** do limite. Uma explicação nova é bloqueada nos 100%.
- `usageTotals` devolve as três somas. O índice `usage_ledger_user_created` já serve estas queries, por isso não é preciso migração.
- Free continua com quota por mailbox (`perMailbox`), o que trava a criação de contas com aliases.

### 4.3 `src/proxy.ts`
- `quotaCode` e `quotaMessage`: mensagens novas, cada uma com a hora de reposição. Os textos ficam no servidor. A app mostra a sua própria versão traduzida a partir do código.
- O resto (estimativa, reserva, `settle`, apagar a reserva se houver erro do provider) mantém-se.

### 4.4 `src/app.ts`
- `/v1/plans`: aceita `?currency=EUR|USD`. Por defeito, escolhe a moeda pelo `cf-ipcountry` (zona euro → EUR, resto → USD). Devolve `taxIncluded: false`.
- `accountPayload.usage`: `{ daily, weekly, monthly }`, cada um com `usedUsdMicros`, `limitUsdMicros` e `resetsAt`. Manter os campos antigos durante uma versão, para as apps já instaladas não partirem.

### 4.5 `src/paddle.ts` e o painel da Paddle
- Um preço por plano e intervalo, com `unit_price` em USD, `unit_price_overrides` em EUR para os países da zona euro, e `tax_mode: "external"` (impostos por fora).
- Plus anual: novo preço de €192/$192. Se o antigo de €190 estiver em uso, arquivá-lo.
- `priceFor` e `planForPrice` continuam a ler os ids de preço do `Env`. Não há ids novos por moeda, porque o override fica dentro do mesmo preço.
- Hoje é tudo sandbox (os hosts live são recusados), por isso **não há subscritores para migrar**.

### 4.6 Testes (só os relacionados)
- `test/api.test.ts`: as três janelas, a ordem dos códigos, a margem de 110% nas continuações, a reposição semanal à segunda-feira, a moeda por país.
- `test-pg/postgres-repo.test.ts`: `reserveUsage` com as somas novas e as continuações em simultâneo.

## 5. App Mac (`LearnLayer/`)

- `AI/BackendClient.swift`: `PlanOffer` com `prices`, `currency` e limites em créditos. `AccountUsage` com `daily`/`weekly`/`monthly`. Os campos novos são opcionais, para a app aguentar um servidor antigo.
- `Account/AccountModel.swift`:
  - `PlanDefaults` passa a ter os valores da secção 2.
  - Helper `credits(fromMicros:)` = `ceil(micros / 10_000)`.
  - O banner passa a dizer qual janela acabou e quando repõe.
- `AI/OpenRouterClient.swift`: reconhecer `quota_weekly` (l. ~61–137) e mandar `x-learnlayer-continuation` nas chamadas de uma explicação já começada. O sítio exato decide-se ao implementar: provavelmente o pedido de resolução depois da pista, o `MascotLessonProvider` e o TTS.
- `Settings/PlanSettingsTab.swift`:
  - Cartões com o preço anual mensal por defeito ("€16 / mês, faturado anualmente · IVA não incluído") e um seletor Anual/Mensal.
  - Na zona de uso, **uma só barra**: a janela mais perto de acabar, com "Repõe sexta às 14:00". Nada na pílula do notch.
- `Resources/Localizable.xcstrings`: todos os textos novos em `en`. Nenhum texto escrito diretamente no código.

### Testes Swift (só os relacionados)
`-only-testing:LearnLayerTests/<classe do AccountModel / PlanDefaults>` e a classe do parsing do `BackendClient`. Os nomes exatos confirmam-se ao implementar.

## 6. Landing (`landing/`)

- `src/components/Pricing.astro`:
  - `data-period="annual"` por defeito. O botão Anual aparece primeiro, com a etiqueta "Save 20%" / "Poupa 20%".
  - O preço grande é o mensal equivalente, e por baixo "billed yearly (€192/yr) · tax not included".
- Moeda: usar `Paddle.PricePreview()` (Paddle.js) para mostrar o preço local certo. Se falhar, escolher EUR ou USD pelo `cf-ipcountry`.
- `src/i18n/en.json` e `pt.json`:
  - Trocar "Explanations a month/day" por "Credits a month / week / day", com "≈ N explanations" em texto secundário.
  - Trocar "Prices include tax" por "Tax not included".
- Rever o `CheckoutPage.astro` e o `AccountPage.astro`, que também mostram preços e limites.

## 7. Ordem dos commits (um por funcionalidade, em inglês)

1. `Credits: plan limits are API cost in day, week and month windows`. Backend: config, repo e testes.
2. `Credits: calls that continue an explanation may pass the cap by 10%`. Backend e header.
3. `Credits: plans priced in EUR and USD, tax added at checkout, yearly 20% off`. Config, `/v1/plans` e os ids da Paddle.
4. `Credits: account payload reports day, week and month usage with reset times`.
5. `Credits: Mac app reads credit limits and shows the nearest one in Settings`.
6. `Credits: Mac app marks explanation follow-up calls as continuations`.
7. `Credits: pricing page defaults to yearly, shows credits and local currency`.

Não há push nem merge sem o Dinis pedir.

## 8. Fora desta versão (para depois)

- Pacote de recarga (€10/$10 = 350 créditos). Não fazer pacotes de €5, porque a taxa fixa da Paddle come a margem.
- Passar para o modelo barato aos 100% (Haiku/DeepSeek, sem voz nem 3D) em vez de bloquear.
- Rollover de créditos não usados.
- Licenças para turmas ou universidades.

## 9. Depois de lançar

- Ao fim de 30 dias com alunos reais, medir, por plano, a mediana e o p90 do custo por utilizador por mês, e a percentagem de utilizadores que bate em cada janela.
- Se a mediana ficar abaixo de 30% do limite, os limites podem subir. Se mais de 10% baterem no limite semanal, a semana está demasiado apertada.
- Não usar `~/Library/Application Support/LearnLayer/usage.jsonl` para isto, porque inclui as avaliações (evals).
