#!/usr/bin/env python3
"""January 2027 pack tables. Run: python3 -I company/reports/finance/2027-01-pack.py
Uses the 2026-12-21 price-check model next to it, unchanged."""
import runpy, io, contextlib, pathlib
with contextlib.redirect_stdout(io.StringIO()):
    g = runpy.run_path(str(pathlib.Path(__file__).with_name("2026-12-21-price-check.py")))
net, cp, be, hand, C, hk = g["net"], g["cp"], g["breakeven"], g["hand"], g["C"], g["haiku"]
cph = g["cost"](g["PLUS"], hk(C))
print("1. Plus only, AT VAT, year-1 bank minimum, typical use, 1 account per payer. Break-even: no licence | $149 | $124")
for name, pr in (("34.99/yr (offering)", 34.99/12), ("39.99/yr", 39.99/12), ("49.99/yr", 49.99/12), ("4.99/mo", 4.99)):
    for lab, v in (("Sonnet", cp), ("Haiku-first", cph)):
        for st in (.15, .26):
            c = net(pr, store=st) - v
            print(f"{name:20s}{lab:12s}{st:4.0%}  contribution {c:5.2f}  " + " | ".join(be(c, lic=L) for L in (0, 149, 124))
                  + f"   left at 500: {hand(500, c):6.0f}  at 1,000: {hand(1000, c):6.0f}")
print("\n2. From December's 1.45 to 1.39 (34.99/yr, Sonnet, 15%)")
steps = [("December", 2.43*.85-.612), ("measured import cost (0.10 -> 0.028, 2 a month)", 2*(.10-C["imp"])),
         ("3 of the 30 questions counted as research", -3*(C["research"]-C["ask"])),
         ("4 cycle checks", -4*C["check"]), ("4 receipts", -4*C["receipt"])]
t = 0
for l, v in steps: t += v; print(f"  {l:52s}{v:7.3f}  -> {t:6.3f}")
print(f"  model: {net(34.99/12)-cp:.3f} (difference is rounding of the net price)")
print("\n3. AI cost of one friend on Max:", f"typical {g['cm']:.2f}, at the ordinary Max caps {g['cost'](g['MAX_CAP'], g['C_CAP']):.2f} a month; comped users are never blocked at the caps")
print("\n4. Known burn a month: Apple", round(99/12, 2), "+ Supabase 0 (Free plan) + Anthropic UNKNOWN + Enable Banking: no evidence of a charge")
