"""Swipe rows and sheet drag: does the snap-back actually ANIMATE, and does an
open row survive the list re-rendering under it?

Both bugs had the same root cause — adding the transition class and changing the
transform in one task, so the browser's before-change style still said
transition:none and nothing ever transitioned.
"""
import json, sys
from playwright.sync_api import sync_playwright

URL = "http://localhost:5173/app.html?demo=1"
SAMPLE = """(sel) => new Promise(res=>{
  const seen=[]; let n=0;
  (function tick(){
    const e=document.querySelector(sel);
    if(e){const m=getComputedStyle(e).transform;
          if(!seen.length||seen[seen.length-1]!==m) seen.push(m);}
    if(++n<40) requestAnimationFrame(tick); else res(seen);
  })();
})"""

def tx(m):                       # matrix(...) -> translateX
    if not m or m == "none": return 0.0
    return round(float(m.split(",")[4]), 1)

def ty(m):
    if not m or m == "none": return 0.0
    return round(float(m.split(",")[5].rstrip(")")), 1)

out = {}
with sync_playwright() as p:
    b = p.webkit.launch()
    ctx = b.new_context(viewport={"width": 420, "height": 900}, has_touch=True, is_mobile=True)
    pg = ctx.new_page()
    errs = []
    pg.on("pageerror", lambda e: errs.append(str(e)))
    pg.goto(URL)
    pg.wait_for_selector(".bnav-item.active", timeout=25000)
    pg.wait_for_timeout(2200)
    pg.evaluate("try{clearTimeout(RECAP_TIMER);RECAP_ROW=null;}catch(e){}"
                "document.getElementById('modal-root').innerHTML=''")
    pg.evaluate("setView('mod_watchlist')")
    pg.wait_for_selector("#view-mod_watchlist .swipe-row[data-swipe-key] .swipe-face", timeout=10000)
    pg.wait_for_timeout(500)

    out["rows_have_keys"] = pg.evaluate(
        "[...document.querySelectorAll('#view-mod_watchlist .swipe-row')].every(r=>r.getAttribute('data-swipe-key'))")

    box = pg.query_selector("#view-mod_watchlist .swipe-row[data-swipe-key] .swipe-face").bounding_box()
    cy = box["y"] + box["height"] / 2

    def drag(to_x, steps=12):
        pg.mouse.move(box["x"] + 300, cy)
        pg.mouse.down()
        for i in range(1, steps + 1):
            pg.mouse.move(box["x"] + 300 - (300 - to_x) * i / steps, cy)
        pg.mouse.up()

    # ── 1. open it, and hold it open through a re-render ─────────────────
    drag(200)                                  # ~100px left, past the 42% commit
    pg.wait_for_timeout(500)
    out["opens"] = tx(pg.evaluate("getComputedStyle(document.querySelector('#view-mod_watchlist .swipe-row[data-swipe-key] .swipe-face')).transform"))
    pg.evaluate("renderWatchlist()")           # exactly what ensureMarketHistory does
    pg.wait_for_timeout(350)
    out["still_open_after_rerender"] = tx(pg.evaluate(
        "getComputedStyle(document.querySelector('#view-mod_watchlist .swipe-row[data-swipe-key] .swipe-face')).transform"))

    # ── 2. the snap-back has to have in-between frames ───────────────────
    pg.evaluate("document.body.click()")       # pointerdown outside closes it
    pg.mouse.move(10, 10); pg.mouse.down(); pg.mouse.up()
    frames = pg.evaluate(SAMPLE, "#view-mod_watchlist .swipe-row[data-swipe-key] .swipe-face")
    vals = [tx(m) for m in frames]
    out["close_frames"] = vals
    out["close_is_animated"] = len([v for v in vals if -70 < v < -4]) >= 3

    # ── 3. the sheet: no upward lift, and a real snap-back ───────────────
    pg.evaluate("openLearnList()")
    pg.wait_for_selector(".modal", timeout=5000)
    pg.wait_for_timeout(600)
    sb = pg.query_selector(".modal").bounding_box()
    gx, gy = sb["x"] + sb["width"] / 2, sb["y"] + 14      # on the grip
    pg.mouse.move(gx, gy); pg.mouse.down()
    for i in range(1, 9):
        pg.mouse.move(gx, gy - 10 * i)                   # drag UP
    out["sheet_lift_on_upward_drag"] = ty(pg.evaluate(
        "getComputedStyle(document.querySelector('.modal')).transform"))
    # releasing up there lands the click on the BACKDROP, which dismisses the
    # sheet — a quirk of driving this with a mouse, not a product behaviour.
    # Re-open before the second half.
    pg.mouse.up(); pg.wait_for_timeout(400)
    pg.evaluate("openLearnList()")
    pg.wait_for_selector(".modal", timeout=5000)
    pg.wait_for_timeout(600)
    sb = pg.query_selector(".modal").bounding_box()
    gx, gy = sb["x"] + sb["width"] / 2, sb["y"] + 14

    # drag DOWN a little, release below the dismiss threshold -> must flow back
    pg.mouse.move(gx, gy); pg.mouse.down()
    for i in range(1, 7):
        pg.mouse.move(gx, gy + 8 * i)
    out["sheet_follows_downward"] = ty(pg.evaluate(
        "getComputedStyle(document.querySelector('.modal')).transform"))
    pg.mouse.up()
    f2 = pg.evaluate(SAMPLE, ".modal")
    v2 = [ty(m) for m in f2]
    out["sheet_snapback_frames"] = v2
    out["sheet_snapback_animated"] = len([v for v in v2 if 2 < v < 46]) >= 3
    out["sheet_no_entry_replay"] = max(v2) < 120     # sheetUp would spike to sheet height

    ctx.close(); b.close()

def smoothness(vals):
    """A transition that RUNS can still look rough. easeOutQuint covered 60% of
    the distance in its first few frames and then spent 8 of 20 frames moving
    under half a pixel — a lurch, then nothing. Two numbers catch that:
    the biggest single-frame step as a share of the whole travel, and how many
    frames are effectively still."""
    steps = [abs(vals[i] - vals[i + 1]) for i in range(len(vals) - 1)]
    total = abs(vals[0] - vals[-1]) or 1
    return {"frames": len(vals), "max_step_pct": round(max(steps) / total * 100, 1),
            "near_still_frames": sum(1 for s in steps if s < 0.5)}

out["close_smoothness"] = smoothness(out["close_frames"])
out["sheet_smoothness"] = smoothness(out["sheet_snapback_frames"])
out["errors"] = [e for e in errs if "frankfurter" not in e]
print(json.dumps(out, indent=2))
fails = []
# no single frame may jump more than a fifth of the travel, and no more than a
# quarter of the frames may be dead - both were violated by the old curve
for label, s in (("row close", out["close_smoothness"]), ("sheet snap-back", out["sheet_smoothness"])):
    if s["max_step_pct"] > 20:
        fails.append(f"{label} lurches: one frame moves {s['max_step_pct']}% of the travel")
    if s["near_still_frames"] > s["frames"] / 4:
        fails.append(f"{label} crawls: {s['near_still_frames']}/{s['frames']} frames barely move")
if not out["rows_have_keys"]: fails.append("rows missing data-swipe-key")
if out["opens"] > -60: fails.append(f"row did not open (tx={out['opens']})")
if out["still_open_after_rerender"] > -60: fails.append("row rolled back on re-render")
if not out["close_is_animated"]: fails.append("swipe snap-back is not animated")
if out["sheet_lift_on_upward_drag"] < -0.5: fails.append("sheet still lifts on an upward drag")
if out["sheet_follows_downward"] < 10: fails.append("sheet does not follow a downward drag")
if not out["sheet_snapback_animated"]: fails.append("sheet snap-back is not animated")
if not out["sheet_no_entry_replay"]: fails.append("sheet replays its entry animation on release")
if out["errors"]: fails.append(f"page errors: {out['errors']}")
if fails:
    print("\nFAILED:"); [print("  -", f) for f in fails]; sys.exit(1)
print("\nAll motion checks passed.")
