#!/usr/bin/env python3
"""App Store Connect client for the DosyaRöntgen iOS release pipeline.

Ported from Kule's release-ios/asc.py (itself ported from MythcastAI). See
Knowledge/howto/store-release-automation.md for why this exists instead of
fastlane (Ruby version mismatch; altool's exit code has been unreliable
since Xcode 26). An upload is verified by asking App Store Connect for the
exact build number just pushed, never by trusting a build tool's exit code.

The app id is resolved from the bundle identifier on every call (the API
cannot create app records; create it by hand in App Store Connect first).

Subcommands:
  bundle-id                    show the registered bundle id + capabilities
  app                          show the app record (fails until it exists)
  groups                       list beta tester groups (internal + external)
  latest-build                 highest build number App Store Connect knows about
  build <version> <build>      show one build's processing state
  wait <version> <build>       block until that EXACT build is VALID (or fail)
  distribute <version> <build> attach changelog + beta groups to a build
  check                        read-only preflight report
  create-group <name>          create a beta group
  add-tester <email> --group   add a tester to a beta group
  profile-install <name>       download a provisioning profile by name and
                               install it for Xcode (both profile folders)
"""
from __future__ import annotations

import argparse
import base64
import os
import sys
import time
from pathlib import Path

import jwt
import requests

API = "https://api.appstoreconnect.apple.com/v1"

KEY_ID = os.environ.get("ASC_KEY_ID", "")
ISSUER_ID = os.environ.get("ASC_ISSUER_ID", "")
BUNDLE_ID = os.environ.get("IOS_BUNDLE_ID", "com.enesakt.dosyaRontgen")
# Optional: skip the bundleId lookup once the numeric id is known.
APP_ID_OVERRIDE = os.environ.get("ASC_APP_ID", "")

KEY_SEARCH_PATHS = [
    Path.home() / ".appstoreconnect" / "private_keys",
    Path.home() / "private_keys",
]

PROFILE_DIRS = [
    Path.home() / "Library" / "MobileDevice" / "Provisioning Profiles",
    Path.home() / "Library" / "Developer" / "Xcode" / "UserData" / "Provisioning Profiles",
]


class AscError(RuntimeError):
    pass


def private_key() -> str:
    override = os.environ.get("ASC_KEY_PATH")
    candidates = [Path(override)] if override else [
        d / f"AuthKey_{KEY_ID}.p8" for d in KEY_SEARCH_PATHS
    ]
    for path in candidates:
        if path.is_file():
            return path.read_text()
    raise AscError(
        f"AuthKey_{KEY_ID}.p8 not found in {[str(p) for p in candidates]}. "
        "The .p8 is downloadable only once; restore it from the backup."
    )


def token() -> str:
    now = int(time.time())
    # Apple caps team-key lifetime at 20 minutes.
    payload = {"iss": ISSUER_ID, "iat": now, "exp": now + 1200, "aud": "appstoreconnect-v1"}
    return jwt.encode(
        payload, private_key(), algorithm="ES256", headers={"kid": KEY_ID, "typ": "JWT"}
    )


def call(method: str, path: str, *, params=None, body=None) -> dict:
    url = path if path.startswith("http") else f"{API}{path}"
    response = requests.request(
        method,
        url,
        params=params,
        json=body,
        headers={
            "Authorization": f"Bearer {token()}",
            "Content-Type": "application/json",
        },
        timeout=60,
    )
    if response.status_code == 429:
        raise AscError("App Store Connect rate limit hit (429). Back off and retry.")
    if response.status_code >= 400:
        raise AscError(
            f"{method} {url} -> {response.status_code}\n{response.text[:2000]}"
        )
    return response.json() if response.content else {}


def app_id() -> str:
    """Resolve the numeric app id from the bundle id, or raise AscError."""
    if APP_ID_OVERRIDE:
        return APP_ID_OVERRIDE
    data = call("GET", "/apps", params={"filter[bundleId]": BUNDLE_ID, "limit": 1})["data"]
    if not data:
        raise AscError(
            f"no app record for bundle id {BUNDLE_ID}. Create it by hand: "
            "App Store Connect -> My Apps -> + -> New App "
            f"(bundle {BUNDLE_ID}, platform iOS). The API cannot create app records."
        )
    return data[0]["id"]


def find_build(app: str, version: str, build: str) -> dict | None:
    """Return the build record, or None while App Store Connect still hides it.

    A build that is still processing can be absent from /v1/builds entirely,
    so "the newest row is not PROCESSING" is a false test -- it reports the
    previous build as ready. Only ever match on the exact build number.
    """
    data = call(
        "GET",
        "/builds",
        params={
            "filter[app]": app,
            "filter[version]": build,
            "filter[preReleaseVersion.version]": version,
            "limit": 5,
            "include": "preReleaseVersion",
        },
    )
    for item in data.get("data", []):
        if item["attributes"].get("version") == build:
            return item
    return None


def cmd_bundle_id(_args) -> int:
    data = call(
        "GET",
        "/bundleIds",
        params={"filter[identifier]": BUNDLE_ID, "include": "bundleIdCapabilities", "limit": 1},
    )
    rows = data.get("data", [])
    if not rows:
        print(f"bundle id {BUNDLE_ID} is not registered", file=sys.stderr)
        return 1
    row = rows[0]
    print(f"bundle id  {BUNDLE_ID}")
    print(f"asc id     {row['id']}")
    print(f"platform   {row['attributes'].get('platform')}")
    print(f"team       {row['attributes'].get('seedId')}")
    caps = [i["id"].split("_", 1)[-1] for i in data.get("included", []) or []
            if i["type"] == "bundleIdCapabilities"]
    print(f"caps       {', '.join(caps) if caps else '(none)'}")
    return 0


def cmd_app(_args) -> int:
    data = call("GET", f"/apps/{app_id()}")["data"]
    attrs = data["attributes"]
    print(f"app        {attrs.get('name')}")
    print(f"bundle id  {attrs.get('bundleId')}")
    print(f"sku        {attrs.get('sku')}")
    print(f"asc id     {data['id']}")
    return 0


def cmd_groups(_args) -> int:
    data = call("GET", f"/apps/{app_id()}/betaGroups", params={"limit": 200})["data"]
    if not data:
        print("no beta groups found", file=sys.stderr)
        return 1
    print(f"{'name':<32} {'kind':<10} {'auto':<6} id")
    for group in data:
        a = group["attributes"]
        kind = "internal" if a.get("isInternalGroup") else "external"
        auto = "yes" if a.get("hasAccessToAllBuilds") else "no"
        print(f"{a.get('name',''):<32} {kind:<10} {auto:<6} {group['id']}")
    return 0


def cmd_latest_build(_args) -> int:
    data = call(
        "GET",
        "/builds",
        params={"filter[app]": app_id(), "limit": 50, "sort": "-uploadedDate"},
    )["data"]
    highest = 0
    for item in data:
        raw = item["attributes"].get("version") or "0"
        if raw.isdigit():
            highest = max(highest, int(raw))
    print(highest)
    return 0


def cmd_build(args) -> int:
    build = find_build(app_id(), args.version, args.build)
    if build is None:
        print(f"build {args.version} ({args.build}) not visible yet")
        return 1
    a = build["attributes"]
    print(f"id         {build['id']}")
    print(f"version    {args.version} ({a.get('version')})")
    print(f"processing {a.get('processingState')}")
    print(f"expired    {a.get('expired')}")
    print(f"uploaded   {a.get('uploadedDate')}")
    return 0


def cmd_wait(args) -> int:
    """Poll for the EXACT build number until it is VALID.

    Never "newest row" logic: a PROCESSING build is invisible in /v1/builds,
    so the newest visible row is the previous, already-VALID build.
    """
    app = app_id()
    deadline = time.time() + args.timeout
    last = None
    while time.time() < deadline:
        build = find_build(app, args.version, args.build)
        if build is not None:
            state = build["attributes"].get("processingState")
            if state != last:
                print(f"  {args.version} ({args.build}) -> {state}", flush=True)
                last = state
            if state == "VALID":
                print(build["id"])
                return 0
            if state in {"INVALID", "FAILED"}:
                raise AscError(
                    f"App Store Connect rejected build {args.build}: {state}. "
                    "Check the e-mail from Apple for the ITMS code."
                )
        elif last is None:
            print("  waiting for App Store Connect to surface the build", flush=True)
            last = "ABSENT"
        time.sleep(args.interval)
    raise AscError(
        f"build {args.build} did not become VALID within {args.timeout}s. "
        "It may still be processing; re-run `asc.py wait` rather than rebuilding."
    )


def cmd_distribute(args) -> int:
    app = app_id()
    build = find_build(app, args.version, args.build)
    if build is None:
        raise AscError(f"build {args.version} ({args.build}) is not visible in App Store Connect")
    build_id = build["id"]

    if args.changelog:
        localizations = call(
            "GET", f"/builds/{build_id}/betaBuildLocalizations", params={"limit": 50}
        )["data"]
        if localizations:
            for loc in localizations:
                call(
                    "PATCH",
                    f"/betaBuildLocalizations/{loc['id']}",
                    body={
                        "data": {
                            "type": "betaBuildLocalizations",
                            "id": loc["id"],
                            "attributes": {"whatsNew": args.changelog},
                        }
                    },
                )
        else:
            call(
                "POST",
                "/betaBuildLocalizations",
                body={
                    "data": {
                        "type": "betaBuildLocalizations",
                        "attributes": {"locale": "en-US", "whatsNew": args.changelog},
                        "relationships": {
                            "build": {"data": {"type": "builds", "id": build_id}}
                        },
                    }
                },
            )
        print(f"  changelog set on build {args.build}")

    wanted = [g.strip() for g in (args.groups or "").split(",") if g.strip()]
    if wanted:
        groups = call("GET", f"/apps/{app}/betaGroups", params={"limit": 200})["data"]
        by_name = {g["attributes"]["name"]: g for g in groups}
        missing = [name for name in wanted if name not in by_name]
        if missing:
            raise AscError(
                f"beta group(s) not found: {missing}. Known groups: {sorted(by_name)}"
            )

        # A group with hasAccessToAllBuilds already holds every build, and
        # App Store Connect rejects an explicit assignment to it with a 422.
        automatic = [n for n in wanted if by_name[n]["attributes"].get("hasAccessToAllBuilds")]
        manual = [n for n in wanted if n not in automatic]
        for name in automatic:
            print(f"  {name} distributes automatically (hasAccessToAllBuilds); skipped")
        if manual:
            call(
                "POST",
                f"/builds/{build_id}/relationships/betaGroups",
                body={"data": [{"type": "betaGroups", "id": by_name[n]["id"]} for n in manual]},
            )
            print(f"  distributed to {', '.join(manual)}")

    return 0


def cmd_create_group(args) -> int:
    app = app_id()
    existing = call("GET", f"/apps/{app}/betaGroups", params={"limit": 200})["data"]
    hit = next((g for g in existing if g["attributes"]["name"] == args.name), None)
    if hit:
        print(f"group '{args.name}' already exists: {hit['id']}")
        return 0
    body = {
        "data": {
            "type": "betaGroups",
            "attributes": {
                "name": args.name,
                "hasAccessToAllBuilds": args.all_builds,
                "isInternalGroup": args.internal,
            },
            "relationships": {"app": {"data": {"type": "apps", "id": app}}},
        }
    }
    result = call("POST", "/betaGroups", body=body)["data"]
    print(f"created group '{args.name}': {result['id']}")
    return 0


def cmd_add_tester(args) -> int:
    app = app_id()
    groups = call("GET", f"/apps/{app}/betaGroups", params={"limit": 200})["data"]
    by_name = {g["attributes"]["name"]: g for g in groups}
    if args.group not in by_name:
        raise AscError(f"group '{args.group}' not found. Known groups: {sorted(by_name)}")
    body = {
        "data": {
            "type": "betaTesters",
            "attributes": {"email": args.email},
            "relationships": {
                "betaGroups": {"data": [{"type": "betaGroups", "id": by_name[args.group]["id"]}]}
            },
        }
    }
    call("POST", "/betaTesters", body=body)
    print(f"added tester {args.email} to group '{args.group}'")
    return 0


def cmd_profile_install(args) -> int:
    """Download a provisioning profile by exact name and install it.

    Xcode 16+ reads `Library/Developer/Xcode/UserData/Provisioning Profiles`;
    older tooling (and altool) still looks in `Library/MobileDevice/...`, so
    the file is written to both, named `<uuid>.mobileprovision`.
    """
    data = call("GET", "/profiles", params={"filter[name]": args.name, "limit": 10})["data"]
    if not data:
        raise AscError(f"no provisioning profile named {args.name!r} in App Store Connect")
    if len(data) > 1:
        names = [f"{p['attributes'].get('name')} ({p['id']})" for p in data]
        raise AscError(f"{len(data)} profiles match {args.name!r}: {names}")
    attrs = data[0]["attributes"]
    if attrs.get("profileState") not in (None, "ACTIVE"):
        raise AscError(
            f"profile {args.name!r} is {attrs.get('profileState')}; regenerate it in the developer portal"
        )
    uuid = attrs.get("uuid")
    content = attrs.get("profileContent")
    if not uuid or not content:
        raise AscError(f"profile {args.name!r} has no uuid/profileContent in the API response")
    raw = base64.b64decode(content)
    for directory in PROFILE_DIRS:
        directory.mkdir(parents=True, exist_ok=True)
        target = directory / f"{uuid}.mobileprovision"
        target.write_bytes(raw)
        print(f"  wrote {target}")
    print(f"installed profile {args.name!r} ({uuid}), expires {attrs.get('expirationDate')}")
    return 0


def cmd_register_bundle_id(args) -> int:
    """Register the bundle id (idempotent; no capabilities needed for this app)."""
    found = call("GET", "/bundleIds", params={"filter[identifier]": BUNDLE_ID, "limit": 5})["data"]
    if any(b["attributes"]["identifier"] == BUNDLE_ID for b in found):
        print(f"bundle id {BUNDLE_ID} already registered")
        return 0
    body = {"data": {"type": "bundleIds", "attributes": {
        "identifier": BUNDLE_ID, "name": args.name, "platform": "IOS"}}}
    res = call("POST", "/bundleIds", body=body)["data"]
    print(f"registered {BUNDLE_ID} (id {res['id']})")
    return 0


def cmd_create_profile(args) -> int:
    """Create an IOS_APP_STORE profile for the bundle id with the distribution certificate
    whose SHA-1 is in the login keychain (--cert-sha1), then install it."""
    bundle = call("GET", "/bundleIds", params={"filter[identifier]": BUNDLE_ID, "limit": 5})["data"]
    bundle = [b for b in bundle if b["attributes"]["identifier"] == BUNDLE_ID]
    if not bundle:
        raise AscError(f"bundle id {BUNDLE_ID} is not registered; run register-bundle-id")
    existing = call("GET", "/profiles", params={"filter[name]": args.name, "limit": 5})["data"]
    if existing and existing[0]["attributes"].get("profileState") == "ACTIVE":
        print(f"profile {args.name!r} already exists and is ACTIVE")
        return cmd_profile_install(args)
    import hashlib
    certs = call("GET", "/certificates", params={"filter[certificateType]": "DISTRIBUTION", "limit": 50})["data"]
    match = None
    for c in certs:
        der = base64.b64decode(c["attributes"]["certificateContent"])
        if hashlib.sha1(der).hexdigest().upper() == args.cert_sha1.replace(":", "").upper():
            match = c
    if not match:
        raise AscError("no DISTRIBUTION certificate in App Store Connect matches --cert-sha1")
    body = {"data": {"type": "profiles",
        "attributes": {"name": args.name, "profileType": "IOS_APP_STORE"},
        "relationships": {
            "bundleId": {"data": {"type": "bundleIds", "id": bundle[0]["id"]}},
            "certificates": {"data": [{"type": "certificates", "id": match["id"]}]}}}}
    res = call("POST", "/profiles", body=body)["data"]
    print(f"created profile {args.name!r} (id {res['id']})")
    return cmd_profile_install(args)


def cmd_check(_args) -> int:
    """Read-only preflight report -- no build, no upload."""
    import datetime as dt
    import plistlib
    import subprocess

    ok = True

    def row(label: str, passed: bool, detail: str) -> None:
        nonlocal ok
        ok = ok and passed
        mark = "OK  " if passed else "MISS"
        print(f"[{mark}] {label:<28} {detail}")

    try:
        private_key()
        row("ASC key", True, f"AuthKey_{KEY_ID}.p8 found")
    except AscError as exc:
        row("ASC key", False, str(exc))

    try:
        data = call("GET", "/bundleIds", params={"filter[identifier]": BUNDLE_ID, "limit": 1})["data"]
        if data:
            row("Bundle id", True, f"{BUNDLE_ID} ({data[0]['id']})")
        else:
            row("Bundle id", False, f"{BUNDLE_ID} not registered")
    except AscError as exc:
        row("Bundle id", False, str(exc))

    try:
        row("App record", True, f"asc id {app_id()}")
    except AscError as exc:
        row("App record", False, str(exc))

    try:
        out = subprocess.run(
            ["security", "find-identity", "-v", "-p", "codesigning"],
            capture_output=True, text=True, timeout=15,
        ).stdout
        dist_lines = [l for l in out.splitlines() if "Apple Distribution" in l]
        if dist_lines:
            row("Distribution cert", True, dist_lines[0].split(")", 1)[-1].strip())
        else:
            row("Distribution cert", False, "no 'Apple Distribution' identity in login keychain")
    except Exception as exc:  # noqa: BLE001
        row("Distribution cert", False, f"could not run security: {exc}")

    try:
        found = None
        for directory in PROFILE_DIRS:
            if not directory.is_dir():
                continue
            for f in directory.glob("*.mobileprovision"):
                try:
                    decoded = subprocess.run(
                        ["security", "cms", "-D", "-i", str(f)], capture_output=True, timeout=15
                    ).stdout
                    plist = plistlib.loads(decoded)
                except Exception:  # noqa: BLE001
                    continue
                ident = plist.get("Entitlements", {}).get("application-identifier", "")
                if ident.endswith("." + BUNDLE_ID):
                    found = plist
                    break
            if found:
                break
        if found:
            expires = found.get("ExpirationDate")
            expired = isinstance(expires, dt.datetime) and expires < dt.datetime.now()
            row(
                "Installed profile", not expired,
                f"{found.get('Name')} ({found.get('UUID')}) "
                f"{'EXPIRED' if expired else 'valid until ' + str(expires)}",
            )
        else:
            row("Installed profile", False, f"no installed profile matches {BUNDLE_ID} (try `profile-install <name>`)")
    except Exception as exc:  # noqa: BLE001
        row("Installed profile", False, f"could not scan profiles: {exc}")

    print()
    print("all preflights OK -- ready to build" if ok else "preflights incomplete -- see MISS rows above")
    return 0 if ok else 1


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="cmd", required=True)

    sub.add_parser("bundle-id").set_defaults(func=cmd_bundle_id)
    sub.add_parser("app").set_defaults(func=cmd_app)
    sub.add_parser("groups").set_defaults(func=cmd_groups)
    sub.add_parser("latest-build").set_defaults(func=cmd_latest_build)
    sub.add_parser("check").set_defaults(func=cmd_check)

    p = sub.add_parser("build")
    p.add_argument("version")
    p.add_argument("build")
    p.set_defaults(func=cmd_build)

    p = sub.add_parser("wait")
    p.add_argument("version")
    p.add_argument("build")
    p.add_argument("--timeout", type=int, default=2400)
    p.add_argument("--interval", type=int, default=30)
    p.set_defaults(func=cmd_wait)

    p = sub.add_parser("create-group")
    p.add_argument("name")
    p.add_argument("--all-builds", action="store_true", help="set hasAccessToAllBuilds")
    p.add_argument("--internal", action="store_true", help="create as an internal group (testers must already be Users and Access members)")
    p.set_defaults(func=cmd_create_group)

    p = sub.add_parser("add-tester")
    p.add_argument("email")
    p.add_argument("--group", required=True)
    p.set_defaults(func=cmd_add_tester)

    p = sub.add_parser("distribute")
    p.add_argument("version")
    p.add_argument("build")
    p.add_argument("--changelog", default="")
    p.add_argument("--groups", default="")
    p.set_defaults(func=cmd_distribute)

    p = sub.add_parser("register-bundle-id")
    p.add_argument("--name", default="DosyaRontgen")
    p.set_defaults(func=cmd_register_bundle_id)

    p = sub.add_parser("create-profile")
    p.add_argument("name", help="profile name (must match ios/ExportOptions.plist)")
    p.add_argument("--cert-sha1", required=True, help="SHA-1 of the distribution certificate in the keychain")
    p.set_defaults(func=cmd_create_profile)

    p = sub.add_parser("profile-install")
    p.add_argument("name", help="exact provisioning profile name")
    p.set_defaults(func=cmd_profile_install)

    args = parser.parse_args()
    try:
        return args.func(args)
    except AscError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
