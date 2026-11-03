#!/usr/bin/env python3
"""Google Play client for the DosyaRöntgen release pipeline.

Ported from MythcastAI's scripts/release/play.py (same shape, same reason to
exist): talks to the Play Developer API v3 with a service-account JSON,
replacing fastlane's `supply`. It never touches metadata, screenshots or the
listing -- it uploads a bundle to one testing track and stops.

Upload shape: edits.insert -> bundles.upload (resumable) -> tracks.update ->
edits.commit. The edit is deleted on ANY error, so a failure leaves nothing
half-done on Play.

Subcommands:
  tracks                 read-only: fresh edit -> list tracks + versionCodes -> delete edit
  latest                 highest versionCode Play knows about, across all tracks
  upload <aab>           upload the bundle and release it on --track (default internal)
  verify <versionCode>   read-back: fresh edit -> tracks.get -> assert the versionCode
                         is in the track -> delete edit (exit 0 only if present)

Production is refused unless ALLOW_PRODUCTION=1 is set in the environment.
`upload --dry-run` makes no network call.
"""
from __future__ import annotations

import argparse
import json
import os
import socket
import sys
import time
from pathlib import Path

# The bundle is ~100+ MB and a slow link can drop mid-upload. httplib2 inherits
# the process-wide default socket timeout, so raise it and send smaller chunks
# -- a lost chunk then costs 2 MB of re-upload, not 8 MB.
socket.setdefaulttimeout(600)
UPLOAD_CHUNK_BYTES = 2 * 1024 * 1024
UPLOAD_RETRIES = 10

SCOPE = "https://www.googleapis.com/auth/androidpublisher"

DEFAULT_PACKAGE = os.environ.get("ANDROID_PACKAGE", "com.enesakt.dosya_rontgen")
DEFAULT_KEY_PATH = os.environ.get(
    "PLAY_SERVICE_ACCOUNT_JSON",
    str(Path.home() / ".config" / "dosya-rontgen" / "play-publisher.json"),
)
DEFAULT_TRACK = "internal"


class PlayError(RuntimeError):
    pass


def check_track(track: str) -> str:
    if track == "production" and os.environ.get("ALLOW_PRODUCTION") != "1":
        raise PlayError(
            "refusing to touch the 'production' track: set ALLOW_PRODUCTION=1 "
            "(only after the owner's 'herkese yolla', D-54 gate 9b)"
        )
    return track


def service(key_path: Path):
    # Imported lazily so `--help` and `upload --dry-run` work outside the venv.
    from google.oauth2 import service_account
    from googleapiclient.discovery import build as build_service

    if not key_path.is_file():
        raise PlayError(
            f"service-account JSON not found at {key_path}.\n"
            "Create it once: Google Cloud Console -> IAM -> Service Accounts -> Keys -> JSON,\n"
            "then invite its e-mail in Play Console -> Users and permissions with\n"
            "'Release apps to testing tracks' + 'View app information'."
        )
    creds = service_account.Credentials.from_service_account_file(str(key_path), scopes=[SCOPE])
    return build_service("androidpublisher", "v3", credentials=creds, cache_discovery=False)


def explain(err) -> str:
    """Turn an HttpError into something that says what to do next."""
    try:
        body = json.loads(err.content.decode())["error"]
        message, status = body.get("message", ""), err.resp.status
    except Exception:
        return f"HTTP {getattr(err.resp, 'status', '?')}: {err}"
    low = message.lower()
    hint = ""
    if "already been used" in low or "version code" in low:
        hint = (
            "\n  -> versionCode collision. Play counts drafts and archived releases too; "
            "check Release > App bundle explorer for the real ceiling."
        )
    elif any(word in low for word in ("wrong key", "certificate", "fingerprint")):
        hint = (
            "\n  -> The AAB was signed with a key Play will not accept as the upload key. "
            "Compare `keytool -list -v -keystore <upload keystore>` against "
            "Play Console > Setup > App integrity > Upload key certificate."
        )
    elif "track" in low and ("not found" in low or "invalid" in low):
        hint = "\n  -> Run `play.py tracks` and copy the exact string it prints."
    elif "draft app" in low:
        hint = "\n  -> The app is still a draft in Play Console: retry with --status draft."
    elif status in (401, 403) and "permission" in low:
        hint = (
            "\n  -> Either the service account lacks 'Release apps to testing tracks' on this app, "
            "or the grant has not propagated yet. A fresh grant can take hours."
        )
    elif "has not been used in project" in low:
        hint = "\n  -> Enable the Google Play Android Developer API in the Cloud project."
    return f"HTTP {status}: {message}{hint}"


class Edit:
    """An edit that is always cleaned up, so a failure leaves nothing half-done on Play."""

    def __init__(self, svc, package: str):
        self.package = package
        self.edits = svc.edits()
        self.id = None

    def __enter__(self):
        self.id = self.edits.insert(packageName=self.package, body={}).execute()["id"]
        return self

    def __exit__(self, exc_type, exc, tb):
        # Runs on success (read-only commands) and on any error. A committed
        # edit sets self.id = None, so it is never deleted.
        if self.id is not None:
            try:
                self.edits.delete(packageName=self.package, editId=self.id).execute()
            except Exception:
                pass
        return False

    def committed(self, **kwargs):
        self.edits.commit(packageName=self.package, editId=self.id, **kwargs).execute()
        self.id = None  # committed edits must not be deleted

    def tracks(self):
        return self.edits.tracks().list(packageName=self.package, editId=self.id).execute().get("tracks", [])


def cmd_tracks(args) -> int:
    from googleapiclient.errors import HttpError

    try:
        with Edit(service(Path(args.key)), args.package) as edit:
            for track in edit.tracks():
                releases = [
                    f"{r.get('status')}:{','.join(r.get('versionCodes') or [])}"
                    for r in track.get("releases", [])
                ]
                print(f"{track['track']:<28} {releases}")
        return 0
    except HttpError as exc:
        print(f"error: {explain(exc)}", file=sys.stderr)
        return 2


def cmd_latest(args) -> int:
    from googleapiclient.errors import HttpError

    try:
        highest = 0
        with Edit(service(Path(args.key)), args.package) as edit:
            for track in edit.tracks():
                for release in track.get("releases", []):
                    for code in release.get("versionCodes") or []:
                        highest = max(highest, int(code))
        print(highest)
        return 0
    except HttpError as exc:
        print(f"error: {explain(exc)}", file=sys.stderr)
        return 2


def cmd_verify(args) -> int:
    """Read-back: the versionCode must be listed on the track in a fresh edit."""
    from googleapiclient.errors import HttpError

    track_name = check_track(args.track)
    wanted = str(args.version_code)
    try:
        with Edit(service(Path(args.key)), args.package) as edit:
            track = edit.edits.tracks().get(
                packageName=args.package, editId=edit.id, track=track_name
            ).execute()
        seen = []
        for release in track.get("releases", []):
            codes = [str(c) for c in (release.get("versionCodes") or [])]
            seen.append(f"{release.get('status')}:{','.join(codes)}")
            if wanted in codes:
                print(f"verified: versionCode {wanted} is on track {track_name!r} ({release.get('status')})")
                return 0
        print(
            f"error: versionCode {wanted} is NOT on track {track_name!r}. Releases seen: {seen}",
            file=sys.stderr,
        )
        return 1
    except HttpError as exc:
        print(f"error: {explain(exc)}", file=sys.stderr)
        return 2


def cmd_upload(args) -> int:
    aab = Path(args.aab)
    key_path = Path(args.key)
    track = check_track(args.track)

    if args.dry_run:
        print("[dry-run] would upload to Google Play -- no network call made")
        print(f"[dry-run]   package:        {args.package}")
        print(f"[dry-run]   bundle:         {aab} ({'exists' if aab.is_file() else 'MISSING'})")
        print(f"[dry-run]   service key:    {key_path} ({'exists' if key_path.is_file() else 'MISSING'})")
        print(f"[dry-run]   track:          {track!r} -> status {args.status!r}")
        if args.release_name:
            print(f"[dry-run]   release name:   {args.release_name!r}")
        if args.notes:
            print(f"[dry-run]   release notes ({args.notes_lang}): {args.notes[:80]!r}")
        print("[dry-run] nothing was uploaded, edited or committed")
        return 0

    from googleapiclient.errors import HttpError
    from googleapiclient.http import MediaFileUpload

    if not aab.is_file():
        raise PlayError(f"bundle not found: {aab}")

    try:
        with Edit(service(key_path), args.package) as edit:
            names = [t["track"] for t in edit.tracks()]
            if track not in names:
                raise PlayError(f"track {track!r} does not exist. Available: {names}")

            size_mb = aab.stat().st_size / 1024 / 1024
            print(f"  uploading {aab.name} ({size_mb:.1f} MB)")
            media = MediaFileUpload(
                str(aab),
                mimetype="application/octet-stream",
                chunksize=UPLOAD_CHUNK_BYTES,
                resumable=True,
            )
            request = edit.edits.bundles().upload(packageName=args.package, editId=edit.id, media_body=media)
            response = None
            failures = 0
            while response is None:
                try:
                    progress, response = request.next_chunk(num_retries=UPLOAD_RETRIES)
                except OSError as exc:
                    # next_chunk's own num_retries does not cover a dropped socket;
                    # a resumable upload survives it, so catch the drop and carry on.
                    failures += 1
                    if failures > UPLOAD_RETRIES:
                        raise
                    delay = min(2**failures, 60)
                    print(
                        f"\n  connection dropped ({type(exc).__name__}); "
                        f"resuming in {delay}s ({failures}/{UPLOAD_RETRIES})",
                        flush=True,
                    )
                    time.sleep(delay)
                    continue
                failures = 0
                if progress:
                    print(f"    {int(progress.progress() * 100)}%", flush=True)
            version_code = response["versionCode"]
            print(f"\n  uploaded versionCode {version_code}")

            release = {"versionCodes": [str(version_code)], "status": args.status}
            if args.release_name:
                release["name"] = args.release_name
            if args.notes:
                release["releaseNotes"] = [{"language": args.notes_lang, "text": args.notes[:500]}]
            edit.edits.tracks().update(
                packageName=args.package,
                editId=edit.id,
                track=track,
                body={"track": track, "releases": [release]},
            ).execute()
            print(f"  track {track!r} set to {args.status}")

            # Play flips on whether changesNotSentForReview is allowed depending on the
            # app's review state, and returns a 400 either way. Try both, in order.
            try:
                edit.committed()
            except HttpError as err:
                message = err.content.decode(errors="replace")
                if "changesNotSentForReview to true" in message:
                    print("  retrying commit with changesNotSentForReview=true")
                    edit.committed(changesNotSentForReview=True)
                    print(
                        "  WARNING: committed without review. Open Play Console and press "
                        "'Send for review', or testers never see this build."
                    )
                elif "changesNotSentForReview must not be set" in message:
                    edit.committed()
                else:
                    raise
            print(f"  committed: versionCode {version_code} on {track!r} (confirm with `play.py verify`)")
        return 0
    except HttpError as exc:
        print(f"error: {explain(exc)}", file=sys.stderr)
        return 2


def main() -> int:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    sub = parser.add_subparsers(dest="cmd", required=True)

    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--package", default=DEFAULT_PACKAGE, help="Android application id (or ANDROID_PACKAGE)")
    common.add_argument("--key", default=DEFAULT_KEY_PATH, help="service-account JSON (or PLAY_SERVICE_ACCOUNT_JSON)")

    sub.add_parser("tracks", parents=[common]).set_defaults(func=cmd_tracks)
    sub.add_parser("latest", parents=[common]).set_defaults(func=cmd_latest)

    p = sub.add_parser("verify", parents=[common])
    p.add_argument("version_code", type=int)
    p.add_argument("--track", default=DEFAULT_TRACK)
    p.set_defaults(func=cmd_verify)

    p = sub.add_parser("upload", parents=[common])
    p.add_argument("aab")
    p.add_argument("--track", default=DEFAULT_TRACK)
    p.add_argument("--status", default="completed", choices=["completed", "draft"])
    p.add_argument("--release-name", default="")
    p.add_argument("--notes", default="")
    p.add_argument("--notes-lang", default="en-US")
    p.add_argument("--dry-run", action="store_true", help="print what would be uploaded and exit, no network call")
    p.set_defaults(func=cmd_upload)

    args = parser.parse_args()
    try:
        return args.func(args)
    except PlayError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
