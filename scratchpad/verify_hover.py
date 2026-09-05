"""The lilac stock-row flicker: :hover latching on a touch device.

A touch device fires :hover on TAP and holds it until you tap elsewhere, so
`.group .cat-row.lift:hover{background:var(--indigo-soft)}` left the tapped
watchlist row filled lilac and blinking as the touch state churned.

Run on WebKit (iOS's engine) with a real touch emulation context.
PASS = after tapping a watchlist row, its computed background is unchanged
from its neighbours', and no row ever picks up the lilac fill.
"""
import json, sys
from playwright.sync_api import sync_playwright

URL = "http://localhost:5173/app.html?demo=1&flow=portfolio"
LILAC = ("238, 239, 253")   # --indigo-soft, light indigo palette

def probe(pg):
    return pg.evaluate("""() => {
      const rows = [...document.querySelectorAll('#view-mod_watchlist .cat-row.swipe-face')];
      return rows.map(r => getComputedStyle(r).backgroundColor);
    }""")

def run(touch):
    with sync_playwright() as p:
        b = p.webkit.launch()
        ctx = b.new_context(viewport={"width": 420, "height": 900},
                            has_touch=touch, is_mobile=touch)
        pg = ctx.new_page()
        errs = []
        pg.on("pageerror", lambda e: errs.append(str(e)))
        pg.goto(URL)
        pg.wait_for_selector(".bnav-item.active", timeout=20000)
        pg.wait_for_timeout(1200)
        pg.evaluate("document.getElementById('modal-root').innerHTML=''")
        # land on the watchlist
        pg.evaluate("setView('mod_watchlist')")
        pg.wait_for_selector("#view-mod_watchlist .cat-row.swipe-face", timeout=10000)
        pg.wait_for_timeout(400)

        before = probe(pg)
        row = pg.query_selector("#view-mod_watchlist .cat-row.swipe-face")
        if touch:
            box = row.bounding_box()
            pg.touchscreen.tap(box["x"] + 20, box["y"] + 12)
        else:
            row.hover()
        pg.wait_for_timeout(500)
        # a tap may open the detail sheet; close it and come back
        pg.evaluate("document.getElementById('modal-root').innerHTML='';setView('mod_watchlist')")
        pg.wait_for_timeout(500)
        after = probe(pg)
        ctx.close(); b.close()
    return {"touch": touch, "before": before[:3], "after": after[:3],
            "lilac_rows_after": sum(1 for c in after if LILAC in c),
            "errors": [e for e in errs if "frankfurter" not in e]}

out = [run(True), run(False)]
print(json.dumps(out, indent=2))
touch = out[0]
sys.exit(0 if touch["lilac_rows_after"] == 0 and not touch["errors"] else 1)
