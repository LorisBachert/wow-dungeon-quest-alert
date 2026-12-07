"""Tests for chains.collect_steps. Run: python -I tools/test_chains.py"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from chains import collect_steps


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


if __name__ == '__main__':
    n = 0
    for name, fn in sorted(globals().items()):
        if name.startswith('test_'):
            fn(); n += 1
            print('ok', name)
    print('%d passed' % n)
