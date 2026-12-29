#!/usr/bin/env python3
"""Bump Gargul's version, commit, push, tag and push the tag.

Usage:
    python3 release.py [patch|minor|major]                   # preview only
    python3 release.py [patch|minor|major] --confirm vX.Y.Z  # release
    python3 release.py beta                                  # preview only
    python3 release.py beta --confirm vX.Y.Z.N-beta          # release a beta

beta pushes the branch and tag vX.Y.Z.N-beta on HEAD, X.Y.Z being the newest stable version. It commits nothing:
the release workflow fills in "## Version: X.Y.Z.N". Clients only compare X.Y.Z, so nobody gets reported as outdated.

The other levels do this:
Bumps "## Version" in Gargul.toc and raises Comm.minimumAppVersion in Data/Constants.lua
to the newest vX.Y.Z tag that is at least one calendar month old, or to --minimum X.Y.Z (never lowers it).
Commits only those two files as "Version vX.Y.Z", pushes, then creates and pushes tag vX.Y.Z.
Without --confirm nothing is changed; --confirm must match the previewed tag.

Every git call runs as IDENTITY regardless of git config or environment, and nothing is pushed
unless all unpushed commits are authored and committed by IDENTITY.
"""

import argparse
import os
import re
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[4]
TOC = ROOT / "Gargul.toc"
CONSTANTS = ROOT / "Data" / "Constants.lua"

TOC_VERSION_RE = re.compile(r"^(## Version: )(\d+\.\d+\.\d+)[ \t]*$", re.MULTILINE)
MIN_VERSION_RE = re.compile(
    r'(channel = "GargulComm2",\s*\n\s*minimumAppVersion = ")(\d+\.\d+\.\d+)(")',
    re.MULTILINE,
)
ANY_MIN_VERSION_RE = re.compile(r'\b(minimum(?:App)?Version) = "(\d+\.\d+\.\d+)"')
TAG_RE = re.compile(r"^v(\d+)\.(\d+)\.(\d+)$")
WORKFLOW = ".github/workflows/package.yml"

IDENTITY_NAME = "papa-smurf"
IDENTITY_EMAIL = "4224975+papa-smurf@users.noreply.github.com"
GIT_ENV = {
    **os.environ,
    "GIT_AUTHOR_NAME": IDENTITY_NAME,
    "GIT_AUTHOR_EMAIL": IDENTITY_EMAIL,
    "GIT_COMMITTER_NAME": IDENTITY_NAME,
    "GIT_COMMITTER_EMAIL": IDENTITY_EMAIL,
}


class ReleaseError(Exception):
    pass


def run(*cmd):
    result = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, encoding="utf-8", env=GIT_ENV)
    if result.returncode != 0:
        raise ReleaseError(f"`{' '.join(cmd)}` failed: {result.stderr.strip() or result.stdout.strip()}")
    return result.stdout.strip()


def parse(version):
    return tuple(int(part) for part in version.split("."))


def fmt(version):
    return ".".join(str(part) for part in version)


def bump(version, level):
    major, minor, patch = version
    if level == "major":
        return major + 1, 0, 0
    if level == "minor":
        return major, minor + 1, 0
    return major, minor, patch + 1


def one_month_ago(now):
    year, month = (now.year, now.month - 1) if now.month > 1 else (now.year - 1, 12)
    days_in_month = (datetime(year + month // 12, month % 12 + 1, 1) - datetime(year, month, 1)).days
    return now.replace(year=year, month=month, day=min(now.day, days_in_month))


def newest_tag_older_than(cutoff):
    output = run("git", "for-each-ref", "--format=%(refname:short) %(creatordate:unix)", "refs/tags")
    best = None
    for line in output.splitlines():
        name, timestamp = line.rsplit(" ", 1)
        match = TAG_RE.match(name)
        if not match or datetime.fromtimestamp(int(timestamp), timezone.utc) > cutoff:
            continue
        version = tuple(int(part) for part in match.groups())
        if best is None or version > best:
            best = version
    return best


def chosen_minimum(version, current_minimum):
    if not TAG_RE.match(f"v{version}") or not run("git", "tag", "--list", f"v{version}"):
        raise ReleaseError(f"--minimum {version} is not a released version (X.Y.Z)")
    if parse(version) < current_minimum:
        raise ReleaseError(f"--minimum {version} is lower than the current {fmt(current_minimum)}")
    return parse(version)


def unreleased_commits():
    """The newest version tag in this branch and the commits made since."""
    tags = [tag for tag in run("git", "tag", "--list", "--merged", "HEAD").splitlines() if TAG_RE.match(tag)]
    last = max(tags, key=lambda tag: parse(tag[1:]), default=None)
    log = run("git", "log", f"{last}..HEAD" if last else "HEAD", "--format=%h %s")
    return last, log.splitlines()


def assert_unpushed_identity(upstream):
    expected = f"{IDENTITY_NAME} <{IDENTITY_EMAIL}>"
    log = run("git", "log", f"{upstream}..HEAD", "--format=%h%x00%an <%ae>%x00%cn <%ce>%x00%s")
    offenders = []
    for line in log.splitlines():
        sha, author, committer, subject = line.split("\x00", 3)
        if author != expected or committer != expected:
            offenders.append(f"    {sha} author: {author}, committer: {committer} ({subject})")
    if offenders:
        raise ReleaseError(
            f"Unpushed commits not made by {expected} would be pushed; nothing pushed:\n" + "\n".join(offenders)
        )


def single_match(regex, text, path):
    matches = regex.findall(text)
    if len(matches) != 1:
        raise ReleaseError(f"Expected exactly one version match in {path.name}, found {len(matches)}")
    return matches[0]


def assert_new_tag(tag):
    if run("git", "tag", "--list", tag) or run("git", "ls-remote", "--tags", "origin", f"refs/tags/{tag}"):
        raise ReleaseError(f"Tag {tag} already exists")


def warn_uncommitted():
    other_changes = run("git", "status", "--porcelain", "--untracked-files=all")
    if other_changes:
        print("WARNING: uncommitted changes that will NOT be part of this release:")
        for line in other_changes.splitlines():
            print(f"    {line}")
        print()


def is_confirmed(confirm, tag):
    if confirm is None:
        print(f"Preview only: nothing changed. Release with --confirm {tag}")
        return False
    if confirm != tag:
        raise ReleaseError(f"--confirm {confirm} does not match the computed tag {tag}; nothing changed")
    return True


def release_beta(branch, upstream, current, constants_text, confirm):
    stable = max(parse(tag[1:]) for tag in run("git", "tag", "--list").splitlines() if TAG_RE.match(tag))
    if current != stable:
        raise ReleaseError(
            f"{TOC.name} is at {fmt(current)} but the newest stable release is {fmt(stable)}; merge v{fmt(stable)} first"
        )

    # Betas count as the stable version, a higher minimum would lock testers out
    too_high = [f"{name} = {version}" for name, version in ANY_MIN_VERSION_RE.findall(constants_text) if parse(version) > stable]
    if too_high:
        raise ReleaseError(f"{CONSTANTS.name} requires more than {fmt(stable)}, beta testers would be locked out: {', '.join(too_high)}")

    if "Set beta version" not in run("git", "show", f"HEAD:{WORKFLOW}"):
        raise ReleaseError(f"The committed {WORKFLOW} has no 'Set beta version' step; commit or merge it first")

    head_tags = run("git", "tag", "--points-at", "HEAD").split()
    if head_tags:
        raise ReleaseError(f"Nothing new to release, HEAD is already {', '.join(head_tags)}")

    beta_re = re.compile(rf"^v{re.escape(fmt(stable))}\.(\d+)-beta$")
    numbers = [int(match[1]) for match in map(beta_re.match, run("git", "tag", "--list").splitlines()) if match]
    version = f"{fmt(stable)}.{max(numbers, default=0) + 1}"
    tag = f"v{version}-beta"
    assert_new_tag(tag)

    warn_uncommitted()
    print(f"Branch:            {branch} -> {upstream} ({run('git', 'rev-list', '--count', f'{upstream}..HEAD')} unpushed commits)")
    print(f"Version:           {version} (beta on top of {fmt(stable)})")
    print(f"Tag:               {tag} on {run('git', 'log', '-1', '--format=%h %s')}")
    print(f"Git identity:      {IDENTITY_NAME} <{IDENTITY_EMAIL}>")

    if not is_confirmed(confirm, tag):
        return

    run("git", "push", "--atomic", "origin", branch, f"HEAD:refs/tags/{tag}")
    run("git", "tag", tag)
    print(f"Released {tag}: {run('git', 'rev-parse', '--short', 'HEAD')}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("level", nargs="?", default="patch", choices=["patch", "minor", "major", "beta"])
    parser.add_argument("--confirm", metavar="TAG", help="release; must equal the previewed tag, e.g. v8.0.3 or v8.0.3.1-beta")
    parser.add_argument("--minimum", metavar="X.Y.Z", help="use this minimumAppVersion instead of the month-old tag")
    args = parser.parse_args()
    if args.minimum and args.level == "beta":
        parser.error("--minimum doesn't work with beta, betas commit nothing")
    sys.stdout.reconfigure(encoding="utf-8")

    branch = run("git", "rev-parse", "--abbrev-ref", "HEAD")
    if branch == "HEAD":
        raise ReleaseError("Detached HEAD; check out a branch first")

    run("git", "fetch", "--tags", "origin")
    upstream = run("git", "rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}")
    behind = int(run("git", "rev-list", "--count", f"HEAD..{upstream}"))
    if behind:
        raise ReleaseError(f"{branch} is {behind} commit(s) behind {upstream}; pull first")
    assert_unpushed_identity(upstream)

    for path in (TOC, CONSTANTS):
        relative = str(path.relative_to(ROOT))
        if run("git", "status", "--porcelain", "--", relative):
            raise ReleaseError(f"{relative} has uncommitted changes; commit or stash them first")

    toc_text = TOC.read_text(encoding="utf-8")
    constants_text = CONSTANTS.read_text(encoding="utf-8")

    current = parse(single_match(TOC_VERSION_RE, toc_text, TOC)[1])
    if args.level == "beta":
        release_beta(branch, upstream, current, constants_text, args.confirm)
        return

    new = bump(current, args.level)
    tag = f"v{fmt(new)}"
    assert_new_tag(tag)

    current_minimum = parse(single_match(MIN_VERSION_RE, constants_text, CONSTANTS)[1])
    cutoff = one_month_ago(datetime.now(timezone.utc))
    candidate = newest_tag_older_than(cutoff)
    new_minimum = max(current_minimum, candidate) if candidate else current_minimum
    if args.minimum:
        new_minimum = chosen_minimum(args.minimum, current_minimum)

    warn_uncommitted()

    last_tag, commits = unreleased_commits()
    print(f"Commits since {last_tag or 'the start'} ({len(commits)}):")
    for commit in commits:
        print(f"    {commit}")
    print()

    print(f"Branch:            {branch} -> {upstream}")
    print(f"Version:           {fmt(current)} -> {fmt(new)} ({args.level})")
    print(f"Month-old cutoff:  {cutoff:%Y-%m-%d} (newest tag before it: {'v' + fmt(candidate) if candidate else 'none'})")
    print(f"minimumAppVersion: {fmt(current_minimum)} -> {fmt(new_minimum)}")
    print(f"Commit + tag:      Version {tag} / {tag}")
    print(f"Git identity:      {IDENTITY_NAME} <{IDENTITY_EMAIL}>")

    if not is_confirmed(args.confirm, tag):
        return

    TOC.write_text(TOC_VERSION_RE.sub(lambda m: m.group(1) + fmt(new), toc_text), encoding="utf-8")
    CONSTANTS.write_text(
        MIN_VERSION_RE.sub(lambda m: m.group(1) + fmt(new_minimum) + m.group(3), constants_text), encoding="utf-8"
    )

    files = [str(TOC.relative_to(ROOT)), str(CONSTANTS.relative_to(ROOT))]
    run("git", "add", "--", *files)
    run("git", "-c", "commit.gpgsign=false", "commit", "--only", "-m", f"Version {tag}", "--", *files)
    assert_unpushed_identity(upstream)
    run("git", "push", "origin", branch)
    run("git", "tag", tag)
    run("git", "push", "origin", tag)
    print(f"Released {tag}: {run('git', 'rev-parse', '--short', 'HEAD')}")


if __name__ == "__main__":
    try:
        main()
    except ReleaseError as error:
        print(f"Error: {error}", file=sys.stderr)
        sys.exit(1)
