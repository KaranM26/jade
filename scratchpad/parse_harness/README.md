# parse_harness

Proves the statement-import path end to end and compares models/prompts, against a
real fixture kept out of git in `scratchpad/fixtures_private/`.

```
npm install
node extract.mjs <pdf>                                    # -> <base>.client.txt, <base>.layout.txt
node redact.mjs <base>.client.txt [--holder "Full Name"]   # -> <base>.redacted.txt
node truth.mjs <base>.layout.txt                           # -> <base>.expected.json, <base>.truth_report.txt
ANTHROPIC_API_KEY=sk-ant-... node run.mjs <base>.redacted.txt <base>.expected.json [--fresh] [--country Austria]
                                                            # -> runs/<base>.<model>.<prompt>.json, runs/report.md
```

Or the whole chain in one go:

```
node all.mjs <pdf> [--holder "Full Name"] [--fresh] [--country Austria]
```

## What each step does

- **extract.mjs** — runs the exact client extraction path (`extractPdfText`, pdf.js
  legacy build, `items.map(it=>it.str).join(' ')` per page) to produce `.client.txt` —
  this is what the app actually redacts and sends. It also renders `.layout.txt` via
  `pdftotext -layout`, which preserves columns pdf.js does not; that file is ONLY
  used to build ground truth in `truth.mjs` and is never sent anywhere.
- **redact.mjs** — runs the real `redactPII()` lifted out of `web/app.html` (same
  technique as `scratchpad/verify_redaction.mjs`) against `.client.txt`, reports
  redaction counts by kind and a leak check, and writes `.redacted.txt` — the only
  text form `run.mjs` is allowed to send.
- **truth.mjs** — a deterministic parser for this statement's own two-line-per-row
  layout. Writes `.expected.json` (what a human reading the PDF would call every
  real transaction) and `.truth_report.txt` (what it skipped, and why) for review.
- **run.mjs** — sends `.redacted.txt` to Claude across four variants
  (`sonnet/compact`, `haiku/compact`, `sonnet/legacy`, `haiku/legacy`), normalises
  the response exactly as `supabase/functions/parse-statement/index.ts` does, scores
  it against `.expected.json`, and writes `runs/report.md`. Requires
  `ANTHROPIC_API_KEY`; exits 2 with instructions if it is not set. Caches every raw
  response at `runs/<base>.<model>.<prompt>.json` — pass `--fresh` to bypass the
  cache.

## Privacy

The fixture PDF and everything derived from it stay under `fixtures_private/`
(git-ignored). Nothing here uploads it anywhere except the redacted text, to
Anthropic, from `run.mjs` — by design the same exposure the production app has.
