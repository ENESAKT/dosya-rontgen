# DosyaRöntgen FINAL single screen (v2-c timeline -> results table, v3 result clarity)

Files: `index.html` (interactive; dev toggle risky/clean on wide windows), PNGs 01, 01b, 02, 03, 04, 04b, 05, 05b (390x844).
Freeze: `?state=idle|scan|done&sc=risky|clean&step=N` (+ `&scroll=expl|px`, `&sheet=1` opens the samples sheet).
Only one screen exists: no tabs, history, settings.

## Palette
App (`lib/app/ui.dart` `C`): paper F3F1EC, ink 15222C, dim 5C6973, line DEDAD1, soft ECE9E2, film 0F1C26, film2 1A2C3A,
bone CFE6EC, boneDim 8FA9B3, scan E8A53A (button, beam), red B3301E/F8E5E0, amber A8700A/FAEFD3, calm 2B6A7F/DFEDF1.
ADD to the app palette: green 2F7A4B / greenBg E1F0E6 (passed, clean band) and the 4 group colours (identity only, never state):
Ad hileleri 2E62A8, Paket türü 94385F, Belge içeriği 8A5A22, Parmak izi 4A4540.
State colour: green passed, red caught, amber "Dikkat", teal "Gerekmedi". Zero count box = soft ECE9E2 + grey text 8A949B.
Fonts: system sans + Menlo mono.

## Checks (order, group, icon follows the number)
Ad hileleri (1-3): 1 Çift uzantı var mı, 2 Görünmez ad karakterleri, 3 Uzantı içerikle uyuşuyor mu.
Paket türü (4-7): 4 ZIP / APK / Office ayrımı, 5 ZIP bombası belirtisi, 6 Zip Slip (tehlikeli yol), 7 APK izinleri.
Belge içeriği (8-11): 8 Office makroları, 9 Office dış bağlantıları ve nesneleri, 10 PDF'de JavaScript ve eylemler, 11 HTML / SVG etkin içerik.
Parmak izi (12): 12 SHA-256 parmak izi.

## Row model (ONE list of 12 drives scanning and table)
`{no, name, group, status: ok|bad|warn|na, short, found, because, advice, why}`
`short` = line under the name while scanning; `found/because/advice` = the 3-line block for bad/warn;
`why` = one sentence for ok ("Neden geçti") and na ("Neden gerekmedi"). Every row shows its block always (no tap, no chevron).
Table row: `№ | badge + name | chip` then the block below. Chip texts: Geçti, Takıldı, Dikkat, Gerekmedi.

## State machine
`idle --Dosya seç / sample tap--> scanning(n) --n==12 (+700 ms)--> done --Başka dosya seç--> idle`, n = finished checks 0..12.
Row at scan time: i<=n status, i==n+1 running, else waiting. Strictly 1..12, 700 ms per check.
Sheet: `idle --Örnek dosyayla dene--> sheet --tap--> scanning` (scrim tap closes).
Severity: any bad -> red band "Bu dosyayı açma"; no bad -> green band "Kırmızı bayrak bulunamadı"
(a warn-only result would be an amber band; not drawn, same layout).
Scenarios: risky "01-rapor.pdf" (APK renamed .pdf): bad 3,4; warn 7; na 8-11; ok 1,2,5,6,12. Clean "temiz-rapor.pdf": ok 1,2,3,10,12; na 4-9,11.
Prototype only: sheet files reuse these two scenarios (names in `assets/demo-samples/_manifest.json`; `expect: bulunamadi` -> clean, else risky).

## Result card (top of done scroll)
Coloured band (icon circle, title, "12 kontrolden N'sinde takıldı" / "12 kontrolden hiçbirinde takılmadı") ->
4 count boxes Takıldı / Dikkat / Geçti / Gerekmedi (0 = grey) -> "Neden?" 2 bullets -> one "Ne yapmalı" line ->
"Parmak izi · SHA-256" + hash + small "dosyanın kimliği". "Başka dosya seç" is the fixed footer button.
Risky advice: "Açma, kurma. Kimden geldiğini bilmiyorsan sil." Clean advice: "Bu bir virüs taraması değil. Tanımadığın biri gönderdiyse yine dikkatli ol."

## Flutter mapping
- `Scaffold` > `Column`: header `Row`, file card, `Expanded` scroll area, bottom footer.
- File card: `Container(C.film)`; thumb `ClipRect` + beam `Positioned` animation; `LinearProgressIndicator`.
- Scanning: `ListView` of `TimelineRow` from the list; rail = 3 px `Container` + 26 px node; running = `CircularProgressIndicator(strokeWidth 2.5)` + pulse `ScaleTransition`;
  auto-scroll `Scrollable.ensureVisible`.
- Done: one `ListView`: `ResultCard` (band `Container`, `Row` of 4 `CountBox`, bullets, advice, hash) then `ResultsTable` = `Column` of `ResultRow`
  (no/badge+name/chip `Row` + always-visible explanation `Container`; bad/warn tinted with 5 px left border).
- Idle footer: `FilledButton` "Dosya seç" + `TextButton` "Örnek dosyayla dene" -> `showModalBottomSheet` with a `ListView` of demo files.
- Done footer: `OutlinedButton` "Başka dosya seç".

## Copy rules
Never "güvenli". Labels: "Burada şu var / Bu yüzden takıldı / Ne yapmalı" (bad and Dikkat rows), "Neden geçti:", "Neden gerekmedi:" (one short sentence).
Warning label is "Dikkat" everywhere. Idle note: "Dosya telefonundan çıkmaz. Antivirüs değildir."

## Neden gerekmedi (fixed, 4-11; 10 is the risky-scenario wording)
4 Paket ayrımı yalnızca ZIP tabanlı dosyalar için yapılır. Bu dosya ZIP değil.
5 ZIP bombası yalnızca sıkıştırılmış paketlerde olur. Bu dosya paket değil.
6 Tehlikeli yol yalnızca paketin içindeki dosya adlarında olur. Bu dosya paket değil.
7 İzin listesi yalnızca telefon uygulamalarında (APK) olur. Bu dosya APK değil.
8 Makro yalnızca Word, Excel ve PowerPoint dosyalarında olur. Bu dosya onlardan biri değil.
9 Dış bağlantı ve gömülü nesne yalnızca Word, Excel ve PowerPoint dosyalarında aranır. Bu dosya onlardan biri değil.
10 Adı PDF ama içi PDF değil (3. kontrol). İçi PDF olmayan dosyada PDF eylemi olamaz. (Clean PDF: check 10 runs and passes.)
11 Bu kontrol yalnızca web sayfaları (HTML) ve SVG resimleri içindir. Bu dosya onlardan biri değil.
(1-3 and 12 always run; they are never "gerekmedi".)

## Neden geçti (one per check)
1 Adda yalnızca bir uzantı var (.pdf); ikinci bir uzantı saklanmamış.
2 Adda yönü çeviren ya da boşluk gibi görünen gizli karakter yok.
3 Ad .pdf diyor; ilk baytlar %PDF. İkisi uyuşuyor.
4 Paketin türü açıkça ayırt edildi ve beklenen türle uyuşuyor.
5 Sıkıştırma oranı normal (1:3); paket şişirilmemiş.
6 Paket içindeki hiçbir dosya yolu dışarı çıkmıyor (../ yok).
7 İstenen izinler uygulamanın işine uygun; tehlikeli izin yok.
8 Dosyada makro bulunmadı.
9 Dosyada dış bağlantı ya da gömülü nesne bulunmadı.
10 Belgede /JavaScript ya da /OpenAction bulunmadı.
11 Sayfada çalışan betik ya da etkin içerik bulunmadı.
12 Parmak izi hesaplandı. Aynı dosya hep aynı izi verir.
