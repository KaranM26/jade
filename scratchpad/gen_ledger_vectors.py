import json, hashlib, os, sys
H = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, H)
from ledger_ref import ledger
OUT = "/private/tmp/claude-501/s/582382986268/scratchpad/ledger-v1.json"
HERO = os.path.join(H, "..", "native/ios/JadeApp/Tests/JadeCoreTests/hero_vectors.json")
KEYS = ["housing","utilities","phone_internet","insurance","subscriptions","fitness","debt_repayments","bills","groceries","eating_out","transport","shopping","travel","gifting","other"]
S, E_, PS, PE = "2026-11-28", "2026-12-27", "2026-10-28", "2026-11-27"
n = [0]
def t(date, amount, category, merchant="M", **kw):
    n[0] += 1; return dict(id="t%03d" % n[0], date=date, amount=amount, category=category, merchant=merchant, **kw)
def inc(date, amount, **kw):
    n[0] += 1; return dict(id="i%03d" % n[0], date=date, amount=amount, category="income", merchant="Employer", **kw)
def prof(goal=0, income=0, groups=None, cur="EUR"):
    return dict(income=income, invest_goal=goal, currency=cur, category_groups=groups or {})
cases = []
def case(name, why, tx=(), income=(), profile=None, keys=None, start=S, end=E_, ps=PS, pe=PE):
    cases.append(dict(name=name, why=why, input=dict(start=start, end=end, prev_start=ps, prev_end=pe,
        profile=profile or prof(), category_keys=list(keys or KEYS), tx=list(tx), income=list(income))))

anchor_tx = [t("2026-11-30", 800, "housing", "Landlord"), t("2026-12-02", 60, "fitness", "Gym"), t("2026-12-03", 200, "groceries", "Market"),
             t("2026-12-05", 150, "eating_out", "Cafe"), t("2026-11-05", 40, "phone_internet", "Internet")]
case("anchor_1_5", "1.5 worked example: in 2000, bills 860, everyday 350, left 790, internet 40 to come, save 300, free 450",
     anchor_tx, [inc("2026-11-28", 2000)], prof(300, 2000))
case("pay_not_arrived", "no income yet and plan income 2000: money in is what came in (0), the plan is expected_in on its own line, never short (walk finding 1)",
     [t("2026-12-01", 3000, "housing")], [], prof(0, 2000))
case("no_income_no_plan", "nothing arrived and no plan income: money in 0, not expected, short when out > 0",
     [t("2026-12-01", 10, "groceries")], [], prof(0, 0))
case("bills_to_everyday", "subscriptions moved to everyday by category_groups", [t("2026-12-01", 15, "subscriptions"), t("2026-12-02", 700, "housing")],
     [inc("2026-11-29", 2000)], prof(groups={"subscriptions": "everyday"}))
case("everyday_to_bills", "groceries moved to bills by category_groups", [t("2026-12-01", 120, "groceries"), t("2026-12-02", 30, "shopping")],
     [inc("2026-11-29", 2000)], prof(groups={"groceries": "bills"}))
case("custom_default_everyday", "a custom category with no group is everyday", [t("2026-12-01", 25, "pets")], [inc("2026-11-29", 500)],
     prof(), KEYS + ["pets"])
case("custom_set_bills", "a custom category set to bills counts as bills", [t("2026-12-01", 90, "childcare")], [inc("2026-11-29", 500)],
     prof(groups={"childcare": "bills"}), KEYS + ["childcare"])
case("legacy_keys_counted", "legacy gambling/gaming count (everyday) when listed in category_keys",
     [t("2026-12-01", 20, "gambling"), t("2026-12-02", 30, "gaming")], [inc("2026-11-29", 500)], prof(), KEYS + ["gambling", "gaming"])
case("category_not_in_keys", "a category not in category_keys is left out of bills and everyday",
     [t("2026-12-01", 20, "gambling"), t("2026-12-02", 30, "groceries"), t("2026-12-03", 40, "housing")], [inc("2026-11-29", 500)],
     prof(), [k for k in KEYS if k != "housing"])
case("stc_case_and_spaces", "same merchant in different case/spaces counts as one: prev sum 30, not paid this cycle",
     [t("2026-11-01", 10, "subscriptions", "Netflix"), t("2026-11-10", 20, "subscriptions", "  NETFLIX ")], [inc("2026-11-29", 500)])
case("stc_paid_this_cycle_other_case", "a bill paid this cycle under another case/spacing is no longer to come",
     [t("2026-11-01", 10, "subscriptions", "Netflix"), t("2026-12-05", 11, "subscriptions", " netflix  ")], [inc("2026-11-29", 500)])
case("stc_ties", "equal amounts sort by name; larger first", [t("2026-11-01", 20, "insurance", "Zeta"), t("2026-11-02", 20, "utilities", "Alpha"),
     t("2026-11-03", 20, "housing", "mid"), t("2026-11-04", 50, "bills", "Big")], [inc("2026-11-29", 500)])
case("stc_ignores_everyday_and_overridden", "everyday prev payments not to come; groceries overridden to bills is",
     [t("2026-11-01", 80, "groceries", "Lidl"), t("2026-11-02", 15, "shopping", "Shop")], [inc("2026-11-29", 500)], prof(groups={"groceries": "bills"}))
case("stc_skips_excluded_settled", "prev excluded or settled rows are not bills still to come",
     [t("2026-11-01", 40, "utilities", "Power", excluded=True), t("2026-11-02", 40, "utilities", "Gas", excluded=True, settled_by="r1")], [inc("2026-11-29", 500)])
case("savings_above_income", "goal 1500 above money in 1000: short threshold is 0 (D-32); left 100 not short",
     [t("2026-12-01", 900, "housing")], [inc("2026-11-29", 1000)], prof(1500))
case("savings_above_income_short", "goal above money in, left -0.01: short", [t("2026-12-01", 1000.01, "housing")], [inc("2026-11-29", 1000)], prof(1500))
case("short_exactly_zero_no_goal", "left exactly 0, no goal: not short", [t("2026-12-01", 100, "groceries")], [inc("2026-11-29", 100)])
case("short_one_cent_below_zero", "left -0.01, no goal: short", [t("2026-12-01", 100.01, "groceries")], [inc("2026-11-29", 100)])
case("short_exactly_goal", "left exactly the goal 300: not short", [t("2026-12-01", 700, "groceries")], [inc("2026-11-29", 1000)], prof(300))
case("short_one_cent_below_goal", "left 299.99 with goal 300: short", [t("2026-12-01", 700.01, "groceries")], [inc("2026-11-29", 1000)], prof(300))
case("goal_equals_income", "goal equal to money in is not 'above': threshold is the goal 1000; left 999.99 is short",
     [t("2026-12-01", 0.01, "groceries")], [inc("2026-11-29", 1000)], prof(1000))
case("moved_out_in", "own-account moves are shown, never counted", [t("2026-12-01", 300, "other", "Savings", excluded=True), t("2026-12-02", 50, "groceries")],
     [inc("2026-11-29", 1000), inc("2026-12-03", 200, excluded=True)])
case("loan_out_in", "excluded + debt_linked is a loan line, not moved (D-35/36)",
     [t("2026-12-01", 150, "other", "Family", excluded=True, debt_linked="d1"), t("2026-12-02", 20, "groceries"), t("2026-12-03", 60, "other", "Mum", excluded=True)],
     [inc("2026-11-29", 1000), inc("2026-12-03", 400, excluded=True, debt_linked="d1"), inc("2026-12-04", 25, excluded=True)])
case("debt_linked_not_excluded", "debt_linked alone (not excluded) still counts as an ordinary row", [t("2026-12-01", 100, "debt_repayments", "Bank", debt_linked="d2")],
     [inc("2026-11-29", 1000, debt_linked="d2")])
case("settled_by_row", "a bank row a receipt now counts instead (settled_by, always also excluded, Flow 12) is in nothing, not moved",
     [t("2026-12-01", 40, "groceries", "Shop"), t("2026-12-01", 40, "groceries", "Shop", excluded=True, settled_by="r9"), t("2026-12-02", 70, "other", "X", excluded=True, settled_by="r9")],
     [inc("2026-11-29", 500)])
case("foreign_two_codes", "rows in USD and GBP are left out and counted: 4 not counted, codes GBP, USD",
     [t("2026-12-01", 50, "shopping", currency="USD"), t("2026-12-02", 60, "travel", currency="gbp"), t("2026-12-03", 10, "groceries", currency="EUR"), t("2026-12-04", 5, "groceries")],
     [inc("2026-11-29", 500), inc("2026-11-30", 100, currency="USD")])
case("foreign_excluded_row", "a foreign-currency excluded row is not counted in moved either",
     [t("2026-12-01", 80, "other", excluded=True, currency="CHF")], [inc("2026-11-29", 500)])
case("foreign_settled_row", "a receipt-settled row is no payment: in nothing, not listed as not counted, whatever its currency",
     [t("2026-12-01", 80, "shopping", excluded=True, settled_by="r1", currency="CHF")], [inc("2026-11-29", 500)])
case("foreign_moves_and_loans", "foreign moved-in and foreign loan rows (out and in) are in no line, only in not counted",
     [t("2026-12-01", 30, "other", excluded=True, debt_linked="d1", currency="CHF"), t("2026-12-02", 10, "other", excluded=True)],
     [inc("2026-11-29", 500), inc("2026-12-03", 70, excluded=True, currency="USD"), inc("2026-12-04", 40, excluded=True, debt_linked="d1", currency="USD"),
      inc("2026-12-05", 15, excluded=True)])
case("excluded_non_positive_out", "a moved money-out row with amount 0 or below is in no line",
     [t("2026-12-01", -50, "other", excluded=True), t("2026-12-02", 0, "other", excluded=True), t("2026-12-03", 25, "other", excluded=True)], [inc("2026-11-29", 500)])
case("foreign_outside_cycle", "a foreign row outside the cycle is not counted as not-counted",
     [t("2026-11-27", 80, "shopping", currency="USD"), t("2026-12-28", 80, "shopping", currency="USD")], [inc("2026-11-29", 500)])
case("foreign_base_other", "profile base currency is not EUR: EUR rows are the foreign ones",
     [t("2026-12-01", 80, "shopping", currency="EUR"), t("2026-12-02", 20, "shopping", currency="DKK"), t("2026-12-03", 5, "shopping")], [inc("2026-11-29", 500)],
     prof(cur="DKK"))
case("edges_inclusive", "start and end day count; the day before and after do not",
     [t("2026-11-27", 1, "groceries"), t("2026-11-28", 2, "groceries"), t("2026-12-27", 4, "groceries"), t("2026-12-28", 8, "groceries")],
     [inc("2026-11-27", 10), inc("2026-11-28", 20), inc("2026-12-27", 40), inc("2026-12-28", 80)])
case("rounding_0_1_0_2", "0.1 + 0.2 sums to 0.30 and left over is exact cents", [t("2026-12-01", 0.1, "groceries"), t("2026-12-02", 0.2, "eating_out")], [inc("2026-11-29", 1.1)])
case("rounding_many_cents", "33 payments of 19.99 and income 1000.01 stay exact to the cent", [t("2026-12-01", 19.99, "groceries") for _ in range(33)], [inc("2026-11-29", 1000.01)])
case("negative_left_over", "spent more than came in: negative left over, short", [t("2026-12-01", 1500, "housing"), t("2026-12-02", 600.5, "groceries")], [inc("2026-11-29", 1000)], prof(100))
case("refund_nets_category", "a refund (negative amount) lowers its category", [t("2026-12-01", 80, "shopping"), t("2026-12-05", -20, "shopping", "Zalando")], [inc("2026-11-29", 500)])
case("free_to_spend_negative", "free to spend can go negative: left 100, still 40, goal 300 gives -240",
     [t("2026-11-01", 40, "utilities", "Power"), t("2026-12-01", 900, "groceries")], [inc("2026-11-29", 1000)], prof(300))
case("no_goal_no_free", "without a goal free to spend is null though bills are still to come", [t("2026-11-01", 40, "utilities", "Power")], [inc("2026-11-29", 500)])
case("plan_never_subtracted", "fixed_expenses in the profile (the plan) never change the ledger",
     [t("2026-12-01", 50, "groceries")], [inc("2026-11-29", 1000)], dict(prof(0, 1000), fixed_expenses=[dict(label="Rent", amount=900)], charts_include_fixed=True))

# convert the web blended hero vector(s)
skipped = []
try:
    hv = json.load(open(HERO))
    import calendar
    for v in hv["vectors"]:
        i = v["input"]; p = i["profile"]
        if not (p.get("charts_include_fixed") and p.get("fixed_expenses")): continue
        if p.get("cycle_day") != 1: skipped.append(v["name"]); continue
        y, m, _ = map(int, i["today"].split("-")); py, pm = (y, m - 1) if m > 1 else (y - 1, 12)
        case("web_" + v["name"], "web hero vector (charts_include_fixed with fixed_expenses), calendar month of today; plan not subtracted",
             i["tx"], i["income"], dict(prof(p.get("invest_goal", 0), p.get("income", 0)), fixed_expenses=p["fixed_expenses"], charts_include_fixed=True),
             hv["catKeys"], "%04d-%02d-01" % (y, m), "%04d-%02d-%02d" % (y, m, calendar.monthrange(y, m)[1]),
             "%04d-%02d-01" % (py, pm), "%04d-%02d-%02d" % (py, pm, calendar.monthrange(py, pm)[1]))
except FileNotFoundError: skipped.append("hero_vectors.json missing")

for c in cases: c["expected"] = ledger(c["input"])

# self-check: the 1.5 anchor, plus hand-computed figures
a = cases[0]["expected"]
assert (a["money_in"], a["bills"], a["everyday"], a["left_over"], a["still_to_come"], a["free_to_spend"], a["is_short"]) == (2000, 860, 350, 790, [["internet", 40]], 450, False), a
x = {c["name"]: c["expected"] for c in cases}
assert x["pay_not_arrived"]["in_is_expected"] and x["pay_not_arrived"]["money_in"] == 0 and x["pay_not_arrived"]["expected_in"] == 2000 and not x["pay_not_arrived"]["is_short"]
assert x["rounding_0_1_0_2"]["everyday"] == 0.3 and x["rounding_0_1_0_2"]["left_over"] == 0.8
assert x["stc_ties"]["still_to_come"] == [["big", 50], ["alpha", 20], ["mid", 20], ["zeta", 20]]
assert x["savings_above_income"]["is_short"] is False and x["savings_above_income_short"]["is_short"] is True
assert (x["short_exactly_zero_no_goal"]["is_short"], x["short_exactly_goal"]["is_short"], x["short_one_cent_below_goal"]["is_short"]) == (False, False, True)
assert x["foreign_two_codes"]["not_counted"] == 3 + 0 and x["foreign_two_codes"]["not_counted_codes"] == ["GBP", "USD"], x["foreign_two_codes"]
assert x["edges_inclusive"]["everyday"] == 6 and x["edges_inclusive"]["money_in"] == 60
assert x["free_to_spend_negative"]["free_to_spend"] == -240
assert x["loan_out_in"]["loan_out"] == 150 and x["loan_out_in"]["loan_in"] == 400 and x["loan_out_in"]["moved_out"] == 60 and x["loan_out_in"]["moved_in"] == 25
assert x["settled_by_row"]["everyday"] == 40 and x["settled_by_row"]["moved_out"] == 0
assert len(cases) >= 20

assumptions = [
 "Row buckets are decided in this order: outside the cycle (ignored) -> settled_by (no payment: in nothing, not listed) -> foreign currency (in no line, listed as not counted) -> excluded (moved, or loan when debt_linked; a money-out row needs amount > 0, else it is in nothing) -> counted.",
 "A row without a currency is in the profile's base currency; currency codes compare case-insensitively and are reported upper-case, sorted, unique. not_counted counts rows (tx + income) inside the cycle only.",
 "debt_linked on a row that is NOT excluded has no effect: it counts as an ordinary row. Loan lines are excluded rows with debt_linked. D-35's cap ('only up to what came through; a payback beyond stays out/in') is NOT modelled: the task spec makes every excluded debt_linked row a loan line.",
 "Amounts are summed signed: a negative amount (refund) lowers its category (1.5 Rule 1). Income rows are summed signed too.",
 "settled_by is set only on money-out rows, always together with excluded (Flow 12: a receipt counts instead); income never carries it.",
 "Still to come: only rows that are not excluded, not settled_by, base currency and whose category is in category_keys and in the bills group are considered, in both cycles. Rows outside both windows are ignored. Blank merchants are ignored.",
 "Still-to-come merchant name is output trimmed and lower-cased (the normalised key); ties on amount sort by that key, plain code-point order.",
 "Still-to-come uses category-group overrides (a category moved to bills is still to come; one moved to everyday is not).",
 "Categories not in category_keys are skipped from bills/everyday and from still-to-come, but income rows are never filtered by category.",
 "Planned income (profile.income) is NEVER money in (walk finding 1, 2026-12-26): when NO counted income exists in the cycle, in_is_expected is true and expected_in is the plan (times the first cycle's share); income that is only excluded/foreign/settled counts as none having arrived.",
 "free_to_spend is computed from the unrounded cent-exact figures: left over - sum(still to come) - invest_goal, and is null unless invest_goal > 0. It may be negative and is computed even while income is expected (the app hides the line then).",
 "is_short threshold: invest_goal > money_in -> 0 (D-32), else max(0, invest_goal); short means left_over < threshold strictly. goal == money_in uses the goal as the threshold.",
 "Sums use exact decimal arithmetic on the amounts' decimal text, rounded half-up to cents at the end; money fields are JSON numbers.",
 "The profile's fixed_expenses / charts_include_fixed / cycle_day are plan data and have no effect on the ledger (carried in 'blended' web cases to prove it).",
 "Web blended cases: cycle = calendar month of `today` (only cycle_day == 1 converted); the previous cycle is the preceding calendar month. Web catKeys are used as category_keys; profile currency EUR; hero_vectors rows have no currency.",
]
doc = dict(generated_from="scratchpad/ledger_ref.py", source="ledger_ref.py@" + hashlib.sha256(open(os.path.join(H, "ledger_ref.py"), "rb").read()).hexdigest(),
           assumptions=assumptions, cases=cases)
json.dump(doc, open(OUT, "w"), indent=1, ensure_ascii=False); open(OUT, "a").write("\n")
print("wrote", OUT, len(cases), "cases; skipped web:", skipped)
