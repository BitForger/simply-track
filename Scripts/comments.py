#!/usr/bin/env python3
"""Finds, bans and removes code comments. See docs/adr/0001-no-comments-in-code.md."""
import argparse
import io
import json
import re
import subprocess
import sys
import tokenize
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BASELINE = ROOT / "Scripts" / "comments-baseline.json"
SWIFT_STRING = re.compile(r'(#*)("""|")')
SWIFT_REGEX = re.compile(r"(#+)/")
ADVICE = "comments are banned: delete it, file an issue or write an ADR (/delete-comment)"


def swift_spans(source):
    spans = []

    def skip_string(index, hashes, quote):
        closing = quote + hashes
        escape = "\\" + hashes
        while index < len(source):
            if source.startswith(closing, index):
                return index + len(closing)
            if source.startswith(escape, index):
                index += len(escape)
                if source.startswith("(", index):
                    index = scan(index + 1, inside_interpolation=True)
                else:
                    index += 1
            elif source[index] == "\n" and quote == '"':
                return index
            else:
                index += 1
        return index

    def skip_block_comment(index):
        depth = 0
        while index < len(source):
            if source.startswith("/*", index):
                depth += 1
                index += 2
            elif source.startswith("*/", index):
                depth -= 1
                index += 2
                if depth == 0:
                    return index
            else:
                index += 1
        return index

    def scan(index, inside_interpolation=False):
        depth = 1
        while index < len(source):
            if source.startswith("//", index):
                end = source.find("\n", index)
                end = len(source) if end == -1 else end
                spans.append((index, end))
                index = end
            elif source.startswith("/*", index):
                end = skip_block_comment(index)
                spans.append((index, end))
                index = end
            elif opening := SWIFT_STRING.match(source, index):
                index = skip_string(opening.end(), opening[1], opening[2])
            elif opening := SWIFT_REGEX.match(source, index):
                closing = source.find("/" + opening[1], opening.end())
                index = len(source) if closing == -1 else closing + 1 + len(opening[1])
            else:
                if inside_interpolation and source[index] in "()":
                    depth += 1 if source[index] == "(" else -1
                    if depth == 0:
                        return index + 1
                index += 1
        return index

    scan(0)
    return spans


def python_spans(source):
    starts = [0]
    for line in source.splitlines(keepends=True):
        starts.append(starts[-1] + len(line))
    return [
        (starts[token.start[0] - 1] + token.start[1], starts[token.end[0] - 1] + token.end[1])
        for token in tokenize.generate_tokens(io.StringIO(source).readline)
        if token.type == tokenize.COMMENT and not (token.start == (1, 0) and token.string.startswith("#!"))
    ]


def shell_spans(source):
    spans = []
    index = 0
    quote = None
    while index < len(source):
        character = source[index]
        if character == "\\" and quote != "'":
            index += 1
        elif quote:
            quote = None if character == quote else quote
        elif character in "\"'":
            quote = character
        elif character == "#" and (index == 0 or source[index - 1] in " \t\n;"):
            end = source.find("\n", index)
            end = len(source) if end == -1 else end
            if not (index == 0 and source.startswith("#!")):
                spans.append((index, end))
            index = end
        index += 1
    return spans


def yaml_spans(source):
    spans = []
    offset = 0
    for line in source.splitlines(keepends=True):
        text = line.rstrip("\r\n")
        quote = None
        for index, character in enumerate(text):
            before = text[index - 1] if index else " "
            if quote:
                quote = None if character == quote else quote
            elif character in "\"'" and before in " \t[{,:":
                quote = character
            elif character == "#" and before in " \t":
                spans.append((offset + index, offset + len(text)))
                break
        offset += len(line)
    return spans


SCANNERS = {
    ".swift": swift_spans,
    ".py": python_spans,
    ".sh": shell_spans,
    ".yml": yaml_spans,
    ".yaml": yaml_spans,
}


def find_comments(source, suffix):
    lines = source.splitlines()
    comments = []
    for start, end in SCANNERS[suffix](source):
        first = source.count("\n", 0, start) + 1
        last = source.count("\n", 0, end) + 1
        line_end = source.find("\n", end)
        rest = source[end:len(source) if line_end == -1 else line_end]
        owns_line = not (source[source.rfind("\n", 0, start) + 1:start] + rest).strip()
        previous = comments[-1] if comments else None
        if owns_line and previous and previous["owns_line"] and previous["last"] + 1 == first:
            previous["last"] = last
            previous["end"] = end
            previous["text"] += "\n" + source[start:end]
        else:
            comments.append({
                "first": first, "last": last, "start": start, "end": end,
                "owns_line": owns_line, "text": source[start:end],
            })
    for comment in comments:
        nearby = lines[comment["last"]:] if comment["owns_line"] else [lines[comment["first"] - 1]]
        comment["code"] = next((line.strip() for line in nearby if line.strip()), "")
    return comments


def remove_comments(source, comments):
    for comment in sorted(comments, key=lambda found: found["start"], reverse=True):
        before, after = source[:comment["start"]], source[comment["end"]:]
        if not comment["owns_line"]:
            source = (before.rstrip(" \t") if after[:1] in ("", "\n") else before) + after
            continue
        before = before[:before.rfind("\n") + 1]
        after = after[after.find("\n") + 1:] if "\n" in after else ""
        opens_block = not before or before.endswith(("\n\n", "{\n"))
        if opens_block:
            after = re.sub(r"\A(?:[ \t]*\n)+", "", after)
        if before.endswith("\n\n") and re.match(r"[ \t]*\}", after):
            before = before.rstrip("\n") + "\n"
        source = before + after
    return source


def tracked_files():
    command = ["git", "ls-files", "-z"]
    names = subprocess.run(command, cwd=ROOT, check=True, capture_output=True, text=True).stdout
    return sorted(
        name for name in names.split("\0")
        if Path(name).suffix in SCANNERS and (ROOT / name).is_file()
    )


def comments_by_file(names):
    found = {name: find_comments((ROOT / name).read_text(encoding="utf-8"), Path(name).suffix) for name in names}
    return {name: comments for name, comments in found.items() if comments}


def line_count(comments):
    return sum(comment["last"] - comment["first"] + 1 for comment in comments)


def problems(found, baseline):
    messages = []
    for name in sorted(found.keys() | baseline.keys()):
        count, allowed = line_count(found.get(name, [])), baseline.get(name, 0)
        if count > allowed:
            messages += [f"{name}:{comment['first']}: error: {ADVICE}" for comment in found[name]]
            if allowed:
                messages.append(f"{name}: error: {count} comment lines, the baseline allows {allowed}")
        elif count < allowed:
            messages.append(f"{name}: error: down to {count} comment lines from {allowed}, run Scripts/comments.py update")
    return messages


def lowered(found, baseline):
    counts = {name: min(line_count(found.get(name, [])), allowed) for name, allowed in baseline.items()}
    return {name: count for name, count in sorted(counts.items()) if count}


def lint(arguments):
    found = comments_by_file(tracked_files())
    messages = problems(found, json.loads(BASELINE.read_text()))
    print("\n".join(messages) if messages else f"{sum(map(len, found.values()))} comments, none new")
    return 1 if messages else 0


def update(arguments):
    baseline = lowered(comments_by_file(tracked_files()), json.loads(BASELINE.read_text()))
    BASELINE.write_text(json.dumps(baseline, indent=2) + "\n")
    return lint(arguments)


def show(arguments):
    found = comments_by_file(arguments.paths or tracked_files())
    if arguments.json:
        print(json.dumps([{"file": name, **comment} for name, comments in found.items() for comment in comments]))
        return 0
    for name, comments in found.items():
        for comment in comments:
            text = " | ".join(line.strip() for line in comment["text"].splitlines())
            print(f"{name}:{comment['first']}\t{text}\t{comment['code']}")
    return 0


def remove(arguments):
    wanted = defaultdict(set)
    for location in arguments.locations:
        name, _, line = location.rpartition(":")
        wanted[name].add(int(line))
    for name, lines in wanted.items():
        path = ROOT / name
        source = path.read_text(encoding="utf-8")
        chosen = [comment for comment in find_comments(source, path.suffix) if comment["first"] in lines]
        missing = lines - {comment["first"] for comment in chosen}
        if missing:
            sys.exit(f"{name}: no comment starts on line {', '.join(map(str, sorted(missing)))}")
        path.write_text(remove_comments(source, chosen), encoding="utf-8")
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(required=True)
    commands.add_parser("lint", help="fail on comments the baseline doesn't allow").set_defaults(run=lint)
    commands.add_parser("update", help="lower the baseline to what is left, never raise it").set_defaults(run=update)
    listing = commands.add_parser("list", help="print every comment with the code it belongs to")
    listing.add_argument("--json", action="store_true")
    listing.add_argument("paths", nargs="*")
    listing.set_defaults(run=show)
    removal = commands.add_parser("remove", help="delete comments by the line they start on")
    removal.add_argument("locations", nargs="+", metavar="path:line")
    removal.set_defaults(run=remove)
    arguments = parser.parse_args()
    return arguments.run(arguments)


if __name__ == "__main__":
    sys.exit(main())
