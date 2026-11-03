#!/usr/bin/env python3
"""Screenshot a URL (or local HTML file) at one or more viewport widths.

Run with the skills venv:
    python3 shoot.py --help

Examples:
    # already-running dev server, desktop only
    shoot.py http://localhost:3000/pricing --out impl.png --width 1440

    # start the dev server first, wait for the port, then shoot
    shoot.py http://localhost:5173 --server "npm run dev" --port 5173 --out impl.png

    # responsive sweep -> impl-390.png, impl-768.png, impl-1440.png
    shoot.py http://localhost:3000 --out impl.png --width 390 768 1440

    # a local file
    shoot.py ./design.html --out ref.png --width 1440
"""

import argparse
import os
import signal
import socket
import subprocess
import sys
import time
from pathlib import Path


def wait_for_port(port: int, timeout: float) -> bool:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        with socket.socket() as s:
            s.settimeout(1.0)
            if s.connect_ex(("127.0.0.1", port)) == 0:
                return True
        time.sleep(0.3)
    return False


def to_url(target: str) -> str:
    if target.startswith(("http://", "https://", "file://")):
        return target
    path = Path(target).expanduser().resolve()
    if not path.exists():
        sys.exit(f"error: no such file and not a URL: {target}")
    return path.as_uri()


def main() -> int:
    ap = argparse.ArgumentParser(
        description="Screenshot a page at given viewport widths.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=__doc__,
    )
    ap.add_argument("target", help="URL, or path to a local HTML file")
    ap.add_argument("--out", "-o", default="shot.png", help="output PNG path (default: shot.png)")
    ap.add_argument(
        "--width", "-w", type=int, nargs="+", default=[1440],
        help="viewport width(s) in px. More than one appends -<width> to the filename.",
    )
    ap.add_argument("--height", type=int, default=900, help="viewport height (default: 900)")
    ap.add_argument("--dpr", type=float, default=2.0, help="device pixel ratio (default: 2)")
    ap.add_argument(
        "--clip", help="CSS selector to screenshot instead of the whole page (for one component)"
    )
    ap.add_argument("--no-full-page", action="store_true", help="viewport-height shot only")
    ap.add_argument("--dark", action="store_true", help="emulate prefers-color-scheme: dark")
    ap.add_argument("--wait", type=float, default=0.4, help="extra settle seconds after load")
    ap.add_argument("--server", help="command to start a dev server before shooting")
    ap.add_argument("--port", type=int, help="port to wait for when using --server")
    ap.add_argument("--server-timeout", type=float, default=90.0, help="seconds to wait for --port")
    args = ap.parse_args()

    try:
        from playwright.sync_api import sync_playwright
    except ImportError:
        sys.exit(
            "error: playwright is not installed in this interpreter.\n"
            "Install with: pip3 install Pillow"
        )

    proc = None
    if args.server:
        if not args.port:
            sys.exit("error: --server requires --port so we know when it is ready")
        print(f"==> starting server: {args.server}", file=sys.stderr)
        proc = subprocess.Popen(
            args.server, shell=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            preexec_fn=os.setsid,
        )
        if not wait_for_port(args.port, args.server_timeout):
            os.killpg(os.getpgid(proc.pid), signal.SIGTERM)
            sys.exit(f"error: port {args.port} never opened within {args.server_timeout}s")
        print(f"==> port {args.port} is up", file=sys.stderr)

    url = to_url(args.target)
    out = Path(args.out).expanduser()
    out.parent.mkdir(parents=True, exist_ok=True)
    written = []

    try:
        with sync_playwright() as p:
            browser = p.chromium.launch(headless=True)
            for width in args.width:
                context = browser.new_context(
                    viewport={"width": width, "height": args.height},
                    device_scale_factor=args.dpr,
                    color_scheme="dark" if args.dark else "light",
                )
                page = context.new_page()
                page.goto(url, wait_until="networkidle", timeout=60_000)
                # let fonts and entrance animations settle
                try:
                    page.evaluate("document.fonts && document.fonts.ready")
                except Exception:
                    pass
                if args.wait:
                    page.wait_for_timeout(int(args.wait * 1000))

                if len(args.width) > 1:
                    dest = out.with_name(f"{out.stem}-{width}{out.suffix or '.png'}")
                else:
                    dest = out

                if args.clip:
                    page.locator(args.clip).first.screenshot(path=str(dest))
                else:
                    page.screenshot(path=str(dest), full_page=not args.no_full_page)

                written.append(dest)
                print(f"wrote {dest}  ({width}x{args.height} @{args.dpr}x)")
                context.close()
            browser.close()
    finally:
        if proc is not None:
            os.killpg(os.getpgid(proc.pid), signal.SIGTERM)
            print("==> server stopped", file=sys.stderr)

    return 0 if written else 1


if __name__ == "__main__":
    raise SystemExit(main())
