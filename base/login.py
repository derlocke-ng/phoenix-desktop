#!/usr/bin/python3
"""Universal Blue's recipe asks GitHub with a login when the build has one: login.py FOLDER, where FOLDER holds copies of bluefin/ and
ublue-main/.

GitHub answers only 60 questions an hour to an address without a login, and its own build machines share addresses: the one question
this recipe has (which cosign is the newest) was refused in one build of two (16 December 2026). Bluefin's recipe has a helper for
that, ghcurl, which sends the token of the build when there is one. This gives the helper to Universal Blue's recipe too. Without a
token nothing changes: the question goes out without a login, as before.

Each change has to find its place exactly once, as in alone.py.
"""
import os
import re
import shutil
import sys

CHANGES = {
    "ublue-main/Containerfile": [
        (r"(    --mount=type=tmpfs,target=/tmp \\\n)(?=    --mount=type=bind,from=akmods,src=/rpms/ublue-os)", r"\1    --mount=type=secret,id=GITHUB_TOKEN \\\n"),
    ],
    "ublue-main/build_files/github-release-install.sh": [
        (r"\ncurl --fail --retry 5 --retry-delay 5 --retry-all-errors -sL \$\{API\} -o \$\{API_JSON\}\n",
         "\n/ctx/ghcurl ${API} --fail --retry 5 --retry-delay 5 --retry-all-errors -o ${API_JSON}\n"),
    ],
}


def main(folder):
    for path, changes in CHANGES.items():
        p = os.path.join(folder, path)
        with open(p) as f:
            text = f.read()
        for old, new in changes:
            text, n = re.subn(old, new if "\\1" in new else (lambda _m, new=new: new), text)
            if n != 1:
                sys.exit("login.py: %s has changed: %d places for %r" % (path, n, old[:70]))
        with open(p, "w") as f:
            f.write(text)
    # (the recipe's files lie at /ctx in its build)
    shutil.copy(os.path.join(folder, "bluefin/build_files/shared/utils/ghcurl"), os.path.join(folder, "ublue-main/build_files/ghcurl"))
    os.chmod(os.path.join(folder, "ublue-main/build_files/ghcurl"), 0o755)


if __name__ == "__main__":
    main(sys.argv[1])
