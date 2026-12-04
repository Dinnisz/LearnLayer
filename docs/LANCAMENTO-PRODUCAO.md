# Pôr o servidor de produção no ar

O servidor de produção é o Worker `learnlayer-api`. Serve o site em `getlearnlayer.com` e a API da app em
`api.getlearnlayer.com`. A configuração está em `backend/wrangler.toml` (secção de topo). O servidor de teste
(`--env test-free`, `learnlayer-api-test.dinnisz.workers.dev`) continua como está.

Os passos estão por ordem. Os que dizem **(Dinis)** precisam das tuas contas. Os outros são comandos que podes correr
tu ou eu, depois de os passos anteriores estarem feitos. Nenhum destes passos é pago, exceto a Paddle, que fica com
uma percentagem de cada venda, e o domínio, que já está pago.

## 1. Domínio (feito)

`getlearnlayer.com` foi registado na Cloudflare a 4 de dezembro de 2026 e já usa os nameservers da Cloudflare, por isso
a zona está na mesma conta do Worker e não há DNS para mudar. Não cries registos para `getlearnlayer.com` nem para
`api.getlearnlayer.com`: o deploy cria-os sozinho (`custom_domain` no `wrangler.toml`).

O antigo `learnlayer.app` (IONOS, suspenso) já não é usado.

**Email de contacto (grátis):** Cloudflare › getlearnlayer.com › Email › Email Routing. Cria, por exemplo,
`ola@getlearnlayer.com` e `privacidade@getlearnlayer.com` a reencaminhar para o teu Gmail. Usa um deles nos termos.

## 2. Base de dados (feito)

O projeto Neon `learnlayer-prod` (Frankfurt, `aws-eu-central-1`, plano grátis) foi criado a 4 de dezembro de 2026, à
parte da base de teste, com as migrações 0001 a 0007 aplicadas. O Hyperdrive `learnlayer-prod` aponta para ele e o id
já está no `[[hyperdrive]]` de topo do `backend/wrangler.toml`.

Migrações novas: `cd backend && DATABASE_URL='<ligação do Neon>' npm run migrate` (a ligação está no Neon › learnlayer-prod
› Connect). Na política de privacidade, o campo `[REGIÃO DA BASE DE DADOS]` é «União Europeia (Frankfurt, Alemanha)».

## 3. Email de entrada (Dinis, grátis até 3 000 emails/mês)

No Resend: Domains › Add › `getlearnlayer.com` (região UE). O Resend mostra registos DNS (SPF, DKIM e, opcionalmente,
DMARC). Se o Resend oferecer pô-los na Cloudflare sozinho, aceita; senão, copia-os em Cloudflare › DNS. Espera pela verificação. O remetente já está configurado como `LearnLayer <hello@getlearnlayer.com>`.

## 4. Segredos

Com `cd backend`, cada um com `npx wrangler secret put <NOME>` (a consola pede o valor; nunca num ficheiro):

| Segredo | De onde vem |
| --- | --- |
| `AUTH_SECRET` | Uma frase aleatória longa: `openssl rand -base64 48`. Diferente da do teste. |
| `OPENROUTER_API_KEY` | OpenRouter › Keys. De preferência uma chave só para produção, com limite de gasto. |
| `RESEND_API_KEY` | Resend › API Keys. |
| `PADDLE_API_KEY` | Paddle **live** › Developer tools › Authentication. |
| `PADDLE_WEBHOOK_SECRET` | Paddle live › Notifications, depois de criar o destino do passo 5. |
| `ADMIN_EMAILS` | O teu email, para os alertas de custos e o painel `/admin`. |
| `ALERT_WEBHOOK_URL` | Opcional. Um webhook do Discord ou do Slack (grátis) para receber os alertas. |
| `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` | Opcional. Só para «Entrar com a Google», com o redirect `https://getlearnlayer.com/v1/auth/google/callback`. |

## 5. Paddle live (Dinis)

1. Pede a aprovação da conta live. A Paddle verifica o site: tem de estar no ar com preços, termos, privacidade e
   reembolsos (passo 7). Faz primeiro o deploy com `PADDLE_LIVE = "0"`.
2. Cria os produtos Plus e Pro com os preços mensal e anual, em EUR e USD, e cola os ids `pri_…` nos
   `PADDLE_PRICE_*` de topo do `wrangler.toml`. Cola também o client-side token live (`live_…`) em `PADDLE_CLIENT_TOKEN`.
3. Notifications › New destination: `https://api.getlearnlayer.com/v1/paddle/webhook`, com os eventos de subscrição e de
   transação. O segredo vai para `PADDLE_WEBHOOK_SECRET` (passo 4).
4. Em Checkout › Website approval, aprova `getlearnlayer.com`.
5. Só então põe `PADDLE_LIVE = "1"` e volta a fazer o deploy. Antes disso, o servidor recusa qualquer pedido à Paddle
   live, mesmo com a chave posta (`paddleAllowed` em `backend/src/paddle.ts`).
6. Faz uma compra real tua de Plus mensal, confirma que o plano muda na app e reembolsa-a no painel da Paddle.

## 6. Termos e privacidade (Dinis)

Preenche os campos entre parênteses retos em `landing/src/i18n/pt.json` e `en.json` (`legal`): nome ou empresa, NIF,
morada, email de contacto e região da base de dados. Depois apaga o aviso de rascunho (`legal.draft`) e sobe
`TERMS_VERSION`/`PRIVACY_VERSION` se o texto mudar depois de haver contas.

## 7. Deploy

```bash
cd landing && npm ci && npm run build
```

```bash
cd backend && npx wrangler deploy
```

Depois confirma:

```bash
curl -s https://api.getlearnlayer.com/health
```

Deve responder `{"ok":true,"service":"learnlayer-api"}`. Abre `https://getlearnlayer.com`, entra com um código por email
e abre `/download`.

## 8. Apontar a app para a produção

As releases da app (`learnlayer-windows`, `.github/workflows/release.yml`) usam o servidor de teste enquanto a variável
do repositório não existir. Quando a produção responder:

```bash
gh variable set LEARNLAYER_BUILD_API_BASE --repo Dinnisz/learnlayer-windows --body https://api.getlearnlayer.com
```

```bash
gh variable set LEARNLAYER_BUILD_SITE_BASE --repo Dinnisz/learnlayer-windows --body https://getlearnlayer.com
```

Depois publica uma versão nova (sobe a versão e cria a tag). Quem já instalou recebe-a pelas atualizações automáticas,
se estiverem ligadas (`docs/ATUALIZACOES.md` no repositório da app).

## 9. Erros e alertas

- **Workers Logs** está ligado (`[observability]`, incluído no plano grátis, até 200 000 linhas por dia). Na Cloudflare:
  Workers & Pages › learnlayer-api › Logs. Filtra por `level = "error"` para as falhas do servidor e por
  `event = "client.error"` para os erros que a app envia (`/v1/client-errors`, sem texto das perguntas).
- **Alertas de custos:** o cron de hora a hora envia email para `ADMIN_EMAILS` quando os gastos com modelos saltam, e
  também para `ALERT_WEBHOOK_URL`, se existir.
- **Corte de emergência:** `SPEND_KILL_MICROS` (50 USD/mês em produção) pausa as explicações quando o gasto total do
  mês passa esse valor. O botão de pausa também está no painel `/admin`.

## 10. Servidor de teste

A app v0.1.0 publicada no GitHub fala com o servidor de teste. Até haver produção, mantém lá limites baixos. Os
valores que estão em `[env.test-free.vars]` no `main` são os que valem num deploy feito a partir do `main`. Uma cópia
local com outros valores, se for publicada com `npx wrangler deploy --env test-free`, substitui-os.
