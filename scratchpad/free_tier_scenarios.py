#!/usr/bin/env python3
"""Free-first launch: what a free user costs per month under each lever.

    python3 scratchpad/free_tier_scenarios.py

Prices verified live 2026-09-06 at platform.claude.com/docs/en/about-claude/pricing:
  Sonnet 5 $2/$10, Haiku 4.5 $1/$5, web search $10/1,000, cache read 0.1x.
Token shapes are the same ASSUMPTIONS as model_unit_economics.py (Sonnet-tokenizer
counts). Everything labelled ASSUMPTION below is one.
"""
USD_EUR = 0.92
SONNET, HAIKU = (2.0, 10.0), (1.0, 5.0)
SEARCH = 10.0 / 1000
# ASSUMPTION: Claude 4.7+ (incl. Sonnet 5) tokenises ~30% denser than Haiku 4.5 for the
# same text (pricing page note). So the same statement is ~1/1.3 of the tokens on Haiku.
TOK = 1 / 1.3

def usd(model, i, o, searches=0): return (i * model[0] + o * model[1]) / 1e6 + searches * SEARCH
def eur(x): return x * USD_EUR

# per-call shapes: (in, out) in Sonnet tokens — from model_unit_economics.py
CHAT = (4900, 400)       # ~2.2k of the input is the cached system prompt
CYCLE = (3600, 350)
CAT = (3000, 2000)
PARSE_TYP = (10000, 2500)  # ASSUMPTION: a 60-txn monthly statement, ~40 out-tokens/txn today
PARSE_HVY = (10000, 8000)  # the cost model's heavy case
RECEIPT = (1800, 1200)
TREAT = (900, 250)

calls = {}
# chat: today = Sonnet, cache hit on ~2.2k, 20% of chats search up to 3x
calls["chat  Sonnet+cache+search (today)"] = eur(usd(SONNET, 4900 - 2200 + 220, 400, 0.2 * 3))
calls["chat  Sonnet+cache, NO search"]     = eur(usd(SONNET, 4900 - 2200 + 220, 400))
calls["chat  Haiku, NO search"]            = eur(usd(HAIKU, 4900 * TOK, 400 * TOK))
calls["cycle Sonnet+cache (1/wk free)"]    = eur(usd(SONNET, 3600 - 2200 + 220, 350))
calls["cycle Haiku"]                       = eur(usd(HAIKU, 3600 * TOK, 350 * TOK))
calls["categ Sonnet (today)"]              = eur(usd(SONNET, *CAT))
calls["categ Haiku"]                       = eur(usd(HAIKU, CAT[0] * TOK, CAT[1] * TOK))
calls["parse Sonnet typical (today)"]      = eur(usd(SONNET, *PARSE_TYP))
calls["parse Sonnet heavy (today)"]        = eur(usd(SONNET, *PARSE_HVY))
calls["parse Haiku typical"]               = eur(usd(HAIKU, PARSE_TYP[0] * TOK, PARSE_TYP[1] * TOK))
calls["parse Haiku heavy"]                 = eur(usd(HAIKU, PARSE_HVY[0] * TOK, PARSE_HVY[1] * TOK))
# compact output: rows as arrays, ~18 out-tokens/txn instead of ~40 → output x0.45
calls["parse Haiku typical + compact rows"] = eur(usd(HAIKU, PARSE_TYP[0] * TOK, PARSE_TYP[1] * TOK * 0.45))
calls["parse Haiku heavy + compact rows"]   = eur(usd(HAIKU, PARSE_HVY[0] * TOK, PARSE_HVY[1] * TOK * 0.45))
calls["recpt Haiku (today, OCR on-device)"] = eur(usd(HAIKU, *RECEIPT))
calls["treat Haiku (today)"]               = eur(usd(HAIKU, *TREAT))

print("=== per call, EUR " + "=" * 40)
for k, v in calls.items(): print(f"  {k:<40} {v:8.4f}")

# ASSUMPTION: realistic monthly use of an ACTIVE free user, inside the caps in entitlements.ts
# (chat 5/mo, cycle 1/wk, categorize 2/mo, parse 1/mo, receipt 4/mo)
USE = {"chat": 3, "cycle": 2, "categ": 1, "parse": 0.3, "recpt": 2, "treat": 3}
CAP = {"chat": 5, "cycle": 4, "categ": 2, "parse": 1, "recpt": 4, "treat": 3}

def scenario(chat, cycle, categ, parse, use):
    return (use["chat"] * calls[chat] + use["cycle"] * calls[cycle] + use["categ"] * calls[categ]
            + use["parse"] * calls[parse] + use["recpt"] * calls["recpt Haiku (today, OCR on-device)"]
            + use["treat"] * calls["treat Haiku (today)"])

S = {
  "A  as-is (Sonnet everywhere, search on)": ("chat  Sonnet+cache+search (today)", "cycle Sonnet+cache (1/wk free)", "categ Sonnet (today)", "parse Sonnet typical (today)"),
  "B  A but no web search on free":          ("chat  Sonnet+cache, NO search", "cycle Sonnet+cache (1/wk free)", "categ Sonnet (today)", "parse Sonnet typical (today)"),
  "C  B + parse & categorize on Haiku":      ("chat  Sonnet+cache, NO search", "cycle Sonnet+cache (1/wk free)", "categ Haiku", "parse Haiku typical"),
  "D  C + compact parse rows":               ("chat  Sonnet+cache, NO search", "cycle Sonnet+cache (1/wk free)", "categ Haiku", "parse Haiku typical + compact rows"),
  "E  everything Haiku, no search":          ("chat  Haiku, NO search", "cycle Haiku", "categ Haiku", "parse Haiku typical + compact rows"),
}
print("\n=== per active free user / month, EUR (realistic | at the caps) " + "=" * 5)
for name, args in S.items():
    print(f"  {name:<42} {scenario(*args, USE):7.3f}  | {scenario(*args, CAP):7.3f}")

FIXED = 99 / 12 + 3.0  # Apple dev + domain; no Enable Banking, no Twelve Data, Supabase free
print(f"\n=== monthly burn at N active free users (realistic use), fixed {FIXED:.0f} EUR " + "=" * 4)
print(f"  {'users':>7} " + " ".join(f"{n[:1]:>6}" for n in S))
for n in (250, 1000, 2500, 5000, 10000):
    print(f"  {n:>7,} " + " ".join(f"{FIXED + n * scenario(*a, USE):6.0f}" for a in S.values()))
