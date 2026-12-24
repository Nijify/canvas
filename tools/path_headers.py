#!/usr/bin/env python3
"""Check or fix repository-relative // Path: headers on tracked Canvas Dart files."""
import argparse
import os
import re
import subprocess
from pathlib import Path

GENERATED = (".g.dart", ".freezed.dart", ".gr.dart", ".chopper.dart", ".gen.dart")
HEADER = re.compile(rb"^\s*//\s*Path:", re.I)


def normalize(name, data):
    bom = b"\xef\xbb\xbf" if data.startswith(b"\xef\xbb\xbf") else b""
    body = data[len(bom):]
    lines = body.splitlines(keepends=True)
    if not lines or b"GENERATED CODE - DO NOT MODIFY" in body[:512]:
        return data
    newline = b"\r\n" if b"\r\n" in body else b"\n"
    # Preserve executable shebangs and leading license blocks.
    pos = 1 if lines[0].startswith(b"#!") else 0
    first = lines[pos].lstrip() if pos < len(lines) else b""
    if first.startswith(b"/*") and not first.startswith(b"/**"):
        while pos < len(lines) and b"*/" not in lines[pos]:
            pos += 1
        if pos == len(lines):
            raise ValueError(f"Unclosed leading comment in {name}")
        pos += 1
    if pos and not lines[pos - 1].endswith(b"\n"):
        lines[pos - 1] += newline
    # Older headers sometimes follow imports. Stop at the first other
    # statement so a header-like line in a multiline string stays intact.
    end = pos
    for line in lines[pos:]:
        stripped = line.strip()
        if stripped and not stripped.startswith((b"//", b"import ")):
            break
        end += 1
    lines[pos:end] = [line for line in lines[pos:end] if not HEADER.match(line)]
    lines.insert(pos, b"// Path: " + os.fsencode(name) + newline)
    return bom + b"".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--check", action="store_true", help="Report only (default)")
    mode.add_argument("--fix", action="store_true", help="Apply changes in place")
    args = parser.parse_args()
    try:
        root = Path(subprocess.check_output(
            ["git", "rev-parse", "--show-toplevel"], text=True, stderr=subprocess.PIPE
        ).strip()).resolve()
    except (FileNotFoundError, subprocess.CalledProcessError):
        parser.error("Git and a Canvas checkout are required")
    if not (root / "packages/canvas_core/pubspec.yaml").is_file():
        parser.error("Run inside the Canvas repository")
    names = subprocess.check_output(
        ["git", "ls-files", "-z", "--", "packages/*.dart"], cwd=root
    )
    count = 0
    for raw in names.split(b"\0"):
        name = os.fsdecode(raw)
        if not name or name.endswith(GENERATED) or "\n" in name or "\r" in name:
            continue
        path = root / name
        if {"generated", ".dart_tool", "build"} & set(Path(name).parts):
            continue
        if not path.is_file() or path.is_symlink() or root not in path.resolve().parents:
            continue
        old = path.read_bytes()
        new = normalize(name, old)
        if new != old:
            print(name)
            count += 1
            if args.fix:
                path.write_bytes(new)
    action = "Updated" if args.fix else "Would update"
    print(f"{action} {count} file(s).")
    return 1 if count and not args.fix else 0


if __name__ == "__main__":
    raise SystemExit(main())
