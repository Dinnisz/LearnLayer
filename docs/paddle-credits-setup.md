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
