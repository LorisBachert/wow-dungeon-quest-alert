"""Print Lua seed lines for flight masters / innkeepers from pfQuest's meta table.

usage: python -I travel_seed.py <pf.pickle> [flight|innkeeper]     (pickle from fetch_pfquest.py; parsed only)
The pickle is trusted-local-only (made by fetch_pfquest.py; pickle.load can run code, never load a downloaded one).
Each line: -- npc <id> <name>, then a position in TravelData style { area, x, y } with faction A/H/N.
Taxi node IDs and names come from the Classic Era TaxiNodes table (wago.tools), not from pfQuest;
use these lines to look up the master's coordinates for a node.
"""
import pickle, sys


def main():
    pf = pickle.load(open(sys.argv[1], 'rb'))
    kind = sys.argv[2] if len(sys.argv) > 2 else 'flight'
    meta, units, names = pf[('meta',)][kind], pf[('units', 'data')], pf[('units', 'enUS')]
    for npc, fac in sorted(meta.items(), key=lambda t: names.get(t[0], '')):
        f = 'N' if fac == 'AH' else fac
        coords = units.get(npc, {}).get('coords', {})
        for c in (coords.values() if isinstance(coords, dict) else coords):
            print('{ f = "%s", a = %d, x = %s, y = %s },  -- npc %d %s' % (f, c[3], c[1], c[2], npc, names.get(npc, '?')))


main()
