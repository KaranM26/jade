import os
# Verifies this round end-to-end in WebKit: no console errors, donut marks,
# the two-part stock read, and the glass inner-surface fix (measured in PIXELS,
# per the lesson in HANDOFF that getComputedStyle lies about these elements).
import asyncio, sys
from playwright.async_api import async_playwright

URL="http://localhost:5173/app.html?demo=1"
errs=[]

async def main():
    async with async_playwright() as pw:
        b=await pw.webkit.launch()
        pg=await (await b.new_context(viewport={'width':390,'height':844},device_scale_factor=2)).new_page()
        # frankfurter FX + the viewport-key warning are pre-existing and unrelated
        # to this round (CORS on a local serve); everything else is a real failure.
        BENIGN=('frankfurter','interactive-widget','Access-Control-Allow-Origin','access control checks')
        keep=lambda s: not any(b in s for b in BENIGN)
        pg.on('console', lambda m: errs.append(m.text) if m.type=='error' and keep(m.text) else None)
        pg.on('pageerror', lambda e: errs.append('PAGEERROR: '+str(e)) if keep(str(e)) else None)
        await pg.goto(URL); await pg.wait_for_timeout(2500)

        print("=== console errors ===")
        print("  none" if not errs else "\n".join("  "+e[:200] for e in errs[:10]))

        # ---- donut: colours + mark spec ----
        await pg.evaluate("setView('history')"); await pg.wait_for_timeout(1800)
        d=await pg.evaluate("""()=>{
          const c=Chart.getChart(document.getElementById('chartDonut'));
          if(!c)return null; const ds=c.data.datasets[0];
          return {n:ds.data.length, bg:ds.backgroundColor.slice(0,4), border:ds.borderColor,
                  bw:ds.borderWidth, br:ds.borderRadius, sp:ds.spacing};
        }""")
        print("\n=== spending donut ===")
        print("  slices:",d and d['n'], "| gap:",d and d['bw'],"px of",d and d['border'],
              "| radius:",d and d['br'],"| spacing:",d and d['sp'])
        print("  fills:", d and d['bg'])
        assert d and d['bw']==2 and d['br']==4, "donut mark spec not applied"
        assert all(not str(x).startswith('rgba') for x in d['bg']), "fills should be solid, not alpha"

        # ---- sector tokens follow the theme ----
        tok=await pg.evaluate("""()=>{const g=n=>getComputedStyle(document.documentElement).getPropertyValue(n).trim();
          return [1,2,3,4,5,6,7,8].map(i=>g('--sec-'+i));}""")
        print("\n=== --sec-* light ===\n ", tok)
        assert tok[0].lower()=='#01785b', "sec-1 not the new jade slot"

        # ---- two-part stock read (demo) ----
        await pg.evaluate("setView('portfolio')"); await pg.wait_for_timeout(1500)
        # a demo nudge card can seize modal-root; clear it before opening the sheet
        await pg.evaluate("try{closeModal()}catch(e){}"); await pg.wait_for_timeout(400)
        await pg.evaluate("openStockDetail('NVDA')"); await pg.wait_for_timeout(2000)
        await pg.evaluate("getStockRead('NVDA')"); await pg.wait_for_timeout(2500)
        # the demo's "You may have missed" nudge re-claims modal-root on a timer;
        # re-assert the sheet so we are measuring renderStockDetail, not modal arbitration
        await pg.evaluate("S.detailSym='NVDA';renderStockDetail()"); await pg.wait_for_timeout(600)
        txt=await pg.evaluate("()=>{const m=document.getElementById('modal-root');return m?m.textContent:''}")
        assert 'NVDA' in txt, "the stock sheet is not the open modal (a nudge stole it)"
        got_moved = 'What moved it' in txt
        print("\n=== stock read ===")
        print("  'What moved it' section rendered:", got_moved)
        print("  both sections present:", got_moved and ("’s read" in txt or "'s read" in txt))
        rd=await pg.evaluate("()=>JSON.stringify(MARKET_READ['NVDA']||null)")
        print("  stored shape:", rd[:150])
        news=await pg.evaluate("()=>JSON.stringify((MARKET_NEWS['NVDA']||[]).map(n=>n.date+' '+n.title.slice(0,40)))")
        print("  news fetched:", news[:180])
        assert got_moved, "the 'What moved it' part did not render"

        # ---- trend block actually sent ----
        tr=await pg.evaluate("()=>{const s=MARKET_SERIES['NVDA'];return JSON.stringify(trendShape(s));}")
        print("  trend block:", tr[:230])

        # ---- glass mode: inner surfaces must not be white blocks ----
        await pg.evaluate("try{closeStockDetail()}catch(e){};try{closeModal()}catch(e){}")
        await pg.wait_for_timeout(400)
        await pg.evaluate("document.documentElement.setAttribute('data-surface','glass')")
        await pg.evaluate("setView('cycle')"); await pg.wait_for_timeout(1200)
        # open the Fixed costs detail the user pointed at
        await pg.evaluate("S.fixedOpen=true;renderCycle()"); await pg.wait_for_timeout(900)
        px=await pg.evaluate("""()=>{
          const el=document.querySelector('.fixed-item'); if(!el)return null;
          el.scrollIntoView({block:'center'});
          const r=el.getBoundingClientRect();
          if(r.width<8||r.height<8) return null;
          return {x:Math.round(r.x+r.width/2), y:Math.round(r.y+r.height/2),
                  w:Math.round(r.width), h:Math.round(r.height), top:Math.round(r.top)};
        }""")
        await pg.wait_for_timeout(500)
        print("\n=== glass mode, Fixed costs detail ===")
        if px:
            shot=await pg.screenshot()
            from PIL import Image; import io
            im=Image.open(io.BytesIO(shot)).convert('RGB')
            W,H=im.size
            clamp=lambda v,m:max(0,min(int(v),m-1))
            cx=clamp(px['x']*2,W)
            chip=im.getpixel((cx, clamp(px['y']*2,H)))
            # the card itself, a little above the chip and still inside the same card
            card=im.getpixel((cx, clamp((px['top']-10)*2,H)))
            delta=sum(abs(a-b) for a,b in zip(chip,card))
            print(f"  chip pixel {chip} vs card pixel {card} -> delta {delta}")
            print("  verdict:", "GLASS (chip blends into the card)" if delta<=40 else "STILL AN OPAQUE BLOCK")
            assert delta<=40, f"fixed-item still opaque in glass mode (delta {delta})"
            await pg.screenshot(path='/private/tmp/claude-501/-Users-<you>-Documents-Finance-finly-cloud/3ee51f5a-d6b9-4cb3-af64-23b90f1122a7/scratchpad/glass_fixed.png')
        else:
            print("  no .fixed-item found"); sys.exit(1)

        assert not errs, f"console errors: {errs[:3]}"
        print("\nALL CHECKS PASSED")
        await b.close()

asyncio.run(main())
