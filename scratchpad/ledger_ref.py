"""Independent reference of Jade's money model (spec: all-flows 1.5-1.7, D-founder-24/26/28/32/35/36).
Written from the spec text only. Stdlib only. ledger(case) -> dict."""
from decimal import Decimal, ROUND_HALF_UP

BILLS = {"housing", "utilities", "phone_internet", "insurance", "subscriptions", "fitness", "debt_repayments", "bills"}

def D(x): return Decimal(repr(x)) if isinstance(x, float) else Decimal(x)
def cents(x): return float(x.quantize(Decimal("0.01"), rounding=ROUND_HALF_UP))
def norm(m): return (m or "").strip().lower()

def ledger(case):
    p = case.get("profile", {}); base = (p.get("currency") or "EUR").upper()
    keys = set(case.get("category_keys", [])); over = p.get("category_groups") or {}
    def group(c):
        g = over.get(c)
        return g if g in ("bills", "everyday") else ("bills" if c in BILLS else "everyday")
    def inwin(r, a, b): return bool(r.get("date")) and a <= r["date"] <= b
    def foreign(r): return (r.get("currency") or base).upper() != base
    out = dict(bills=Decimal(0), everyday=Decimal(0), inc=Decimal(0), mo=Decimal(0), mi=Decimal(0), lo=Decimal(0), li=Decimal(0))
    nc = 0; codes = set()
    def sweep(rows, a, b, isout, cur):
        # one pass over rows in the window: classify each row into exactly one bucket
        nonlocal nc
        for r in rows:
            if not inwin(r, a, b): continue
            if cur:
                if r.get("settled_by"): continue
                if foreign(r): nc += 1; codes.add(r["currency"].upper()); continue
                if r.get("excluded"):
                    if isout and D(r["amount"]) <= 0: continue
                    k = ("lo" if isout else "li") if r.get("debt_linked") else ("mo" if isout else "mi")
                    out[k] += D(r["amount"]); continue
            amt = D(r["amount"])
            if isout:
                c = r.get("category")
                if c in keys: out[group(c)] += amt
            else: out["inc"] += amt
    sweep(case.get("tx", []), case["start"], case["end"], True, True)
    sweep(case.get("income", []), case["start"], case["end"], False, True)
    # previous cycle bill payments by merchant (counted rows only: not excluded, not settled, base currency)
    prev, here = {}, set()
    for r in case.get("tx", []):
        if r.get("excluded") or r.get("settled_by") or foreign(r) or r.get("category") not in keys or group(r["category"]) != "bills": continue
        m = norm(r.get("merchant"))
        if not m: continue
        if inwin(r, case["start"], case["end"]): here.add(m)
        elif inwin(r, case["prev_start"], case["prev_end"]): prev[m] = prev.get(m, Decimal(0)) + D(r["amount"])
    stc = sorted(((m, v) for m, v in prev.items() if m not in here), key=lambda t: (-t[1], t[0]))
    goal = D(p.get("invest_goal") or 0); plan = D(p.get("income") or 0)
    expected = out["inc"] == 0 and plan > 0
    # walk finding 1 / Flow 15 §1.4 (2026-12-26): the plan's pay is never "in"; it is its own expected line
    min_ = out["inc"]
    o = out["bills"] + out["everyday"]; left = min_ - o
    free = left - sum((v for _, v in stc), Decimal(0)) - goal if goal > 0 else None
    thr = Decimal(0) if goal > min_ else max(Decimal(0), goal)
    return dict(money_in=cents(min_), in_is_expected=expected, expected_in=cents(plan * D(case.get("share", 1))) if expected else None, bills=cents(out["bills"]), everyday=cents(out["everyday"]),
        out=cents(o), left_over=cents(left), still_to_come=[[m, cents(v)] for m, v in stc],
        free_to_spend=None if free is None else cents(free), is_short=(not expected) and left < thr,
        moved_out=cents(out["mo"]), moved_in=cents(out["mi"]), loan_out=cents(out["lo"]), loan_in=cents(out["li"]),
        not_counted=nc, not_counted_codes=sorted(codes))
