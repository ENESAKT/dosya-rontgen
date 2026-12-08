# DosyaRöntgen, single screen v2-B (coloured röntgen cabinet + results table)

Files: `index.html` (interactive; dev toggle risky/clean outside the frame; freeze with `?state=idle|scan|done&sc=risky|clean&step=N[&scroll=PX]`), `01-idle.png`, `02-scanning.png`, `03-done-risky.png`, `04-done-risky-table.png`, `05-done-clean.png`.
Base: `design/tek-ekran-b` (stage, beam, 4x3 tiles kept). Changes: tile label 12 px (2 lines allowed), group colours, amber warning state, caption card fills the space (group legend pinned to its bottom), done state = summary card + results table.

## Palette
App (`lib/app/ui.dart` class `C`): paper F3F1EC, card FFF, ink 15222C, dim 5C6973, line DEDAD1, soft ECE9E2, film 0F1C26, film2 1A2C3A, bone CFE6EC, boneDim 8FA9B3, scan E8A53A, filmLine 2D4454, red B3301E/F8E5E0, amber A8700A/FAEFD3, calm 2B6A7F/DFEDF1.
Not in `C` yet: green 2F7A4B/E1F0E6 (`ok`,`okBg`); amber text darkened to 8F5F06 for 4.5:1 on amber bg + amber border D9A436; four group colours below; row tints FDF4F1 (bad), FEF9EC (warn), FBFAF7 (group header).
State colours: green = Geçti, red = Takıldı, amber = Dikkat (warning), calm teal = Gerekmedi. Colour carries state only; the group colour is a 5 px top stripe on tiles, the number badge in the table and the group header.
Group colours: Ad hileleri (1-3) 3566A8 blue; Paket türü (4-7) 9A5B2E copper; Belge içeriği (8-11) 7A3F6B muted plum; Parmak izi (12) 4A5B66 graphite. No gradients except the beam glow in scan amber.
Fonts: system sans + Menlo mono, as in the app.

## State machine (one list drives all)
```
enum Phase { idle, scanning, done }
class ScanState { Phase phase; int step /*0..12 done*/; Set<int> open; }
class Row { int no; String name, label; int group /*1..4*/; Status status /*ok|bad|warn|na*/;
            String found, because, advice, shortReason; }
final rows = List<Row>.generate(12, ...);   // the ONLY data source
```
idle --pick--> scanning --step++ every 700 ms--> done; done --"Başka dosya seç"--> idle; scanning --"Vazgeç"--> idle.
Tile i = i<step ? rows[i].status : (i==step && scanning ? run : wait). Caption (scanning) = rows[step].name + last row with bad/warn: "N. kontrol takıldı/uyardı: shortReason". Table opens bad/warn rows by default (`open`), tap toggles any row.

## Flutter mapping
- Stage: same as B (`AnimatedContainer` 236 -> 64 px, `Stack`, grid `CustomPaint`, beam `AnimatedBuilder`); group ticks = `Row` of 4 `Expanded(flex: 3,4,4,1)` bars.
- Tiles: `GridView.count(4, 8/8, ratio ~1.18, shrinkWrap)`; tile = `ClipRRect` + `Stack` (5 px `ColoredBox` top stripe in group colour), number mono 15 bold, label 12 w650 maxLines 2.
- Caption: `Container` flex `Expanded`, legend `Wrap` pinned bottom (`Spacer`); left border 5 px amber/red when a flag exists.
- Done: `CustomScrollView` under the compact stage: `SliverToBoxAdapter` summary card (severity left border 6 px, `Pill`, headline, 3 sentences, count chips, "Parmak izi" `Lab` + mono hash), then table = per group a header + rows. Row = `InkWell` + `AnimatedSize` expansion (`ExpansionTile` without dividers also works). "Başka dosya seç" in a fixed bottom bar outside the scroll view.
- Chip = `Container` pill, 26 px, icon 13 px + label 12.5 w700; Takıldı chip is solid red with white text.

## Copy rules
Never "güvenli". Clean = "Kırmızı bayrak bulunamadı"; summary says what is not checked (no known-malware list). Takıldı/Dikkat rows: "Burada şu var / Bu yüzden takıldı (uyardı) / Ne yapmalı". Geçti/Gerekmedi rows: optional "Burada şu var" + "Neden geçti / Neden gerekmedi". Backtick text in the prototype = mono chip (`code`).
Timings: step 700 ms, tile fade 250 ms, stage collapse 500 ms, beam 1.5 s.
