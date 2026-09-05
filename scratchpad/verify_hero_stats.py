# Pixel-measure the hero's stat figures against what is actually behind them,
# in every palette x theme x surface. getComputedStyle lies about layered
# translucent backgrounds, so this samples rendered pixels (same lesson as the
# glass-card round in HANDOFF).
import asyncio, io, sys
from playwright.async_api import async_playwright
from PIL import Image
PALS=['jade','amber','dusk','rouge','orchid']
def lum(c):
    c=[x/255 for x in c[:3]]
    c=[x/12.92 if x<=0.04045 else ((x+0.055)/1.055)**2.4 for x in c]
    return 0.2126*c[0]+0.7152*c[1]+0.0722*c[2]
def ct(a,b):
    la,lb=lum(a),lum(b); hi,lo=max(la,lb),min(la,lb); return (hi+0.05)/(lo+0.05)
async def main():
    fails=[]
    async with async_playwright() as pw:
        b=await pw.webkit.launch()
        pg=await (await b.new_context(viewport={'width':390,'height':844},device_scale_factor=2)).new_page()
        await pg.goto("http://localhost:5173/app.html?demo=1"); await pg.wait_for_timeout(2800)
        for _ in range(3):
            await pg.evaluate("try{closeModal()}catch(e){}"); await pg.wait_for_timeout(220)
        print(f"{'palette':8} {'theme':6} {'surface':8} {'strip figure vs its panel':>26}")
        for pal in PALS:
            for mode in ('verdant','dark'):
                for surf in ('solid','glass'):
                    await pg.evaluate(f"()=>{{setPalette('{pal}');applyTheme('{mode}');applySurface('{surf}');setView('cycle');}}")
                    await pg.wait_for_timeout(700)
                    await pg.evaluate("try{closeModal()}catch(e){}"); await pg.wait_for_timeout(200)
                    box=await pg.evaluate("""()=>{const v=document.querySelector('.ah-strip .sc-val');
                       if(!v)return null;const r=v.getBoundingClientRect();
                       const s=document.querySelector('.ah-strip').getBoundingClientRect();
                       return {tx:Math.round(r.x+r.width/2),ty:Math.round(r.y+r.height/2),
                               px:Math.round(s.x+s.width-8),py:Math.round(s.y+s.height/2)};}""")
                    if not box: continue
                    im=Image.open(io.BytesIO(await pg.screenshot())).convert('RGB')
                    W,H=im.size; cl=lambda v,m:max(0,min(int(v),m-1))
                    # darkest pixel in the glyph box = the text; panel sampled beside it
                    reg=im.crop((cl(box['tx']*2-26,W),cl(box['ty']*2-9,H),cl(box['tx']*2+26,W),cl(box['ty']*2+9,H)))
                    px=list(reg.getdata()); txt=min(px,key=lum); panel=im.getpixel((cl(box['px']*2,W),cl(box['py']*2,H)))
                    # if the panel is dark, the glyph is the LIGHTEST pixel instead
                    if lum(panel)<0.35: txt=max(px,key=lum)
                    c=ct(txt,panel)
                    flag='' if c>=4.5 else '   <-- LOW'
                    print(f"{pal:8} {('dark' if mode=='dark' else 'light'):6} {surf:8} {c:>10.2f}{flag}")
                    if c<4.5: fails.append(f"{pal}/{mode}/{surf} strip figure {c:.2f}")
        await b.close()
    print("\n"+("FAILED:\n  "+"\n  ".join(fails) if fails else "every hero stat figure clears 4.5:1 on its own panel"))
    sys.exit(1 if fails else 0)
asyncio.run(main())
