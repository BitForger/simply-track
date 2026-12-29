#!/usr/bin/env python3
"""Stops Claude from opening a pull request while its branch has comments the baseline doesn't allow."""
import json
import os
import re
import subprocess
import sys
from pathlib import Path

from comments import BASELINE, ROOT, SCANNERS, find_comments, problems

BASELINE_PATH = BASELINE.relative_to(ROOT).as_posix()
CREATE_COMMAND = re.compile(r"\bgh\s+pr\s+(?:create|new)\b")
CHANGE_DIRECTORY = re.compile(r"\bcd\s+(\"[^\"]+\"|'[^']+'|[^\s;&|]+)")
SHOWN_PROBLEMS = 20


def git(directory, *arguments, stdin=None):
    result = subprocess.run(["git", "-C", str(directory), *arguments], input=stdin, capture_output=True)
    return result.stdout if result.returncode == 0 else None


def flag(names, text):
    found = re.search(rf"(?:^|\s)(?:{names})[\s=]*[\"']?([^\s\"']+)", text)
    return found[1] if found else None


def requested(call):
    directory = Path(call.get("cwd") or ".")
    values = call.get("tool_input", {})
    if call.get("tool_name") != "Bash":
        return directory, values.get("head"), values.get("repo")
    command = values.get("command", "")
    create = CREATE_COMMAND.search(command)
    if not create:
        return None
    for path in CHANGE_DIRECTORY.findall(command[:create.start()]):
        directory /= os.path.expanduser(os.path.expandvars(path.strip("\"'")))
    options = command[create.end():]
    return directory, flag("--head|-H", options), flag("--repo|-R", options)


def is_other_repository(directory, repository):
    remote = git(directory, "remote", "get-url", "origin")
    name = repository.rstrip("/").rpartition("/")[2]
    return remote is None or remote.decode().strip().removesuffix(".git").rpartition("/")[2].lower() != name.lower()


def find_commit(directory, head):
    branch = head.rpartition(":")[2] if head else "HEAD"
    for name in (branch, f"origin/{branch}"):
        commit = git(directory, "rev-parse", "--verify", "--quiet", f"{name}^{{commit}}")
        if commit:
            return commit.decode().strip()
    return None


def comments_at(directory, commit):
    names, hashes = [], []
    for entry in git(directory, "ls-tree", "-rz", "--full-tree", commit).decode().split("\0"):
        details, _, name = entry.partition("\t")
        if details.startswith("100") and Path(name).suffix in SCANNERS:
            names.append(name)
            hashes.append(details.split()[2])
    contents = git(directory, "cat-file", "--batch", stdin="\n".join(hashes).encode())
    found, position = {}, 0
    for name in names:
        header_end = contents.index(b"\n", position)
        size = int(contents[position:header_end].split()[2])
        source = contents[header_end + 1:header_end + 1 + size].decode()
        position = header_end + size + 2
        comments = find_comments(source, Path(name).suffix)
        if comments:
            found[name] = comments
    return found


def objection(call):
    request = requested(call)
    if request is None:
        return None
    directory, head, repository = request
    if not directory.is_dir() or (repository and is_other_repository(directory, repository)):
        return None
    commit = find_commit(directory, head)
    baseline = commit and git(directory, "show", f"{commit}:{BASELINE_PATH}")
    if not baseline:
        return None
    messages = problems(comments_at(directory, commit), json.loads(baseline))
    if not messages:
        return None
    shown = messages[:SHOWN_PROBLEMS]
    if len(messages) > len(shown):
        shown.append(f"and {len(messages) - len(shown)} more")
    return "\n".join([
        f"The pull request was not created: {head or 'this branch'} at {commit[:7]} has comments that Scripts/comments.py lint rejects.",
        "Run the /delete-comment skill on that branch now, commit and push the result, then create the pull request again.",
        "Do that once. If this refusal comes back after the sweep, stop and tell the user which comments are left, or that the hook "
        "is looking at another commit than the one you pushed. Don't sweep again.",
        *shown,
    ])


def main():
    reason = objection(json.load(sys.stdin))
    if reason:
        print(json.dumps({"hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "deny",
            "permissionDecisionReason": reason,
        }}))


if __name__ == "__main__":
    main()
