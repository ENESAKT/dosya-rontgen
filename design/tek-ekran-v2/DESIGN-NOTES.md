# DosyaRöntgen single screen v2 (design notes)

Files: `index.html` (interactive; dev toggle left of the phone), `01-idle.png`, `02-scanning.png`, `03-done-risky.png`,
`04-done-risky-table.png` (scrolled), `05-done-clean.png`.
Freeze a state: `index.html?state=idle|scan|done&sc=risky|clean&step=N&scroll=PX`.

## Palette
From `lib/app/ui.dart` class `C`: paper F3F1EC, card FFFFFF, ink 15222C, dim 5C6973, line DEDAD1, soft ECE9E2, film 0F1C26,
film2 1A2C3A, bone CFE6EC, scan E8A53A (accent, button, beam), red B3301E / F8E5E0, amber A8700A / FAEFD3, calm 2B6A7F / DFEDF1.
NOT in `C`: green 2F7A4B / E1F0E6 (passed; same as v1); group colours g2 3F6FA3 (blue), g3 8A6A3D (bronze), g4 4A5A66 (slate).
Group g1 reuses calm 2B6A7F. Group colours only tint bands and row numbers, never states.
State chips: Geçti green, Takıldı red (solid), Uyarı amber, Gerekmedi calm teal, Sırada grey, Bakılıyor amber.

## Layout
Fixed `film` header band (brand + "Cihazda çalışır"), ONE scrolling body, fixed footer only in idle.
Body (scanning/done): file card (beam) > progress (scanning) or summary card (done) > table of 4 group cards.
Group card = coloured band (name, "Kontrol a–b", in done "N takıldı") + rows. Row: № · Kontrol · chip · chevron.
Caught/warning rows are open by default with the explanation block; passed / not-needed rows open on tap ("Neden geçti / gerekmedi").

## Flutter mapping
- `Scaffold` > `Column`: header `Container(color: C.film)`, `Expanded(SingleChildScrollView/ListView)`, idle `FilledButton`.
- File card: `ClipRRect` + `Stack`; beam = `AnimatedBuilder` `Positioned` (56 px gradient + 2 px `C.scan` edge), 1.6 s ease-in-out reverse repeat.
- Summary: `Card` with severity-coloured top `Container`, `Text`, hash `Container`, `OutlinedButton`.
- Group: `ClipRRect` `Column`; row: `InkWell` + `Row`; explanation: `AnimatedSize` + `Column` of `RichText`.
- Chip: `Container(radius 99)` with 12 px icon + label.

## State machine
`idle` --pick--> `scanning(n)` (n = finished checks 0..12, 700 ms each) --n==12--> `done` --again--> `idle`.
ONE list of 12 items: `{no, name, group, status (ok|bad|warn|na), found, because, advice, why}`.
Row kind: done -> status; no <= n -> status; no == n+1 -> running; else waiting. Summary: any bad -> red, else green
(warn alone -> amber); counts come from the list. Engine Finding.evidence/reason fill `found`/`because`.

## Copy rules
Never "güvenli"; clean title is "Kırmızı bayrak bulunamadı". Block format: "Burada şu var / Bu yüzden takıldı / Ne yapmalı" (warn rows reuse it).
Check 1 example uses first bytes `PK` (APK = ZIP), not `MZ`, to match the risky scenario.
