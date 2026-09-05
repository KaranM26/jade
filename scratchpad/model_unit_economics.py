#!/usr/bin/env python3
"""Jade unit economics — edit the ASSUMPTIONS block and re-run.

    python3 scratchpad/model_unit_economics.py

Grounded in the repo where possible:
  - tier prices          docs/plans/PLAN_monetisation.md
  - soft caps            supabase/functions/_shared/entitlements.ts  (LIMITS)
  - model + max_tokens   supabase/functions/*/index.ts
Everything else is an assumption and is labelled as one.
"""

# ══════════════════ ASSUMPTIONS ══════════════════

USD_EUR = 0.92          # assumption: FX

# ── Anthropic list prices, $ per 1M tokens (in, out) ──
# CORRECTED 2026-08-12: Sonnet 5 is $2/$10 PERMANENTLY (Anthropic email + live pricing
# docs). The old "intro expires 2026-08-31, plan on 3/15" note was wrong. Haiku 4.5 is 1/5.
SONNET = (2.0, 10.0)
HAIKU  = (1.0, 5.0)

def cost(model, tok_in, tok_out):
    """$ for one call."""
    return (tok_in * model[0] + tok_out * model[1]) / 1_000_000

# ── per-call token estimates (assumption; measure with count_tokens to firm up) ──
# ask-finly system prompt is ~2.2k tok, buildAIContext ~1.2k, history slice(-8) ~1.5k.
CALL = {
    # name            model    in     out    $/call
    "chat":          (SONNET, 4900,  400),
    "cycle_check":   (SONNET, 3600,  350),
    "categorize":    (SONNET, 3000, 2000),   # max_tokens 8000, typical ~2k
    "parse_stmt":    (SONNET,10000, 8000),   # max_tokens 16000 — the expensive one
    "receipt":       (HAIKU,  1800, 1200),
    "treat":         (HAIKU,   900,  250),
    "pulse":         (SONNET, 2500, 2500),
    "discover":      (SONNET, 3000, 2500),
    "stock_read":    (HAIKU,  2000,  600),
}

# ── server-side web search, $10 per 1,000 searches ──
# ADDED 2026-08-16. This model priced everything from tokens alone and therefore
# UNDERSTATED every call that searches — a flat per-search fee tokens cannot see.
# These counts are the `max_uses` ceilings in the edge functions, so they are an
# UPPER bound, not a measurement: the model does not always use its full budget.
# Replace them with real figures from the logs before trusting any number here:
#   supabase functions logs analyze-portfolio | grep JADE_USAGE
# `logUsage()` in supabase/functions/_shared/usage.ts emits the `searches` field.
SEARCH_USD = 10.0 / 1000
SEARCHES = {
    "pulse": 4,   # analyze-portfolio — now scaled 2..4 by portfolio size, was always 4
    "chat": 0,    # only research-flavoured questions search (max 3); see note below
}
# The share of chats that trigger the research path. A guess, and a load-bearing one:
# at 20% it adds ~€0.028 to every fifth chat. Measure it — the logs distinguish
# ask-finly:research from ask-finly:chat.
CHAT_RESEARCH_RATE = 0.20
CHAT_RESEARCH_MAX_USES = 3

UNIT = {k: cost(m, i, o) for k, (m, i, o) in CALL.items()}
# fold the search fee into the per-call unit cost
for _k, _n in SEARCHES.items():
    UNIT[_k] += _n * SEARCH_USD
UNIT["chat"] += CHAT_RESEARCH_RATE * CHAT_RESEARCH_MAX_USES * SEARCH_USD

# ── realistic monthly calls per ACTIVE user (assumption — well under the soft caps) ──
USE_FREE = {"chat": 3, "parse_stmt": 0.3, "categorize": 1, "receipt": 2, "treat": 3}
USE_PLUS = {"chat": 25, "cycle_check": 4, "categorize": 3, "parse_stmt": 2,
            "receipt": 8, "treat": 10}
USE_MAX  = dict(USE_PLUS, pulse=3, discover=6, stock_read=20)

# ── the soft caps actually enforced in entitlements.ts (worst case per user) ──
CAP_PLUS = {"chat": 300, "cycle_check": 30, "categorize": 60, "parse_stmt": 30, "receipt": 60}
CAP_MAX  = dict(CAP_PLUS, pulse=4, discover=20, stock_read=60)

# ── prices (PLAN_monetisation.md) ──
PRICE = {"plus_m": 3.99, "plus_y": 41.99, "max_m": 6.99, "max_y": 71.99}
VAT = 0.21              # assumption: blended EU VAT. Apple is merchant of record.
APPLE_COMMISSION = 0.15 # 15% under the App Store Small Business Program (<$1M/yr). 0.30 otherwise.

# ── fixed monthly overhead, EUR (Enable Banking is modelled separately below) ──
FIXED = {
    "Twelve Data ($150)":          150 * USD_EUR,
    "Supabase Pro ($25)":           25 * USD_EUR,
    "Apple Developer (99/yr)":      99 / 12,
    "Domain + mail (assumption)":    3.00,
}

# ══════════ Enable Banking — the ACTUAL quote, 2026-08-12 ══════════
# Source: Enable+Banking+-+Startup+Offer.pdf (Fadi Pola, Open Banking Integration
# Specialist). Startup offer = a 3-year ramp that replaces the standard minimum.
#
#   year 1   500 EUR/mo, includes 1,000 accounts
#   year 2   750 EUR/mo, includes 1,500 accounts
#   year 3 1,000 EUR/mo, includes 2,000 accounts
#   after  standard AISP: MINIMUM INVOICING 1,500 EUR/mo
#
# Per-account tiers (monthly fee per account, applied above the included allowance):
#   0–5,000 -> 0.50   5,001–15,000 -> 0.30   15,000+ -> 0.20
#
# NOTE the ramp is exactly 0.50/account at every step (500/1000, 750/1500, 1000/2000).
# The startup offer is therefore NOT a per-account discount — its entire value is
# dodging the 1,500 EUR/mo minimum for three years.
EB_RAMP = {1: (500.0, 1000), 2: (750.0, 1500), 3: (1000.0, 2000)}
EB_STANDARD_MINIMUM = 1500.0
EB_TIERS = [(5_000, 0.50), (15_000, 0.30), (float("inf"), 0.20)]

def eb_cost(accounts, year):
    """EUR/month billed by Enable Banking for `accounts` connected accounts."""
    if year in EB_RAMP:
        base, included = EB_RAMP[year]
        return base + eb_tiered(max(0, accounts - included), start=included)
    return max(EB_STANDARD_MINIMUM, eb_tiered(accounts, start=0))

def eb_tiered(billable, start=0):
    """Tiered per-account charge for `billable` accounts sitting above `start`."""
    total, lo = 0.0, start
    for ceiling, rate in EB_TIERS:
        if billable <= 0:
            break
        band = min(billable, max(0.0, ceiling - lo))
        total += band * rate
        billable -= band
        lo += band
    return total

def eb_marginal(accounts, year):
    """EUR/month for ONE more account at this scale — 0 while inside the allowance."""
    return eb_cost(accounts + 1, year) - eb_cost(accounts, year)

ACCTS_PER_BANK_USER = 2.5       # assumption: current + savings + card. THE DOMINANT UNKNOWN.
PCT_BANK_CONNECTED = 0.60       # assumption
MIX_MAX = 0.30                  # assumption: share of paid users on Max
MIX_ANNUAL = 0.50               # assumption: share paying annually
CONVERSION = 0.05               # assumption: free -> paid

# ══════════════════ MODEL ══════════════════

def ai(usage):
    return sum(UNIT[k] * n for k, n in usage.items()) * USD_EUR

def net(price, months):
    """EUR/month Apple actually pays out, per user."""
    return price / (1 + VAT) * (1 - APPLE_COMMISSION) / months

def line(label, v, w=42):
    print(f"  {label:<{w}} {v:>9}")

print("\n=== 1. AI cost per call (EUR) " + "=" * 34)
for k in CALL:
    line(k, f"{UNIT[k] * USD_EUR:.4f}")

print("\n=== 2. AI cost per active user / month (EUR) " + "=" * 19)
ai_free, ai_plus, ai_max = ai(USE_FREE), ai(USE_PLUS), ai(USE_MAX)
line("free  (realistic)", f"{ai_free:.2f}")
line("plus  (realistic)", f"{ai_plus:.2f}")
line("max   (realistic)", f"{ai_max:.2f}")
line("plus  AT THE SOFT CAP", f"{ai(CAP_PLUS):.2f}")
line("max   AT THE SOFT CAP", f"{ai(CAP_MAX):.2f}")

print("\n=== 3. Net revenue after VAT + Apple (EUR/user/month) " + "=" * 10)
n = {
    "Plus monthly  3.99":  net(PRICE["plus_m"], 1),
    "Plus annual  41.99":  net(PRICE["plus_y"], 12),
    "Max  monthly  6.99":  net(PRICE["max_m"], 1),
    "Max  annual  71.99":  net(PRICE["max_y"], 12),
}
for k, v in n.items():
    line(k, f"{v:.2f}")
print(f"  (VAT {VAT:.0%}, Apple {APPLE_COMMISSION:.0%})")

print("\n=== 4. Contribution per paid user / month (EUR) " + "=" * 16)
# Above the included allowance an extra bank-connected user costs 0.50 x their accounts.
# INSIDE the allowance the marginal cost is zero — the allowance is already paid for.
# This section prices the pessimistic (above-allowance) case; section 7 does it properly.
eb_user = EB_TIERS[0][1] * ACCTS_PER_BANK_USER
rev_plus = (1 - MIX_ANNUAL) * n["Plus monthly  3.99"] + MIX_ANNUAL * n["Plus annual  41.99"]
rev_max  = (1 - MIX_ANNUAL) * n["Max  monthly  6.99"] + MIX_ANNUAL * n["Max  annual  71.99"]
line("Plus, bank connected", f"{rev_plus - ai_plus - eb_user:.2f}")
line("Plus, no bank", f"{rev_plus - ai_plus:.2f}")
line("Max,  bank connected", f"{rev_max - ai_max - eb_user:.2f}")
line("Max,  no bank", f"{rev_max - ai_max:.2f}")

rev_blend = (1 - MIX_MAX) * rev_plus + MIX_MAX * rev_max
ai_blend = (1 - MIX_MAX) * ai_plus + MIX_MAX * ai_max
eb_blend = PCT_BANK_CONNECTED * eb_user
contrib = rev_blend - ai_blend - eb_blend
print()
line("blended revenue", f"{rev_blend:.2f}")
line("blended AI", f"-{ai_blend:.2f}")
line("blended Enable Banking accounts", f"-{eb_blend:.2f}")
line("BLENDED CONTRIBUTION", f"{contrib:.2f}")

print("\n=== 5. Free users are a cost centre " + "=" * 28)
free_per_paid = (1 - CONVERSION) / CONVERSION
drag = free_per_paid * ai_free
line(f"free users carried per paid user @ {CONVERSION:.0%}", f"{free_per_paid:.1f}")
line("their AI cost, per paid user", f"-{drag:.2f}")
line("TRUE CONTRIBUTION per paid user", f"{contrib - drag:.2f}")

print("\n=== 5b. Free-first launch: monthly burn (EUR) " + "=" * 19)
# No Enable Banking (deferred), no Twelve Data (only serves Max, which you
# cannot sell without market data). Supabase free tier until real load.
FREE_FIRST_FIXED = FIXED["Apple Developer (99/yr)"] + FIXED["Domain + mail (assumption)"]
# same free tier, but chat + categorize routed to Haiku and no free statement parse
UNIT["chat_h"] = cost(HAIKU, *CALL["chat"][1:])
# The search fee rides along regardless of model — a cheaper model does not search less,
# and $10/1,000 is flat. Dropping it here would make the "fixed" column look better than
# it is, which is the same mistake the whole model made before searches were priced.
UNIT["chat_h"] += CHAT_RESEARCH_RATE * CHAT_RESEARCH_MAX_USES * SEARCH_USD
UNIT["cat_h"] = cost(HAIKU, *CALL["categorize"][1:])   # categorize never searches
USE_FREE_HAIKU = {"chat_h": 3, "cat_h": 1, "receipt": 2, "treat": 3}
ai_free_haiku = ai(USE_FREE_HAIKU)
line("free user / month, as-is", f"{ai_free:.3f}")
line("free user / month, Haiku + no free parse", f"{ai_free_haiku:.3f}")
print(f"\n  {'active free users':>18} {'as-is':>12} {'fixed':>12}")
for u in (250, 1000, 2500, 5000, 10000, 25000):
    print(f"  {u:>18,} {FREE_FIRST_FIXED + u * ai_free:>11,.0f} {FREE_FIRST_FIXED + u * ai_free_haiku:>11,.0f}")

print("\n=== 6. Fixed overhead (excl. Enable Banking) " + "=" * 19)
for k, v in FIXED.items():
    line(k, f"{v:.2f}")
other_fixed = sum(FIXED.values())
line("TOTAL, non-EB / MONTH", f"{other_fixed:.2f}")
line("Enable Banking, year 1 floor", f"{EB_RAMP[1][0]:.2f}")
line("TOTAL FIXED / MONTH, year 1", f"{other_fixed + EB_RAMP[1][0]:.2f}")

# ══════════════════════════════════════════════════════════════════════════════
print("\n=== 7. THE REAL P&L — Enable Banking's actual contract " + "=" * 9)
print("""
  Revenue and AI scale with paid users; Enable Banking scales with ACCOUNTS, and
  is a step function, not a rate. Contribution below EXCLUDES Enable Banking; the
  EB column is the whole bill at that scale.
""")

# revenue+AI contribution per paid user, before any Enable Banking cost
contrib_ex_eb = rev_blend - ai_blend - drag

def pnl(paid, year):
    accounts = paid * PCT_BANK_CONNECTED * ACCTS_PER_BANK_USER
    eb = eb_cost(accounts, year)
    gross = paid * contrib_ex_eb
    return accounts, eb, gross - eb - other_fixed

for year in (1, 2, 3, 4):
    label = f"year {year}" + ("  (standard pricing kicks in)" if year == 4 else
                              f"  ({EB_RAMP[year][0]:,.0f}/mo, {EB_RAMP[year][1]:,} accts incl.)")
    print(f"  {label}")
    print(f"  {'paid users':>11} {'accounts':>10} {'EB bill':>10} {'net/mo':>10}")
    for paid in (250, 500, 1000, 2000, 3000, 5000, 10000):
        accounts, eb, net_mo = pnl(paid, year)
        print(f"  {paid:>11,} {accounts:>10,.0f} {eb:>10,.0f} {net_mo:>10,.0f}")
    # break-even search
    be = next((p for p in range(50, 60_001, 25) if pnl(p, year)[2] > 0), None)
    line("  BREAK-EVEN paid users", f"{be:,}" if be else "not reached <60k")
    print()

def fmt_be(b):
    return f"{b:,}" if b else "never"

print("  Sensitivity — accounts per bank-connected user is the dominant unknown:")
print(f"  {'accts/user':>11} {'yr1 break-even':>16} {'yr4 break-even':>16}")
_orig = ACCTS_PER_BANK_USER
for a in (1.0, 1.5, 2.0, 2.5, 3.0, 4.0):
    ACCTS_PER_BANK_USER = a
    be1 = next((p for p in range(50, 60_001, 25) if pnl(p, 1)[2] > 0), None)
    be4 = next((p for p in range(50, 60_001, 25) if pnl(p, 4)[2] > 0), None)
    print(f"  {a:>11.1f} {fmt_be(be1):>16} {fmt_be(be4):>16}")
ACCTS_PER_BANK_USER = _orig

print(f"""
  THE YEAR-4 CLIFF
  The ramp ends at 1,000/mo for 2,000 included accounts. Standard pricing has a
  {EB_STANDARD_MINIMUM:,.0f} EUR/mo MINIMUM, which at 0.50/account buys {EB_STANDARD_MINIMUM/0.50:,.0f} accounts.
  So unless you hold >= {EB_STANDARD_MINIMUM/0.50:,.0f} accounts
  (~{EB_STANDARD_MINIMUM/0.50/(PCT_BANK_CONNECTED*ACCTS_PER_BANK_USER):,.0f} paid users at {PCT_BANK_CONNECTED:.0%} connected x {ACCTS_PER_BANK_USER} accts)
  when the ramp ends, the bill jumps 50% for zero extra capacity.
""")

# ══════════════════════════════════════════════════════════════════════════════
print("=== 8. WHAT ACTUALLY FIXES IT " + "=" * 33)
print("""
  Section 7 says the business never breaks even. Enable Banking is NOT the reason.
  The reason is section 5: at 5% conversion each paid user carries 19 free users,
  whose AI cost (0.11 each) is 2.09 — more than the 3.21 blended revenue can bear
  once AI and bank costs are paid. Every bank-connected user added ABOVE the
  allowance then costs 0.50 x accts, which exceeds what they contribute.

  So the levers are the free tier's AI cost, conversion, and accounts per user.
  The interesting one: moving categorize / parse-receipt / suggest-treat ON-DEVICE
  (Apple Core AI, PLAN_2026-08-12_native_ios.md §4) drives free-tier AI toward
  zero on iOS. That was justified on privacy grounds. It is also what closes the model.
""")

scenarios = [
    ("as-is (today)",                  ai_free,       CONVERSION, 2.5),
    ("free tier on Haiku",             ai_free_haiku, CONVERSION, 2.5),
    ("free tier on Haiku, 10% conv",   ai_free_haiku, 0.10,       2.5),
    ("free tier ON-DEVICE (iOS)",      0.0,           CONVERSION, 2.5),
    ("on-device, 4 accts/user",        0.0,           CONVERSION, 4.0),
    ("on-device, 1 acct/user",         0.0,           CONVERSION, 1.0),
]
print(f"  {'scenario':<32} {'contrib/paid':>13} {'yr1 B/E':>9} {'yr4 B/E':>9}")
for name, free_ai, conv, accts in scenarios:
    d = (1 - conv) / conv * free_ai
    c = rev_blend - ai_blend - d

    def pnl_s(paid, year, _c=c, _a=accts):
        return paid * _c - eb_cost(paid * PCT_BANK_CONNECTED * _a, year) - other_fixed

    b1 = next((p for p in range(50, 60_001, 25) if pnl_s(p, 1) > 0), None)
    b4 = next((p for p in range(50, 60_001, 25) if pnl_s(p, 4) > 0), None)
    print(f"  {name:<32} {c:>13.2f} {fmt_be(b1):>9} {fmt_be(b4):>9}")
ACCTS_PER_BANK_USER = _orig

print(f"""
  Three things this table says that are not obvious:

  1. Conversion barely matters once free-tier AI is near zero. It only ever mattered
     as a multiplier on free-user AI cost — kill the cost and the 19:1 ratio is
     harmless. Chasing conversion is the wrong fix; chasing free-tier cost is right.

  2. Accounts per user does not matter at your scale either. The {EB_STANDARD_MINIMUM:,.0f} EUR/mo
     minimum covers {EB_STANDARD_MINIMUM/0.50:,.0f} accounts, so capping accounts per user buys nothing
     until you are past ~{EB_STANDARD_MINIMUM/0.50/PCT_BANK_CONNECTED:,.0f} paid users. Do not build that gate yet.

  3. Read the yr4 column, not yr1. Year 4 is the {EB_STANDARD_MINIMUM:,.0f} EUR/mo minimum, and a plan
     that only works during the ramp is a plan to fail in month 37.
""")
