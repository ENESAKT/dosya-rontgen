# DosyaRöntgen - single screen, direction C (step card + progress rail)

Files: `index.html` (interactive; dev toggle left of the frame switches risky/clean file; `?s=idle|scan3|risky|clean` freezes a state for PNGs), `01-idle.png`, `02-scanning.png` (step 3 running, check 1 already red), `03-done-risky.png`, `04-done-clean.png`.

## Palette / type / radii (from `lib/app/ui.dart`)
paper F3F1EC, card FFFFFF, ink 15222C, dim 5C6973, line DEDAD1, soft ECE9E2, film 0F1C26 / film2 1A2C3A, bone CFE6EC, scan (accent, button, spinner) E8A53A, red B3301E / F8E5E0, calm 2B6A7F / DFEDF1.
Added only for state: green 2F7A4B / E1F0E6 (same as the approved tek-ekran), "not needed" segment B9CCC3. Amber stays reserved for medium severity in the report pill.
Fonts: system sans for text, Menlo mono for the step number, file name, labels, fingerprint. Radii: card 20, result block 14, file header 16, button 16, chips 99, rail segment 3.

## Flutter mapping
- One `List<Check>` of 12 (`name`, `what`, `okText`) plus `List<Outcome>` (`ok|bad|na`, `reason`) from the engine. One state object drives everything.
- State: `Idle -> Scanning(n) -> Done(view)`. `Scanning.n` = index being checked (0..11); results `0..n-1` are final. `Done.view` = `null` (report) or a check index (reopened card).
- Center: `AnimatedSwitcher(duration: 340ms, transitionBuilder: SlideTransition from Offset(0.15,0) + FadeTransition)` keyed by `(mode, n/view)`. Reopening a card from the rail uses reverse direction when going to an earlier index. (A `PageView` with `NeverScrollableScrollPhysics` works equally well.)
- Rail: `Row` of 12 `Expanded` + `GestureDetector` (30 px tap height, 6 px bar, 4 px gap). Segment colour = outcome; running segment fills `scan` over 900 ms (`TweenAnimationBuilder`); selected one grows to 12 px with an ink outline. Disabled until finished.
- File header: film container, `CustomPaint`/`AnimatedPositioned` scan line (1.2 s ping-pong) only while Scanning.
- Report card: severity `Pill`, 3-4 sentences, `Wrap` of red chips (call `view = i`), fingerprint row (shortened SHA-256, first 4 + last 4 hex).

## Timings
Per check 900 ms: spinner 550 ms, result appears (in place), 350 ms later the next card slides in (340 ms). Total about 11 s. Reopening a card: instant result, 340 ms slide.

## Copy rules kept
Never "güvenli"; clean report headline "Bu kontrollerde sorun bulunmadı". Not-applicable checks say "Bu dosya türü için gerekmiyor" in calm blue-grey. Result texts are one line.
