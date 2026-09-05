"""Verify the bottom-nav highlight pill no longer flickers.

Flicker mechanism (pre-fix): renderTabs() rewrote #tabs-row.innerHTML, which
destroyed the .bnav-slider child. positionNavSlider() then re-created it at
opacity:0 and faded it back in -> a visible blink on EVERY renderTabs call
(boot x2-3, every tab tap, every settings save, every AI action).

Checks:
 1. the pill node SURVIVES a renderTabs() call (same DOM node object)
 2. its computed opacity never drops below 1 across renders / tab switches
 3. it actually moves (left changes) when the active tab changes
"""
import json
from playwright.sync_api import sync_playwright

URL = "http://localhost:5173/app.html?demo=1"

with sync_playwright() as p:
    b = p.chromium.launch()
    pg = b.new_page(viewport={"width": 420, "height": 900})
    errs = []
    pg.on("pageerror", lambda e: errs.append(str(e)))
    pg.goto(URL)
    pg.wait_for_selector(".bnav-item.active", timeout=15000)
    pg.wait_for_timeout(1200)

    # sample opacity every animation frame while we hammer renderTabs + switch tabs
    pg.evaluate("""() => {
      const nav = document.getElementById('tabs-row');
      const pill = nav.querySelector('.bnav-slider');
      pill.__id = 'MARK';                     // identity marker
      window.__min = 1; window.__samples = 0;
      (function tick(){
        const s = document.querySelector('.bnav-slider');
        if (s) { window.__min = Math.min(window.__min, parseFloat(getComputedStyle(s).opacity)); window.__samples++; }
        requestAnimationFrame(tick);
      })();
    }""")

    pg.evaluate("renderTabs(); renderTabs(); renderTabs();")
    pg.wait_for_timeout(400)
    survived = pg.evaluate("document.querySelector('.bnav-slider').__id === 'MARK'")
    left0 = pg.evaluate("document.querySelector('.bnav-slider').style.left")

    # the demo boot may open a cycle-recap modal; dismiss it so the nav is clickable
    pg.evaluate("document.getElementById('modal-root').innerHTML=''")
    pg.wait_for_timeout(200)

    # real tab switch
    tabs = pg.query_selector_all(".bnav-item")
    tabs[-1].click()                       # settings
    pg.wait_for_timeout(700)
    left1 = pg.evaluate("document.querySelector('.bnav-slider').style.left")
    survived2 = pg.evaluate("document.querySelector('.bnav-slider').__id === 'MARK'")

    res = pg.evaluate("({min: window.__min, samples: window.__samples})")
    ready = pg.evaluate("document.querySelector('.bnav-slider').classList.contains('ready')")
    b.close()

print(json.dumps({
    "pill_survived_renderTabs": survived,
    "pill_survived_tab_switch": survived2,
    "min_opacity_observed": res["min"],
    "frames_sampled": res["samples"],
    "left_before": left0, "left_after": left1,
    "moved": left0 != left1,
    "still_ready": ready,
    "page_errors": errs,
}, indent=2))

ok = (survived and survived2 and res["min"] == 1 and left0 != left1
      and ready and not errs and res["samples"] > 30)
print("PASS" if ok else "FAIL")
