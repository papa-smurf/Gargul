#!/usr/bin/env python3
"""Check that what players download works, before releasing.

Usage:
    python Scripts/release_check.py                          # static checks only (seconds)
    python Scripts/release_check.py build [--flavor retail]  # checks + build the release package
    python Scripts/release_check.py install _forever_        # checks + build + install it in that game folder
    python Scripts/release_check.py restore _forever_        # run the FreeFileSync batch to put your dev copy back

Static checks: Lua syntax, test files only listed inside the TOC's #@do-not-package@ block and ignored
in .pkgmeta, no shipped code referencing test code (GL.Test, GL.Tests, GL.Interface.Tests), and the same
versions in the TOCs' ## Interface and ## Interface-<Client> lines.

build runs the packager the release workflow uses (latest BigWigsMods/packager, same flags and .pkgmeta) on the
committed HEAD, in a clone on a Linux disk (WSL on Windows: building from /mnt/<drive> is very slow).
Uncommitted changes are not part of the build. The package is then checked for test files.

install replaces <game folder>/Interface/AddOns/Gargul and Gargul_ItemData with the package. Every game folder
but retail is a FreeFileSync copy of retail, so nothing is lost: restore runs the FreeFileSync batch, which puts
the dev copy back (a sync during a test does the same). Retail itself can't be the target.
Batch: GARGUL_FFS_BATCH or ~/Documents/WoW_AddOns.ffs_batch. FreeFileSync: GARGUL_FFS or its default install path.
"""

import argparse
import os
import re
import shutil
import stat
import subprocess
import sys
import tarfile
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WOW_ROOT = ROOT.parents[3]
TOC = ROOT / "Gargul.toc"
PKGMETA = ROOT / ".pkgmeta"

ADDONS = ("Gargul", "Gargul_ItemData")
TEST_ROOTS = ("Test.lua", "Tests", "Interface/Tests")
NOT_SHIPPED = {".git", ".agents", ".github", ".release", "Libs", "Scripts", "automations", "Data/APIAvailability", *TEST_ROOTS}
TEST_REFERENCE_RE = re.compile(r"\b(?:GL|Gargul)\.Tests?\b|\bInterface\.Tests\b")
BLOCK_COMMENT_RE = re.compile(r"--\[(=*)\[.*?\]\1\]", re.DOTALL)
LINE_COMMENT_RE = re.compile(r"--.*")
MARKER = ".release-check"
FFS_BATCH = Path(os.environ.get("GARGUL_FFS_BATCH", Path.home() / "Documents" / "WoW_AddOns.ffs_batch"))
FFS = Path(os.environ.get("GARGUL_FFS", r"C:\Program Files\FreeFileSync\FreeFileSync.exe"))

# Game folder => packager game type, override with --flavor
FLAVORS = {
    "_retail_": "retail", "_ptr_": "retail", "_xptr_": "retail", "_beta_": "retail",
    "_classic_era_": "classic", "_classic_era_ptr_": "classic",
    "_anniversary_": "bcc",
    "_classic_": "mists", "_classic_ptr_": "mists",
    "_forever_": "forever",
}

BUILD_SCRIPT = r"""
set -euo pipefail
src="$1"; flavor="$2"; tar_out="$3"
work="$HOME/.cache/gargul-release-check"
mkdir -p "$work"
if [ ! -d "$work/repo/.git" ]; then
    echo "First run: cloning the repo to $work/repo ..."
    git clone --quiet --no-checkout "$src" "$work/repo"
fi
cd "$work/repo"
git fetch --quiet --tags --force "$src" HEAD
git checkout --quiet --force --detach FETCH_HEAD
git clean --quiet -fdx
# The release workflow runs BigWigsMods/packager@master, not the older copy in .release/
curl -fsSL https://raw.githubusercontent.com/BigWigsMods/packager/master/release.sh -o "$work/release.sh.new" \
    && mv "$work/release.sh.new" "$work/release.sh" \
    || echo "Couldn't download the latest packager, using the last one"
[ -f "$work/release.sh" ] || cp .release/release.sh "$work/release.sh"
rm -rf "$work/package"
bash "$work/release.sh" -d -z -l -S -u -m .pkgmeta -g "$flavor" -r "$work/package" > "$work/packager.log" 2>&1 \
    || { tail -30 "$work/packager.log"; exit 1; }
tar -C "$work/package" -cf "$tar_out" Gargul Gargul_ItemData
"""


class CheckError(Exception):
    pass


def is_test_path(path):
    path = path.replace("\\", "/")
    return any(path == root or path.startswith(root + "/") for root in TEST_ROOTS)


def section(title):
    print(f"\n== {title}")


# --- static checks ---

def check_lua():
    section("Lua syntax")
    lua = ROOT / "Scripts" / "bin" / ("lua5.1.exe" if os.name == "nt" else "lua5.1")
    result = subprocess.run([str(lua), "Scripts/validate_lua.lua"], cwd=ROOT, capture_output=True, text=True)
    failures = [line for line in result.stdout.splitlines() if not line.startswith("OK ")]
    print("\n".join(failures).strip() or "All files passed")
    if result.returncode != 0:
        raise CheckError("Lua syntax errors")


def toc_files(toc_text):
    """(path, inside the do-not-package block) for every file the TOC loads"""
    inside = False
    for line in toc_text.splitlines():
        line = line.strip()
        if line == "#@do-not-package@":
            inside = True
        elif line == "#@end-do-not-package@":
            inside = False
        elif line and not line.startswith("#"):
            yield line, inside


def check_test_isolation():
    section("Test code stays out of releases")
    problems = []

    for path, inside in toc_files(TOC.read_text(encoding="utf-8")):
        if is_test_path(path) and not inside:
            problems.append(f"Gargul.toc loads test file {path} outside the #@do-not-package@ block")
        elif inside and not is_test_path(path):
            problems.append(f"Gargul.toc: {path} is inside the #@do-not-package@ block, players won't get it")

    ignored = set(re.findall(r"^\s*-\s*(\S+)\s*$", PKGMETA.read_text(encoding="utf-8"), re.MULTILINE))
    for root in TEST_ROOTS:
        if root not in ignored:
            problems.append(f".pkgmeta doesn't ignore {root}")

    for file in shipped_code():
        code = LINE_COMMENT_RE.sub("", BLOCK_COMMENT_RE.sub("", file.read_text(encoding="utf-8", errors="replace")))
        for match in TEST_REFERENCE_RE.finditer(code):
            line = code.count("\n", 0, match.start()) + 1
            problems.append(f"{file.relative_to(ROOT).as_posix()}:{line} references {match.group(0)}, players don't have it")

    print("\n".join(problems) or "OK")
    if problems:
        raise CheckError("Test code would leak into, or be referenced by, the release")


def check_interface_versions():
    section("Interface versions")
    problems = []

    # The game only reads "## Interface:", the packager only reads the "## Interface-<Client>:" lines
    for toc in (TOC, ROOT / "Gargul_ItemData" / "Gargul_ItemData.toc"):
        lines = re.findall(r"^## Interface(-\w+)?:(.*)$", toc.read_text(encoding="utf-8"), re.MULTILINE)
        versions = {client: re.findall(r"\d+", value) for client, value in lines}
        for client, numbers in versions.items():
            missing = [number for number in numbers if number not in versions.get("", [])]
            if missing:
                problems.append(f"{toc.name}: {', '.join(missing)} is in ## Interface{client} but not in ## Interface, the dev copy won't load there")

        listed = {number for client, numbers in versions.items() if client for number in numbers}
        # Retail (12xxxx) has no line of its own
        extra = [number for number in versions.get("", []) if len(number) < 6 and number not in listed]
        if extra:
            problems.append(f"{toc.name}: {', '.join(extra)} is in ## Interface but not in its ## Interface-<Client> line")

    print("\n".join(problems) or "OK")
    if problems:
        raise CheckError("The Interface lines don't match")


def shipped_code():
    for directory, subdirectories, files in os.walk(ROOT):
        relative = Path(directory).relative_to(ROOT).as_posix()
        subdirectories[:] = [
            name for name in subdirectories
            if (f"{relative}/{name}" if relative != "." else name) not in NOT_SHIPPED
        ]
        for name in files:
            path = name if relative == "." else f"{relative}/{name}"
            if name.endswith(".lua") and path not in NOT_SHIPPED:
                yield ROOT / path


def run_checks():
    check_lua()
    check_test_isolation()
    check_interface_versions()


# --- build ---

def to_wsl_path(path):
    result = subprocess.run(["wsl", "-e", "wslpath", "-a", str(path)], capture_output=True, text=True)
    if result.returncode != 0:
        raise CheckError(f"WSL is needed to build on Windows: {result.stderr.strip()}")
    return result.stdout.strip()


def warn_uncommitted():
    status = subprocess.run(["git", "status", "--porcelain"], cwd=ROOT, capture_output=True, text=True).stdout.rstrip()
    if status:
        print("WARNING: uncommitted changes are not part of the build:")
        print(status)


def build(flavor, tar_path):
    section(f"Build the {flavor} package from HEAD")
    warn_uncommitted()

    args = [str(ROOT), flavor, str(tar_path)]
    command = ["bash", "-c", BUILD_SCRIPT, "release_check"]
    if os.name == "nt":
        args = [to_wsl_path(ROOT), flavor, to_wsl_path(tar_path)]
        command = ["wsl", "-e", *command]

    if subprocess.run([*command, *args]).returncode != 0:
        raise CheckError("The packager failed, see the log above (~/.cache/gargul-release-check/packager.log)")

    check_package(tar_path)


def check_package(tar_path):
    section("Package contents")
    problems = []

    with tarfile.open(tar_path) as archive:
        names = archive.getnames()
        toc = archive.extractfile("Gargul/Gargul.toc").read().decode("utf-8")

    for addon in ADDONS:
        if f"{addon}/{addon}.toc" not in names:
            problems.append(f"{addon}/{addon}.toc is missing")

    problems += [f"Test file in the package: {name}" for name in sorted(names) if name.startswith("Gargul/") and is_test_path(name[len("Gargul/"):])]
    problems += [f"Packaged Gargul.toc still loads test file {path}" for path, _ in toc_files(toc) if is_test_path(path)]

    missing = [path for path, _ in toc_files(toc) if f"Gargul/{path}" not in names]
    problems += [f"Packaged Gargul.toc loads {path}, but it's not in the package" for path in missing]

    if "@project-version@" in toc:
        problems.append("The version wasn't filled in (@project-version@ is still in Gargul.toc)")

    version = re.search(r"^## Title: Gargul \|c\w{8}(.*?)\|r", toc, re.MULTILINE)
    print("\n".join(problems) or f"OK, version {version.group(1) if version else '?'}, {len(names)} files and folders")
    if problems:
        raise CheckError("The package isn't what players should get")


# --- install / restore ---

def synced_addons(game):
    """The game folder's AddOns, as long as the FreeFileSync batch keeps it a copy of this checkout's AddOns"""
    addons = WOW_ROOT / game / "Interface" / "AddOns"

    if not (WOW_ROOT / game).is_dir():
        raise CheckError(f"No game folder {WOW_ROOT / game}")
    if addons == ROOT.parent:
        raise CheckError(f"{game} is where you develop, pick a game folder your FreeFileSync batch copies to (e.g. _forever_)")
    if not FFS_BATCH.is_file():
        raise CheckError(f"No FreeFileSync batch at {FFS_BATCH}, set GARGUL_FFS_BATCH")

    batch = FFS_BATCH.read_text(encoding="utf-8")
    pairs = re.findall(r"<Left>(.*?)</Left>\s*<Right>(.*?)</Right>", batch)
    if not any(Path(left) == ROOT.parent and Path(right) == addons for left, right in pairs):
        raise CheckError(f"{FFS_BATCH.name} doesn't copy {ROOT.parent} to {addons}, so restore couldn't put it back")

    return addons


def remove_tree(path):
    # Git objects are read-only on Windows
    def make_writable(function, target, *_):
        os.chmod(target, stat.S_IWRITE)
        function(target)

    if sys.version_info >= (3, 12):
        shutil.rmtree(path, onexc=make_writable)
    else:
        shutil.rmtree(path, onerror=make_writable)


def install(game, tar_path):
    addons = synced_addons(game)
    section(f"Install in {game}")

    try:
        for addon in ADDONS:
            if (addons / addon).exists():
                remove_tree(addons / addon)
    except OSError as error:
        raise CheckError(f"Couldn't remove {addons / addon}, close the game and anything with it open ({error})")

    with tarfile.open(tar_path) as archive:
        if hasattr(tarfile, "data_filter"):
            archive.extractall(addons, filter="data")
        else:
            archive.extractall(addons)

    for addon in ADDONS:
        (addons / addon / MARKER).write_text("Installed by Scripts/release_check.py, remove with: restore\n")

    print(f"Installed the package in {addons}")
    print(f"Done testing? python Scripts/release_check.py restore {game} (or run your FreeFileSync batch)")


def restore(game):
    addons = synced_addons(game)
    section(f"Restore {game} with {FFS_BATCH.name}")

    if not FFS.is_file():
        raise CheckError(f"FreeFileSync not found at {FFS}, set GARGUL_FFS")

    # 0 = done, 1 = done with warnings, 2 = errors, 3 = aborted
    code = subprocess.run([str(FFS), str(FFS_BATCH)]).returncode
    if code >= 2:
        raise CheckError(f"FreeFileSync stopped with exit code {code}")

    leftovers = [addon for addon in ADDONS if (addons / addon / MARKER).exists()]
    if leftovers:
        raise CheckError(f"The package's {', '.join(leftovers)} is still in {addons}")

    print(f"Your dev copy is back in {addons}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("action", nargs="?", choices=("check", "build", "install", "restore"), default="check")
    parser.add_argument("game", nargs="?", help="Game folder for install/restore, e.g. _forever_")
    parser.add_argument("--flavor", help="Packager game type (retail, classic, bcc, wrath, cata, mists, forever, titan)")
    args = parser.parse_args()

    if args.action in ("install", "restore") and not args.game:
        parser.error(f"{args.action} needs a game folder, e.g. _forever_")

    try:
        if args.action == "restore":
            restore(args.game)
            return 0

        if args.action == "install":
            synced_addons(args.game)

        run_checks()

        if args.action == "check":
            print("\nAll checks passed")
            return 0

        flavor = args.flavor or FLAVORS.get(args.game or "_retail_", "retail")
        with tempfile.TemporaryDirectory() as temp:
            tar_path = Path(temp) / "package.tar"
            build(flavor, tar_path)

            if args.action == "install":
                install(args.game, tar_path)

        print("\nAll checks passed")
        return 0
    except CheckError as error:
        print(f"\nFAILED: {error}")
        return 1


if __name__ == "__main__":
    sys.exit(main())
