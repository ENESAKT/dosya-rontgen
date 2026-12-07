# Dosya Röntgeni sunum örnekleri

`dosyalar/` klasöründe her yöntem için bir örnek var. Derste dosyaları iOS simülatöründeki Dosyalar uygulamasından DosyaRöntgen’e gönder. Arşivleri çıkarmadan tara. 03 numaralı dosyanın gerçek adında `U+202E` var. Tablodaki `[U+202E]` yalnızca karakterin yerini gösterir.

| No | Yöntem | Dosya | Beklenen karar | Uygulamada görünen bulgu başlığı | Sunumda ne söylenir |
|---|---|---|---|---|---|
| 01 | Uzantı ile içerik uyuşmuyor | `01-rapor.pdf` | Kırmızı bayrak | Uzantı ile gerçek tür uyuşmuyor | Dosya adı PDF diyor, başlangıç baytları Windows programı biçimini gösteriyor. |
| 02 | Çift uzantı | `02-fatura.pdf.exe` | Kırmızı bayrak | Çift uzantı | Sondaki `.exe`, `.pdf` bölümünün verdiği belge izlenimini bozuyor. |
| 03 | Görünmez ad karakterleri | `03-March 25 [U+202E]fdp.exe` | Kırmızı bayrak | Dosya adında yön değiştirme hilesi (RTLO) | Motor, dosya adının ekrandaki sırasını değiştirebilen görünmez karakteri koduyla gösteriyor. |
| 04 | ZIP, APK ve Office ayrımı | `04-kargo.pdf` | Kırmızı bayrak | Uzantı ile gerçek tür uyuşmuyor | ZIP başlığına sahip bu dosya, iç kayıtları sayesinde Android paketi olarak tanınıyor. |
| 05 | APK izinleri | `05-izinler.apk` | Kırmızı bayrak | Tehlikeli izin birleşimi | Tarama, SMS gönderme, erişilebilirlik ve paket kurma izinlerinin birlikte bildirildiğini gösteriyor. |
| 06 | ZIP bombası belirtisi | `06-oran.zip` | Kırmızı bayrak | Zip bombası belirtisi | Yalnızca 64 KiB sıfır içeren örneğin yaklaşık 338:1 oranı eşik değerini aşıyor. |
| 07 | Zip Slip: tehlikeli yol | `07-arsiv-yolu.zip` | Kırmızı bayrak | Zip Slip: tehlikeli yol | Arşiv dizinindeki `../marker.txt` yolu üst klasörü işaret ediyor. |
| 08 | Diğer arşiv uyarıları | `08-arsiv-uyarilari.zip` | Kırmızı bayrak | Sembolik bağ girdisi · Arşiv içinde çift uzantılı dosya · Şifreli girdiler var · Arşiv içinde çalıştırılabilir dosya | Motor dört işareti gösteriyor ve çift uzantı genel kararı kırmızıya çıkarıyor. |
| 09 | Office makroları | `09-makro.docm` | Kırmızı bayrak | Belgede makro (VBA) var | Word paketindeki `vbaProject.bin` kaydı, bu örnekte yalnızca bir başlık taşısa da makro işaretini tetikliyor. |
| 10 | Office dış bağlantıları ve nesneler | `10-dis-kaynak.docx` | Kırmızı bayrak | Gömülü OLE nesnesi · Uzak şablon enjeksiyonu · Dış kaynağa bağlantı | Motor dış kaynak işaretlerini ve gömülü nesnenin biçim imzasını ayrı ayrı gösteriyor. |
| 11 | PDF’de JavaScript ve eylemler | `11-pdf-eylemleri.pdf` | Kırmızı bayrak | PDF açılır açılmaz kod çalıştırıyor | Bu başlık, motorun yorum satırında JavaScript ve açılış eylemi işaretlerini birlikte bulmasıyla çıkıyor. |
| 12 | PDF ekleri ve dış bağlantılar | `12-pdf-ekleri.pdf` | Dikkat | PDF içine dosya gömülü · PDF içinde web bağlantısı eylemi | Motor ek ve web bağlantısı işaretlerini ayrı bulgular olarak gösteriyor. |
| 13 | HTML ve SVG etkin içeriği | `13-etkin-icerik.html` | Kırmızı bayrak | HTML kaçakçılığı (HTML smuggling) belirtisi · SVG görseli kod içeriyor · Otomatik yönlendirme | Tek bir HTML yorumunda indirme, SVG betiği ve yönlendirme işaretlerinin üçü de görülebiliyor. |
| 14 | SHA-256 parmak izi | `14-parmak-izi.txt` | Bulunamadı | Bulgu yok · SHA-256 parmak izi | İçeriğin parmak izini ekrandan okuyup aşağıdaki referans değerle karşılaştırıyoruz. |
| 15 | Bulgudan sonuca | `15-notlar.txt` | Bulunamadı | Bulgu yok · Kırmızı bayrak bulunamadı | Motor bu dosyada kurallarına uyan bir uyarı işareti bulmadığı için sonuç ekranı bu kararı gösteriyor. |

14 numaralı dosyanın SHA-256 referans değeri, `shasum -a 256` ile de doğrulandı.

```text
2f1073b278c1c577df8892f232a2e7fb5b21fc14dec5b07502bfae02fcf3947b
```

04, ZIP başlığına rağmen APK olarak tanınan sunum örneğini gösterir. Word ayrımını 09 ve 10 gösterir. 10, eski Office biçiminin imzasını Word içine gömülü nesnede gösterir. 12’deki `PDF şifreli` başlığı motor çıktısında bilgi düzeyindedir ve uygulamanın bulgu listesinde gösterilmez. PDF ve HTML yorumları ile Office paketindeki ilişki yorumları yalnızca tarama işaretleri taşır.

Depo kökünden yeniden üretim ve doğrulama:

```sh
python3 samples/sunum-15/make_sunum15.py
dart run tool/demo.dart -v samples/sunum-15/dosyalar
```
