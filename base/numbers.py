#!/usr/bin/python3
"""Gives the users and groups of an image the same numbers in every build.

  numbers.py LISTS [ROOT]         renumber ROOT (/), files included; LISTS holds passwd (name:uid) and group (name:gid)
  numbers.py LISTS ROOT --check   change nothing, fail if a number is not the one it should be

Packages take the next free number when they are installed. One package more or less, and docker's files in /var belong to another
group after an update. The lists hold the numbers of Universal Blue's Bluefin, so a computer that comes from there keeps its files.
A name that is in no list gets a number made from the name: the same one in every build, without a record of the build before.
"""
import os
import sys
import zlib

LOW, HIGH = 201, 999  # what packages take from when they ask for no number of their own


def rows(path):
    with open(path) as f:
        return [line.rstrip("\n").split(":") for line in f if line.strip() and not line.startswith("#")]


def wanted(have, listed):
    """{name: number}: the list's, else a package's own fixed number, else one made from the name."""
    want = {n: listed[n] for n in have if n in listed}
    taken = set(listed.values())
    rest = sorted(n for n in have if n not in listed)
    for n in rest:
        if not LOW <= have[n] <= HIGH and have[n] not in taken:
            want[n] = have[n]
            taken.add(have[n])
    for n in rest:
        if n in want:
            continue
        number = LOW + zlib.crc32(n.encode()) % (HIGH - LOW + 1)
        while number in taken:
            number = LOW if number == HIGH else number + 1
        want[n] = number
        taken.add(number)
    return want


def moves(have, want):
    """{old number: new number}, only what changes. Two names on one number cannot part: their files do not say whose they are."""
    move = {}
    for n, old in have.items():
        if move.setdefault(old, want[n]) != want[n]:
            sys.exit("numbers.py: %s shares the number %d with another name, and they should get different ones" % (n, old))
    return {old: new for old, new in move.items() if old != new}


def own(root, uids, gids):
    """Every file of the old numbers to the new ones, in one pass: two names may swap theirs."""
    count, stack = 0, [root]
    while stack:
        with os.scandir(stack.pop()) as entries:
            for e in entries:
                s = e.stat(follow_symlinks=False)
                if e.is_dir(follow_symlinks=False):
                    if os.path.ismount(e.path):
                        continue
                    stack.append(e.path)
                if s.st_uid not in uids and s.st_gid not in gids:
                    continue
                link = e.is_symlink()
                # a new owner takes away setuid, setgid and capabilities
                caps = None
                if not link and "security.capability" in os.listxattr(e.path):
                    caps = os.getxattr(e.path, "security.capability")
                os.lchown(e.path, uids.get(s.st_uid, s.st_uid), gids.get(s.st_gid, s.st_gid))
                if not link:
                    os.chmod(e.path, s.st_mode & 0o7777)
                if caps:
                    os.setxattr(e.path, "security.capability", caps)
                count += 1
    return count


def main(lists, root="/", check=None):
    files = {f: os.path.join(root, "usr/lib", f) for f in ("passwd", "group")}
    move, want = {}, {}
    for f, path in files.items():
        have = {r[0]: int(r[2]) for r in rows(path)}
        listed = {r[0]: int(r[1]) for r in rows(os.path.join(lists, f))}
        want[f] = wanted(have, listed)
        move[f] = moves(have, want[f])
        for n in sorted(have):
            if n not in listed:
                print("::warning::%s: %s is in no list, it has %d (add %s:%d to base/numbers/%s)" % (f, n, want[f][n], n, want[f][n], f))
            if have[n] != want[f][n]:
                print("%s: %s %d -> %d" % (f, n, have[n], want[f][n]))
    if check:
        sys.exit("numbers.py: not the numbers they should be" if move["passwd"] or move["group"] else 0)
    for f, path in files.items():
        lines = rows(path)
        for r in lines:
            r[2] = str(want[f][r[0]])
            if f == "passwd":
                r[3] = str(move["group"].get(int(r[3]), int(r[3])))
        with open(path, "w") as out:
            out.writelines(":".join(r) + "\n" for r in lines)
    print("numbers.py: %d files have another owner now" % own(root, move["passwd"], move["group"]))


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    main(*sys.argv[1:4])
