#!/usr/bin/env python3
"""Applies build/patches/*.patch to a Dawn source tree, in name order.

Each one states what it changes and why. Safe to run again: a patch that is already in is left alone, so an incremental
build is not invalidated.

Usage: patch.py <Dawn source>
"""
import glob
import os
import subprocess
import sys


def git_apply(source, patch, *options):
    return subprocess.run(["git", "-C", source, "apply", "--ignore-whitespace", *options, patch], capture_output=True, text=True)


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    source = sys.argv[1]
    patches = sorted(glob.glob(os.path.join(os.path.dirname(os.path.abspath(__file__)), "patches", "*.patch")))
    if not patches:
        sys.exit("No patch found in build/patches")
    for patch in patches:
        name = os.path.basename(patch)
        if git_apply(source, patch, "--reverse", "--check").returncode == 0:
            print(f"{name} is already applied")
            continue
        result = git_apply(source, patch)
        if result.returncode != 0:
            sys.exit(f"{name} does not apply to {source}; rebase it on the commit in dawn.json:\n{result.stderr}")
        print(f"Applied {name}")


if __name__ == "__main__":
    main()
