import sys, asyncio, json
from playwright.async_api import async_playwright
F = sys.argv[1]
async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
        pg = await b.new_page(viewport={'width': 1440, 'height': 900})
        errs = []
        pg.on('pageerror', lambda e: errs.append(str(e)))
        await pg.goto('file://' + F); await pg.wait_for_timeout(500)
        res = await pg.evaluate('''() => {
          const terms = new Map();
          for (const p of P) { const m = p.h.matchAll(/href="#\\/s\\/([^"]+)"/g); for (const x of m) { const t = decodeURIComponent(x[1].replace(/&amp;/g,'&')); if(!terms.has(t)) terms.set(t, p.id); } }
          const dead = [], weak = [];
          for (const [t, pid] of terms) { const r = search(t, 5); if (!r.length) dead.push([t, pid]); }
          return {n: terms.size, dead};
        }''')
        print('search-link terms', res['n'], 'with no result', len(res['dead']))
        for t in res['dead'][:80]: print('  ', t)
        print('errors', errs)
        await b.close()
asyncio.run(main())
