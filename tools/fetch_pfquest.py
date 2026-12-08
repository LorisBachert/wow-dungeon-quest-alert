"""Download pfQuest's vanilla database (MIT, (c) Shagu) and pickle it for build.py.

usage: python -I fetch_pfquest.py <outdir>     (outdir must be new/empty, outside the repo)
The downloaded files are untrusted data: they are only parsed by luadata, never executed.
"""
import sys, os, pickle, urllib.request
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import luadata

BASE = 'https://raw.githubusercontent.com/shagu/pfQuest/master/'
FILES = ['db/quests.lua', 'db/units.lua', 'db/items.lua', 'db/objects.lua', 'db/zones.lua',
         'db/enUS/quests.lua', 'db/enUS/units.lua', 'db/enUS/zones.lua', 'db/enUS/objects.lua', 'db/enUS/items.lua',
         'db/meta.lua']


def main():
    out = sys.argv[1]
    if os.path.exists(out) and os.listdir(out):
        sys.exit('outdir must be empty: ' + out)
    pf = {}
    for rel in FILES:
        path = os.path.join(out, *rel.split('/'))
        os.makedirs(os.path.dirname(path), exist_ok=True)
        req = urllib.request.Request(BASE + rel, headers={'User-Agent': 'dqa-fetch'})
        with urllib.request.urlopen(req, timeout=120) as r, open(path, 'wb') as f:
            f.write(r.read())
        for keys, tbl in luadata.load_assignments(path).items():
            # pfDB["quests"]["enUS"] -> ('quests','enUS'); pfDB["quests"]["data"] -> ('quests','data')
            pf[keys] = tbl
        print('fetched', rel)
    pickle.dump(pf, open(os.path.join(out, 'pf.pickle'), 'wb'))
    print('keys:', sorted(pf))


main()
