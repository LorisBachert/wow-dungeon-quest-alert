"""Tests for spawns.py: merging one spot that pfQuest lists on several zone maps.

usage: python -I tools/test_spawns.py
"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from spawns import merge_projections, world_pos
from curation import SPAWN_ZONE, ZONE_MAPS
from map_bounds import MAP_BOUNDS

failures = []


def check(name, cond, info=''):
    print(('ok   ' if cond else 'FAIL ') + name + ('' if cond else '  ' + str(info)))
    if not cond:
        failures.append(name)


# Apothecary Zamah (3419), raw pfQuest spawns: Mulgore, Desolace and Thunder Bluff maps.
zamah = [(215, 34.4, 21.1), (405, 88, 48.3), (1638, 22.8, 20.9)]
w = [world_pos(*p) for p in zamah]
check('the three map points are one world spot', all(abs(a[1] - w[0][1]) < 30 and abs(a[2] - w[0][2]) < 30 for a in w), w)
check('Zamah -> Thunder Bluff (city wins)', merge_projections(('U', 3419), zamah) == [(1638, 22.8, 20.9)])

# Shadowmage Vivian Lagrave (9078) at Kargath, the Badlands' west edge: the curated zone wins.
viv = [(3, 2.9, 47.8), (51, 81.9, 39.1)]
check('Vivian Lagrave -> Badlands (curated)', merge_projections(('U', 9078), viv) == [(3, 2.9, 47.8)])
check('without the override the edge spot goes to the central map',
      merge_projections(('U', -1), viv) == [(51, 81.9, 39.1)])

# Real second spawns stay, and points in the same zone are never merged.
two = [(405, 66.5, 7.9), (406, 41, 83), (405, 20, 20)]
check('Brother Anton keeps Desolace and the far spawn', merge_projections(('U', 1182), two) == [(405, 66.5, 7.9), (405, 20, 20)])
same = [(3, 50, 50), (3, 50.1, 50.1)]
check('close spawns in one zone stay apart', merge_projections(('U', -1), same) == same)

# Every zone map has bounds and every override names a known zone.
check('bounds for every zone map', all(z[1] in MAP_BOUNDS for z in ZONE_MAPS.values()),
      [a for a, z in ZONE_MAPS.items() if z[1] not in MAP_BOUNDS])
check('overrides name known zones', all(a in ZONE_MAPS for a in SPAWN_ZONE.values()))

print('%d failed' % len(failures) if failures else 'all passed')
sys.exit(1 if failures else 0)
