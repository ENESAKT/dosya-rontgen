# DosyaRöntgen, single screen, direction B ("röntgen cabinet")

Files: `index.html` (interactive; dev toggle left of the frame; `?s=idle|scan|risky|clean` freezes a state for PNG export), `01-idle.png`, `02-scanning.png`, `03-done-risky.png`, `04-done-clean.png`.

## Palette (identical to `lib/app/ui.dart` class `C`)
paper F3F1EC, card FFF, ink 15222C, dim 5C6973, line DEDAD1, soft ECE9E2, film 0F1C26, film2 1A2C3A, bone CFE6EC, boneDim 8FA9B3,
scan E8A53A (beam, running tile, primary button), red B3301E/F8E5E0, amber A8700A/FAEFD3 (token kept, unused in demo files), calm 2B6A7F/DFEDF1 (not applicable).
One addition, already in `design/tek-ekran`: green 2F7A4B / E1F0E6 for "passed" (add to `C` as `ok`, `okBg`).
Fonts: system sans for text, Menlo mono (`mono()`) for numbers, file name, labels. No custom fonts.

## One state, one list
```
enum Phase { idle, scanning, done }
class ScanState { Phase phase; int step /*0..12 completed*/; int? sel; }
final checks = [ Check(short, title, explain, result(file)) ] x 12;   // result: ok | bad(reason) | na
tileState(i) = i < step ? result : (i == step && phase == scanning ? run : wait)
```
Everything (stage, 12 tiles, caption zone, report) is derived from `ScanState`; no other state.
Machine: idle --pick--> scanning(0) --every 700 ms step++--> scanning(12) --> done; done --"Başka dosya seç"--> idle; scanning --"Vazgeç"--> idle. Tapping a tile only sets `sel` (done only).

## Widget mapping
- Stage: `AnimatedContainer` (268 -> 68 px, 500 ms easeOut) with `Stack`; grid via `CustomPaint` (26 px lines, film-line colour) under a radial vignette. Beam: `AnimatedBuilder` + `Align`/`Positioned` line 2 px scan colour with `BoxShadow` and a 34 px `LinearGradient` trail; 1.5 s repeat-reverse over the 156 px document sheet. Sheet border turns red-tinted once any check has caught something.
- Tiles: `GridView.count(crossAxisCount: 4, mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio ~ 1.4)`, `shrinkWrap`, no scroll. Tile = `Material` + `InkWell` (disabled until done): number (mono 15 bold), short label (10.5 w600), 16 px glyph. Running tile: `AnimatedContainer` border scan + pulsing `BoxShadow` (1 s).
- Caption / sheet zone (one fixed-height-ish card under the grid): scanning = current check title + the last caught reason in red; done = selected tile's result, reason and plain explanation (`AnimatedSwitcher`). It is a normal in-flow card, not a `showModalBottomSheet`, so there is no navigation.
- Report card: `Container` with 5 px left border in severity colour, `Pill`, title, 3-4 sentences, "Parmak izi" `Lab` + mono short hash (first 4 + last 4 hex).
- Buttons: idle accent "Dosya seç"; scanning ghost "Vazgeç"; done ghost "Başka dosya seç".

## Timings
Step 700 ms; tile colour fade 250 ms; stage collapse 500 ms; beam sweep 1.5 s; run pulse 1 s. Full scan = 12 x 700 = 8.4 s.

## Copy rules
Never "güvenli". Clean headline pill: "Bu kontrollerde sorun bulunmadı". Not-applicable reason: "Bu dosya türü için gerekmiyor". Tile hover (desktop) = tap.
