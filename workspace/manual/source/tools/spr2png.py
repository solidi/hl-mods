"""Read GoldSrc .spr (v2) sprites as RGBA images (load_spr), used by make_icons.py.

As a library: load_spr(path) returns (image, texture format). Its command-line mode (an older icon
pipeline: OUT_DIR ASSETS_DIR MOD_SPRITES_DIR VALVE_SPRITES_DIR, reading iconmap.json and itemmap.json)
is not needed for this manual.
"""
import struct, json, os, sys
from PIL import Image

ROOTS = []

def find_spr(name):
    for r in ROOTS:
        for cand in (name, name.lower()):
            p = os.path.join(r, cand + '.spr')
            if os.path.exists(p):
                return p
        # case-insensitive search
        d = os.path.join(r, os.path.dirname(name))
        if os.path.isdir(d):
            b = os.path.basename(name).lower() + '.spr'
            for f in os.listdir(d):
                if f.lower() == b:
                    return os.path.join(d, f)
    return None

_cache = {}
def load_spr(path):
    if path in _cache: return _cache[path]
    data = open(path, 'rb').read()
    ident, ver, typ, texfmt, rad, mw, mh, nframes, beam, sync = struct.unpack_from('<4siiifiiifi', data, 0)
    assert ident == b'IDSP' and ver == 2, (path, ident, ver)
    off = 40
    ncol, = struct.unpack_from('<h', data, off); off += 2
    pal = data[off:off + ncol * 3]; off += ncol * 3
    pal = [tuple(pal[i*3:i*3+3]) for i in range(ncol)]
    grp, = struct.unpack_from('<i', data, off); off += 4
    ox, oy, w, h = struct.unpack_from('<iiii', data, off); off += 16
    px = data[off:off + w * h]
    img = Image.new('RGBA', (w, h))
    out = []
    last = pal[-1] if pal else (255, 255, 255)
    for idx in px:
        r, g, b = pal[idx]
        if texfmt == 1:      # additive: brightness acts as alpha
            a = max(r, g, b)
            if a: out.append((min(255, r*255//a), min(255, g*255//a), min(255, b*255//a), a))
            else: out.append((0, 0, 0, 0))
        elif texfmt == 2:    # indexalpha
            out.append((last[0], last[1], last[2], idx))
        elif texfmt == 3:    # alphatest: index 255 transparent
            out.append((r, g, b, 0 if idx == 255 else 255))
        else:
            out.append((r, g, b, 255))
    img.putdata(out)
    _cache[path] = (img, texfmt)
    return _cache[path]

def is_additive(name):
    p = find_spr(name)
    return p is not None and load_spr(p)[1] == 1

def crop(name, x, y, w, h):
    p = find_spr(name)
    if not p: return None
    img, fmt = load_spr(p)
    return img.crop((x, y, x + w, y + h))

if __name__ == '__main__':
    outdir, A = sys.argv[1], sys.argv[2].rstrip('/\\') + '/'
    ROOTS[:] = sys.argv[3:5]
    os.makedirs(outdir, exist_ok=True)
    report = {}
    for mapf in ('iconmap.json', 'itemmap.json'):
        m = json.load(open(A + mapf))
        for key, (res, spr, x, y, w, h) in m.items():
            im = crop(spr, x, y, w, h)
            nm = key[:-4] if key.endswith('.txt') else key
            nm = nm.replace('/', '__').replace(':', '__').lower()
            if im is None or im.getbbox() is None:
                report[nm] = 'MISSING' if im is None else 'EMPTY'
                continue
            if is_additive(spr):
                r, g, b, a = im.split()
                lut = [0 if v < 60 else min(255, (v - 60) * 255 // 150) for v in range(256)]
                im = Image.merge('RGBA', (r, g, b, a.point(lut)))
                if im.getbbox() is None or im.getchannel('A').getextrema()[1] < 90:
                    report[nm] = 'EMPTY'; continue   # too faint to show anything useful
            im = im.crop(im.getbbox())
            # normalise size: max 256 wide
            if im.width > 256:
                im = im.resize((256, max(1, round(im.height * 256 / im.width))), Image.LANCZOS)
            im.save(os.path.join(outdir, nm + '.png'))
            report[nm] = '%dx%d' % im.size
    json.dump(report, open(A + 'icon_report.json', 'w'), indent=0)
    bad = {k: v for k, v in report.items() if not v[0].isdigit()}
    print(len(report), 'icons;', len(bad), 'bad:', bad)
