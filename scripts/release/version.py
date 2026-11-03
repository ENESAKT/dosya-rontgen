#!/usr/bin/env python3
"""Version arithmetic for the DosyaRöntgen release pipeline.

`pubspec.yaml` is the only source of truth: Flutter regenerates the
iOS Generated.xcconfig and the Android versionCode from its `version:` line on
every build. Only that one line is ever read or written here.

Version is `0.1.0+YYMMDDNN` (name overridable with --name or
RELEASE_VERSION_NAME). The build number is

    max(today's YYMMDD00 + 1, highest ASC build + 1, highest Play versionCode + 1,
        current pubspec build + 1)

so it can never land at or below a build a store has already seen (clock set
backwards, hand-edited pubspec, a build made on another machine). The same
number is used on both platforms.

Usage:
  version.py [--repo DIR] [--platform ios|android|both] [--name 0.1.0]
             [--dry-run] [--no-store] [--read]

Prints "<name> <build>" on stdout (everything else goes to stderr). Without
--dry-run it rewrites the `version:` line of pubspec.yaml.
--no-store skips the App Store Connect / Play lookups (offline).
--read prints the current pubspec version and changes nothing.
"""
from __future__ import annotations

import argparse
import datetime as dt
import os
import re
import subprocess
import sys
from pathlib import Path

VERSION_RE = re.compile(r"^version:\s*(\d+)\.(\d+)\.(\d+)\+(\d+)\s*$", re.MULTILINE)
VERSION_CODE_MAX = 2_100_000_000  # Play's versionCode ceiling
DEFAULT_NAME = "1.0.0"
HERE = Path(__file__).resolve().parent


class VersionError(RuntimeError):
    pass


def default_repo() -> Path:
    out = subprocess.run(
        ["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True
    )
    if out.returncode != 0 or not out.stdout.strip():
        raise VersionError("not inside a git repository; pass --repo")
    return Path(out.stdout.strip())


def release_python() -> str:
    env = os.environ.get("RELEASE_PYTHON")
    if env:
        return env
    venv = Path.home() / ".venvs" / "dosya-rontgen-release" / "bin" / "python"
    return str(venv) if venv.is_file() else sys.executable


def read_pubspec(pubspec: Path) -> tuple[str, int]:
    if not pubspec.is_file():
        raise VersionError(f"{pubspec} does not exist")
    match = VERSION_RE.search(pubspec.read_text())
    if not match:
        raise VersionError(f"no `version: X.Y.Z+BUILD` line in {pubspec}")
    major, minor, patch, build = match.groups()
    return f"{major}.{minor}.{patch}", int(build)


def write_pubspec(pubspec: Path, name: str, build: int) -> None:
    text = pubspec.read_text()
    updated, count = VERSION_RE.subn(f"version: {name}+{build}", text, count=1)
    if count != 1:
        raise VersionError(f"could not rewrite the version line in {pubspec}")
    pubspec.write_text(updated)


def store_max(script: str, *args: str) -> int:
    """Ask a store for its highest known build. A crash is an error, never 0."""
    proc = subprocess.run(
        [release_python(), str(HERE / script), *args], capture_output=True, text=True
    )
    if proc.returncode != 0:
        raise VersionError(
            f"{script} {' '.join(args)} failed (a crash, not a real 0): {proc.stderr.strip()[:500]}"
        )
    out = proc.stdout.strip().splitlines()[-1] if proc.stdout.strip() else ""
    if not out.isdigit():
        raise VersionError(f"{script} returned non-numeric output: {proc.stdout.strip()[:200]!r}")
    return int(out)


def next_build(floor: int, today: dt.date | None = None) -> int:
    """Smallest YYMMDDNN that is strictly greater than `floor`."""
    today = today or dt.date.today()
    prefix = int(today.strftime("%y%m%d"))
    candidate = prefix * 100 + 1
    if candidate <= floor:
        candidate = floor + 1
        if candidate // 100 != prefix:
            print(
                f"warning: build {candidate} no longer encodes today's date "
                f"({prefix}) -- the floor {floor} is ahead of the clock",
                file=sys.stderr,
            )
        elif candidate % 100 == 0:
            raise VersionError(f"more than 99 builds for {prefix}; the NN counter is exhausted for today")
    if candidate > VERSION_CODE_MAX:
        raise VersionError(f"build {candidate} exceeds the versionCode ceiling")
    return candidate


def main() -> int:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("--repo", help="repo root (default: git toplevel of the cwd)")
    parser.add_argument("--platform", default="both", choices=["ios", "android", "both"])
    parser.add_argument("--name", default=os.environ.get("RELEASE_VERSION_NAME", DEFAULT_NAME))
    parser.add_argument("--dry-run", action="store_true", help="print the next version, write nothing")
    parser.add_argument("--no-store", action="store_true", help="skip App Store Connect / Play lookups")
    parser.add_argument("--read", action="store_true", help="print the current pubspec version and exit")
    args = parser.parse_args()

    try:
        repo = Path(args.repo).resolve() if args.repo else default_repo()
        pubspec = repo / "pubspec.yaml"
        current_name, current_build = read_pubspec(pubspec)
        if args.read:
            print(f"{current_name} {current_build}")
            return 0
        if not re.fullmatch(r"\d+\.\d+\.\d+", args.name):
            raise VersionError(f"--name must look like X.Y.Z, got {args.name!r}")

        floor = current_build
        if args.no_store:
            print("  store lookups skipped (--no-store)", file=sys.stderr)
        else:
            if args.platform in ("ios", "both"):
                asc = store_max("asc.py", "latest-build")
                print(f"  App Store Connect has up to build {asc}", file=sys.stderr)
                floor = max(floor, asc)
            if args.platform in ("android", "both"):
                play = store_max("play.py", "latest")
                print(f"  Play has up to versionCode {play}", file=sys.stderr)
                floor = max(floor, play)

        build = next_build(floor)
        if args.dry_run:
            print(f"  dry run: {pubspec} would change {current_name}+{current_build} -> {args.name}+{build}", file=sys.stderr)
        else:
            write_pubspec(pubspec, args.name, build)
            print(f"  wrote {args.name}+{build} to {pubspec}", file=sys.stderr)
        print(f"{args.name} {build}")
    except VersionError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
