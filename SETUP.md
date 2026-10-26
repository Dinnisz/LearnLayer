# LearnLayer — o que o Dinis tem de criar

O código da API e a integração na app estão neste repositório. **Nada disto foi criado em contas reais:** não há deploy, não há DNS, não há projeto Neon, não há domínio na Resend, não há produto na Paddle e não foi gasto dinheiro. Os sítios abaixo são o que tens de abrir e clicar tu. Segredos ficam no Wrangler ou no Keychain, nunca no git. Não commits de `.dev.vars`, de chaves, nem de `.eval/`.

A app continua a ser só para Mac. O endereço `https://api.learnlayer.app` no código é um marcador: até existir DNS, a app lê `LEARNLAYER_API_BASE`.

## O que já funciona no código

- Worker em `backend/` (TypeScript, Wrangler, Hono): saúde em `GET /health`, planos, código por e-mail, tokens de acesso (15 min) e de atualização (30 dias, rotativos), `GET /v1/me`, proxy com streaming para o OpenRouter em `/v1/chat/completions` e `/v1/audio/speech`.
- O servidor impõe o modelo. No plano grátis nunca sai Sonnet. Haiku, Gemini Flash e Sonnet seguem a área e o plano; o cliente não escolhe um modelo caro no grátis. Cabeçalhos: `X-LearnLayer-Area`, `X-LearnLayer-Route`, `X-LearnLayer-Figure`, `X-LearnLayer-Purpose`.
- Quotas (grátis 8/dia, 40/mês, 0,40 USD; pago 150/dia, 2000/mês, 8 USD), limite por utilizador e por IP, e um interruptor global de gasto (Durable Object `Gatekeeper`). Cada pedido fica no livro de uso (tokens e custo).
- Preços em configuração, não espalhados pelo código: 2000 cêntimos = 20 €/mês. O anual fica fechado até `PAID_YEARLY_CENTS` e `PADDLE_PRICE_YEARLY`.
- Paddle só em sandbox: link de checkout e webhook com assinatura HMAC. Sem chave ou sem preço, o checkout responde `{ "url": null, "stub": true }` e a app não abre um URL morto.
- Postgres (Drizzle + `backend/migrations/0001_init.sql`) via Hyperdrive. Os testes usam um repositório em memória dentro do Miniflare, para não precisarem de uma base paga. Em produção `DB_DRIVER=memory` é recusado.
- Na app: ecrã de código por e-mail, sessão no Keychain (`LearnLayer.Session`), plano e uso em Definições, botão de upgrade, erros de quota sem saltar para um modelo mais caro. Avaliações (`-eval`, `-solve`, e os outros flags em `AIGateway.localKeyFlags`, ou `LEARNLAYER_USE_LOCAL_KEY=1`) continuam a usar a chave local do Keychain (`LearnLayer.OpenRouter`). Uma build de debug sem sessão e sem `LEARNLAYER_API_BASE` também usa essa chave. Uma build de release não envia a chave do utilizador ao OpenRouter.

## O que fica em esboço até teres as contas

- Iniciar sessão com a Apple: `POST /v1/auth/apple` responde 501. Não é preciso para vender.
- Checkout anual: 409 `yearly_unpriced` até existirem o preço em cêntimos e o price id da Paddle.
- Checkout real: só aparece quando `PADDLE_API_KEY` e `PADDLE_PRICE_MONTHLY` estão definidos e o anfitrião é `sandbox-api.paddle.com`.
- O id do Hyperdrive em `backend/wrangler.toml` é `00000000000000000000000000000000`. Substitui-o depois de criares o config.
- Não há deploy. O Worker não está na Cloudflare.

## Custo mensal esperado

Preços públicos de outubro de 2026, em USD, à parte do IVA. Não são uma fatura. A infraestrutura é pequena; o OpenRouter é o custo que importa. O interruptor global vem a **50 USD** (`SPEND_KILL_MICROS=50000000`). Sobe-o antes de haver alunos reais, senão a API pausa cedo. O livro `-costCap` da app (Application Support/LearnLayer/cost-ledger.json) é outro contador, só desta Mac.

Pressupostos da coluna «IA esperada»: 80% no grátis a gastar cerca de 0,08 USD (bem abaixo do teto de 0,40 USD) e 20% no pago a gastar cerca de 3 USD (abaixo do teto de 8 USD). A coluna «IA no teto» é o mesmo mistura se todos esgotarem o teto do plano. Não é uma previsão de uso.

| Alunos | Infra (Workers + Neon + Resend) | IA esperada | IA se todos baterem no teto | Receita ilustrativa, 20% no plano de 20 € |
| --- | --- | --- | --- | --- |
| 100 | ~5 USD | ~66 USD | ~168 USD | 20 × 20 € |
| 1 000 | ~5–10 USD | ~664 USD | ~1 920 USD | 200 × 20 € |
| 10 000 | ~25–30 USD | ~6 640 USD | ~19 200 USD | 2 000 × 20 € |

De onde vêm os números da infra:

- **Cloudflare Workers Paid, 5 USD/mês.** Inclui 10 milhões de pedidos, Hyperdrive e a base dos Durable Objects (1 milhão de pedidos e 400 000 GB-s; depois 0,15 USD por milhão de pedidos e 12,50 USD por milhão de GB-s). O plano grátis da Cloudflare não chega para Durable Objects em produção. A 10 000 alunos o Workers continua perto dos 5 USD se o tráfego for o da app (explicações, não um site).
- **Neon.** Plano Free: 0 USD, 100 CU-horas e cerca de 0,5–1 GB. Chega para 100 alunos e, com a base a adormecer, para muito do caminho até 1 000. Launch: 0,106 USD por CU-hora e 0,35 USD por GB-mês, sem mínimo. A 10 000 alunos conta com 0–5 USD se o livro de uso crescer; apaga ou agrega linhas antigas se passar disso.
- **Resend.** Free: 3 000 e-mails/mês e 100/dia, 0 USD. 100 alunos cabe. 1 000 cabe no mês se cada um pedir poucos códigos, mas o teto de 100/dia aperta no dia do lançamento. 10 000 alunos, ~2 e-mails cada um, ~20 000 e-mails: plano Pro, 20 USD por 50 000. Por isso a linha dos 10 000 inclui esses 20 USD.
- **Paddle.** Sandbox: 0 USD. Em produção a comissão (cerca de 5% + 0,50 USD por transação, mais IVA que a Paddle liquida) sai da receita, não é uma conta de servidores.
- **OpenRouter e ElevenLabs (via OpenRouter).** São a coluna da IA. A voz paga (`eleven-v4-turbo`) só no plano pago; o grátis fica no `eleven-flash-v2.5`.

## 1. Cloudflare

1. Cria conta em [dash.cloudflare.com](https://dash.cloudflare.com).
2. Workers & Pages → Plans → **Workers Paid** (5 USD/mês). Sem este plano os Durable Objects do limite e do interruptor de gasto não ficam disponíveis como precisamos.
3. No teu Mac, com o repositório clonado:

   ```bash
   cd backend
   npm install
   npx wrangler login
   ```

4. Ainda não faças deploy até o Hyperdrive e os segredos existirem. O comando, quando chegares lá, é `npx wrangler deploy` dentro de `backend/`. Não há domínio à espera: o Wrangler dá um `*.workers.dev`. A app usa esse URL em `LEARNLAYER_API_BASE` até comprares DNS.

## 2. Neon

1. [console.neon.tech](https://console.neon.tech) → New project. Nome à tua escolha, região perto dos alunos (por exemplo `aws-eu-central-1`). Plano **Free**.
2. No painel, copia a connection string (com a palavra-passe). Não a commits.
3. Na tua máquina, uma vez:

   ```bash
   cd backend
   DATABASE_URL='postgres://…' npm run migrate
   ```

   Isto aplica `backend/migrations/0001_init.sql` (utilizadores, códigos, aparelhos, sessões, subscrições, livro de uso, eventos da Paddle). O Worker não corre migrações em cada pedido.

## 3. Hyperdrive

1. No painel da Cloudflare: Storage & databases → Hyperdrive → Create.
2. Cola a connection string do Neon. Nome, por exemplo, `learnlayer-db`.
3. Copia o **id** do config.
4. Em `backend/wrangler.toml`, substitui o id `00000000000000000000000000000000` por esse id. O `localConnectionString` pode ficar: só serve para `wrangler dev`.
5. Não definas `DB_DRIVER=memory` em produção. Sem Hyperdrive, ou com `DB_DRIVER=memory`, o processo recusa arrancar quando `ENVIRONMENT=production`.

## 4. Resend

1. [resend.com](https://resend.com) → Domains → Add domain. O domínio de envio é teu (não tem de ser o da API).
2. A Resend mostra registos DNS (SPF, DKIM). Crias esses registos no sítio onde o domínio está. Sem isto os códigos caem no spam ou nem saem. O plano Free só deixa enviar para o teu próprio e-mail enquanto o domínio não estiver verificado; para alunos, o domínio tem de ficar **Verified**.
3. API Keys → Create. Guarda a chave `re_…`.
4. O remetente entra em `RESEND_FROM`, por exemplo `LearnLayer <ola@o-teu-dominio>`. No Free há 100 e-mails por dia: um lançamento com muitos códigos no mesmo dia precisa do Pro mais cedo do que a tabela sugere.

Em desenvolvimento (`ENVIRONMENT=development`) sem chave Resend, a resposta de `POST /v1/auth/email/start` inclui `devCode` para conseguires entrar. Em `production` esse campo não existe e, sem chave, o pedido falha com `email_failed`. O código nunca é escrito nos logs.

## 5. Paddle sandbox

1. [sandbox-vendors.paddle.com](https://sandbox-vendors.paddle.com) → cria a conta sandbox. Não uses o painel live.
2. Catalog → Products → novo produto «LearnLayer».
3. Um preço **recorrente mensal de 20,00 EUR**. Copia o price id (`pri_…`) para `PADDLE_PRICE_MONTHLY`.
4. Não cries já o preço anual. Enquanto `PADDLE_PRICE_YEARLY` e `PAID_YEARLY_CENTS` estiverem vazios, o botão anual na app fica desligado («Preço a anunciar») e `POST /v1/billing/checkout` com `interval: "year"` responde 409 `yearly_unpriced`.
5. Developer tools → Authentication → cria uma API key de sandbox (`pdl_sdbx_…`, ou a forma que o painel mostrar). É o `PADDLE_API_KEY`.
6. Developer tools → Notifications → novo destino. URL: `https://<o-teu-worker>/v1/paddle/webhook`. Eventos: `subscription.created`, `subscription.updated`, `subscription.canceled`, `subscription.past_due`, `transaction.completed`. Copia o segredo para `PADDLE_WEBHOOK_SECRET`.
7. `PADDLE_API_BASE` tem de continuar `https://sandbox-api.paddle.com`. Outro anfitrião faz o checkout responder como mal configurado, de propósito, para ninguém cobrar em live por engano.

A app só abre o URL se for `https` e o anfitrião for `paddle.com` ou um subdomínio. Imposto: a Paddle é o comerciante e trata do IVA na UE. O texto na app é «Billed by Paddle. Tax is included.»

Um pagamento sandbox marca a subscrição como paga. O plano efetivo fica `paid` em `active` ou `trialing`, ou enquanto `currentPeriodEnd` ainda não passou.

## 6. Segredos

Dentro de `backend/`, cada um à parte (o Wrangler pergunta o valor; não o ponhas na linha de comando de um sítio que fique no histórico se puderes evitar):

```bash
npx wrangler secret put AUTH_SECRET
npx wrangler secret put OPENROUTER_API_KEY
npx wrangler secret put RESEND_API_KEY
npx wrangler secret put PADDLE_API_KEY
npx wrangler secret put PADDLE_WEBHOOK_SECRET
npx wrangler secret put PADDLE_PRICE_MONTHLY
```

- `AUTH_SECRET`: uma frase longa e aleatória. Assina os JWT e os hashes dos códigos e dos refresh tokens. Se a mudares, toda a gente tem de entrar outra vez.
- `OPENROUTER_API_KEY`: a tua chave OpenRouter. É a única cópia que a app vendida usa. A chave no Keychain do aluno não vai para o OpenRouter numa release.
- Os outros quatro são os da Resend e da Paddle sandbox.

Opcionais, também por segredo ou em `[vars]` se não forem secretos: `PADDLE_PRICE_YEARLY`, `PAID_YEARLY_CENTS`, `SPEND_KILL_MICROS`, `SPEND_KILL_SWITCH` (`1` pausa a IA toda).

Em `[vars]` do `wrangler.toml` (já no repo, não são segredos) ficam os limites e `PAID_MONTHLY_CENTS=2000`. `ENVIRONMENT` já vem como `production` no `wrangler.toml` (em `development` a API devolve o código de login na resposta); o `.dev.vars` usa `development` só em local.

Variáveis que **não** são segredos e podes ajustar no `wrangler.toml`: `RESEND_FROM`, `FREE_DAILY_REQUESTS`, `FREE_MONTHLY_REQUESTS`, `FREE_MONTHLY_COST_MICROS`, `PAID_DAILY_REQUESTS`, `PAID_MONTHLY_REQUESTS`, `PAID_MONTHLY_COST_MICROS`, `RATE_USER_PER_MINUTE` (30), `RATE_IP_PER_MINUTE` (90), `AUTH_PER_HOUR` (8), `PADDLE_API_BASE`.

Confirma a saúde, depois do deploy: `curl https://<o-teu-worker>/health` → `{"ok":true,"service":"learnlayer-api"}`.

Na app, até haver DNS:

```bash
LEARNLAYER_API_BASE='https://<o-teu-worker>' 
```

(no esquema do Xcode, ou no ambiente do processo). Sem isto, a release aponta para `https://api.learnlayer.app`, que ainda não existe.

## 7. Apple Developer (assinatura e notarização)

A venda é direta, com a Paddle como comerciante. Não uses compras integradas da Mac App Store para este plano: a Paddle não passa por lá.

1. [developer.apple.com/programs](https://developer.apple.com/programs) → inscreve o Apple Developer Program (a taxa anual é da Apple, à parte desta API).
2. Certificates, Identifiers & Profiles → um certificado **Developer ID Application** (distribuição fora da App Store).
3. Um App ID para o bundle da LearnLayer.
4. Notarização: uma palavra-passe de app em appleid.apple.com e `notarytool` (`xcrun notarytool store-credentials`). Cada build que fores entregar passa por `codesign` com o Developer ID e por `notarytool submit`, e só depois é que a agrafas o ticket.
5. Iniciar sessão com a Apple não é obrigatório. O endpoint está em esboço. Se um dia o quiseres, aí sim um Services ID e uma chave Sign in with Apple.

O desenvolvimento no Xcode pode continuar com a assinatura automática da equipa, sem notarizar, até a build que entregas a alunos.

## 8. Na tua máquina, sem contas

```bash
cd backend
npm install
cp .dev.vars.example .dev.vars
npm test
npm run typecheck
npx wrangler dev
```

O `.dev.vars` está no `.gitignore`. O exemplo só tem marcadores. Com `DB_DRIVER=memory` e `ENVIRONMENT=development`, não precisas de Neon: os dados vivem no processo e o `devCode` volta na resposta do código. `npm test` corre Vitest no Miniflare (16 testes de encaminhamento, quotas, webhook e streaming) e não fala com a rede.

## 9. Avaliações que já existem

Não tires a chave `LearnLayer.OpenRouter` do Keychain. Lança com `-eval`, `-evalExam`, `-evalPapers`, `-evalFigures`, `-evalTry`, `-evalVariants`, `-solve`, `-illustrationCheck`, `-voiceCheck`, `-liveExplanation` ou `-useLocalKey`, ou com `LEARNLAYER_USE_LOCAL_KEY=1`. Esses caminhos falam com o OpenRouter direto e ignoram a sessão. Uma build de debug, sem sessão e sem `LEARNLAYER_API_BASE`, faz o mesmo, para o `xcodebuild` do dia a dia não depender da API.

As avaliações longas continuam a ir sob `caffeinate -i`, como no `CLAUDE.md`. O teto `-costCap` é local e não é o interruptor do servidor.

## 10. O que não fazer

- Não commits de `backend/.dev.vars`, de `DATABASE_URL`, nem de nada dentro de `.eval/`.
- Não apontes `PADDLE_API_BASE` ao API live.
- Não deixes `SPEND_KILL_MICROS` em 50 USD no dia em que abrires a alunos.
- Não faças deploy a partir de uma máquina que ainda tenha o id falso do Hyperdrive, com `ENVIRONMENT=production`.
