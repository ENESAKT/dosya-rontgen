---
name: design-to-code
description: Use when porting a design into a real codebase and the result must look identical to the reference — a Claude Design (claude.ai/design) screen, a chat/artifact design, a Figma frame, or a reference screenshot. Enforces spec extraction before coding and a render→screenshot→compare→fix loop until the pixel diff is closed. Trigger on "make it look exactly like this", "this doesn't match the design", "port this design", "pixel perfect", "convert the artifact to code".
---

# Design → Code, without the drift

The reason a design "doesn't come out the same" is almost never talent — it is that
the design was read once by eye, translated from memory, and never verified against
the original. This skill removes both failure modes: **extract exact values before
writing code**, then **prove the result matches by rendering and comparing**.

Never skip straight to writing components. Never declare it done without a screenshot
comparison.

## Step 1 — Get the real source, not a picture of it

Fidelity is decided here. Rank the source by how exact it is and always take the
highest available rung:

| Source | Do this | Fidelity |
|---|---|---|
| Approved HTML design (`design/`, with PNG exports next to it) | The approved HTML is the source of truth. Read its CSS and tokens; compare against the PNG of the same screen. | Exact |
| claude.ai/design project | Export or read the HTML/CSS source. | Exact |
| Claude artifact (HTML/React) | Fetch the source with WebFetch on the `claude.ai/code/artifact/{uuid}` URL, or ask for the raw code. **Read the actual CSS/Tailwind classes.** | Exact |
| Figma / design file | Pull the frame's inspect values (fills, type styles, auto-layout gaps, radii, effects). | Exact |
| Screenshot only | Measure against the image — see Step 2. Say out loud that values are measured, not authoritative. | Approximate |

If a design exists as both an artifact and a screenshot, use the artifact. Reading
code beats reading pixels every time.

## Step 2 — Write the spec table before any component

Produce this table and show it before writing code. If a value is guessed rather than
read from source, mark it `(est.)`.

- **Color** — every distinct fill/text/border/ring as hex or the exact token name.
  Include hover, focus, disabled, and dark-mode variants.
- **Type** — family, weight, size, line-height, letter-spacing, per text role.
  Weight and line-height are the two most commonly lost values.
- **Spacing** — real px/rem for padding, gaps, and margins. Look for the underlying
  rhythm (4/8pt) and note where the design deliberately breaks it.
- **Shape** — border radius per element, border width, shadow (full CSS value).
- **Layout** — container max-width, column counts, gaps, and the breakpoints where
  they change.
- **Assets** — icon set and icon size, image aspect ratios.

For a screenshot-only source, measure instead of guessing: crop regions and read
colors programmatically rather than naming them by eye.

```bash
python3 .claude/skills/design-to-code/scripts/inspect_image.py ref.png --palette
```

## Step 3 — Map onto the project's system, don't bolt on

This is where a technically-correct port still looks wrong. Before writing:

1. Read the project's existing tokens — `tailwind.config.*`, `globals.css` CSS
   variables, theme provider, or the `design-system` skill's token layers.
2. For each spec value, decide: **existing token**, **new token**, or **one-off**.
   Prefer existing; add tokens rather than sprinkling arbitrary values.
3. Reuse the project's real components (Flutter: the app's own widgets and `ThemeData`).
   A hand-rolled button that looks right today drifts tomorrow.
4. Only then write markup.

State the mapping decisions briefly. Silent one-off values are the seed of future drift.

## Step 4 — Render and compare. This is not optional.

Screenshot the built UI at the **same viewport** as the reference, then diff.

```bash
# 1. shoot the implementation (starts the dev server if you pass --server)
python3 .claude/skills/design-to-code/scripts/shoot.py \
  http://localhost:3000/pricing --out impl.png --width 1440

# 2. diff against the reference
python3 .claude/skills/design-to-code/scripts/compare.py \
  ref.png impl.png --out diff/
```

`compare.py` writes a side-by-side, a highlighted difference map, and a numeric diff
percentage. **Read the numeric result and band table first.** Open an image only for a failing
band, and only a cropped region (the number says whether you are done; a crop shows what to fix).
Prefer page/error text over screenshots. Max 3 rounds per screen × state, then stop and escalate
with the diff.

**Flutter:** run the app in debug on an emulator at the reference's device size, capture the screen (`flutter screenshot -o impl.png`), then run the same `compare.py` with looser limits: `--threshold 1.0 --band-threshold 2.5` (web: the defaults 0.5 / 1.5).

For anything more involved than a screenshot (interaction states, scrolling, multi-step
flows), drive the app by hand or with Playwright.

## Step 5 — Close the diff, then check what screenshots miss

Loop Step 4 (3 rounds max per screen × state) until the numbers pass. Work top-down: layout and sizing first,
then spacing, then color and type detail. Do not fix a 2px radius while the container
width is still wrong.

Drift hides in these — check each explicitly before claiming a match:

- Font **weight** and **line-height** (the classic pair; a heading at 600 vs 700 reads
  as "close but off")
- Letter-spacing on display type
- Border radius consistency across sibling elements
- Shadow spread/opacity — usually too heavy in the port
- Exact color, not the nearest Tailwind step (`slate-600` vs the design's actual hex)
- Icon size and optical alignment against adjacent text
- Hover / focus-visible / active / disabled states
- Dark mode, if the project has it
- Every breakpoint the spec named, not just desktop

## Reporting

Report honestly: final diff percentage, what still differs and why, and any value
marked `(est.)`. "Matches the design" without a comparison run is a claim, not a result.
If something in the design cannot be reproduced (a font you do not have a license for,
an effect the stack does not support), say so and name the substitution.

## Related skills

`ui-ux-pro-max` for design decisions · `frontend-design` for aesthetic direction ·
`design-system` for token architecture.
