# Gates the three device fixes from 2026-08-05:
#   1. trackViewport no longer writes --vv-h/--vv-top on every viewport scroll
#      event (the per-frame :root invalidation that made scrolling scrappy).
#   2. The find-&-edit sheet has exactly ONE scroller, and the list fills it.
#   3. Chart canvases declare touch-action:pan-y.
# Run against `npm run serve` on :5173.
import asyncio, json, os, sys
from playwright.async_api import async_playwright

URL = "http://localhost:5173/app.html?demo=1"
os.makedirs("scratchpad/.shots", exist_ok=True)
fails = []


def check(ok, label, detail=""):
    print(("  PASS  " if ok else "  FAIL  ") + label + (("   " + detail) if detail else ""))
    if not ok:
        fails.append(label)


# count :root custom-property writes without touching app code
COUNT = """
window.__vvWrites=0;
const sp=CSSStyleDeclaration.prototype.setProperty;
CSSStyleDeclaration.prototype.setProperty=function(n,v,p){
  if(n==='--vv-h'||n==='--vv-top')window.__vvWrites++;
  return sp.call(this,n,v,p);
};
"""


async def main():
    async with async_playwright() as pw:
        b = await pw.webkit.launch()
        ctx = await b.new_context(viewport={'width': 390, 'height': 844},
                                  has_touch=True, device_scale_factor=2)
        pg = await ctx.new_page()
        await pg.add_init_script(COUNT)
        await pg.goto(URL)
        await pg.wait_for_timeout(2500)
        await pg.evaluate("try{closeModal()}catch(e){}")

        # ---- 1. viewport write storm ----
        print("\n=== trackViewport write rate ===")
        base = await pg.evaluate("window.__vvWrites")
        # 60 visualViewport scroll events, the shape iOS produces during momentum
        await pg.evaluate("""async()=>{
          const vv=window.visualViewport;
          for(let i=0;i<60;i++){vv.dispatchEvent(new Event('scroll'));
            await new Promise(r=>requestAnimationFrame(r));}
        }""")
        await pg.wait_for_timeout(300)
        after = await pg.evaluate("window.__vvWrites")
        n = after - base
        check(n == 0, "60 no-op viewport scrolls cause 0 :root writes", f"(got {n})")

        # a REAL change must still land
        before = await pg.evaluate("window.__vvWrites")
        await pg.evaluate("""()=>{Object.defineProperty(window.visualViewport,'height',
            {value:420,configurable:true}); window.visualViewport.dispatchEvent(new Event('resize'));}""")
        await pg.wait_for_timeout(200)
        moved = await pg.evaluate("window.__vvWrites") - before
        vvh = await pg.evaluate("getComputedStyle(document.documentElement).getPropertyValue('--vv-h').trim()")
        check(moved > 0 and vvh == "420px", "a real viewport change still publishes", f"(--vv-h={vvh})")
        await pg.reload(); await pg.wait_for_timeout(2500)
        await pg.evaluate("try{closeModal()}catch(e){}")

        # ---- 2. the sheet ----
        print("\n=== find & edit sheet ===")
        await pg.evaluate("openManageTxModal('')")
        await pg.wait_for_timeout(900)
        m = await pg.evaluate("""()=>{
          const sheet=document.querySelector('.modal'), list=document.getElementById('mtx-list');
          const scrollers=[...sheet.querySelectorAll('*')].filter(e=>
            e.scrollHeight>e.clientHeight+1 && /auto|scroll/.test(getComputedStyle(e).overflowY))
            .map(e=>e.id||e.className);
          const row=list.querySelector('.list-row');
          const stick=sheet.querySelector('.sheet-stick'); const scs=getComputedStyle(stick);
          const panel=sheet.querySelector('.glass-soft');
          return {sheetOverflow:sheet.scrollHeight-sheet.clientHeight,
                  sheetH:sheet.getBoundingClientRect().height,
                  listH:list.getBoundingClientRect().height,
                  listScroll:list.scrollHeight, innerScrollers:scrollers,
                  rowBg:row?getComputedStyle(row).backgroundColor:null,
                  rowBorderBottom:row?getComputedStyle(row).borderBottomWidth:null,
                  rowBorderTop:row?getComputedStyle(row).borderTopWidth:null,
                  stickPos:scs.position,
                  stickBlur:(scs.backdropFilter||scs.webkitBackdropFilter||'none'),
                  panelBottom:panel?panel.getBoundingClientRect().bottom:null,
                  sheetBottom:sheet.getBoundingClientRect().bottom};
        }""")
        print(json.dumps(m, indent=2))
        check(m['sheetOverflow'] <= 1, "the sheet itself does not scroll", f"(overflow {m['sheetOverflow']}px)")
        check(m['innerScrollers'] == ['mtx-list'], "exactly one scroller, the list",
              f"(got {m['innerScrollers']})")
        check(m['listH'] > m['sheetH'] * 0.60, "list fills the leftover space",
              f"({m['listH']:.0f} of {m['sheetH']:.0f}px = {m['listH']/m['sheetH']*100:.0f}%)")
        check(m['rowBg'] in ('rgba(0, 0, 0, 0)', 'transparent'), "rows are not chips (no fill)",
              f"(bg {m['rowBg']})")
        check(m['rowBorderTop'] == '0px' and m['rowBorderBottom'] != '0px',
              "rows are hairline-divided, not boxed")
        check(m['stickBlur'] == 'none', "sticky header dropped its nested blur",
              f"(blur {m['stickBlur']})")

        await pg.screenshot(path="scratchpad/.shots/mtx_after.png")

        # keyboard-sized viewport: the list must survive, the sheet must stay put
        await pg.evaluate("document.documentElement.style.setProperty('--vv-h','420px')")
        await pg.wait_for_timeout(300)
        k = await pg.evaluate("""()=>{
          const sheet=document.querySelector('.modal'), list=document.getElementById('mtx-list');
          return {sheetH:sheet.getBoundingClientRect().height, top:sheet.getBoundingClientRect().top,
                  listH:list.getBoundingClientRect().height,
                  overflow:sheet.scrollHeight-sheet.clientHeight,
                  searchVisible:document.getElementById('mtx-search').getBoundingClientRect().top};
        }""")
        print("\n  at --vv-h:420px ->", json.dumps(k))
        check(k['overflow'] <= 1, "still one scroller with a keyboard open", f"(overflow {k['overflow']}px)")
        check(k['top'] >= -1, "sheet does not climb off the top", f"(top {k['top']:.0f})")
        check(k['searchVisible'] >= 0, "search field stays on screen", f"(top {k['searchVisible']:.0f})")
        check(k['listH'] > 40, "list keeps a usable height", f"({k['listH']:.0f}px)")

        # ---- 3. chart canvas ----
        print("\n=== chart canvases ===")
        await pg.evaluate("closeModal(); setView('history')")
        await pg.wait_for_timeout(2200)
        c = await pg.evaluate("""()=>[...document.querySelectorAll('.chart-wrap canvas')]
            .map(el=>({id:el.id, ta:getComputedStyle(el).touchAction}))""")
        print("  ", c)
        check(len(c) > 0 and all(x['ta'] == 'pan-y' for x in c),
              "every chart canvas declares touch-action:pan-y")

        # ---- 4. the dismiss gesture must not fight an inner scroller ----
        # This is what made scrolling choppy on device: sheetDrag only asked whether
        # the SHEET scrolls, so on every sheet with an inner list it attached a
        # non-passive pointermove to the document for each touch and preventDefault()ed
        # downward moves. Assert it now stands down, on every such sheet.
        print("\n=== dismiss gesture vs inner scrollers ===")
        await pg.evaluate("""()=>{
          window.__np=0;
          const oe=document.addEventListener.bind(document);
          document.addEventListener=function(t,f,o){
            if(t==='pointermove'&&!(o&&o.passive))window.__np++;
            return oe(t,f,o);
          };
        }""")
        for opener, name in [("openManageTxModal('')", "find & edit"),
                             ("donutDrill(0)", "category drill"),
                             ("openPeriodDetail('6m',5)", "period detail"),
                             ("openChatList&&openChatList()", "your chats")]:
            await pg.evaluate("try{closeModal()}catch(e){}"); await pg.wait_for_timeout(250)
            try:
                await pg.evaluate(opener)
            except Exception:
                print(f"  skip {name} (not available in demo)"); continue
            await pg.wait_for_timeout(700)
            got = await pg.evaluate("""()=>{
              const sheet=document.querySelector('.modal');
              const sc=sheet&&sheet.querySelector('.sheet-scroll');
              if(!sheet||!sc)return null;
              const before=window.__np;
              const r=sc.getBoundingClientRect();
              const el=document.elementFromPoint(r.x+r.width/2, r.y+Math.min(40,r.height/2));
              el.dispatchEvent(new PointerEvent('pointerdown',{bubbles:true,clientX:r.x+r.width/2,
                clientY:r.y+Math.min(40,r.height/2)}));
              const after=window.__np;
              document.dispatchEvent(new PointerEvent('pointerup',{bubbles:true}));
              return {added:after-before, transform:sheet.style.transform||'none',
                      ta:getComputedStyle(sc).touchAction,
                      outer:sheet.scrollHeight-sheet.clientHeight};
            }""")
            if got is None:
                print(f"  skip {name} (no .sheet-scroll)"); continue
            check(got['added'] == 0, f"{name}: touch on the list adds no non-passive pointermove",
                  f"(added {got['added']})")
            check(got['transform'] in ('none', ''), f"{name}: sheet not transformed by the touch")
            check(got['ta'] == 'pan-y', f"{name}: scroller declares touch-action:pan-y", f"(got {got['ta']})")
            check(got['outer'] <= 1, f"{name}: only the list scrolls", f"(sheet overflow {got['outer']}px)")

        # The mirror case: a list that does NOT overflow is not a scroller, so a
        # drag on it must still dismiss the sheet (short-sheet behaviour, unchanged).
        await pg.evaluate("try{closeModal()}catch(e){}"); await pg.wait_for_timeout(250)
        await pg.evaluate("openPeriodDetail('month',25)"); await pg.wait_for_timeout(700)
        short = await pg.evaluate("""()=>{
          const sheet=document.querySelector('.modal'), sc=sheet&&sheet.querySelector('.sheet-scroll');
          if(!sc)return null;
          const overflows=sc.scrollHeight>sc.clientHeight+1;
          const before=window.__np; const r=sc.getBoundingClientRect();
          sc.dispatchEvent(new PointerEvent('pointerdown',{bubbles:true,clientX:r.x+r.width/2,clientY:r.y+20}));
          const added=window.__np-before;
          document.dispatchEvent(new PointerEvent('pointerup',{bubbles:true}));
          return {overflows,added,rows:sc.querySelectorAll('.list-row').length};
        }""")
        check(short is not None and not short['overflows'] and short['added'] > 0,
              "a NON-scrolling list still arms drag-to-dismiss", f"({short})")

        # the grip must STILL be able to dismiss
        await pg.evaluate("try{closeModal()}catch(e){}"); await pg.wait_for_timeout(250)
        await pg.evaluate("openPeriodDetail('month',25)"); await pg.wait_for_timeout(700)
        grip = await pg.evaluate("""()=>{
          const sheet=document.querySelector('.modal'), g=sheet.querySelector('.sheet-grip');
          if(!g)return null;
          const before=window.__np;
          g.dispatchEvent(new PointerEvent('pointerdown',{bubbles:true,clientX:195,clientY:g.getBoundingClientRect().y+8}));
          const added=window.__np-before;
          document.dispatchEvent(new PointerEvent('pointerup',{bubbles:true}));
          return {added};
        }""")
        check(grip is not None and grip['added'] > 0,
              "the grip still arms drag-to-dismiss", f"({grip})")

        await b.close()

    print("\n" + ("ALL PASS" if not fails else "FAILED: " + "; ".join(fails)))
    sys.exit(1 if fails else 0)

asyncio.run(main())
