#!/usr/bin/env python3
"""Read exact values out of a reference image instead of guessing them by eye.

Use when the only source is a screenshot. Anything you can read from real code
(an artifact, a Figma inspect panel, /design-sync) beats this.

Run with the skills venv:
    python3 inspect_image.py --help

Examples:
    inspect_image.py ref.png --palette              # dominant colors as hex
    inspect_image.py ref.png --at 320 180           # exact color at one pixel
    inspect_image.py ref.png --region 0 0 1440 96   # palette of the header only
    inspect_image.py ref.png --edges-x 200          # vertical edges -> spacing/gutters
"""

import argparse
import sys
from collections import Counter
from pathlib import Path

try:
    from PIL import Image
except ImportError:
    sys.exit(
        "error: Pillow is not installed in this interpreter.\n"
        "Install with: pip3 install Pillow"
    )


def hexof(rgb):
    return "#{:02x}{:02x}{:02x}".format(*rgb[:3])


def quantize(rgb, step):
    return tuple(min(255, (c // step) * step) for c in rgb[:3])


def main() -> int:
    ap = argparse.ArgumentParser(
        description="Extract colors and edge positions from a reference image.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=__doc__,
    )
    ap.add_argument("image")
    ap.add_argument("--palette", action="store_true", help="list dominant colors")
    ap.add_argument("--top", type=int, default=12, help="how many colors (default: 12)")
    ap.add_argument("--bucket", type=int, default=8, help="color quantization step (default: 8)")
    ap.add_argument("--at", type=int, nargs=2, metavar=("X", "Y"), help="exact color at a pixel")
    ap.add_argument(
        "--region", type=int, nargs=4, metavar=("L", "T", "R", "B"),
        help="restrict --palette to this box",
    )
    ap.add_argument(
        "--edges-x", type=int, metavar="Y",
        help="scan row Y and report x positions where the color changes sharply "
             "(reveals gutters, column widths, padding)",
    )
    ap.add_argument(
        "--edges-y", type=int, metavar="X",
        help="scan column X and report y positions where the color changes sharply "
             "(reveals vertical rhythm and section heights)",
    )
    ap.add_argument("--edge-delta", type=int, default=32, help="edge sensitivity (default: 32)")
    args = ap.parse_args()

    path = Path(args.image).expanduser()
    if not path.exists():
        sys.exit(f"error: no such image: {path}")
    img = Image.open(path).convert("RGB")
    print(f"{path.name}: {img.width}x{img.height}")

    did_something = False

    if args.at:
        x, y = args.at
        if not (0 <= x < img.width and 0 <= y < img.height):
            sys.exit(f"error: ({x},{y}) is outside {img.width}x{img.height}")
        px = img.getpixel((x, y))
        print(f"\npixel ({x},{y}) = {hexof(px)}  rgb{px}")
        did_something = True

    if args.palette:
        region = img.crop(tuple(args.region)) if args.region else img
        raw = region.tobytes()
        counts = Counter(
            quantize(raw[i:i + 3], args.bucket) for i in range(0, len(raw), 3)
        )
        total = sum(counts.values())
        label = f" in region {tuple(args.region)}" if args.region else ""
        print(f"\ndominant colors{label} (bucket={args.bucket}):")
        for rgb, n in counts.most_common(args.top):
            print(f"  {hexof(rgb)}  {'rgb' + str(rgb):<22} {100.0 * n / total:5.1f}%")
        print("\nNote: bucketed. Use --at X Y on a flat area for the exact value to put in code.")
        did_something = True

    for axis, line in (("x", args.edges_x), ("y", args.edges_y)):
        if line is None:
            continue
        limit = img.height if axis == "x" else img.width
        if not (0 <= line < limit):
            sys.exit(f"error: --edges-{axis} {line} is outside the image")
        span = img.width if axis == "x" else img.height
        prev, edges = None, []
        for i in range(span):
            px = img.getpixel((i, line) if axis == "x" else (line, i))
            if prev is not None and sum(abs(a - b) for a, b in zip(px, prev)) > args.edge_delta:
                edges.append(i)
            prev = px
        other = "row" if axis == "x" else "column"
        print(f"\nedges along {other} {line} ({len(edges)} found):")
        print("  positions:", ", ".join(map(str, edges[:60])) or "  (none)")
        if len(edges) > 1:
            gaps = [b - a for a, b in zip(edges, edges[1:]) if b - a > 1]
            common = Counter(gaps).most_common(8)
            print("  common gaps (px):", ", ".join(f"{g}x{n}" for g, n in common))
            print("  -> repeated gaps are your spacing scale; check them against 4/8pt.")
        did_something = True

    if not did_something:
        ap.print_help()
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
