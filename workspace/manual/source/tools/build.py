#!/usr/bin/env python3
"""Assemble the Cold Ice Remastered manual into one self-contained HTML file.

Usage: python3 build.py PARTS_DIR ICONS_DIR TEMPLATE OUT.html
Reads every *.json part (see BRIEF.md), sanitises the HTML to the allowed subset,
resolves links, builds the search index and writes one offline file.
"""
import base64, html, json, os, re, sys
from urllib.parse import quote
from html.parser import HTMLParser

PARTS, ICONS, TEMPLATE, OUT = sys.argv[1:5]

CATEGORY_ORDER = [
    'Getting Started', 'Weapons', 'Game Modes', 'Mutators', 'Moves & Abilities', 'Items & Runes', 'Bots', 'Voting',
    'Game Rules & Servers', 'HUD & Interface', 'Commands & Settings', 'Maps', 'Mapping', 'Modding & SDK', 'Single Player',
]
# optional fixed section order per category; sections not listed are ordered by their lowest page order
SECTION_ORDER = {'Weapons': ['Guides', 'Slot 1: melee', 'Slot 2: pistols & SMGs', 'Slot 3: shotguns & rifles',
                             'Slot 4: heavy weapons', 'Slot 5: throwables & equipment', 'Slot 6: dual weapons',
                             'Slot 7: heavy duals', 'Ammunition', 'Icon gallery']}
# HUD lists whose weapon has another classname in the code
ICON_PAGE = {'weapon_9mmhandgun': 'weapon-glock', 'weapon_357': 'weapon-python', 'weapon_9mmar': 'weapon-mp5'}
SECTION_RENAME = {}
ALLOWED = {'h2', 'h3', 'h4', 'p', 'ul', 'ol', 'li', 'table', 'thead', 'tbody', 'tr', 'th', 'td',
           'code', 'pre', 'strong', 'em', 'a', 'br', 'div', 'span', 'kbd', 'blockquote', 'b', 'i'}
VOID = {'br'}
CLASS_OK = {'div', 'span', 'table'}
ID_RE = re.compile(r'^[a-z0-9][a-z0-9-]*$')
warnings = []


def warn(msg):
    warnings.append(msg)


# ---------------------------------------------------------------- load parts
pages = []
seen = {}
for fn in sorted(os.listdir(PARTS)):
    if not fn.endswith('.json'):
        continue
    try:
        data = json.load(open(os.path.join(PARTS, fn), encoding='utf-8'))
    except Exception as e:
        warn(f'{fn}: does not parse: {e}')
        continue
    for p in data.get('pages', []):
        pid = str(p.get('id', '')).strip().lower()
        if not ID_RE.match(pid):
            warn(f'{fn}: bad page id {pid!r}')
            continue
        if pid in seen:
            warn(f'{fn}: duplicate page id {pid} (also in {seen[pid]}); later one renamed')
            n = 2
            while f'{pid}-{n}' in seen:
                n += 1
            pid = f'{pid}-{n}'
        seen[pid] = fn
        p['id'] = pid
        p['_part'] = fn
        pages.append(p)

page_ids = {p['id'] for p in pages}


# ---------------------------------------------------------------- sanitiser
class Sanitiser(HTMLParser):
    def __init__(self, pid):
        super().__init__(convert_charrefs=True)
        self.pid = pid
        self.out = []
        self.stack = []
        self.ids = set()
        self.links = []   # (index in out, href, data-search)

    def handle_starttag(self, tag, attrs):
        tag = tag.lower()
        if tag == 'b':
            tag = 'strong'
        if tag == 'i':
            tag = 'em'
        if tag not in ALLOWED:
            warn(f'{self.pid}: dropped <{tag}>')
            return
        a = dict((k.lower(), v or '') for k, v in attrs)
        parts = [tag]
        if 'id' in a:
            aid = a['id'].strip().lower()
            if ID_RE.match(aid) and aid not in self.ids:
                self.ids.add(aid)
                parts.append(f'id="{self.pid}--{aid}"')
            else:
                warn(f'{self.pid}: bad/duplicate anchor {aid!r}')
        if 'class' in a and tag in CLASS_OK:
            cls = ' '.join(c for c in a['class'].split() if re.match(r'^[a-z0-9-]+$', c))
            if cls:
                parts.append(f'class="{cls}"')
        if tag == 'a':
            self.links.append((len(self.out), a.get('href', ''), a.get('data-search', '')))
            self.out.append(None)   # placeholder, filled in later
            self.stack.append(tag)
            return
        self.out.append('<' + ' '.join(parts) + '>')
        if tag not in VOID:
            self.stack.append(tag)

    def handle_startendtag(self, tag, attrs):
        self.handle_starttag(tag, attrs)
        if tag.lower() not in VOID and tag.lower() in ALLOWED:
            self.handle_endtag(tag)

    def handle_endtag(self, tag):
        tag = tag.lower()
        tag = {'b': 'strong', 'i': 'em'}.get(tag, tag)
        if tag not in ALLOWED or tag in VOID:
            return
        if tag not in self.stack:
            return
        while self.stack:
            t = self.stack.pop()
            self.out.append(f'</{t}>')
            if t == tag:
                break

    def handle_data(self, data):
        self.out.append(html.escape(data, quote=False))

    def close(self):
        super().close()
        while self.stack:
            self.out.append(f'</{self.stack.pop()}>')


def strip_tags(s):
    s = re.sub(r'<pre[^>]*>', ' ', s)
    s = re.sub(r'<[^>]+>', ' ', s)
    return html.unescape(re.sub(r'\s+', ' ', s)).strip()


# first pass: sanitise, collect anchors
san = {}
anchors = {}
for p in pages:
    s = Sanitiser(p['id'])
    s.feed(p.get('html', '') or '')
    s.close()
    san[p['id']] = s
    anchors[p['id']] = s.ids

# entry index by name for data-search resolution
entry_names = {}
for p in pages:
    for e in p.get('entries', []) or []:
        nm = str(e.get('name', '')).strip().lower()
        if nm and e.get('anchor', '').lower() in anchors[p['id']]:
            entry_names.setdefault(nm, []).append((p['id'], e['anchor'].lower()))
    entry_names.setdefault(str(p.get('title', '')).strip().lower(), []).append((p['id'], ''))

stats = {'links': 0, 'broken_page': 0, 'broken_anchor': 0, 'search_links': 0, 'resolved_search': 0}


def link_html(pid, href, term):
    href = (href or '').strip()
    term = (term or '').strip()
    stats['links'] += 1
    if href.startswith('#') and not href.startswith('#/'):
        href = f'#/p/{pid}/{href[1:]}'
    m = re.match(r'^#/p/([a-z0-9-]+)(?:/([a-z0-9-]+))?$', href.lower()) if href else None
    if m:
        tp, ta = m.group(1), m.group(2)
        if tp not in page_ids:
            stats['broken_page'] += 1
            warn(f'{pid}: link to missing page {tp}')
            return None  # caller turns into search link using the link text
        if ta and ta not in anchors[tp]:
            stats['broken_anchor'] += 1
            warn(f'{pid}: link to missing anchor {tp}/{ta}')
            ta = None
        return f'<a href="#/p/{tp}' + (f'/{ta}' if ta else '') + '">'
    if href.startswith('http://') or href.startswith('https://'):
        return f'<a href="{html.escape(href)}" target="_blank" rel="noopener">'
    if term:
        hit = entry_names.get(term.lower())
        if hit and len(hit) == 1:
            stats['resolved_search'] += 1
            tp, ta = hit[0]
            return f'<a href="#/p/{tp}' + (f'/{ta}' if ta else '') + '">'
        stats['search_links'] += 1
        return f'<a class="slink" href="#/s/{html.escape(quote(term, safe=""))}">'
    return None


for p in pages:
    s = san[p['id']]
    out = s.out
    for idx, href, term in s.links:
        # link text = data up to the matching </a>
        j = idx + 1
        txt = []
        while j < len(out) and out[j] != '</a>':
            if out[j] and not out[j].startswith('<'):
                txt.append(out[j])
            j += 1
        text = html.unescape(''.join(txt)).strip()
        tag = link_html(p['id'], href, term)
        if tag is None:
            tag = f'<a class="slink" href="#/s/{html.escape(quote(term or text, safe=""))}">'
            stats['search_links'] += 1
        out[idx] = tag
    p['html'] = ''.join(x for x in out if x is not None)
    if p.get('title') and re.search(r'<h2[^>]*>\s*' + re.escape(html.escape(p['title'], quote=False)) + r'\s*</h2>', p['html']):
        warn(f"{p['id']}: page repeats its title as h2")

# ---------------------------------------------------------------- icons
icon_files = {f[:-4]: os.path.join(ICONS, f) for f in os.listdir(ICONS) if f.endswith('.png')}


def icon_for(cn):
    if not cn:
        return None
    cn = str(cn).lower().strip()
    for c in (cn, cn.replace('-', '_'), cn.replace('weapon_', '').replace('weapon-', '')):
        if c in icon_files:
            return c
    return None


used_icons = {}
no_icon = []
for p in pages:
    # overview/guide pages about many weapons get no single weapon's picture
    ic = None if re.match(r'^weapon-(list|guide)-', p['id']) else icon_for(p.get('icon'))
    if p.get('icon') and not ic:
        no_icon.append(p.get('icon'))
    if ic:
        used_icons[ic] = 1
    p['_icon'] = ic
# ---------------------------------------------------------------- order + index
cat_rank = {c: i for i, c in enumerate(CATEGORY_ORDER)}
for p in pages:
    if p.get('category') not in cat_rank:
        warn(f"{p['id']}: unknown category {p.get('category')!r}")
# section order = min page order in the section
sec_min = {}
for p in pages:
    k = (p.get('category'), p.get('section') or '')
    try:
        o = float(p.get('order', 1000))
    except Exception:
        o = 1000
    p['_order'] = o
    sec_min[k] = min(sec_min.get(k, 1e9), o)
sec_min[('Weapons', 'Icon gallery')] = 99999
def sec_rank(p):
    lst = SECTION_ORDER.get(p.get('category'), [])
    sec = p.get('section') or ''
    if sec in lst:
        return (lst.index(sec), 0)
    return (len(lst), sec_min.get((p.get('category'), sec), 1e9))


pages.sort(key=lambda p: (cat_rank.get(p.get('category'), 99), str(p.get('category')),
                          sec_rank(p), str(p.get('section') or ''), p['_order'], str(p.get('title'))))
for p in pages:
    p['section'] = SECTION_RENAME.get((p.get('category'), p.get('section')), p.get('section'))

# ---------------------------------------------------------------- generated: HUD icon gallery
def gallery():
    groups = {}
    seen_ic = set()
    for p in pages:
        if p['_icon'] and p.get('category') in ('Weapons',) and p['_icon'] not in seen_ic \
                and p['id'] == ICON_PAGE.get(p['_icon'], 'weapon-' + p['_icon'].replace('weapon_', '').replace('_', '-')):
            seen_ic.add(p['_icon'])
            groups.setdefault((p.get('category'), p.get('section') or p.get('category')), []).append(
                (p['_icon'], p['title'], f"#/p/{p['id']}"))
    hud = []
    for p in pages:
        if p['_icon'] and p.get('category') not in ('Weapons',) and p['_icon'] not in seen_ic:
            seen_ic.add(p['_icon'])
            hud.append((p['_icon'], p['title'], f"#/p/{p['id']}"))
    if hud:
        groups[('Weapons', 'HUD symbols')] = hud
    h = ['<p>Every weapon picture the manual uses, cut from the HUD sprites in Cold Ice Remastered\'s <code>pak0.pak</code> '
         '(the sheets <code>640hud*.spr</code> and <code>640hudof*.spr</code>) at the place each <code>sprites/weapon_*.txt</code> gives for the weapon selection menu. '
         'Eight weapons have no list of their own and use Half-Life\'s list from the valve folder. Nine pictures come from sheets the mod does not ship, so the game shows Half-Life\'s own art for them: '
         'the crossbow, gauss, egon, hornet gun and RPG (<code>640hud2.spr</code>), and the hand grenade, satchel, tripmine and snark (<code>640hud3.spr</code>). '
         'Click a picture to open its page.</p>']
    n = 0
    for (cat, sec), items in groups.items():
        h.append(f'<h2 id="weapon-x-icon-gallery--g{n}">{html.escape(sec)}</h2><div class="gal">')
        for k, t, href in items:
            used_icons[k] = 1
            h.append(f'<a class="gi" href="{href}"><img data-icon="{k}" alt=""><span>{html.escape(t)}</span></a>')
        h.append('</div>')
        n += 1
    return {'id': 'weapon-x-icon-gallery', 'title': 'Weapon picture gallery', 'category': 'Weapons',
            'section': 'Icon gallery', '_order': 99999, 'summary':
            'All weapon pictures from the game\'s HUD on one page, each linking to its manual page.',
            'keywords': ['icons', 'hud', 'sprites', 'gallery', 'pictures', 'weapon icons'],
            'html': ''.join(h), 'entries': [], '_icon': None}


gp = gallery()
pages.append(gp)
page_ids.add(gp['id'])
anchors[gp['id']] = set()
pages.sort(key=lambda p: (cat_rank.get(p.get('category'), 99), str(p.get('category')),
                          sec_rank(p), str(p.get('section') or ''), p['_order'], str(p.get('title'))))

icons_b64 = {k: 'data:image/png;base64,' + base64.b64encode(open(icon_files[k], 'rb').read()).decode()
             for k in used_icons}


out_pages = []
for p in pages:
    ents = []
    for e in p.get('entries', []) or []:
        a = str(e.get('anchor', '')).lower()
        if a not in anchors[p['id']]:
            warn(f"{p['id']}: entry {e.get('name')!r} anchor {a!r} not in html")
            a = ''
        ents.append({'a': a, 'n': str(e.get('name', '')), 's': str(e.get('summary', '')),
                     'k': [str(k) for k in (e.get('keywords') or [])]})
    out_pages.append({
        'id': p['id'], 't': str(p.get('title', p['id'])), 'c': str(p.get('category', 'Other')),
        'sec': str(p.get('section') or ''), 's': str(p.get('summary', '')),
        'k': [str(k) for k in (p.get('keywords') or [])], 'i': p['_icon'], 'h': p['html'],
        'e': ents, 'x': strip_tags(p['html']).lower(),
    })

counts = {}
for p in out_pages:
    counts[p['c']] = counts.get(p['c'], 0) + 1
n_entries = sum(len(p['e']) for p in out_pages)

payload = {'pages': out_pages, 'icons': icons_b64, 'cats': CATEGORY_ORDER,
           'stats': {'pages': len(out_pages), 'entries': n_entries, 'counts': counts}}
js = json.dumps(payload, ensure_ascii=False, separators=(',', ':')).replace('</', '<\\/')

tpl = open(TEMPLATE, encoding='utf-8').read()
doc = tpl.replace('/*__MANUAL_DATA__*/null', js)
open(OUT, 'w', encoding='utf-8', newline='\n').write(doc)

print(f'pages {len(out_pages)}  entries {n_entries}  icons {len(icons_b64)}  size {len(doc)//1024} KB')
print('per category:', counts)
print('links:', stats)
print(f'{len(no_icon)} pages name an icon the game has no real HUD picture for (shown without one)')
print(f'{len(warnings)} warnings')
for w in warnings:
    print('  ' + w)
