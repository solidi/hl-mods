"""Dump the entity lump of every GoldSrc BSP (v30) in a folder to <map>.ent text files,
and write maps_summary.json: per map the classname counts, changelevel targets, landmarks, worldspawn keys.
Usage: python3 bsp_ents.py MAPS_DIR OUT_DIR"""
import os, sys, struct, re, json, collections
src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
summary = {}
for fn in sorted(os.listdir(src), key=str.lower):
    if not fn.lower().endswith('.bsp'): continue
    d = open(os.path.join(src, fn), 'rb').read()
    ver, off, ln = struct.unpack_from('<iii', d, 0)
    txt = d[off:off+ln].split(b'\0')[0].decode('latin-1')
    name = fn[:-4].lower()
    open(os.path.join(out, name + '.ent'), 'w').write(txt)
    ents = []
    for blk in re.findall(r'\{(.*?)\}', txt, re.S):
        ents.append(dict(re.findall(r'"([^"]*)"\s+"([^"]*)"', blk)))
    cnt = collections.Counter(e.get('classname', '?') for e in ents)
    cl = sorted({(e.get('map', '').lower(), e.get('landmark', '')) for e in ents if e.get('classname') == 'trigger_changelevel'})
    summary[name] = {'version': ver, 'entities': len(ents), 'worldspawn': ents[0] if ents else {},
                     'changelevel': cl, 'classes': dict(sorted(cnt.items()))}
json.dump(summary, open(os.path.join(out, 'maps_summary.json'), 'w'), indent=1)
print(len(summary), 'maps')
