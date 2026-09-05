"""Invariant: at most ONE swipe row is ever revealed.

The regression: the open row was tracked as an ELEMENT reference. A list rebuild
replaces every row, so that reference went stale — closing "the open row" then
shut a detached ghost while the row actually on screen kept its inline
translateX(-74px) and stayed revealed forever. Swiping several rows in turn left
two or three Remove buttons on screen at once, which read as the tile flickering
between states.

Drives real drags across several rows, with list rebuilds in between, and
asserts the invariant after every step.
"""
import json, sys
from playwright.sync_api import sync_playwright

URL = "http://localhost:5173/app.html?demo=1"
ROWS = "#view-mod_watchlist .swipe-row[data-swipe-key]"

OPEN_COUNT = """() => [...document.querySelectorAll('.swipe-face')]
    .filter(f => f.style.transform && f.style.transform !== 'translateX(0px)').length"""

steps, out = [], {}
with sync_playwright() as p:
    b = p.webkit.launch()
    ctx = b.new_context(viewport={"width": 420, "height": 900}, has_touch=True, is_mobile=True)
    pg = ctx.new_page()
    errs = []
    pg.on("pageerror", lambda e: errs.append(str(e)))
    pg.goto(URL)
    pg.wait_for_selector(".bnav-item.active", timeout=25000)
    pg.wait_for_timeout(2500)
    pg.evaluate("try{clearTimeout(RECAP_TIMER);RECAP_ROW=null;}catch(e){}"
                "document.getElementById('modal-root').innerHTML=''")
    pg.evaluate("setView('mod_watchlist')")
    pg.wait_for_selector(ROWS, timeout=10000)
    pg.wait_for_timeout(1200)

    n = pg.evaluate(f"document.querySelectorAll('{ROWS}').length")
    out["rows"] = n

    def swipe(i):
        box = pg.query_selector_all(f"{ROWS} .swipe-face")[i].bounding_box()
        cy = box["y"] + box["height"] / 2
        x0 = box["x"] + 320
        pg.mouse.move(x0, cy); pg.mouse.down()
        for k in range(1, 13):
            pg.mouse.move(x0 - k * 9, cy); pg.wait_for_timeout(12)
        pg.mouse.up(); pg.wait_for_timeout(650)

    # swipe each of the first few rows in turn — the exact sequence in the video
    for i in range(min(4, n)):
        swipe(i)
        steps.append({"after_swiping_row": i, "rows_open": pg.evaluate(OPEN_COUNT)})
        # and again with a rebuild landing between swipes
        pg.evaluate("renderWatchlist()"); pg.wait_for_timeout(400)
        steps.append({"after_rebuild_following_row": i, "rows_open": pg.evaluate(OPEN_COUNT)})

    out["steps"] = steps
    # a tap outside must close the last one
    pg.mouse.move(210, 120); pg.mouse.down(); pg.mouse.up(); pg.wait_for_timeout(600)
    out["open_after_tapping_away"] = pg.evaluate(OPEN_COUNT)
    ctx.close(); b.close()

out["errors"] = [e for e in errs if "frankfurter" not in e]
print(json.dumps(out, indent=2))

fails = [f"{s}" for s in steps if s["rows_open"] > 1]
if out["open_after_tapping_away"] != 0:
    fails.append(f"a row stayed open after tapping away ({out['open_after_tapping_away']})")
if not any(s["rows_open"] == 1 for s in steps):
    fails.append("no row ever opened - the drag did not take")
if out["errors"]:
    fails.append(f"page errors: {out['errors']}")

if fails:
    print("\nFAILED - more than one row revealed at once:")
    for f in fails: print("  -", f)
    sys.exit(1)
print("\nAt most one row revealed, across every swipe and rebuild.")
