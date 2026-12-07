"""Parse pfQuest-style Lua data files (`pfDB["a"]["b"] = { ... }`) as pure data.
No Lua code is executed: only table constructors, strings, numbers, booleans, nil are accepted."""
import re

_tok = re.compile(r'''
    (?P<ws>\s+|--\[\[.*?\]\]|--[^\n]*)
  | (?P<str>"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*')
  | (?P<num>-?(?:0x[0-9a-fA-F]+|\d+\.?\d*(?:[eE][-+]?\d+)?|\.\d+))
  | (?P<name>[A-Za-z_][A-Za-z0-9_]*)
  | (?P<sym>[{}\[\]=,;])
''', re.S | re.X)

_esc = {'n': '\n', 't': '\t', 'r': '\r', '\\': '\\', '"': '"', "'": "'"}


def _unescape(s):
    out, i = [], 0
    while i < len(s):
        c = s[i]
        if c == '\\' and i + 1 < len(s):
            n = s[i + 1]
            if n.isdigit():
                j = i + 1
                while j < len(s) and j < i + 4 and s[j].isdigit():
                    j += 1
                out.append(chr(int(s[i + 1:j])))
                i = j
                continue
            out.append(_esc.get(n, n))
            i += 2
            continue
        out.append(c)
        i += 1
    return ''.join(out)


def tokenize(text):
    pos, n = 0, len(text)
    toks = []
    while pos < n:
        m = _tok.match(text, pos)
        if not m:
            raise ValueError('bad token at %d: %r' % (pos, text[pos:pos + 40]))
        pos = m.end()
        kind = m.lastgroup
        if kind == 'ws':
            continue
        v = m.group(kind)
        if kind == 'str':
            toks.append(('v', _unescape(v[1:-1])))
        elif kind == 'num':
            toks.append(('v', int(v, 16) if v.lower().startswith(('0x', '-0x')) else (float(v) if any(c in v for c in '.eE') else int(v))))
        elif kind == 'name':
            if v in ('true', 'false'):
                toks.append(('v', v == 'true'))
            elif v == 'nil':
                toks.append(('v', None))
            else:
                toks.append(('n', v))
        else:
            toks.append(('s', v))
    return toks


class _P:
    def __init__(self, toks):
        self.t, self.i = toks, 0

    def peek(self, k=0):
        return self.t[self.i + k] if self.i + k < len(self.t) else (None, None)

    def take(self, kind=None, val=None):
        tok = self.t[self.i]
        if (kind and tok[0] != kind) or (val is not None and tok[1] != val):
            raise ValueError('expected %s %s got %s at token %d' % (kind, val, tok, self.i))
        self.i += 1
        return tok

    def value(self):
        k, v = self.peek()
        if k == 's' and v == '{':
            return self.table()
        if k == 'v':
            self.i += 1
            return v
        raise ValueError('unexpected %r' % ((k, v),))

    def table(self):
        self.take('s', '{')
        out, idx = {}, 1
        while True:
            k, v = self.peek()
            if k == 's' and v == '}':
                self.i += 1
                return out
            if k == 's' and v == '[':
                self.i += 1
                key = self.value()
                self.take('s', ']')
                self.take('s', '=')
                out[key] = self.value()
            elif k == 'n' and self.peek(1) == ('s', '='):
                self.i += 2
                out[v] = self.value()
            else:
                out[idx] = self.value()
                idx += 1
            k, v = self.peek()
            if k == 's' and v in (',', ';'):
                self.i += 1


def load_assignments(path):
    """Return {(key1, key2, ...): table} for each `pfDB[..][..] = {...}` statement."""
    text = open(path, encoding='utf-8', errors='replace').read()
    p = _P(tokenize(text))
    result = {}
    while p.i < len(p.t):
        p.take('n')                      # pfDB
        keys = []
        while p.peek() == ('s', '['):
            p.i += 1
            keys.append(p.value())
            p.take('s', ']')
        p.take('s', '=')
        result[tuple(keys)] = p.value()
    return result
