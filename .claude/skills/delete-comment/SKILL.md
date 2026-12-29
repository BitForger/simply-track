---
name: delete-comment
description: Sorts code comments into tautology, excuse, stale and decision record, then deletes them, files issues for the shortcuts they excuse and moves the decisions into ADRs in docs/adr. Use it for /delete-comment, whenever someone asks to remove, clean up, sweep or review comments in this repository, when Scripts/comments.py lint or the Comments check fails, when the pull request hook stops a pull request, and after a merge or a new feature brings comments in.
---

# Delete comments

Code in this repository has no comments ([ADR-0001](../../../docs/adr/0001-no-comments-in-code.md)). A comment usually holds one of four things, and three of them are worth something elsewhere or nothing at all. The work is in telling which one you are looking at, so read the code before you decide.

If the request names files, a folder or a branch, sweep only that. Otherwise sweep everything the lint finds.

If a hook sent you here because it stopped a pull request, sweep the branch it named, commit, push, and then create the pull request again. Its description should say how the comments were sorted and which issues and ADRs came out of it.

Do this once for each pull request. If the hook refuses again after the sweep, the skill can't fix it: either a comment has to stay and needs its number set by hand (see step 2), or the hook read another commit than the one you pushed. Its message names the commit. Stop there and tell the user.

## 1. List them

```sh
python3 Scripts/comments.py list
python3 Scripts/comments.py list --json simply-track/Services
```

Each entry is one comment with the line it starts on and the code it belongs to. Comment lines that follow each other are one entry. Look at every one; don't sort by pattern. For a large sweep, keep a ledger outside the repository with one category per comment, and check that its length matches the list.

## 2. Sort them

| Category | What it is | What happens |
| --- | --- | --- |
| Tautology | The names, types and code already say it. Includes `MARK:` labels and file headers. | Delete |
| Stale | It describes code, a version or a plan that is gone. | Delete |
| Excuse | It explains why a shortcut is fine: "for now", "good enough", "should never happen", a magic delay, a copied table. | Delete and file an issue |
| Decision record | It gives a reason the code can't show, and someone without it could break something. | Move into an ADR, then delete |

**Check what the comment claims.** Open the code it talks about, its callers and, for a system API, the SDK header. Two examples from the first sweep:

- A comment listed CloudKit error codes, and the code trusted it. The SDK header had different numbers, so it was a bug, not a decision.
- A comment about a "V6 score" looked stale. The V6 code was still there, so it was a decision.

**When it could be two things:**

- A reason and a restatement together is a decision record. Keep the reason only.
- A decision defends a choice you would make again. An excuse defends one you would fix with more time. If you can describe a better version of the code, it's an excuse.
- If you aren't sure that something is recorded elsewhere, treat it as a decision. A spare line in an ADR costs little, and a lost reason is hard to get back.
- A comment a tool reads, such as `// swift-tools-version` or a linter directive, isn't any of these. Leave it and say so in your report. It needs its number of lines in `Scripts/comments-baseline.json`, set by hand.

## 3. File the excuses

Search the open and closed issues first. File one issue per shortcut, not per comment, since several comments often excuse the same thing. Give it:

- what the code does now, with file and line at a commit
- what goes wrong because of it, or what could, saying which
- what a fix would look like

Call it a bug only if you traced a wrong result. The repository is public, so leave out personal data, and don't publish the details of a security hole. Tell the user about that instead.

Don't fix the shortcut in the same change. A sweep that changes no behavior is easy to review.

## 4. Move the decisions

Find the ADR that covers the file or the topic:

```sh
grep -l HealthKitService.swift docs/adr/*.md
```

Add to that ADR if one fits, and add the file to its "Applies to" list. Otherwise write a new one as `docs/adr/README.md` describes. Group by topic, not by file.

Write the rule and its reason, not the old comment. It has to make sense to someone who hasn't opened the file. Where the comment and the code disagree, the code is what happens today, so record that and tell the user.

## 5. Delete them

Work on a branch. Take one category at a time and commit each on its own, so the history shows how every comment was sorted:

```sh
python3 Scripts/comments.py remove simply-track/RootView.swift:12 simply-track/RootView.swift:40
python3 Scripts/comments.py update
python3 Scripts/comments.py lint
```

`remove` takes the line each comment starts on. Removing moves the lines below it, so pass everything for a file in one call and list again before the next category. `update` lowers the baseline and never raises it. Commit the baseline with the sweep.

Name the issues in the commit that deletes the excuses, and put the ADRs in the commit that deletes the decisions.

## 6. Check it

Nothing but comments may change. This should print only lines that lost a comment at their end:

```sh
git diff <base> -- '*.swift' '*.sh' '*.py' '*.yml' '*.yaml' | grep '^+' | grep -v '^+++'
```

Then build, run the unit tests and run `python3 -m unittest discover -s Scripts`. If the lint missed a comment or took code for one, fix `Scripts/comments.py` and add a test for it.

## 7. Report

Give the count for each category, the issues filed, the ADRs added or changed, the comments you left and why, and the lines shed:

```sh
git diff --shortstat <base> -- '*.swift' '*.sh' '*.py' '*.yml' '*.yaml'
```

Say how many lines the ADRs added, too. Mention anything that turned out to be a bug first.
