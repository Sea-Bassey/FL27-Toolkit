"""Minifaces step for the Mod Studio (GigaPack) world.

Does by hand what the GigaPack minifaces pack's INSTALAR.bat does in its step 3:
every player id that has a miniface in the given livecpk folders is moved from the
"newfaces" list to the "newfaces3d" list in SiderAddons\\modules\\fl26world.txt.
A Mod Studio Build rewrites fl26world.txt, so run this again after every Build.

Usage (game closed, back up fl26world.txt first):
    python minifaces_newfaces3d.py "<SiderAddons folder>" "Minifaces Africa" "Minifaces Europa" ...
"""
import os
import re
import sys


def ids_in(siderdir, folders):
    ids = set()
    for d in folders:
        p = os.path.join(siderdir, 'livecpk', d, 'common', 'render', 'symbol', 'player')
        for f in os.listdir(p):
            b, e = os.path.splitext(f)
            if e.lower() == '.dds' and b.isdigit():
                ids.add(int(b))
    return ids


def ranges(s):
    s = sorted(s)
    out, i = [], 0
    while i < len(s):
        a = b = s[i]
        while i + 1 < len(s) and s[i + 1] == b + 1:
            i += 1
            b = s[i]
        out.append(str(a) if a == b else '%d-%d' % (a, b))
        i += 1
    return out


def lines(key, s):
    r = ranges(s)
    return [key + ' ' + ' '.join(r[j:j + 64]) for j in range(0, len(r), 64)]


def main():
    siderdir, folders = sys.argv[1], sys.argv[2:]
    ids = ids_in(siderdir, folders)
    world = os.path.join(siderdir, 'modules', 'fl26world.txt')
    txt = open(world, 'rb').read().decode('latin1')   # keep bytes as they are
    nl = '\r\n' if '\r\n' in txt else '\n'
    rows = txt.split(nl)
    nf, n3 = set(), set()
    for l in rows:
        m = re.match(r'^\s*(newfaces3d|newfaces)\s+(.*)$', l)
        if m:
            dst = n3 if m.group(1) == 'newfaces3d' else nf
            for a, b in re.findall(r'(\d+)(?:-(\d+))?', m.group(2)):
                a = int(a)
                dst.update(range(a, (int(b) if b else a) + 1))
    moved = nf & ids
    nf -= moved
    n3 |= moved
    out, put = [], False
    for l in rows:
        if re.match(r'^\s*newfaces(3d)?\s', l):
            if not put:
                out += (lines('newfaces', nf) if nf else []) + (lines('newfaces3d', n3) if n3 else [])
                put = True
            continue
        out.append(l)
    open(world, 'wb').write(nl.join(out).encode('latin1'))
    print('minifaces', len(ids), 'moved to newfaces3d', len(moved), 'left in newfaces', len(nf))


if __name__ == '__main__':
    main()
