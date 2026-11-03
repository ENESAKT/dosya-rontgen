#!/usr/bin/env python3
"""Record an owner approval for a D-54 gate (9a = send to test tracks, 9b = production).

  approve.py <9a|9b> --build <n> --quote "<owner's exact words>" [--repo DIR]

Writes docs/approvals/<gate>-<build>.json with gate, build, quote, ISO timestamp and the git
commit it was recorded on. release.sh refuses to upload a build without its 9a file, so an
agent cannot proceed on a paraphrase: the quote must be the owner's own words, pasted verbatim.
Run it only after the owner has actually answered in the conversation.
"""
from __future__ import annotations

import argparse
import datetime as dt
import json
import subprocess
import sys
from pathlib import Path


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("gate", choices=["9a", "9b"])
    ap.add_argument("--build", required=True, help="build number (digits), e.g. 26100701")
    ap.add_argument("--quote", required=True, help="the owner's exact words")
    ap.add_argument("--repo", default=str(Path(__file__).resolve().parents[2]))
    args = ap.parse_args()

    if not args.build.isdigit():
        print("error: --build must be digits", file=sys.stderr)
        return 2
    quote = args.quote.strip()
    if len(quote) < 2:
        print("error: --quote must be the owner's exact words (non-empty)", file=sys.stderr)
        return 2
    repo = Path(args.repo)
    try:
        commit = subprocess.run(["git", "-C", str(repo), "rev-parse", "HEAD"], check=True,
                                capture_output=True, text=True).stdout.strip()
    except (subprocess.CalledProcessError, FileNotFoundError):
        print(f"error: {repo} is not a git repository with a commit", file=sys.stderr)
        return 2

    out = repo / "docs" / "approvals" / f"{args.gate}-{args.build}.json"
    if out.exists():
        print(f"error: {out} already exists; approvals are never overwritten", file=sys.stderr)
        return 2
    out.parent.mkdir(parents=True, exist_ok=True)
    record = {
        "gate": args.gate,
        "build": int(args.build),
        "quote": quote,
        "timestamp": dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds"),
        "git_commit": commit,
    }
    out.write_text(json.dumps(record, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"recorded {out.relative_to(repo)}")
    print("commit it with the release:  git add docs/approvals && git commit -m 'docs: record %s approval'" % args.gate)
    return 0


if __name__ == "__main__":
    sys.exit(main())
