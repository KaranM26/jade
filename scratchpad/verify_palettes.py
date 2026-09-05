# Switch through every palette x theme x surface in the real app and assert:
#  - the picker offers exactly the v3 set
#  - each palette's tokens actually resolve (no fallthrough to jade)
#  - hero separates from the page, and hero type is legible on the hero
#  - a retired id in storage MIGRATES rather than resetting to jade
#  - no console errors anywhere
import asyncio, sys
from playwright.async_api import async_playwright
URL="http://localhost:5173/app.html?demo=1"
BENIGN=('frankfurter','interactive-widget','Access-Control','access control checks')
EXPECT=['jade','amber','dusk','rouge','orchid']
def lum(h):
    h=h.strip().lstrip('#')
    if len(h)!=6: return None
    c=[int(h[i:i+2],16)/255 for i in (0,2,4)]
    c=[x/12.92 if x<=0.04045 else ((x+0.055)/1.055)**2.4 for x in c]
    return 0.2126*c[0]+0.7152*c[1]+0.0722*c[2]
def ct(a,b):
    la,lb=lum(a),lum(b)
    if la is None or lb is None: return None
    hi,lo=max(la,lb),min(la,lb); return (hi+0.05)/(lo+0.05)

async def main():
    fails=[]; BASE={}
    async with async_playwright() as pw:
        b=await pw.webkit.launch()
        pg=await (await b.new_context(viewport={'width':390,'height':844})).new_page()
        errs=[]
        pg.on('console', lambda m: errs.append(m.text) if m.type=='error' and not any(x in m.text for x in BENIGN) else None)
        pg.on('pageerror', lambda e: errs.append(str(e)) if not any(x in str(e) for x in BENIGN) else None)
        await pg.goto(URL); await pg.wait_for_timeout(2600)

        ids=await pg.evaluate("()=>PALETTES.map(p=>p.id)")
        print("picker offers:", ids)
        if ids!=EXPECT: fails.append(f"palette list {ids} != {EXPECT}")

        for pal in EXPECT:
            for mode in ('light','dark'):
                for surf in ('solid','glass'):
                    await pg.evaluate(f"""()=>{{
                      setPalette('{pal}');
                      applyTheme('{'dark' if mode=='dark' else 'verdant'}');
                      applySurface('{surf}');
                    }}""")
                    await pg.wait_for_timeout(230)
                    t=await pg.evaluate("""()=>{const g=n=>getComputedStyle(document.documentElement).getPropertyValue(n).trim();
                      return {bg:g('--bg'),hero:g('--hero-bg'),hi:g('--hero-ink'),ink:g('--ink'),
                              f2:g('--forest-2'),surface:g('--surface'),attr:document.documentElement.getAttribute('data-palette')};}""")
                    exp = None if pal=='jade' else pal
                    if t['attr']!=exp: fails.append(f"{pal}/{mode}: data-palette={t['attr']} expected {exp}")
                    # A palette whose tokens RESOLVE to jade's is silently broken:
                    # the attribute is set, the CSS block exists, but the selector
                    # never matches. Every bar still passes, because jade's values
                    # pass them — which is exactly how a stray selector prefix
                    # fusing two rules into a descendant combinator went unnoticed.
                    if pal!='jade':
                        base=BASE.get((mode,surf))
                        if base and all(t[k]==base[k] for k in ('bg','hero','f2')):
                            fails.append(f"{pal}/{mode}/{surf}: tokens identical to jade — the block is not applying")
                    if pal=='jade': BASE[(mode,surf)]=dict(t)
                    sep=ct(t['hero'],t['bg'])
                    hi = t['hi'] if t['hi'].startswith('#') else t['ink']
                    leg=ct(hi,t['hero'])
                    if sep and sep<1.25: fails.append(f"{pal}/{mode}/{surf}: hero vs page only {sep:.2f}")
                    if leg and leg<6.5: fails.append(f"{pal}/{mode}/{surf}: hero type only {leg:.2f} on hero")
                    if mode=='light' and surf=='solid':
                        print(f"  {pal:7} bg {t['bg']:8} hero {t['hero']:8} sep {sep:.2f}  heroInk {hi:8} legibility {leg:.1f}")

        # a retired palette in storage must MIGRATE, not reset to the default
        for old,expect in (('indigo','dusk'),('sky','dusk'),('terra','rouge'),('ember','rouge'),('neon','rouge'),('olive','jade')):
            got=await pg.evaluate(f"()=>{{localStorage.setItem('finly_cloud_palette','{old}');return currentPalette();}}")
            ok = got==expect
            print(f"  migrate {old:7} -> {got:7} {'ok' if ok else 'EXPECTED '+expect}")
            if not ok: fails.append(f"migration {old} -> {got}, expected {expect}")

        print("\nconsole errors:", errs[:4] or "none")
        if errs: fails.append(f"console errors: {errs[:2]}")
        await b.close()
    print("\n"+("FAILED:\n  "+"\n  ".join(fails) if fails else "ALL PALETTE CHECKS PASSED"))
    sys.exit(1 if fails else 0)
asyncio.run(main())
