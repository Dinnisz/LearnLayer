# Shared answer and audio cache (backend design note)

Status: client hook merged behind `CostFlags.sharedAnswerCache` (off). The backend below does not exist yet.

## Why

Public exam questions repeat across students. A solution that one student's request paid for (about $0.03 to $0.045 on Sonnet, $0.015 on Gemini) can serve the next student for the price of a key-value read. The pricing analysis assumes about 25% of questions repeat. The client skips questions that point at a figure, graph or table (the key does not cover the image), so the usable hit rate is lower, roughly 10 to 15% of explanations until figure questions are keyed by their image.

The same applies to voice. A pt-PT clip costs about $0.024. The same spoken text in the same voice is the same bytes.

## What is cached

| Kind | Key | Value |
|---|---|---|
| `solution` | SHA-256 of `solution`, key version, language code, normalised question, parts asked for | The `ProblemSolution` JSON the app showed, after its own checks passed or the strong model wrote it |
| `explanation` | same, kind `explanation` | An `ExplanationScript` JSON (formula explanations that carry no personal plan) |
| `audio` | SHA-256 of `audio`, key version, language code, voice id, exact spoken text | MP3 bytes |

Normalisation (`SharedAnswerCache.normalize`): Unicode compatibility mapping, lower case, whitespace runs collapsed to one space. Digits, signs and symbols are never changed: `2x` and `x2` are different questions. The parts asked for are part of the key (`SharedAnswerCache.scoped`), because a solution is cut back to those parts. The language is part of the key. Bump `keyVersion` to drop every old entry.

Never cached: personal explanations (memory plan, attempts, selected passages), anything with a figure/graph/table pointer, text under 40 letters.

## API (Cloudflare Worker)

```
GET  /v1/answers/{key}   -> 200 application/json (the stored value) | 404
PUT  /v1/answers/{key}   body: JSON; headers X-LL-Kind, X-LL-Prompt (prompt version) -> 204
GET  /v1/audio/{key}     -> 200 audio/mpeg | 404
PUT  /v1/audio/{key}     body: MP3 -> 204
```

The client uses a 4 second timeout. A miss, a timeout and an error all look the same, and the app asks the model as before.

Storage:

- Answers: Neon Postgres, one table.

```sql
create table answer (
  key            char(64) primary key,
  kind           text        not null check (kind in ('solution','explanation')),
  prompt_version text        not null,
  body           jsonb       not null,
  confirmed      boolean     not null default false,  -- set by the 2nd upload, see below
  hits           integer     not null default 0,
  created_at     timestamptz not null default now(),
  last_hit_at    timestamptz
);
```

  A Worker with Hyperdrive (or the Neon serverless driver) reads and writes it. For the hot read path put a Workers KV or Cache API layer in front: key to JSON, TTL 30 days.
- Audio: R2 object `audio/{key}.mp3`, public-read through the Worker only. Lifecycle rule: delete after 90 days without a read (R2 has no last-read time, so refresh `customMetadata.lastHit` on a hit and sweep with a scheduled Worker).

## Trust and quality

A shared answer is served to everyone, so one wrong upload hurts many students.

1. The client uploads only after the app confirmed the answer: its numeric checks passed, or the strong model wrote it (`QuestionSession.publishToSharedCache`).
2. The server keeps the first upload as `confirmed = false` and serves it only once a second client uploads the same body hash for the same key (two independent confirmations), or once an operator marks it. Until then a GET returns 404. This costs one extra model run per new question and removes single-writer poisoning.
3. `prompt_version` below the minimum the server is configured with is ignored on read, so a prompt fix retires old answers without a migration.
4. A "report wrong answer" button (not built) would set `confirmed = false` and add the key to a blocklist.
5. Per-device token on PUT (the Worker signs a device token at install) and a rate limit per token, 60 writes per hour. GET needs the same token so the cache cannot be scraped.

## Privacy

The question text is public exam text, but a student can open any PDF. Only text that is already a detected exam question is sent, never the file, a title, a path or an account id. The flag is off by default, and Settings should name what is sent when it is turned on. The token identifies a device, not a person, and the server stores no IP address.

## Cost

Workers $5 per month, R2 $0.015 per GB-month with no egress charge, Neon free tier up to 0.5 GB (a solution is about 6 KB, so 80,000 solutions). The read path costs fractions of a cent per thousand.

## Rollout

1. Build the Worker with the four routes and the two-confirmation rule.
2. Set `learnLayerSharedCacheURL` (https only) and turn on `learnLayerSharedAnswerCache` for the developer's Mac. Log hit rate: hits over lookups, and dollars not spent (cost of the model call that did not happen).
3. Compare answer correctness on the eval set with the flag on and off before enabling for anyone else. Cached answers equal the answers already confirmed, so it should match.
4. Free tier limits (30 a month) can go back to 40 once the hit rate is measured, as the pricing analysis suggests.
