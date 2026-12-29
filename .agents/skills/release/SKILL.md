---
name: release
description: Releases a new Gargul version by bumping the version in Gargul.toc, raising Comm.minimumAppVersion, committing "Version vX.Y.Z", pushing, and creating and pushing tag vX.Y.Z. Also releases betas to CurseForge and Wago by pushing tag vX.Y.Z.N-beta. Use when the user says "release", "release new version", "release minor", "release major", or "release beta".
---

# Release

Map the request to a level:

| User says | Level | 8.0.2 becomes |
|-----------|-------|---------------|
| "release" / "release new version" | `patch` | 8.0.3 |
| "release minor" | `minor` | 8.1.0 |
| "release major" | `major` | 9.0.0 |
| "release beta" | `beta` | 8.0.2.1, then 8.0.2.2, ... |

For `beta`, follow [Beta](#beta) instead of steps 1-4.

Git network access is required (`git fetch`/`push` to origin). Run everything from the repo root.

Every commit and push must be made as `papa-smurf <4224975+papa-smurf@users.noreply.github.com>`, never a real name or email. The script forces that identity and refuses to push unpushed commits made by anyone else. Never commit, tag, or push for a release outside the script, and never bypass its identity check (e.g. by amending or rebasing other commits) without the user explicitly asking.

## 1. Preview

```bash
python3 .agents/skills/release/scripts/release.py <level>
```

Only when the user names a `minimumAppVersion`, add `--minimum X.Y.Z` here and in step 4.

This changes nothing. It aborts if HEAD is detached, the branch is behind its upstream, an unpushed commit has a different author or committer, `Gargul.toc` or `Data/Constants.lua` has uncommitted changes, or the tag already exists. On error, report the message and stop; don't work around it.

## 2. Test the package in game

```bash
python3 Scripts/release_check.py install _forever_
```

Checks Lua syntax and test code isolation, builds what players will download from HEAD (takes a minute or two, run it in the background and wait) and installs it in the Forever client. If it fails, report the failure and stop. The user can name another client (e.g. `_classic_era_`).

## 3. Confirm

Always ask with the AskQuestion tool before releasing, even if the user already said "release". Options: "Yes, release vX.Y.Z" and "No, cancel". Right below the version lines, ask them to check the package first: `/reload` in Forever, no Lua errors, the version in the addon list title, `/gl t` unknown, and the windows changed since the last release work.

Skipping or closing the question counts as "No, cancel". Whatever they pick, put their dev copy back before doing anything else, and report it if this fails:

```bash
python3 Scripts/release_check.py restore _forever_
```

If the preview printed a `WARNING: uncommitted changes` block, the prompt MUST start with it, in capitals, listing every file, e.g.:

```
⚠️ YOU HAVE UNCOMMITTED CHANGES THAT WILL NOT BE PART OF THIS RELEASE:
- Interface/Settings/PackMuleRules.lua (modified)
- .agents/skills/ (untracked)

About to release v8.0.3, you sure?
- Version: 8.0.2 → 8.0.3
- minimumAppVersion: 8.0.0 → 8.0.1
- Commit "Version v8.0.3" pushed to origin/master, tag v8.0.3 pushed
- As papa-smurf <4224975+papa-smurf@users.noreply.github.com>
```

Without changed files, start with "About to release vX.Y.Z, you sure?".

The prompt MUST also list every commit from the preview's `Commits since` block, subject only, never summarized or cut off:

```
6 commits since v8.0.2:
- Fix: Lua error when trade timer bars expire while hovered
- ...
```

## 4. Release

Only after the user picks yes:

```bash
python3 .agents/skills/release/scripts/release.py <level> --confirm vX.Y.Z
```

`--confirm` must equal the previewed tag, otherwise the script refuses. It bumps `## Version:` in `Gargul.toc`, sets `minimumAppVersion` in `Data/Constants.lua` to the newest `vX.Y.Z` tag created at least one calendar month ago (only if higher), commits only those two files as `Version vX.Y.Z`, pushes the branch, then creates lightweight tag `vX.Y.Z` and pushes it.

Reply with the old and new version, the `minimumAppVersion` change, and the commit hash.

## Beta

Betas can be released from any branch that has the newest stable version merged in. They count as that stable version for other players (clients only compare X.Y.Z), so addon messages must keep working with it. Never put a suffix like `-beta` in `## Version:`, it causes Lua errors for other players.

1. Preview. On error, report the message and stop; don't work around it:

   ```bash
   python3 .agents/skills/release/scripts/release.py beta
   ```

2. Check and build the package (takes a minute or two, run it in the background and wait). If it fails, report the failure and stop. Only do the in-game test of step 2 above if the user asks for it, and restore their dev copy afterwards:

   ```bash
   python3 Scripts/release_check.py build
   ```

3. Confirm with the AskQuestion tool, even if the user already said "release beta". Same options and uncommitted changes warning as step 3 above, e.g.:

   ```
   About to release v8.0.2.1-beta, you sure?
   - Version: 8.0.2.1 (beta on top of 8.0.2)
   - Branch my-feature pushed to origin (3 unpushed commits), tag v8.0.2.1-beta pushed
   - Uploaded as beta to CurseForge and Wago
   - As papa-smurf <4224975+papa-smurf@users.noreply.github.com>
   ```

4. Only after the user picks yes:

   ```bash
   python3 .agents/skills/release/scripts/release.py beta --confirm vX.Y.Z.N-beta
   ```

   This commits nothing: it pushes the branch and the tag, `.github/workflows/package.yml` fills in the version and uploads.

Reply with the beta version and commit hash.
