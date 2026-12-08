# DosyaRöntgen single screen v2-c: colour-coded timeline -> results table

Files: `index.html` (interactive; dev toggle risky/clean left of the phone on wide windows), PNGs 01-05.
Freeze: `?state=idle|scan|done&sc=risky|clean&step=N` (+ `&scroll=expl|px`, `&open=2,3` for done).

## Palette
App (`lib/app/ui.dart` `C`): paper F3F1EC, ink 15222C, dim 5C6973, line DEDAD1, soft ECE9E2, film 0F1C26, film2 1A2C3A,
bone CFE6EC, boneDim 8FA9B3, scan E8A53A (button, beam), red B3301E/F8E5E0, amber A8700A/FAEFD3, calm 2B6A7F/DFEDF1.
NOT in the app (new): green 2F7A4B / greenBg E1F0E6 (passed); group colours (identity only, never state):
Ad hileleri 2E62A8 (blue), Paket türü 94385F (berry), Belge içeriği 8A5A22 (brown), Parmak izi 4A4540 (graphite).
State colour: green passed, red caught, amber warning, teal "gerekmedi". Group colour appears only on badge/legend/running ring.

## Fonts
System sans + Menlo mono (as app). No custom fonts.

## Row model (ONE list of 12 drives everything)
`{no, name, group, status: ok|bad|warn|na, short, found, because, advice, why}`
`short` = one line under the name while scanning; `found/because/advice` = the three lines of the explanation block (bad/warn);
`why` = "Neden geçti / gerekmedi" text shown on tap.

## State machine
`idle --pick--> scanning(n) --n==12 (+700 ms)--> done --again--> idle`, n = finished checks 0..12.
Row at scan time: i<=n -> status; i==n+1 -> running; else waiting. Strictly 1..12, 700 ms per check.
Severity: any bad -> red card, else any warn -> amber card, else green card ("Kırmızı bayrak bulunamadı").

## Flutter mapping
- Screen: `Scaffold` > `Column`: header `Row`, file card, `Expanded` scroll area, bottom button.
- File card: `Container(C.film)`; thumb `ClipRect` + `AnimatedBuilder` beam `Positioned`; `LinearProgressIndicator`.
- Scanning: `ListView` of `TimelineRow` built from the list; rail = `Stack` with 3 px `Container` + 26 px node `Container`
  (waiting: border; running: `CircularProgressIndicator(strokeWidth 2.5)` + pulse `ScaleTransition`; done: filled circle + `Icon`).
  Badge = 34 px `Container(radius 10)` + `CustomPainter`/SVG line icon. Auto-scroll with `Scrollable.ensureVisible`.
- Done: one `ListView`: summary card (left 6 px border by severity), then results table = `Column` of `ResultRow`
  (24/flex/chip/chevron `Row`) + `AnimatedSize` explanation block (always open when bad/warn, toggled by tap otherwise).
- Footer: idle `FilledButton` "Dosya seç" (scan colour), done `OutlinedButton` "Başka dosya seç".

## Copy rules
Never "güvenli". Explanation block labels: "Burada şu var / Bu yüzden takıldı / Ne yapmalı" (amber rows reuse them).
Passed/n-a rows: "Neden geçti / Neden gerekmedi". Not-applicable = "Bu dosya türü için gerekmiyor".
