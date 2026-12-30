import sys, asyncio
from playwright.async_api import async_playwright
F = sys.argv[1]
async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
        pg = await b.new_page(viewport={'width': 1440, 'height': 900})
        errs = []
        pg.on('pageerror', lambda e: errs.append(str(e)))
        pg.on('console', lambda m: errs.append(m.text) if m.type == 'error' else None)
        await pg.goto('file://' + F)
        await pg.wait_for_timeout(800)
        await pg.screenshot(path='/tmp/s_home.png')
        await pg.click('#q'); await pg.keyboard.type('deagle')
        await pg.wait_for_timeout(300)
        await pg.screenshot(path='/tmp/s_sugg.png')
        await pg.keyboard.press('ArrowDown'); await pg.keyboard.press('Enter')
        await pg.wait_for_timeout(500)
        print('after sugg:', await pg.evaluate('location.hash'))
        await pg.screenshot(path='/tmp/s_page.png')
        await pg.goto('file://' + F + '#/s/awp'); await pg.wait_for_timeout(400)
        await pg.screenshot(path='/tmp/s_search.png')
        await pg.goto('file://' + F + '#/random'); await pg.wait_for_timeout(400)
        print('random ->', await pg.evaluate('location.hash'))
        await pg.goto('file://' + F + '#/index'); await pg.wait_for_timeout(400)
        await pg.screenshot(path='/tmp/s_index.png')
        # every page renders without error
        ids = await pg.evaluate('DATA.pages.map(p=>p.id)')
        empty = []
        for i in ids:
            await pg.evaluate(f'location.hash="#/p/{i}"')
            n = await pg.evaluate('document.querySelector(".doc") ? document.querySelector(".doc").innerText.length : -1')
            if n < 200: empty.append((i, n))
        print('pages', len(ids), 'short/empty', empty[:20])
        await pg.set_viewport_size({'width': 420, 'height': 860})
        await pg.evaluate(f'location.hash="#/p/{ids[0]}"'); await pg.wait_for_timeout(300)
        await pg.screenshot(path='/tmp/s_mobile.png')
        print('errors', errs[:10])
        await b.close()
asyncio.run(main())
