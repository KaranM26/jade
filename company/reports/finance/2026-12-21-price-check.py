#!/usr/bin/env python3
"""Price check 2026-12-21: Plus 4.99 / Max 8.99 a month. SCENARIO MODEL, not a forecast.
Run: python3 -I company/reports/finance/2026-12-21-price-check.py      (no network, no files read)
Sources and the status of every input: 2026-12-21-price-check.md. USD is treated as EUR 1:1 (house rule; ECB
rate 10 Dec 1.0855, so AI costs are overstated by about 8%)."""
import math

# ---------- unit costs, EUR per use ----------
SONNET_IN, SONNET_OUT = 2/1e6, 10/1e6            # Anthropic price page, read 2026-12-21
PARSE = [(3831,1139),(7076,2376),(5761,1840),(5224,1376),(5525,1712)]   # MEASURED: JADE_USAGE logs, 2026-12-21
parse_cost = sum(i*SONNET_IN+o*SONNET_OUT for i,o in PARSE)/len(PARSE)
C = dict(ask=0.012,        # ESTIMATE (11-19): Sonnet, as deployed (ask-finly v32, checked 2026-12-21)
         research=0.06,    # ESTIMATE (11-19) ceiling: 3 searches + result tokens
         check=0.012,      # cycle_check runs the same Sonnet call
         imp=parse_cost,   # MEASURED, n=5, one small batch each
         cat=0.026,        # ESTIMATE (11-05)
         receipt=0.003,    # ASSUMED, Haiku
         pulse=0.12,       # ESTIMATE: 4 searches 0.04 + ~25K in 0.05 + ~2.5K out 0.025
         discover=0.02,    # ESTIMATE: Sonnet, NO web search in the code; ~1K in, ~1.5K out
         stock=0.001)      # ESTIMATE: Haiku
C_CAP = dict(C, imp=0.10)                        # at the caps assume bigger statements (11-05 estimate)
HAIKU = 0.0007                                   # Ask on Haiku (11-05)
WORST_IMPORT = 4*(15000*SONNET_IN+16000*SONNET_OUT)   # 4 batches x 45k chars (~15K tokens), full 16K output each

def haiku(c): return dict(c, ask=HAIKU, check=HAIKU)
def cost(u, c=C): return sum(c[k]*n for k,n in u.items())

PLUS = dict(ask=27, research=3, check=4, imp=2, cat=2, receipt=4)                                  # ASSUMED typical
MAX  = dict(ask=22, research=8, check=4, imp=2, cat=2, receipt=4, pulse=4, discover=4, stock=15)   # ASSUMED typical
PLUS_CAP = dict(ask=270, research=30, check=30, imp=30, cat=60, receipt=60)                        # entitlements.ts
MAX_CAP  = dict(ask=220, research=80, check=30, imp=30, cat=60, receipt=60, pulse=4, discover=20, stock=60)

# ---------- revenue ----------
def net(price, vat=.20, store=.15): return price/(1+vat)*(1-store)
P, M = 4.99, 8.99
OTHER = 25 + 8.25                                # Supabase Pro at launch (today: FREE plan) + Apple 99/yr

def bank(accounts, floor=500):
    """Enable Banking quote: monthly floor, else 0.50 / 0.30 / 0.20 per account by band (bands assumed marginal)."""
    f = .5*min(accounts,5000) + .3*max(0,min(accounts,15000)-5000) + .2*max(0,accounts-15000)
    return max(floor, f)
def hand(n, c, acc=1, floor=500, lic=0): return n*c - bank(n*acc, floor) - OTHER - lic
def breakeven(c, acc=1, floor=500, lic=0):
    for n in range(1, 60001):
        if hand(n, c, acc, floor, lic) >= 0:
            fails = next((k for k in range(n, 20001) if hand(k, c, acc, floor, lic) < 0), None)
            return f"{n}" + (f" (loses again from {fails})" if fails else "")
    return "never"
def h(t): print("\n"+t+"\n"+"-"*len(t))
def e(x): return f"{x:8.2f}"

# regression: the 11-19/December figures must still come out
assert round(2.43*.85-(.36+.20+.052),2)==1.45 and math.ceil(533.25/(2.43*.85-.612))==367

cp, cm = cost(PLUS), cost(MAX)
h("0. Variable cost per payer-month, EUR (bank accounts are NOT in here; they are in the fixed/bank line)")
print(f"measured cost per import: {parse_cost:.4f}   largest possible import: {WORST_IMPORT:.2f}")
for n,u,uc in (("Plus",PLUS,PLUS_CAP),("Max",MAX,MAX_CAP)):
    print(f"{n:5s} typical {cost(u):6.2f} (Haiku-first {cost(u,haiku(C)):5.2f})   at today's caps {cost(uc,C_CAP):6.2f} (Haiku-first {cost(uc,haiku(C_CAP)):5.2f})")
print("Max typical by line:", {k: round(C[k]*v,3) for k,v in MAX.items()})
print("Max caps by line:   ", {k: round(C_CAP[k]*v,2) for k,v in MAX_CAP.items()})

h("1. Contribution per payer-month (net price - typical variable cost; before bank and fixed costs)")
print(f"{'price':22s}{'net AT15':>9s}{'AT 15%':>9s}{'AT 26%':>9s}{'DE 15%':>9s}{'DE 26%':>9s}")
for name,pr,v in (("Plus 4.99/mo",P,cp),("Plus 3.49/mo",3.49,cp),("Plus 34.99/yr",34.99/12,cp),
                  ("Max 8.99/mo",M,cm),("Max 6.99/mo",6.99,cm),("Max 59.99/yr",59.99/12,cm)):
    print(f"{name:22s} {e(net(pr))} "+" ".join(e(net(pr,vat,s)-v) for vat in (.20,.19) for s in (.15,.26)))

h("2. Break-even payers (AT VAT, year-1 bank floor 500, typical use, no market-data licence)")
mixes = (("Plus only",0),("10% Max",.10),("25% Max",.25))
def mix(share, store=.15, c=C): return (1-share)*(net(P,store=store)-cost(PLUS,c)) + share*(net(M,store=store)-cost(MAX,c))
print(f"{'mix':12s}{'store':>6s}{'contrib':>9s}   accounts per payer: 1 | 2 | 5")
for name,s in mixes:
    for st in (.15,.26):
        print(f"{name:12s}{st:6.0%}{mix(s,st):9.2f}   "+" | ".join(breakeven(mix(s,st),a) for a in (1,2,5)))
print("Haiku-first, Plus only, 15%:", round(mix(0,c=haiku(C)),2), "->", breakeven(mix(0,c=haiku(C))))
print("today's proposal, Plus 34.99/yr, same new cost basis:", breakeven(net(34.99/12)-cp), "  3.49/mo:", breakeven(net(3.49)-cp))

h("3. Left per month BEFORE income tax and social insurance (AT VAT, year 1)")
N = (200,500,1000,2000)
print(f"{'mix':12s}{'store':>6s}{'acc':>4s}"+"".join(f"{n:>9d}" for n in N))
for name,s in mixes:
    for st in (.15,.26):
        for a in (1,2,5): print(f"{name:12s}{st:6.0%}{a:4d}"+"".join(f"{hand(n,mix(s,st),a):9.0f}" for n in N))

h("4. Bank price steps: Plus only, 15%")
for lab,fl in (("Y1 500",500),("Y2 750",750),("Y3 1000",1000),("after: 1500",1500)):
    for a in (1,2,5): print(f"{lab:12s} acc {a}: break-even {breakeven(mix(0),a,fl):26s}"+"".join(f"{hand(n,mix(0),a,fl):9.0f}" for n in N))

h("5. Free users are not in 1-4. Cost per PAYER, by conversion (free user at the free caps)")
FREE = dict(ask=5, check=4.3, imp=1, cat=2, receipt=4)
fs = cost(FREE, dict(C, imp=.005, cat=.0013)); fh = cost(FREE, haiku(dict(C, imp=.005, cat=.0013)))
print(f"one free user using every free cap: {fs:.3f} on Sonnet (as deployed), {fh:.3f} Haiku-first")
for conv in (.02,.05,.10):
    r=(1-conv)/conv
    print(f"conversion {conv:4.0%}: {r:4.0f} free per payer -> Sonnet {r*fs:5.2f}, Haiku-first {r*fh:5.2f} per payer-month"
          f" | Plus contribution left {mix(0)-r*fs:6.2f} / {mix(0,c=haiku(C))-r*fh:5.2f}")

h("6. At the caps: does the plan lose money? (net - variable; bank excluded)")
def capcase(name,u,price,c): print(f"{name:58s} cost {cost(u,c):6.2f}  left at 15% {net(price)-cost(u,c):7.2f}  at 26% {net(price,store=.26)-cost(u,c):7.2f}")
five = lambda u,**k: dict(u, imp=5, **k)
capcase("Plus today's caps (also Karan's month one: 30 imports)",PLUS_CAP,P,C_CAP)
capcase("Plus 5 imports (Karan's later months)",five(PLUS_CAP),P,C_CAP)
capcase("Plus 5 imports, Haiku-first",five(PLUS_CAP),P,haiku(C_CAP))
capcase("Plus 5 imports, Haiku-first, 15 categorize, 15 research",five(PLUS_CAP,cat=15,research=15),P,haiku(C_CAP))
capcase("  same, month one with 30 imports",dict(PLUS_CAP,cat=15,research=15),P,haiku(C_CAP))
capcase("Max today's caps",MAX_CAP,M,C_CAP)
capcase("Max 5 imports, Haiku-first",five(MAX_CAP),M,haiku(C_CAP))
capcase("Max 5 imports, Haiku-first, 15 categorize, 30 research",five(MAX_CAP,cat=15,research=30),M,haiku(C_CAP))
print(f"30 imports instead of 5 in month one: once {25*parse_cost:.2f} at measured size, {25*.10:.2f} at 0.10, {25*WORST_IMPORT:.2f} if all are the largest possible")

h("7. Market-data licence: OPEN. Extra payers per 100 a month")
for name,s in mixes: print(f"{name:12s} 100/{mix(s):.2f} = {100/mix(s):.0f} more payers; break-even with 100: {breakeven(mix(s),lic=100)}")

h("8. Churn (Plus 4.99, 15%, contribution before bank/fixed)")
for ch in (.03,.05,.10,.15):
    print(f"{ch:4.0%} a month: stays {1/ch:4.0f} months, worth {mix(0)/ch:6.2f} in total; to hold 500 payers replace {500*ch:.0f} a month")
be = 500
h("9. Yearly price beside 4.99 (contribution over 12 months; monthly payer = expected over 12 months)")
for y in (34.99,39.99,44.99,49.99):
    c=net(y/12)-cp; print(f"{y}/yr: {1-y/(12*P):4.0%} off, {c:5.2f} a month, {12*c:6.2f} a year, break-even {breakeven(c)}")
for ch in (0,.05,.10,.15):
    m=sum((1-ch)**k for k in range(12)); print(f"monthly payer at {ch:4.0%} churn: {m:4.1f} months, {m*mix(0):6.2f} in the first year")

h("10. ESTIMATE for a tax adviser: Austrian self-employed, 2026 rates (2027 not confirmed), app is the only income")
BR=((13539,0),(21992,.20),(36458,.30),(70365,.40),(104859,.48),(1e6,.50))
def itax(x):
    t=lo=0
    for hi,r in BR: t+=max(0,min(x,hi)-lo)*r; lo=hi
    return t
def after(pm, marginal=None):
    y=pm*12
    if y<=0: return pm
    base=min(max(y/12,551.10),8085)*12
    sv=base*(.185+.068+.0153)+12.95*12
    taxable=max(0,(y-sv)); taxable-=.15*min(taxable,33000)
    return (y-sv-(itax(taxable) if marginal is None else marginal*taxable))/12
print(f"{'Plus only, 15%, 1 account':34s}"+"".join(f"{n:>9d}" for n in N))
for lab,f in (("before tax",lambda x:x),("after, app is only income",after),("after, on top of a 40%-bracket job",lambda x:after(x,.40))):
    print(f"{lab:34s}"+"".join(f"{f(hand(n,mix(0))):9.0f}" for n in N))
print(f"Small-business VAT exemption (under 55,000/yr): foreign suppliers' 20% reverse charge would not be deductible: +{.2*(500+25):.0f} a month fixed, +{.2*cp:.2f} per Plus payer")

h("11. What moves Plus break-even and money left at 1,000 payers (base: 15%, 1 account)")
b=mix(0)
for lab,c,a in (("base",b,1),("store 26%",mix(0,.26),1),("2 accounts",b,2),("5 accounts",b,5),("Haiku-first",mix(0,c=haiku(C)),1),
                ("usage doubled",net(P)-2*cp,1),("free users, 5% convert, Sonnet",b-19*fs,1),("free users, 2% convert, Sonnet",b-49*fs,1),
                ("free users, 5% convert, Haiku-first",mix(0,c=haiku(C))-19*fh,1)):
    print(f"{lab:38s} contrib {c:6.2f}  break-even {breakeven(c,a):28s} at 1,000: {hand(1000,c,a):8.0f}")
