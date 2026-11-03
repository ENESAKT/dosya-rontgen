#!/usr/bin/env python3
"""Compare a reference design image against an implementation screenshot.

Writes three images plus a numeric verdict, so "does it match?" stops being a
matter of opinion.

Run with the skills venv:
    python3 compare.py --help

Example:
    compare.py ref.png impl.png --out diff/

Outputs in --out:
    side-by-side.png   reference | implementation, aligned
    heatmap.png        implementation dimmed, differing pixels burned in red
    overlay.png        50/50 blend — reveals offsets and size mismatches
Exit code is 0 when the diff is at or under --threshold, 1 otherwise.
"""

import argparse
import sys
from pathlib import Path

try:
    from PIL import Image, ImageChops, ImageDraw
except ImportError:
    sys.exit(
        "error: Pillow is not installed in this interpreter.\n"
        "Install with: pip3 install Pillow"
    )


def load(path: str) -> "Image.Image":
    p = Path(path).expanduser()
    if not p.exists():
        sys.exit(f"error: no such image: {p}")
    return Image.open(p).convert("RGB")


def normalize(ref: "Image.Image", impl: "Image.Image"):
    """Scale impl to ref's width, then pad both to a common height."""
    notes = []
    if impl.width != ref.width:
        notes.append(f"width differs ({impl.width} vs {ref.width}) — impl scaled to match")
        h = max(1, round(impl.height * ref.width / impl.width))
        impl = impl.resize((ref.width, h), Image.LANCZOS)
    if impl.height != ref.height:
        notes.append(f"height differs ({impl.height} vs {ref.height}) — shorter one padded")
        h = max(ref.height, impl.height)
        for name in ("ref", "impl"):
            img = ref if name == "ref" else impl
            if img.height < h:
                canvas = Image.new("RGB", (ref.width, h), (255, 0, 255))
                canvas.paste(img, (0, 0))
                if name == "ref":
                    ref = canvas
                else:
                    impl = canvas
    return ref, impl, notes


def band_report(diff_mask, height, bands=10):
    """Where in the page does the difference live?"""
    rows = []
    step = max(1, height // bands)
    for top in range(0, height, step):
        box = (0, top, diff_mask.width, min(top + step, height))
        region = diff_mask.crop(box)
        hist = region.histogram()
        differing = sum(hist[1:])
        total = region.width * region.height
        rows.append((top, min(top + step, height), 100.0 * differing / total if total else 0.0))
    return rows


def main() -> int:
    ap = argparse.ArgumentParser(
        description="Pixel-diff a design reference against an implementation screenshot.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=__doc__,
    )
    ap.add_argument("reference", help="the design / reference image")
    ap.add_argument("implementation", help="screenshot of the built UI")
    ap.add_argument("--out", "-o", default="diff", help="output directory (default: diff/)")
    ap.add_argument(
        "--tolerance", type=int, default=12,
        help="per-channel value a pixel may differ by before it counts (default: 12, "
             "absorbs antialiasing and font rendering)",
    )
    ap.add_argument(
        "--threshold", type=float, default=0.5,
        help="max %% differing pixels overall still considered a match (default: 0.5)",
    )
    ap.add_argument(
        "--band-threshold", type=float, default=1.5,
        help="max %% differing pixels in any single horizontal band (default: 1.5). Catches a "
             "wrong heading weight or button color that a whole-page average would dilute away.",
    )
    args = ap.parse_args()

    ref = load(args.reference)
    impl = load(args.implementation)
    ref, impl, notes = normalize(ref, impl)

    outdir = Path(args.out).expanduser()
    outdir.mkdir(parents=True, exist_ok=True)

    # --- difference mask -------------------------------------------------
    diff = ImageChops.difference(ref, impl).convert("L")
    mask = diff.point(lambda v: 255 if v > args.tolerance else 0, mode="1")
    hist = mask.histogram()
    differing = hist[-1] if len(hist) == 2 else sum(hist[1:])
    total = ref.width * ref.height
    pct = 100.0 * differing / total if total else 0.0

    # --- heatmap ---------------------------------------------------------
    heat = Image.blend(impl, Image.new("RGB", impl.size, (255, 255, 255)), 0.55)
    heat.paste(Image.new("RGB", impl.size, (255, 40, 40)), (0, 0), mask)
    heat.save(outdir / "heatmap.png")

    # --- side by side ----------------------------------------------------
    gap = 24
    sbs = Image.new("RGB", (ref.width * 2 + gap, ref.height + 34), (250, 250, 250))
    sbs.paste(ref, (0, 34))
    sbs.paste(impl, (ref.width + gap, 34))
    d = ImageDraw.Draw(sbs)
    d.text((8, 12), "REFERENCE", fill=(20, 20, 20))
    d.text((ref.width + gap + 8, 12), "IMPLEMENTATION", fill=(20, 20, 20))
    sbs.save(outdir / "side-by-side.png")

    # --- overlay ---------------------------------------------------------
    Image.blend(ref, impl, 0.5).save(outdir / "overlay.png")

    # --- report ----------------------------------------------------------
    for n in notes:
        print(f"note: {n}")
    print(f"\ncompared {ref.width}x{ref.height}, tolerance +/-{args.tolerance}/channel")
    print(f"differing pixels: {differing:,} / {total:,}  =  {pct:.2f}%")
    print(f"\nwrote {outdir}/side-by-side.png, heatmap.png, overlay.png")
    print("\nper-band difference (top -> bottom):")
    bands = band_report(mask, ref.height)
    hot = []
    for top, bottom, band_pct in bands:
        bar = "#" * min(40, int(band_pct / 2.5))
        flag = ""
        if band_pct > args.band_threshold:
            flag = "  <-- LOOK HERE"
            hot.append((top, bottom, band_pct))
        print(f"  y {top:>6}-{bottom:<6} {band_pct:6.2f}%  {bar}{flag}")

    if pct <= args.threshold and not hot:
        print(f"\nMATCH — {pct:.2f}% <= threshold {args.threshold}%, no band over "
              f"{args.band_threshold}%")
        print("Still read heatmap.png: a low score can hide a wrong font weight or color.")
        return 0

    if hot and pct <= args.threshold:
        print(f"\nMISMATCH — overall {pct:.2f}% is low, but {len(hot)} band(s) exceed "
              f"{args.band_threshold}%.")
        print("A localized defect (wrong font weight, radius, or accent color) is hiding "
              "inside an otherwise-correct page. Crop to the flagged band and compare again.")
    else:
        print(f"\nMISMATCH — {pct:.2f}% > threshold {args.threshold}%")
    print("Open heatmap.png and fix the largest bands first (layout before detail).")
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
