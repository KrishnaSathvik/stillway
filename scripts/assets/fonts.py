"""Makes the four weights of Inter Tight that Stillway uses, from the open variable font (npm: @fontsource-variable/inter-tight)."""
import sys
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from fontTools.merge import Merger
src, out = sys.argv[1:3]
for w, name in ((380, 'Light'), (450, 'Regular'), (500, 'Medium'), (580, 'Semi')):
    parts = []
    for sub in ('latin', 'latin-ext'):
        f = TTFont(f'{src}/inter-tight-{sub}-wght-normal.woff2'); f = instantiateVariableFont(f, {'wght': w}); f.flavor = None
        p = f'/tmp/{name}-{sub}.ttf'; f.save(p); parts.append(p)
    m = Merger().merge(parts)
    fam = 'Stillway Text'
    for r in list(m['name'].names):
        if r.nameID in (1, 2, 3, 4, 6, 16, 17, 21, 22, 25): m['name'].removeNames(nameID=r.nameID)
    for i, s in ((1, f'{fam} {name}'), (2, 'Regular'), (3, f'StillwayText-{name}'), (4, f'{fam} {name}'), (6, f'StillwayText-{name}'), (16, fam), (17, name)): m['name'].setName(s, i, 3, 1, 0x409)
    m['OS/2'].usWeightClass = {'Light': 300, 'Regular': 400, 'Medium': 500, 'Semi': 600}[name]
    m.save(f'{out}/StillwayText-{name}.ttf'); print(name, len(m.getGlyphOrder()))
