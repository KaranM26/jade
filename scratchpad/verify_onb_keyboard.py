# Regression gate for the onboarding "Let's make it yours" (9/13) keyboard bug.
# .onb-body is a flex column AND the scroll container. A flex item's automatic
# minimum size does not protect items whose own overflow is not visible, so the
# <textarea> (overflow:auto by default) was the one child flex-shrink could crush
# — 52px natural down to 22px, under one line, placeholder clipped.
# Asserts: with a keyboard-sized viewport, NO child is shorter than its natural
# height, and the body scrolls instead.
import asyncio, sys
from playwright.async_api import async_playwright
URL="http://localhost:5173/app.html?demo=1&onb=1"
KBD_H=420  # ~iPhone visible height with the keyboard up

async def main():
    async with async_playwright() as pw:
        b=await pw.webkit.launch()
        pg=await (await b.new_context(viewport={'width':390,'height':844},has_touch=True,is_mobile=True)).new_page()
        await pg.goto(URL); await pg.wait_for_timeout(2600)
        await pg.evaluate("try{closeModal()}catch(e){}")
        idx=await pg.evaluate("()=>{const s=onbVisible();const i=s.findIndex(x=>x.id==='ai_intro');ONB.idx=i;onbRender();return i;}")
        await pg.wait_for_timeout(800)
        print(f"step ai_intro = index {idx} ({idx+1}/13)")

        async def kids():
            return await pg.evaluate("""()=>{
              const body=document.getElementById('onb-body');
              return {bodyH:Math.round(body.getBoundingClientRect().height),
                      scrollH:body.scrollHeight,
                      canScroll:body.scrollHeight>body.clientHeight+1,
                      kids:[...body.children].map(el=>({
                        tag:el.tagName.toLowerCase()+(el.className?'.'+String(el.className).split(' ')[0]:''),
                        h:Math.round(el.getBoundingClientRect().height), nat:el.scrollHeight}))};
            }""")

        fails=[]
        for label,vv in (("no keyboard",None),(f"keyboard open (--vv-h {KBD_H}px)",KBD_H)):
            if vv: await pg.evaluate(f"()=>document.documentElement.style.setProperty('--vv-h','{vv}px')")
            await pg.wait_for_timeout(600)
            r=await kids()
            print(f"\n--- {label} ---  body {r['bodyH']}px, scrollHeight {r['scrollH']}, scrollable={r['canScroll']}")
            for k in r['kids']:
                crushed = k['h'] < k['nat']-2
                print(f"    {k['tag']:<22} h={k['h']:<5} natural={k['nat']}{'   <-- CRUSHED' if crushed else ''}")
                if crushed: fails.append(f"{label}: {k['tag']} {k['h']}<{k['nat']}")
            if vv and not r['canScroll']:
                fails.append(f"{label}: body does not scroll, so content is unreachable")

        # the textarea must be usable: focus it and confirm it is a real field
        ta=await pg.evaluate("""()=>{const t=document.getElementById('onb-sit-text');if(!t)return null;
            t.focus(); const r=t.getBoundingClientRect();
            return {h:Math.round(r.height), rows:t.rows, focused:document.activeElement===t};}""")
        print("\n  textarea after focus:", ta)
        if not ta or ta['h']<40: fails.append(f"textarea still too short: {ta}")

        print("\n"+("FAILED:\n  "+"\n  ".join(fails) if fails else "PASS — nothing is crushed and the body scrolls"))
        await b.close()
        sys.exit(1 if fails else 0)
asyncio.run(main())
