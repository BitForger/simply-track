# ADR-0001: No comments in code

**Status:** Accepted
**Date:** 2026-12-28

## Context

By 2027.2 the repository held 799 comments. More than half repeated the code under them. Some described how things worked before an earlier change. Others explained away a shortcut, which made the shortcut look approved and easy to copy; a table of CloudKit error codes in one of them was simply wrong, and the code trusted it. The useful ones recorded decisions, but only in the one file where someone happened to write them.

## Decision

Code in this repository has no comments. That includes documentation comments, `MARK:` labels, file headers and comments in shell, Python and YAML files. When there is something to say:

- What the code does goes into names, types and tests.
- Why it is that way goes into an ADR here.
- What is wrong with it goes into an issue.

`Scripts/comments.py lint` enforces this, and `.github/workflows/comments.yml` runs it on every pull request. It works as a ratchet: `Scripts/comments-baseline.json` holds the number of comment lines each file may still have. A file over its number fails. A file under its number also fails until `Scripts/comments.py update` lowers the baseline, and that command never raises one.

The `/delete-comment` skill sorts and removes comments that arrive another way, such as a merge.

A Claude Code hook (`.claude/settings.json`, `Scripts/comments_hook.py`) runs before Claude opens a pull request with `gh` or an MCP tool. If the branch has comments the lint rejects, the hook refuses and tells Claude to run the skill first. It refuses instead of running the skill itself, because sorting comments means reading the code and filing issues, and that should happen in the session where someone can see it. It reads the commit the pull request would use, not the working folder, which can be on another branch.

The hook can't loop on its own. It runs once for each attempt, starts nothing and only refuses. So that Claude doesn't keep sweeping and retrying either, the refusal names the commit it read and says to stop after one sweep and tell the user.

## Consequences

- Xcode's jump bar has no `MARK:` sections and Quick Help has no text for our own types. A file that is hard to move around in is a reason to split it.
- Reasons are no longer next to the code. Before changing a file, search this folder for its name. Each ADR lists the files it applies to.
- The hook lets through what it can't check, such as a branch that isn't on this computer. The workflow still checks it.
- Letting a comment in means raising a number in the baseline by hand, where a reviewer sees it.
- The lint reads `.swift`, `.sh`, `.py`, `.yml` and `.yaml` files that git tracks. It doesn't read the Xcode project, property lists, HTML mockups or the CloudKit schema. A bare Swift regex literal that ends in an escaped slash (`/a\//`) would be read as a comment; use `#/a//#`.

## Applies to

Every tracked source file, `Scripts/comments.py`, `Scripts/comments_hook.py`, `Scripts/comments-baseline.json`, `.claude/settings.json`
