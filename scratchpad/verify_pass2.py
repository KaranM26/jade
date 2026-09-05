"""Verification for the 2026-08-04 pass-2 build (13 review items + flicker +
page transitions + the jade-tree loader).

Runs on WebKit — iOS's engine — because the headline bug of this pass (:hover
latching on touch) does not reproduce on a desktop Chromium mouse context.

Usage:  npm run serve   # in another shell
        python3 scratchpad/verify_pass2.py
Exit 0 = every assertion held.
"""
import json, sys, pathlib
from PIL import Image
from playwright.sync_api import sync_playwright

SHOT_DIR = pathlib.Path(__file__).parent / ".shots"
SHOT_DIR.mkdir(exist_ok=True)

URL = "http://localhost:5173/app.html"
FAILS, NOTES = [], {}

def check(name, got, want=True):
    ok = (got == want) if not callable(want) else want(got)
    NOTES[name] = got
    if not ok:
        FAILS.append(f"{name}: got {got!r}, wanted {want!r}")
    return ok

def boot(pg, q="?demo=1"):
    pg.goto(URL + q)
    pg.wait_for_selector(".bnav-item.active", timeout=25000)
    pg.wait_for_timeout(2200)
    # the demo recap owns #modal-root and re-renders on a 5.2s timer; stop it
    pg.evaluate("try{clearTimeout(RECAP_TIMER);RECAP_ROW=null;}catch(e){}"
                "document.getElementById('modal-root').innerHTML=''")

def main():
    with sync_playwright() as p:
        b = p.webkit.launch()

        # ── 1. the flicker: :hover must not latch on a touch device ──────────
        ctx = b.new_context(viewport={"width": 420, "height": 900},
                            has_touch=True, is_mobile=True)
        pg = ctx.new_page()
        errs = []
        pg.on("pageerror", lambda e: errs.append(str(e)))
        boot(pg)
        pg.evaluate("setView('mod_watchlist')")
        pg.wait_for_selector("#view-mod_watchlist .cat-row.swipe-face", timeout=10000)
        pg.wait_for_timeout(400)
        row = pg.query_selector("#view-mod_watchlist .cat-row.swipe-face")
        box = row.bounding_box()
        pg.touchscreen.tap(box["x"] + 20, box["y"] + 12)
        pg.wait_for_timeout(500)
        pg.evaluate("document.getElementById('modal-root').innerHTML='';setView('mod_watchlist')")
        pg.wait_for_timeout(400)
        lilac = pg.evaluate("""() => [...document.querySelectorAll('#view-mod_watchlist .cat-row.swipe-face')]
            .filter(r => getComputedStyle(r).backgroundColor.includes('238, 239, 253')).length""")
        check("no lilac row latched after a tap (touch)", lilac, 0)
        check("all :hover rules are gated", pg.evaluate("""() => {
            let total=0, gated=0;
            for (const ss of document.styleSheets) {
              let rules; try { rules = ss.cssRules } catch(e) { continue }
              const walk = (rs, inHoverMQ) => { for (const r of rs) {
                if (r.type === CSSRule.MEDIA_RULE)
                  walk(r.cssRules, inHoverMQ || r.conditionText.includes('hover: hover'));
                else if (r.selectorText && r.selectorText.includes(':hover')) {
                  total++; if (inHoverMQ) gated++; } } };
              walk(rules, false);
            }
            return total > 0 && total === gated;
        }"""))
        ctx.close()

        # ── everything else on a normal mobile page ──────────────────────────
        pg = b.new_page(viewport={"width": 420, "height": 900})
        errs = []
        pg.on("pageerror", lambda e: errs.append(str(e)))
        boot(pg)

        # ── 2. nav: no DOM churn on re-render, pill survives, still slides ────
        pg.evaluate("""() => { window.__mut=0;
          new MutationObserver(ms=>{for(const m of ms) if(m.addedNodes.length||m.removedNodes.length) window.__mut++;})
            .observe(document.getElementById('tabs-row'),{childList:true});
          document.querySelectorAll('#tabs-row > *').forEach((n,i)=>n.__mark='N'+i); }""")
        pg.evaluate("renderTabs();renderTabs();renderTabs()")
        pg.wait_for_timeout(200)
        check("nav does not rebuild on re-render", pg.evaluate("window.__mut"), 0)
        check("nav node identity preserved", pg.evaluate(
            "[...document.querySelectorAll('#tabs-row > *')].every((n,i)=>n.__mark==='N'+i)"))

        # ── 3. page transitions ──────────────────────────────────────────────
        pg.evaluate("setView('settings')")
        check("rightward switch slides in from the right",
              pg.evaluate("document.getElementById('view-settings').className"), "page-in-r")
        pg.wait_for_timeout(450)
        pg.evaluate("setView('cycle')")
        check("leftward switch slides in from the left",
              pg.evaluate("document.getElementById('view-cycle').className"), "page-in-l")
        pg.wait_for_timeout(500)
        check("transition class is cleaned up",
              pg.evaluate("document.getElementById('view-cycle').className"), "")
        check("no horizontal overflow", pg.evaluate(
            "document.documentElement.scrollWidth>document.documentElement.clientWidth"), False)
        pg.evaluate("window.scrollTo(0,400)")
        check("sticky topbar still sticks", pg.evaluate(
            "Math.round(document.querySelector('.topbar').getBoundingClientRect().top)"), 0)

        # ── 4. toast replaced every alert() ──────────────────────────────────
        check("no alert()/confirm-free surface left in source", pg.evaluate("""async () => {
            const src = await (await fetch('app.html')).text();
            // count real calls, not the word in prose (prose writes bare "alert()")
            return (src.replace(/alert\\(\\)/g,'').match(/[^a-zA-Z.]alert\\(/g)||[]).length;
        }"""), 0)
        r = pg.evaluate("""() => { document.getElementById('toast-root').innerHTML='';
          toast('a'); toastWarn('b'); toastErr('c'); toast('d');
          const h=document.getElementById('toast-root');
          return {n:h.children.length, kinds:[...h.children].map(c=>c.getAttribute('data-kind'))}; }""")
        check("toast stack caps at 3", r["n"], 3)
        check("toast tones", r["kinds"], ["warn", "error", "ok"])
        check("toast escapes third-party text", pg.evaluate(
            """() => {document.getElementById('toast-root').innerHTML='';toast('<img src=x>');
                return document.getElementById('toast-root').innerHTML.includes('&lt;img');}"""))

        # ── 5. numeral weight, scoped (the second family was rejected) ───────
        # matches the Google Fonts URL form only — the prose in the CSS comment
        # explains why the family was rejected and says the name with a space
        check("no second font family shipped", pg.evaluate("""async () => {
            const src = await (await fetch('app.html')).text();
            return src.includes('Space+Grotesk') ? 'still linked' : 'clean'; }"""),
            lambda v: v == "clean")
        check("display figures are heavier than body", pg.evaluate("""() => ({
            hero:+getComputedStyle(document.querySelector('.ah-amount')).fontWeight,
            strip:+getComputedStyle(document.querySelector('.ah-strip .sc-val')).fontWeight,
            row:+getComputedStyle(document.querySelector('.cat-amount')).fontWeight,
            body:+getComputedStyle(document.body).fontWeight })"""),
            lambda v: v["hero"] == 800 and v["strip"] == 800 and v["row"] == 700 and v["body"] == 400)
        check("all figures stay in the UI face", pg.evaluate(
            """['.ah-amount','.ah-strip .sc-val','.cat-amount']
                 .every(s=>getComputedStyle(document.querySelector(s)).fontFamily.includes('DM Sans'))"""))

        # ── 6. the jade-tree loader ──────────────────────────────────────────
        pg.evaluate("document.getElementById('view-cycle').innerHTML=jadeTreeLoader()")
        check("loader draws the tree, not a skeleton", pg.evaluate(
            "document.querySelectorAll('.jade-load .tree-cluster').length"), 5)
        check("loader is announced", pg.evaluate(
            "document.querySelector('.jade-load').getAttribute('role')"), "status")
        pg.evaluate("renderCycle()")

        # ── 7. tinted insight cards share the recap's tone vocabulary ────────
        check("every tone resolves to a fill", pg.evaluate("""() => {
            const d=document.createElement('div'); document.body.appendChild(d);
            const out={};
            for (const k of ['good','warn','bad','info','pop','neutral']) {
              d.setAttribute('data-tone',k);
              out[k]=getComputedStyle(d).getPropertyValue('--tone-bg').trim().length>0; }
            d.remove(); return Object.values(out).every(Boolean); }"""))
        check("insight cards carry a tone", pg.evaluate(
            "[...document.querySelectorAll('.insight')].every(e=>e.getAttribute('data-tone'))"))

        # ── 8. chart draw-on: on arrival, not on every data render ───────────
        # NB: setView('cycle') does not re-render Overview — it is the only tab
        # that doesn't (history/ai/settings/modules all do). So the wipe there
        # lands at boot and on any render inside the arrival window, which is
        # what this tests; Portfolio, which does re-render on arrival, wipes on
        # every visit and is covered below.
        pg.evaluate("setView('settings')"); pg.wait_for_timeout(300)
        pg.evaluate("setView('cycle'); renderCycle()")
        check("pace curve wipes in inside the arrival window",
              pg.evaluate("!!document.querySelector('.pace-svg.draw-on')"))
        pg.wait_for_timeout(900); pg.evaluate("renderCycle()")
        check("steady-state re-render does not replay it",
              pg.evaluate("!!document.querySelector('.pace-svg.draw-on')"), False)
        pg.evaluate("setView('mod_portfolio')"); pg.wait_for_timeout(150)
        check("portfolio line wipes in on arrival",
              pg.evaluate("!!document.querySelector('#view-mod_portfolio .chart-wrap.draw-on')"))
        pg.evaluate("setView('cycle')")

        # ── 9. Overview card order ───────────────────────────────────────────
        check("edit affordance present", pg.evaluate("!!document.querySelector('.cards-edit')"))
        pg.evaluate("saveCycleCards(['recent','pace','insights','summary','spending','ledger'],['spending']);renderCycle()")
        pg.wait_for_timeout(200)
        check("hidden card disappears", pg.evaluate(
            "!!document.querySelector('#view-cycle .cat-row')"), False)
        check("reorder takes effect", pg.evaluate(
            """() => {const h=document.getElementById('view-cycle').innerHTML;
                return h.indexOf('pace-card') > h.indexOf('group-head');}"""))
        pg.evaluate("saveCycleCards(CYCLE_CARDS_DEFAULT.slice(),[]);renderCycle()")
        pg.wait_for_timeout(200)
        check("reset restores everything", pg.evaluate(
            "!!document.querySelector('#view-cycle .cat-row')"))

        # ── 10. explainer library, both languages ────────────────────────────
        check("no missing explainer strings", pg.evaluate("""() => {
            const bad=[]; const old=LANG;
            for (const l of SUPPORTED_LANGS) { LANG=l;
              for (const k of LEARN) for (const s of ['t','b'])
                if (!STRINGS[l]['learn.'+k+'.'+s]) bad.push(l+':'+k+'.'+s); }
            LANG=old; return bad; }"""), [])

        # ── 11. the pause moment ─────────────────────────────────────────────
        check("small planned outflows do not pause", pg.evaluate("needsPause('out',20)"), False)
        check("income never pauses", pg.evaluate("needsPause('in',99999)"), False)
        check("a large planned outflow pauses", pg.evaluate(
            "needsPause('out', pauseThreshold()+1)"))

        # ── 12. the reflection ───────────────────────────────────────────────
        check("recap ends on the reflection", pg.evaluate("""() => {
            const row = (typeof pendingRecap==='function' && pendingRecap()) ||
                        (CYCHIST && CYCHIST[CYCHIST.length-1]);
            if (!row) return 'no-cycle-history';
            const cs = recapCards(row); return cs[cs.length-1].kind; }"""), "mood")

        # ── 13. palettes, light and dark ─────────────────────────────────────
        # Tide replaced the original olive rather than sitting alongside it —
        # same id, so anyone already on olive migrates without an orphaned key
        # Jade is the default AND the base: no data-palette attribute at all.
        check("Jade leads and is the default",
              pg.evaluate("PALETTES.map(p=>p.id+':'+p.swatch)"),
              lambda v: v == ["jade:#5A7264", "indigo:#6366F1", "sky:#4E7DE0",
                              "terra:#C4704F", "neon:#C41E96"])
        check("the default palette carries NO attribute (no first-paint flash)",
              pg.evaluate("""() => {applyPalette('jade');
                return document.documentElement.getAttribute('data-palette');}"""), None)
        check("a stored 'olive' migrates to jade unchanged", pg.evaluate("""() => {
            localStorage.setItem('finly_cloud_palette','olive');
            const p=currentPalette();
            return [p, localStorage.getItem('finly_cloud_palette')]; }"""), ["jade", "jade"])
        for mode in ("verdant", "dark"):
            pg.evaluate(f"applyTheme('{mode}')")
            for pal in ["jade", "indigo", "sky", "terra", "neon"]:
                pg.evaluate(f"setPalette('{pal}')")
                pg.wait_for_timeout(60)
                v = pg.evaluate("getComputedStyle(document.body).getPropertyValue('--forest').trim()")
                check(f"{mode}/{pal} resolves an accent", bool(v))
        pg.evaluate("applyTheme('verdant');setPalette('jade')")

        # ── 14. liquid glass is a MODE, and defaults off ─────────────────────
        check("solid is the default surface", pg.evaluate("currentSurface()"), "solid")
        glass = pg.evaluate("""() => {
          applySurface('glass');
          const h=getComputedStyle(document.querySelector('.accent-hero'));
          const f=getComputedStyle(document.body).background;
          return {fill:h.backgroundImage.includes('linear-gradient'),
                  blur:(h.backdropFilter||h.webkitBackdropFilter||'').includes('blur'),
                  rim:h.boxShadow.includes('inset'),
                  field:f.includes('gradient')}; }""")
        check("glass: gradient fill (R3)", glass["fill"])
        check("glass: backdrop blur", glass["blur"])
        check("glass: rim highlight (R2)", glass["rim"])
        check("glass: a field behind it (R1)", glass["field"])
        # A swipe row inside a glass card must not be an opaque white block.
        # Measured in PIXELS, not computed style: the row's colour comes from a
        # layered background over a blurred parent, and getComputedStyle reports
        # that unreliably in WebKit — it kept insisting the face was white long
        # after screenshots showed it was not. What the user sees is the header
        # of the card and the row inside it being the same colour.
        def card_delta():
            groups = [e for e in pg.query_selector_all("#view-cycle .group")
                      if e.query_selector(".swipe-face")]
            if not groups:
                return None
            shot = SHOT_DIR / "verify-card.png"
            groups[0].screenshot(path=str(shot))
            im = Image.open(shot).convert("RGB")
            w, h = im.size
            head = im.getpixel((int(w * .5), int(h * .06)))   # card header
            row = im.getpixel((int(w * .55), int(h * .30)))   # inside a row
            return max(abs(a - b) for a, b in zip(head, row))

        pg.evaluate("applySurface('glass');setPalette('jade')")
        pg.wait_for_timeout(400)
        check("glass: rows are the same material as the card they sit in",
              card_delta(), lambda v: v is not None and v <= 8)
        check("glass: the action layer is hidden until a row is revealed",
              pg.evaluate("""() => {
                const g=[...document.querySelectorAll('#view-cycle .group')].find(x=>x.querySelector('.swipe-actions'));
                const a=g.querySelector('.swipe-actions');
                const rest=getComputedStyle(a).visibility;
                a.closest('.swipe-row').classList.add('revealed');
                const shown=getComputedStyle(a).visibility;
                a.closest('.swipe-row').classList.remove('revealed');
                return [rest, shown]; }"""), ["hidden", "visible"])
        pg.evaluate("applySurface('solid')")
        pg.wait_for_timeout(400)
        check("solid: rows stay an opaque white card", card_delta(),
              lambda v: v is not None and v <= 4)
        check("solid mode really is opaque", pg.evaluate("""() => {
          const h=getComputedStyle(document.querySelector('.accent-hero'));
          return (h.backdropFilter||h.webkitBackdropFilter||'none'); }"""), "none")

        # ── 15. TIDE onboarding: 2x2 tiles + the personalisation beat ────────
        check("goal step is a 2x2 tile grid", pg.evaluate("""() => {
          const st=ONB_STEPS.find(s=>s.id==='goal');
          const h=st.render({});
          return (h.match(/onb-tile/g)||[]).length >= 4 && h.includes('ot-ic'); }"""))
        check("the personalisation beat exists and is real work", pg.evaluate("""() => {
          const st=ONB_STEPS.find(s=>s.id==='building');
          return !!st && st.render().includes('onb-beat'); }"""))

        # ── 14. every view still renders clean ───────────────────────────────
        views = pg.evaluate("['cycle','history','ai','settings'].concat(Object.keys(MODULES).map(k=>'mod_'+k))")
        for v in views:
            pg.evaluate(f"setView('{v}')")
            pg.wait_for_timeout(320)
            check(f"view {v} has content", pg.evaluate(
                f"document.getElementById('view-{v}').innerHTML.length"), lambda n: n > 200)

        check("no page errors", [e for e in errs if "frankfurter" not in e], [])
        b.close()

main()
print(json.dumps(NOTES, indent=2, default=str))
if FAILS:
    print("\nFAILED:")
    for f in FAILS:
        print("  -", f)
    sys.exit(1)
print(f"\nAll {len(NOTES)} assertions held.")
