# Paddle dashboard steps (do not run from CI)

Sandbox only today. No live subscribers to migrate.

## Prices (one EUR id + one USD id per plan × interval)

Paddle allows a single `tax_mode` per price, so EUR (VAT included) and USD (tax exclusive)
are **separate price ids**. The backend picks by checkout currency via `priceFor(plan, interval, currency)`.

For each of Plus monthly, Plus yearly, Pro monthly, Pro yearly:

1. **EUR / EU** — `unit_price` in **EUR** (€20 / €190 / €50 / €480), `tax_mode: "internal"` (VAT included — "IVA incluído").
2. **USD** — `unit_price` in **USD** ($20 / $192 / $50 / $480), `tax_mode: "external"` (tax not included).

Env vars:

| Role | Vars |
|------|------|
| EUR (internal) | `PADDLE_PRICE_MONTHLY`, `_YEARLY`, `_PRO_MONTHLY`, `_PRO_YEARLY` |
| USD (external) | `PADDLE_PRICE_USD_MONTHLY`, `_USD_YEARLY`, `_USD_PRO_MONTHLY`, `_USD_PRO_YEARLY` |

Do **not** apply these in the live Paddle account until Dinis confirms legal/VAT wording and a deploy.

**Plus at 23 / 230 (decided 2026-12-23), both currencies; Pro is unchanged.** The four live Plus prices are edited in
place in Paddle (same ids), right after the deploy that shows the new price. The sandbox prices below are still 20 / 190.

## Sandbox price ids (2026-11-09)

### EUR — tax_mode internal

| Plan | Interval | Price id |
|------|----------|----------|
| Plus | monthly | `pri_01m7076s3nzhm327q61ksn5xma` |
| Plus | yearly | `pri_01m7076s8zjfztcr1963y0xvpp` |
| Pro | monthly | `pri_01m7076sebb2vjqay0pbqr3w5z` |
| Pro | yearly | `pri_01m7076skrnsty06astrr053k1` |

### USD — tax_mode external

| Plan | Interval | Price id |
|------|----------|----------|
| Plus | monthly | `pri_01m707fgm21bn8n1kfk2jt6x3q` |
| Plus | yearly | `pri_01m707fgs8dtc70122yymvrrc1` |
| Pro | monthly | `pri_01m707fgxrjvxyzaqrwc62w40j` |
| Pro | yearly | `pri_01m707fh2rwmh0qwz792xrq6hj` |

Archived earlier EUR-only €190 Plus yearly (`pri_01m5z8d5e5hx6zbfw22fpbqk46`) and the other Oct 27 EUR-only prices. Wired into `backend/wrangler.toml` `[env.test-free.vars]`.

## Account payload

`/v1/me` reports `usage.daily` / `weekly` / `monthly` with `usedUsdMicros`,
`limitUsdMicros` and `resetsAt`, and keeps the legacy request fields for one
app version.
