# Paddle dashboard steps (do not run from CI)

Sandbox only today. No live subscribers to migrate.

## Prices (one price id per plan × interval)

For each of Plus monthly, Plus yearly, Pro monthly, Pro yearly:

1. Open the sandbox price (or create a new one if Plus yearly must move from €190 → €192).
2. Set `unit_price` in **USD** ($20 / $192 / $50 / $480).
3. Add `unit_price_overrides` for eurozone countries in **EUR** (€20 / €192 / €50 / €480).
4. Tax:
   - EUR overrides: `tax_mode: "internal"` (VAT included — "IVA incluído").
   - USD base price: `tax_mode: "external"` (tax not included).
5. If the old Plus yearly (€190) is still referenced, archive it after the new €192/$192 price is wired into `PADDLE_PRICE_YEARLY`.

Env vars stay the same (`PADDLE_PRICE_MONTHLY`, `_YEARLY`, `_PRO_MONTHLY`, `_PRO_YEARLY`) — currency overrides live inside each price, not as extra ids.

Do **not** apply these in the live Paddle account until Dinis confirms legal/VAT wording and a deploy.

## Account payload

`/v1/me` reports `usage.daily` / `weekly` / `monthly` with `usedUsdMicros`,
`limitUsdMicros` and `resetsAt`, and keeps the legacy request fields for one
app version.


## Sandbox price ids (2026-11-09)

Created on sandbox (USD base + eurozone EUR overrides, `tax_mode: internal` — Paddle allows only one tax_mode per price, so EU VAT-inclusive wins over USD external):

| Plan | Interval | Price id |
|------|----------|----------|
| Plus | monthly | `pri_01m7076s3nzhm327q61ksn5xma` |
| Plus | yearly | `pri_01m7076s8zjfztcr1963y0xvpp` |
| Pro | monthly | `pri_01m7076sebb2vjqay0pbqr3w5z` |
| Pro | yearly | `pri_01m7076skrnsty06astrr053k1` |

Archived old EUR-only prices including Plus yearly €190 (`pri_01m5z8d5e5hx6zbfw22fpbqk46`). Wired into `backend/wrangler.toml` `[env.test-free.vars]`.
