# DosyaRöntgen single screen (design notes)

Files: `index.html` (interactive, fake timers; dev toggle left of the phone), `01-idle.png`, `02-scanning.png`, `03-done-risky.png`, `04-done-clean.png`.
Freeze a state for screenshots: `index.html?state=idle|scan|done&sc=risky|clean&step=5`.

## Colours (from `lib/app/ui.dart` class `C`)
paper F3F1EC, card FFFFFF, ink 15222C, dim 5C6973, line DEDAD1, soft ECE9E2, film 0F1C26, film2 1A2C3A, bone CFE6EC,
boneDim 8FA9B3, scan (accent, button, running row, scanner line) E8A53A, red B3301E / redBg F8E5E0, amber A8700A / amberBg FAEFD3, calm 2B6A7F / calmBg DFEDF1.
NEW (not in `C`): green 2F7A4B / greenBg E1F0E6 for "nothing found" (owner asked green); n/a grey-green 6F8F7C on DCE8E0.
Colour = state only: red caught, green passed, grey-green not applicable, amber accent = currently running.

## Fonts / spacing
System sans (as app); `mono` (Menlo) for file name, numbers, small caps labels (`Lab`). Page padding 20, radius 16 (cards, buttons 54 high), row radius 12.
Rows: 4 px vertical padding, number 18 px, icon 22 px, title 14 px/22, reason 12.5 px/17. Min row height about 30 px; 12 rows fit with the report card at 390x844.

## Flutter mapping
- Screen: `Scaffold` > `Column`; header `Row` (title + `Pill` "Cihazda çalışır").
- Idle: `Column` centred; film icon `Container`; `FilledButton` "Dosya seç" (scan colour) pinned at the bottom.
- File card: `Container(color: C.film)` + `Row` (thumb with `ClipRect` + `AnimatedBuilder` scanner line `Positioned`) + `Text` mono.
- Progress: `Lab` row + `LinearProgressIndicator(value: step/12)` (hidden in done).
- Report card: `Container` with left 5 px border colour by severity, `Pill`, `Text`, mono hash. Shown only when phase == done.
- List: ONE `ListView` of 12 `CheckRow(index, name, kind, reason)`, built from `kind(i)`; running row gets `C.scan` border + `CircularProgressIndicator(strokeWidth: 2.5)`; auto-scroll with `Scrollable.ensureVisible` on the current row.
- Footer: idle "Dosya seç", done "Başka dosya seç" (`OutlinedButton`).

## State machine
`idle` --pick--> `scanning(step n)`, n = number of finished checks 0..12 --(n == 12)--> `done` --again--> `idle`.
Row kind: i <= n -> result(i) in {ok, na, bad}; i == n+1 while scanning -> running; else waiting. Report severity: any bad -> red, else green (amber for medium findings, same card).

## Timings
Each check 700 ms (real engine: min 700 ms even if faster so the teacher can follow). Scanner line sweep 1.4 s ease-in-out alternate. Spinner 0.8 s linear. Progress bar 350 ms ease. Row highlight 200 ms.

## Copy rules
Never "güvenli". Clean card: "Bu kontrollerde sorun bulunmadı". N/A rows show a short "gerekmiyor" tag; legend line explains "Bu dosya türü için gerekmiyor".
