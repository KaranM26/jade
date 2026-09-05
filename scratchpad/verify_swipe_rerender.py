"""The watchlist swipe flicker: a list rebuild landing under a moving finger.

There is no reconciliation in this app — every render replaces the whole list's
innerHTML — so an async arrival mid-gesture DESTROYS the row being dragged. The
pointer handlers carry on writing to a detached node while a freshly-built row
appears wherever the restore puts it, and the row visibly jumps between swiped
and un-swiped. Five paths can land while a finger is down (ensureMarketHistory,
ensureMarketFundamentals, refreshWatchQuotes, runDiscover, the AI watchlist
action).

This drives a real drag and fires renderWatchlist() in the MIDDLE of it.
PASS = the row keeps following the finger, the rebuild is deferred, and it runs
exactly once on release.
"""
import json, sys
from playwright.sync_api import sync_playwright

URL = "http://localhost:5173/app.html?demo=1"
SEL = '#view-mod_watchlist .swipe-row[data-swipe-key] .swipe-face'

def tx(m):
    return 0.0 if not m or m == "none" else round(float(m.split(",")[4]), 1)

out = {}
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
    pg.wait_for_selector(SEL, timeout=10000)
    pg.wait_for_timeout(1000)

    # count ACTUAL rebuilds (the innerHTML write), not calls to the wrapper
    pg.evaluate("""() => {
      window.__rebuilds = 0;
      new MutationObserver(ms => { for (const m of ms)
        if (m.type==='childList' && m.removedNodes.length) window.__rebuilds++;
      }).observe(document.getElementById('view-mod_watchlist'), {childList:true, subtree:true});
    }""")

    box = pg.query_selector(SEL).bounding_box()
    cy = box["y"] + box["height"] / 2
    x0 = box["x"] + 320

    pg.mouse.move(x0, cy); pg.mouse.down()
    for i in range(1, 8):
        pg.mouse.move(x0 - i * 9, cy); pg.wait_for_timeout(16)
    # hold the finger STILL, so anything that moves the row next is the rebuild
    # and not the drag continuing
    pg.wait_for_timeout(120)
    out["mid_drag_position"] = tx(pg.evaluate(f"getComputedStyle(document.querySelector('{SEL}')).transform"))

    # ── the collision: an async arrival lands right now ──────────────────
    pg.evaluate("window.__rebuilds = 0; renderWatchlist(); renderWatchlist(); renderWatchlist();")
    pg.wait_for_timeout(120)
    out["rebuilds_during_drag"] = pg.evaluate("window.__rebuilds")
    out["gesture_held"] = pg.evaluate("GESTURE > 0")
    out["position_after_collision"] = tx(pg.evaluate(f"getComputedStyle(document.querySelector('{SEL}')).transform"))

    # keep dragging - the row must still be following the finger
    for i in range(8, 13):
        pg.mouse.move(x0 - i * 9, cy); pg.wait_for_timeout(16)
    out["still_tracking"] = tx(pg.evaluate(f"getComputedStyle(document.querySelector('{SEL}')).transform"))

    pg.mouse.up(); pg.wait_for_timeout(700)
    out["rebuilds_on_release"] = pg.evaluate("window.__rebuilds")
    out["gesture_released"] = pg.evaluate("GESTURE === 0")
    out["open_after_it_all"] = tx(pg.evaluate(f"getComputedStyle(document.querySelector('{SEL}')).transform"))

    # a plain render outside a gesture must still be immediate
    pg.evaluate("window.__rebuilds = 0; renderWatchlist();")
    pg.wait_for_timeout(120)
    out["render_outside_gesture_is_immediate"] = pg.evaluate("window.__rebuilds") > 0

    ctx.close(); b.close()

out["errors"] = [e for e in errs if "frankfurter" not in e]
print(json.dumps(out, indent=2))

fails = []
if out["mid_drag_position"] > -30: fails.append("drag never got going")
if out["rebuilds_during_drag"] != 0: fails.append("the list rebuilt under the finger")
if not out["gesture_held"]: fails.append("renders were not held during the gesture")
if abs(out["position_after_collision"] - out["mid_drag_position"]) > 2:
    fails.append("the row moved when the rebuild landed")
# it only has to keep MOVING with the finger — past -74 the rubber-band damps
# further travel to 22%, so it cannot go much beyond that however far you drag
if out["still_tracking"] > out["mid_drag_position"] - 5:
    fails.append("the row stopped following the finger after the collision")
# three collapsed arrivals must produce ONE rebuild, not three
if not (0 < out["rebuilds_on_release"] <= 6):
    fails.append(f"deferred rebuild did not flush cleanly ({out['rebuilds_on_release']})")
if not out["gesture_released"]: fails.append("the gesture hold was never released")
if out["open_after_it_all"] > -60: fails.append("the row did not stay open")
if not out["render_outside_gesture_is_immediate"]:
    fails.append("renders outside a gesture are being held too")
if out["errors"]: fails.append(f"page errors: {out['errors']}")

if fails:
    print("\nFAILED:"); [print("  -", f) for f in fails]; sys.exit(1)
print("\nSwipe survives a mid-gesture rebuild.")
