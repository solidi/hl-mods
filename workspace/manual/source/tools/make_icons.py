"""Make the manual's HUD weapon icons from a game's HUD sprites.

Usage: python3 make_icons.py <first folder> <second folder> source/assets [keep,list|all] [sprite@x@y,...]
(the first folder, or a .pak, is searched first, then the second. Cold Ice Remastered: the first folder holds the
sprites and weapon_*.txt lists taken out of ice_v1_2/pak0.pak; the second holds Half-Life's valve/sprites/640hud*.spr
plus the eight valve weapon_*.txt lists the mod lacks: weapon_357, 9mmar, shotgun, crossbow, gauss, egon, hornetgun,
tripmine). Both weapon_*.txt and tf_weapon_*.txt lists are read. The optional fourth argument names weapons that keep a
picture shared with other lists, comma-separated, or "all" to give every list its own copy (used here). An optional
fifth argument lists pictures to skip as sprite@x@y (not needed for Cold Ice). The script crops the 640 "weapon"
picture from the sprite each list names (the first folder's first, then the second's), and writes
source/assets/icons/<weapon>.png and source/assets/iconmap.json. Weapons whose HUD picture is another
weapon's, or whose sprite is missing, get no icon.
Needs Pillow and spr2png.py (in this folder).
"""
import glob, json, os, struct, sys, tempfile
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import spr2png as S

SS, V, A = sys.argv[1], sys.argv[2], sys.argv[3]
# optional 4th argument: weapons that keep a picture other weapon files share
# (Counter-Strike: weapon_shield.txt reuses the Desert Eagle's picture -> "weapon_deagle")
KEEP = set(sys.argv[4].lower().split(',')) if len(sys.argv) > 4 else set()
# "all" in the 4th argument: every list gets its own copy of a shared picture (some games reuse many)
ALL = 'all' in KEEP
# optional 5th argument: pictures to skip, as sprite@x@y, comma-separated (e.g. a "? ? ?" placeholder)
SKIP = set(tuple(t.split('@')) for t in sys.argv[5].lower().split(',')) if len(sys.argv) > 5 else set()
if os.path.isfile(SS) and SS.lower().endswith('.pak'):   # take the sprites out of the pak
    data = open(SS, 'rb').read()
    assert data[:4] == b'PACK', SS
    off, ln = struct.unpack_from('<ii', data, 4)
    SS = tempfile.mkdtemp()
    for i in range(ln // 64):
        name = data[off + i * 64:off + i * 64 + 56].split(b'\0')[0].decode('latin-1')
        o, l = struct.unpack_from('<ii', data, off + i * 64 + 56)
        if name.lower().startswith('sprites/') and name.lower().endswith('.spr'):
            open(os.path.join(SS, os.path.basename(name)), 'wb').write(data[o:o + l])
txts = {os.path.basename(p)[:-4].lower(): p for p in glob.glob(os.path.join(V, 'weapon_*.txt')) + glob.glob(os.path.join(V, 'tf_weapon_*.txt'))}
txts.update({os.path.basename(p)[:-4].lower(): p for p in glob.glob(os.path.join(SS, 'weapon_*.txt')) + glob.glob(os.path.join(SS, 'tf_weapon_*.txt'))})
rects = {}
for k, p in sorted(txts.items()):
    for line in open(p, errors='replace'):
        f = line.split()
        if len(f) == 7 and f[0] == 'weapon' and f[1] == '640':
            rects[k] = [f[2]] + [int(x) for x in f[3:7]]
seen, out = {}, {}
for k, r in sorted(rects.items()):
    key = tuple(x.lower() if isinstance(x, str) else x for x in r)
    seen.setdefault(key, []).append(k)
os.makedirs(os.path.join(A, 'icons'), exist_ok=True)
jobs = []
for key, ks in seen.items():
    if (key[0], str(key[1]), str(key[2])) in SKIP:
        continue
    if ALL:
        jobs += ks
        continue
    owner = ks[0] if len(ks) == 1 else next((k for k in ks if k in KEEP), None)
    if owner is not None:
        jobs.append(owner)
for owner in jobs:
    spr, x, y, w, h = rects[owner]
    p = next((os.path.join(d, c) for d in (SS, V) for c in os.listdir(d) if c.lower() == spr.lower() + '.spr'), None)
    if not p:
        continue
    im, fmt = S.load_spr(p)
    im = im.crop((x, y, x + w, y + h))
    if fmt == 1:   # additive: drop the faint scanline background
        r_, g_, b_, a_ = im.split()
        # scale to the picture's own brightness: a dim picture keeps its shape
        hist = a_.histogram()
        total, acc, top = sum(hist[1:]), 0, 255
        for v in range(255, 0, -1):
            acc += hist[v]
            if acc >= total * 0.02:
                top = v
                break
        lo, hi = max(8, top * 60 // 255), max(top * 210 // 255, 16)
        lut = [0 if v < lo else min(255, (v - lo) * 255 // max(1, hi - lo)) for v in range(256)]
        im = Image.merge('RGBA', (r_, g_, b_, a_.point(lut)))
    if im.getbbox() is None:
        continue
    im.crop(im.getbbox()).save(os.path.join(A, 'icons', owner + '.png'))
    out[owner] = rects[owner]
json.dump(out, open(os.path.join(A, 'iconmap.json'), 'w'), indent=1)
print(len(out), 'icons;', 'no icon (shared, skipped, empty or missing picture):', sorted(k for k in rects if k not in out))
