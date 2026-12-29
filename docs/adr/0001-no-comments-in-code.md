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

## Consequences

- Xcode's jump bar has no `MARK:` sections and Quick Help has no text for our own types. A file that is hard to move around in is a reason to split it.
- Reasons are no longer next to the code. Before changing a file, search this folder for its name. Each ADR lists the files it applies to.
- Letting a comment in means raising a number in the baseline by hand, where a reviewer sees it.
- The lint reads `.swift`, `.sh`, `.py`, `.yml` and `.yaml` files that git tracks. It doesn't read the Xcode project, property lists, HTML mockups or the CloudKit schema. A bare Swift regex literal that ends in an escaped slash (`/a\//`) would be read as a comment; use `#/a//#`.

## Applies to

Every tracked source file, `Scripts/comments.py`, `Scripts/comments-baseline.json`
