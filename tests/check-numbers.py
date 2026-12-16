#!/usr/bin/python3
"""base/numbers.py on a small system made up here. Run as root of a user namespace: podman unshare tests/check-numbers.py"""
import os
import subprocess
import sys
import tempfile
import zlib

PROGRAM = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "base", "numbers.py")
CAPS = bytes.fromhex("0100000200040000000000000000000000000000")  # cap_net_bind_service+ep


def write(path, text, mode=0o644):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)
    os.chmod(path, mode)


def system(root, groups, users):
    write(root + "/usr/lib/group", "".join("%s:x:%d:\n" % g for g in groups.items()))
    write(root + "/usr/lib/passwd", "".join("%s:x:%d:%d::/:/sbin/nologin\n" % (n, u, g) for n, (u, g) in users.items()))


def run(*args):
    return subprocess.run([sys.executable, PROGRAM, *args], capture_output=True, text=True)


def numbers(root, f):
    return {r[0]: r[2:4] for r in (line.split(":") for line in open(root + "/usr/lib/" + f))}


with tempfile.TemporaryDirectory() as tmp:
    lists, root = tmp + "/lists", tmp + "/root"
    write(lists + "/group", "# name:number\ndocker:946\nlibvirt:952\nchrony:992\ngone:950\n")
    write(lists + "/passwd", "chrony:994\n")
    # docker and libvirt hold each other's number, "fresh" is new and sits on chrony's, "fixed" has a number of its own
    system(root, {"docker": 952, "libvirt": 946, "chrony": 990, "fresh": 992, "fixed": 173}, {"chrony": (991, 990)})
    write(root + "/usr/bin/a", "docker's")
    write(root + "/usr/bin/b", "libvirt's")
    write(root + "/usr/bin/c", "chrony's")
    write(root + "/usr/bin/d", "fresh's")
    write(root + "/usr/bin/e", "root's")
    os.symlink("nowhere", root + "/usr/bin/link")
    os.chown(root + "/usr/bin/a", 0, 952)
    os.chown(root + "/usr/bin/b", 0, 946)
    os.chown(root + "/usr/bin/c", 991, 990)
    os.chown(root + "/usr/bin/d", 0, 992)
    os.lchown(root + "/usr/bin/link", 991, 990)
    os.chmod(root + "/usr/bin/a", 0o2755)
    os.chmod(root + "/usr/bin/c", 0o4750)
    os.setxattr(root + "/usr/bin/b", "security.capability", CAPS)
    caps = os.getxattr(root + "/usr/bin/b", "security.capability")

    assert run(lists, root, "--check").returncode == 1, "a wrong number has to fail the check"
    r = run(lists, root)
    assert r.returncode == 0, r.stderr
    fresh = 201 + zlib.crc32(b"fresh") % 799
    g = {n: int(v[0]) for n, v in numbers(root, "group").items()}
    assert g == {"docker": 946, "libvirt": 952, "chrony": 992, "fresh": fresh, "fixed": 173}, g
    assert numbers(root, "passwd")["chrony"] == ["994", "992"], "a user's main group follows its group"
    owner = {n: (s.st_uid, s.st_gid, s.st_mode & 0o7777) for n in ("a", "b", "c", "d", "e", "link")
             for s in [os.lstat(root + "/usr/bin/" + n)]}
    assert owner["a"] == (0, 946, 0o2755), owner["a"]
    assert owner["b"] == (0, 952, 0o644), owner["b"]
    assert owner["c"] == (994, 992, 0o4750), owner["c"]
    assert owner["d"] == (0, fresh, 0o644), owner["d"]
    assert owner["e"] == (0, 0, 0o644), owner["e"]
    assert owner["link"][:2] == (994, 992), owner["link"]
    assert os.getxattr(root + "/usr/bin/b", "security.capability") == caps, "capabilities are kept"
    assert "fresh is in no list" in r.stdout and "fixed is in no list" in r.stdout, r.stdout

    again = run(lists, root)
    assert "0 files have another owner now" in again.stdout, again.stdout
    assert run(lists, root, "--check").returncode == 0, "a second run finds nothing to do"

    system(root, {"docker": 952, "libvirt": 952}, {})
    assert run(lists, root).returncode == 1, "two names on one number cannot be told apart"
print("base/numbers.py: OK")
