"""Tests for chains.collect_steps. Run: python -I tools/test_chains.py"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from chains import collect_steps, effective_faction_fn


def world(quests, units=None, items=None, objects=None):
    return {
        ('quests', 'data'): quests,
        ('quests', 'enUS'): {q: {'T': 'Q%d' % q} for q in quests},
        ('units', 'data'): units or {},
        ('units', 'enUS'): {},
        ('objects', 'data'): objects or {},
        ('items', 'data'): items or {},
    }


def test_walks_prereqs_backwards():
    d = world({3: {'pre': {1: 2}}, 2: {'pre': {1: 1}}, 1: {}, 4: {}})
    steps = collect_steps(d, {3: 1581})
    assert set(steps) == {1, 2, 3}, set(steps)
    assert steps[3]['p'] == [2]


def test_any_one_pre_keeps_all_branches():
    d = world({3: {'pre': {1: 1, 2: 2}}, 1: {}, 2: {}})
    assert set(collect_steps(d, {3: 1581})) == {1, 2, 3}


def test_item_objective_resolves_to_droppers():
    d = world({2: {'obj': {'I': {1: 500}}}},
              units={77: {'coords': {1: [10, 10, 1, 0]}}},
              items={500: {'U': {77: 30}}})
    assert collect_steps(d, {2: 1581})[2]['t'] == [77]


def test_item_started_quest():
    d = world({5: {'start': {'I': {1: 600}}}},
              units={88: {'coords': {1: [10, 10, 1, 0]}}},
              items={600: {'U': {88: 5}}})
    assert collect_steps(d, {5: 1581})[5]['gi'] == [88]


def test_item_started_quest_exports_item_id():
    d = world({5: {'start': {'I': {1: 600}}}, 6: {}},
              units={88: {'coords': {1: [10, 10, 1, 0]}}},
              items={600: {'U': {88: 5}}})
    steps = collect_steps(d, {5: 1581, 6: 1581})
    assert steps[5]['it'] == 600
    assert 'it' not in steps[6]


def test_instance_objective_flagged():
    d = world({4: {'obj': {'U': {1: 99}}}}, units={99: {'coords': {}}})
    assert collect_steps(d, {4: 1581})[4]['ins'] == 1581
    d = world({4: {'obj': {'U': {1: 99}}}}, units={99: {'coords': {1: [1, 1, 1, 0]}}})
    assert 'ins' not in collect_steps(d, {4: 1581})[4]


def test_breadcrumb():
    d = world({3: {}, 9: {'next': 3}})
    steps = collect_steps(d, {3: 1581})
    assert steps[9]['bc'] == 3, steps
    d = world({3: {'pre': {1: 9}}, 9: {'next': 3}})
    assert 'bc' not in collect_steps(d, {3: 1581})[9]


ALLI = {'fac': 'A'}
HORD = {'fac': 'H'}


def giver(u):
    return {'start': {'U': {1: u}}}


def test_effective_faction_from_chain():
    qs = {3: {'pre': {1: 2}}, 2: giver(50)}
    d = world(qs, units={50: ALLI})
    steps = collect_steps(d, {3: 1581})
    assert steps[3]['f'] == 'A' and steps[2]['f'] == 'A', steps
    assert effective_faction_fn(qs, d[('units', 'data')])(3) == 'A'


def test_effective_faction_any_branch():
    qs = {3: {'pre': {1: 1, 2: 2}}, 1: giver(50), 2: giver(60)}
    d = world(qs, units={50: ALLI, 60: HORD})
    assert collect_steps(d, {3: 1581})[3]['f'] == 'N'


def test_effective_faction_transitive():
    qs = {3: {'pre': {1: 2}}, 2: {'pre': {1: 1}}, 1: giver(60)}
    d = world(qs, units={60: HORD})
    steps = collect_steps(d, {3: 1581})
    assert steps[3]['f'] == 'H' and steps[2]['f'] == 'H' and steps[1]['f'] == 'H', steps


def test_own_faction_kept():
    qs = {3: {'race': 77, 'pre': {1: 1}}, 1: giver(60)}
    d = world(qs, units={60: HORD})
    assert collect_steps(d, {3: 1581})[3]['f'] == 'A'


def test_no_branch_for_either_faction():
    # neutral 3 has branches 1 (Alliance race, needs Horde-only 4) and 2 (Horde race, needs Alliance-only 5)
    qs = {3: {'pre': {1: 1, 2: 2}}, 1: {'race': 77, 'pre': {1: 4}}, 2: {'race': 178, 'pre': {1: 5}},
          4: {'race': 178}, 5: {'race': 77}}
    w = []
    steps = collect_steps(world(qs), {3: 1581}, warnings=w)
    assert steps[3]['f'] == 'N' and w and '3' in w[0], (steps[3], w)


if __name__ == '__main__':
    n = 0
    for name, fn in sorted(globals().items()):
        if name.startswith('test_'):
            fn(); n += 1
            print('ok', name)
    print('%d passed' % n)
