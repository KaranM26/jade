# Does five taps on the brandmark actually land in demo mode, and can ordinary
# mis-taps ever trigger it?
import asyncio
from playwright.async_api import async_playwright
async def main():
    async with async_playwright() as pw:
        b=await pw.webkit.launch()
        ctx=await b.new_context(viewport={'width':390,'height':844},has_touch=True,is_mobile=True)
        pg=await ctx.new_page()
        errs=[]
        # the frankfurter FX call is pre-existing and CORS-blocked on a local serve
        BENIGN=('frankfurter','access control checks','Access-Control-Allow-Origin')
        pg.on('pageerror', lambda e: errs.append(str(e)) if not any(b in str(e) for b in BENIGN) else None)

        # 1) four taps must NOT open demo
        await pg.goto("http://localhost:5173/index.html"); await pg.wait_for_timeout(1200)
        for _ in range(4): await pg.tap('#brandmark'); await pg.wait_for_timeout(90)
        await pg.wait_for_timeout(400)
        print("after 4 taps ->", pg.url.split('/')[-1] or 'index.html')
        assert 'demo' not in pg.url, "4 taps should not open demo"

        # 2) slow taps must NOT accumulate (window expires)
        await pg.goto("http://localhost:5173/index.html"); await pg.wait_for_timeout(900)
        for _ in range(6): await pg.tap('#brandmark'); await pg.wait_for_timeout(1400)
        print("after 6 SLOW taps ->", pg.url.split('/')[-1] or 'index.html')
        assert 'demo' not in pg.url, "slow taps must not accumulate"

        # 3) five quick taps DO open demo
        await pg.goto("http://localhost:5173/index.html"); await pg.wait_for_timeout(900)
        for _ in range(5): await pg.tap('#brandmark'); await pg.wait_for_timeout(90)
        await pg.wait_for_timeout(2500)
        print("after 5 quick taps ->", pg.url.split('/')[-1])
        assert 'app.html?demo=1' in pg.url, f"expected demo, got {pg.url}"

        # 4) and it is genuinely the full-feature tier
        await pg.wait_for_timeout(2500)
        tier=await pg.evaluate("()=>DEMO && ENT && ENT.tier")
        view=await pg.evaluate("()=>S && S.view")
        print("demo tier:", tier, "| landed on view:", view)
        assert tier=='max', f"demo should be tier max, got {tier}"
        assert not errs, errs[:2]
        print("\nDEMO DOOR WORKS")
        await b.close()
asyncio.run(main())
