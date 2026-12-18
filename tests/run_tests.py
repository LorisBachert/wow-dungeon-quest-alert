"""Offline tests for DungeonQuestAlert: syntax check of every addon file plus scenario tests
against a mocked WoW API, using the Lua runtime from the `lupa` package.

usage: python -I tests/run_tests.py [path-to-dir-containing-lupa]
"""
import os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
ADDON = os.path.join(ROOT, 'DungeonQuestAlert')
if len(sys.argv) > 1:
    sys.path.insert(0, sys.argv[1])
try:
    import lupa.lua54 as lupa_mod  # noqa: E402
except ImportError:
    # Windows application control may block one of lupa's runtime DLLs: take the closest one that loads
    try:
        import lupa.lua53 as lupa_mod  # noqa: E402
    except ImportError:
        import lupa.lua51 as lupa_mod  # noqa: E402  (WoW's own Lua version)


def toc_files():
    files = []
    for line in open(os.path.join(ADDON, 'DungeonQuestAlert.toc'), encoding='utf-8'):
        line = line.strip()
        if line and not line.startswith('#'):
            files.append(line.replace('\\', os.sep))
    return files


def main():
    lua = lupa_mod.LuaRuntime(unpack_returned_tuples=True)
    lua.execute('if _VERSION == "Lua 5.1" then load = loadstring; table.unpack = table.unpack or unpack end')
    files = toc_files()

    # 1. Syntax check (compile only)
    compile_ = lua.eval('function(src, name) local f, err = load(src, "@" .. name) return err end')
    bad = 0
    for f in files:
        src = open(os.path.join(ADDON, f), encoding='utf-8').read()
        err = compile_(src, f)
        if err:
            bad += 1
            print('SYNTAX ERROR', err)
        # Lua 5.1 compatibility: reject 5.2+ only syntax that 5.4 would accept
        for pat, what in ((r'\bgoto\b', 'goto'), (r'//', 'floor division'), (r'(?<![\w.])<<|>>', 'bit shift'),
                          (r'(?<!~)~(?!=)', 'bitwise not/xor'), (r'&(?!&)', 'bitwise and')):
            for i, line in enumerate(src.splitlines(), 1):
                code = re.sub(r'--.*$', '', re.sub(r'"(\\.|[^"\\])*"', '""', line))
                if re.search(pat, code):
                    bad += 1
                    print('LUA 5.1 INCOMPATIBLE (%s) %s:%d: %s' % (what, f, i, line.strip()))
    print('syntax check: %d files, %d problems' % (len(files), bad))

    # 2. Scenarios
    lua.execute(open(os.path.join(HERE, 'wow_mock.lua'), encoding='utf-8').read())
    loader = lua.eval('function(src, name, ns) local f = assert(load(src, "@" .. name)); f("DungeonQuestAlert", ns) end')
    ns = lua.table()
    for f in files:
        loader(open(os.path.join(ADDON, f), encoding='utf-8').read(), f, ns)
    lua.globals().DQA = ns
    failures = lua.execute(open(os.path.join(HERE, 'scenarios.lua'), encoding='utf-8').read())
    route_failures = lua.execute(open(os.path.join(HERE, 'route_scenarios.lua'), encoding='utf-8').read())
    return 1 if (bad or failures or route_failures) else 0


if __name__ == '__main__':
    sys.exit(main())
