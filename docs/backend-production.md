# Backend: production readiness

What the API (Cloudflare Worker + Neon via Hyperdrive + Resend + Paddle) does to be safe
in production, and the operational plan that still needs a person. Nothing here changes
a paid plan or applies a migration; `npm run migrate` stays a manual step.

## Data model (migration `0003_prod_readiness.sql`)

| Area | What changed |
| --- | --- |
| Erasure | Every user-owned table has `ON DELETE CASCADE` to `users`. `deleteAccount` deletes the user (and email codes by address) in one transaction. |
| Devices & sessions | `devices.revoked_at`. `GET /v1/devices`, `POST /v1/devices/:id/revoke`. Revoking a device revokes its refresh sessions and its access tokens stop working immediately (checked on every bearer request). |
| Encrypted Memória sync | `memory_device_keys` (per-device public key + memory key wrapped for that device, versioned) and `memory_blobs` (ciphertext + nonce + key version, optimistic `version`). The server never sees plaintext or the memory key. `GET/PUT /v1/memory/keys`, `GET /v1/memory/blobs?since=`, `PUT /v1/memory/blobs/:id` with `expectedVersion` (409 + `currentVersion` on conflict). Base64 only, 1 MB per blob. |
| Consents | `consents (user, document, version, accepted_at)`. `GET/POST /v1/account/consents`; only the published version (`TERMS_VERSION`, `PRIVACY_VERSION`) can be accepted. |
| GDPR export | `GET /v1/account/export` returns one JSON file with the user, identities, devices, sessions (no secrets/hashes), subscription, usage ledger, consents, memory blobs and keys. |
| Account delete | `POST /v1/account/delete` cancels the Paddle subscription immediately first; if Paddle can’t confirm, nothing is deleted (502) and an alert fires. |
| Free-account aliases | `users.email_canonical` (gmail dots/googlemail, `+tags`). Free quotas are counted per mailbox; the per-email auth rate limit uses the canonical key. |
| Quotas | `reserveUsage` checks daily/monthly/cost and inserts the ledger row in one transaction under `pg_advisory_xact_lock` (per user, or per mailbox for free). Totals are SQL aggregates (`count(*) filter`, `sum`). |
| Webhooks | Claim-first dedupe: `INSERT … ON CONFLICT DO NOTHING` before applying; `processed_at` set after; the claim is released if applying throws so Paddle’s retry works. |

The Mac app refuses an `http://` `LEARNLAYER_API_BASE` in release builds (debug keeps it for `wrangler dev`).

## Health, logs and alerts

- `GET /health` – liveness, no database.
- `GET /health/ready` – runs `select 1` through Hyperdrive; 503 and an alert when the DB is down. Point the uptime check here (e.g. Cloudflare Health Checks or any free pinger, every 1–5 min).
- Logs are one JSON line with `ts`, `level` (`info|warn|error|alert`) and `event`. Never tokens, codes or bodies.
- `alert()` logs at `level: "alert"` and, if the secret `ALERT_WEBHOOK_URL` (https) is set, posts `{ text, event, … }` (Slack/Discord compatible). Fired on: spend kill switch, DB down, unhandled errors, failed webhook apply, failed Paddle cancel on delete.
- Turn on Workers Logs (or Logpush) and add a notification on `level = "alert"`.

## Backups and point-in-time recovery (Neon) – plan, not applied

1. **Production branch**: keep `main` as the production branch, protected; apply migrations to a child branch first (`neon branches create --parent main`), run the API tests against it, then apply to `main`.
2. **PITR window**: Neon’s history retention is the PITR window. Free tier gives a short window (hours–1 day); on a paid plan set it to **7 days** (Launch) or more (Scale). Decide when billing starts; no plan change was made here.
3. **Restore drill** (monthly, and before risky migrations): create a branch from a timestamp (`neon branches create --parent main@<ISO time>`), point a staging Hyperdrive at it, run `GET /health/ready` and a smoke test, delete the branch.
4. **Logical backups**: nightly `pg_dump --format=custom` of `main` to an encrypted bucket (R2 with a lifecycle rule: 30 daily, 12 monthly), run from a scheduled CI job using a read-only role. Covers account loss or a PITR window that’s too short.
5. **Erasure vs backups**: deleted accounts disappear from backups when they age out (≤30 days dumps, PITR window). State this in the privacy policy.
6. **Secrets**: the Neon connection string lives only in Hyperdrive/CI secrets; rotate the role password after staff changes.
7. **RPO/RTO targets**: RPO ≤ 5 min (PITR), RTO ≤ 1 h (branch restore + Hyperdrive switch).

## Still to do (needs accounts or a decision)

- Apply `0003` to the test and production databases (`npm run migrate`), test branch first.
- Create the alert webhook and set `ALERT_WEBHOOK_URL`; set up the uptime check.
- Neon paid plan / retention, the nightly dump job and the R2 bucket.
- The Mac client for devices, consents, export and memory sync (endpoints are ready).
