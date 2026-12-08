"""Merge pfQuest spawns that are one spot projected onto several zone maps (see curation.SPAWN_ZONE)."""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from curation import ZONE_MAPS, SPAWN_ZONE, CITY_AREAS
from map_bounds import MAP_BOUNDS

MERGE_YARDS = 30   # spawns closer than this on one continent are one spot seen on several maps


def world_pos(area, x, y):
    """(continent, x, y) in yards of a zone map point (percent), or None for a zone without bounds."""
    z = ZONE_MAPS.get(area)
    b = z and MAP_BOUNDS.get(z[1])
    if not b:
        return None
    c, x0, y0, x1, y1 = b
    return c, x1 - (y / 100.0) * (x1 - x0), y1 - (x / 100.0) * (y1 - y0)


def merge_projections(key, pts, merged=None):
    """pts = [(area, x, y)]. Copies of one spot on several zone maps become the one in its real zone:
    SPAWN_ZONE[key], else a city, else the map where the spot is most central. Order is kept."""
    groups = []
    for p in pts:
        w = world_pos(*p)
        for g in groups:
            gw = g[0][1]
            if w and gw and w[0] == gw[0] and all(q[0] != p[0] for q, _ in g) \
                    and ((w[1] - gw[1]) ** 2 + (w[2] - gw[2]) ** 2) ** 0.5 < MERGE_YARDS:
                g.append((p, w))
                break
        else:
            groups.append([(p, w)])
    out = []
    for g in groups:
        if len(g) == 1:
            out.append(g[0][0])
            continue
        want = SPAWN_ZONE.get(key)
        best = max((p for p, _ in g), key=lambda p: (p[0] == want, p[0] in CITY_AREAS,
                                                       min(p[1], 100 - p[1], p[2], 100 - p[2])))
        out.append(best)
        if merged is not None:
            merged.append((key, best[0], sorted({p[0] for p, _ in g})))
    return out
