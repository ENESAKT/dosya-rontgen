# DosyaRöntgen — ekran listesi (E115)

Her ekran `ekran.html#<id>` adresindedir; PNG dosyaları `ekranlar/<sıra>-<id>.png`.

| # | id | Ekran | Amaç | Ana eylemler | Gösterilen veri | Flutter notları |
|---|---|---|---|---|---|---|
| 01 | `splash` | Açılış | Yalnızca marka; 2 sn sonra karşılama. | Dokun: karşılama | Ad, slogan | Native splash (flutter_native_splash) + ilk kare; SharedPreferences ile "ilk açılış" bayrağı |
| 02 | `onb1` | Karşılama 1/3 | Ana fikir: ad ile içerik karşılaştırması. | Devam, Atla | Örnek kargo-bilgisi.pdf, 50 4B 03 04 | PageView + 3 sayfa; illüstrasyon CustomPaint/Container |
| 03 | `onb2` | Karşılama 2/3 | Gizlilik sözü. | Devam, Atla | Çevrimdışı rozeti | Aynı PageView |
| 04 | `onb3` | Karşılama 3/3 | İki giriş yolunu tanıtır. | Başla | Seç / Paylaş kartları | Aynı PageView; son sayfada FilledButton |
| 05 | `izin` | İzin açıklaması | Sistem diyaloğundan önce neden izin istenmediğini ve veri yolunu anlatır (mağaza zorunlu ekranı). | Anladım, başla | 3 adımlı veri yolu | İzin yok; file_picker + receive_sharing_intent. Android manifest: READ_EXTERNAL_STORAGE EKLENMEZ |
| 06 | `home` | Ana ekran | Dosya seç, paylaşma yolu, son taramalar. | Dosya seç; Adım adım göster; Tümü; Örnek dosyalarla dene; sekmeler | 3 son tarama, rozet | file_picker (FileType.any); ListView; BottomNavigationBar; receive_sharing_intent dinleyicisi ana ekranı atlar |
| 07 | `home-bos` | Ana ekran (boş durum) | İlk açılışta tarama geçmişi yok. | Dosya seç; Örnekle dene | Boş illüstrasyon | Aynı sayfa, history.isEmpty dalı |
| 08 | `paylas` | Paylaş menüsünden gönder | Paylaşım yolunu iki platform için gösterir. | Geri | Mock paylaş sayfası | Android: intent-filter SEND/VIEW; iOS: Share Extension + App Group (receive_sharing_intent) |
| 09 | `scanning` | Tarama sürüyor | Hızlı, çevrimdışı tarama ilerlemesi. | Vazgeç; (tasarımda 4 sn sonra sonuca geçer) | Dosya adı/boyutu, 5 adım, %72 | Isolate.run + Stream<ScanProgress>; LinearProgressIndicator; iptal = isolate kill |
| 10 | `sonuc` | Sonuç: Kırmızı bayrak | Ürünün kalbi: karar bandı, ad/içerik karşılaştırması, en önemli 3 neden. | Neden satırı -> kanıt sayfası; Tüm bulgular; Parmak izi | Karar, 3 bulgu, ilk 4 bayt | Karar bandı: Container + Icon; karşılaştırma: Row; neden satırları ListTile; kanıt BottomSheet (showModalBottomSheet, isScrollControlled) |
| 11 | `bulgular` | Tüm bulgular ve ne yapmalı | Her bulgunun sade nedeni, kısa kanıtı ve yapılacaklar. | Kanıtı aç (her bulgu); Parmak izini gör | 3 bulgu, ne yapmalı, sınırlar | ExpansionTile yerine kart listesi; Finding.whyText i18n anahtarı; limits[] listesi |
| 12 | `sonuc-dikkat` | Sonuç: Dikkat | Orta düzey bulgu için "Dikkat" kararı. | Kanıtı gör | ISO imzası 0x8001 | Aynı sonuç sayfası, farklı verdict sınıfı |
| 13 | `sonuc-temiz` | Sonuç: Kırmızı bayrak bulunamadı | Üçüncü dürüst karar: "güvenli" demez. | Parmak izini gör | Kontrol tablosu, sınırlar | Aynı sayfa |
| 14 | `d-uyumsuz` | Kanıt: Uzantı ile içerik uyuşmuyor | Sonuç sayfasındaki ana bulgunun kanıtı. | Kapat | Beklenen/bulunan başlık baytları | Hex görünümü: SelectableText + RichText spans; BottomSheet |
| 15 | `d-cift-uzanti` | Kanıt: Çift uzantı | Çift uzantı hilesi. | Kapat | Ad parçaları, MZ başlığı | RegExp kural sınıfı; RichText ile renkli ad |
| 16 | `d-rtlo` | Kanıt: Ters yazı (RTLO) hilesi | Dosya adı hilesi, harf görselleştirmesiyle. | Kapat | Adın iki hâli, E2 80 AE | Karakter görselleştirme: unicode kontrol karakterlerini [RLO] chip'ine çeviren yardımcı |
| 17 | `d-zipslip` | Kanıt: Zip Slip | Zip Slip kanıtı. | Kapat; Arşivin tüm girişlerini gör | Giriş adları, yol hesabı | Kendi merkezi dizin ayrıştırıcısı (core/parsers/zip_cd.dart) |
| 18 | `d-bomba` | Kanıt: Zip bombası | Zip bombası. | Kapat | Oran tablosu, merkezi dizin | Boyut toplamları int64; eşikler ayarlanabilir sabitler |
| 19 | `d-exe-arsiv` | Kanıt: Arşivin içinde program | Arşivde çalıştırılabilir dosya. | Kapat | Giriş yolu, MZ başlığı | Üye başına en çok 64 KB inflate (archive paketi yerine özel ayrıştırıcı) |
| 20 | `d-makro` | Kanıt: Office makrosu | Makro kanıtı. | Kapat | vbaProject.bin, OLE imzası | ZIP üyesi adı + her üyenin ilk baytı (adı değiştirilse de yakalanır) |
| 21 | `d-sablon` | Kanıt: Dış şablon enjeksiyonu | Dış şablon enjeksiyonu (MITRE T1221). | Kapat | İlişki satırı | XML ayrıştırma: .rels dosyalarında TargetMode=External |
| 22 | `d-pdf` | Kanıt: PDF OpenAction + JavaScript | PDF anahtar sözcük taraması. | Kapat | Anahtar sözcükler, ofsetler (gerçek örnek PDF'ten) | Dart: 1 MB parçalarla tarama; #XX çözücü |
| 23 | `d-apk` | Kanıt: APK izinleri | APK manifestinden okunan izinler. | Kapat | Manifest alanları, DEX imzası | Kendi AXML ayrıştırıcısı (core/parsers/axml.dart): string pool + START_ELEMENT |
| 24 | `d-smuggle` | Kanıt: HTML kaçakçılığı | HTML smuggling (MITRE T1027.006). | Kapat | Kod parçaları, MZ çözümü | Metin olarak ilk 2 MB; anahtar sözcük taraması |
| 25 | `d-iso` | Kanıt: ISO / IMG | ISO / IMG için dürüst uyarı. | Kapat | ISO imzası 0x8001 | RandomAccessFile ile belirli ofset okuma (0x8001, 0x8801, 0x9001) |
| 26 | `arsiv` | Arşiv gezgini | Arşivin ağaç/liste görünümü; açmadan, bayraklarla. | Filtre: İşaretli/Tümü; satır -> ilgili kanıt | 7 giriş, 5 bayrak | ListView.builder; rozet chip; yol uzun ise ellipsize yok, kırılır (word-break) |
| 27 | `parmak-izi` | Parmak izi | Üç özet değeri; VirusTotal bağlantısı (yükleme yok). | Kopyala; VirusTotal'da aç; Kendi anahtarım | SHA-256/SHA-1/MD5 | crypto paketi, chunked conversion tek geçiş; url_launcher (LaunchMode.externalApplication) -> https://www.virustotal.com/gui/file/<sha256> |
| 28 | `vt-key` | VirusTotal anahtarı (isteğe bağlı) | İsteğe bağlı BYO-anahtar. | Kaydet; Sil | Maskeli alan, kota notu | flutter_secure_storage; sorgu: GET /files/{sha256} x-apikey; INTERNET izni yalnız bu özellik açılırsa (v1.1) |
| 29 | `vt-cevrimdisi` | VirusTotal: internet yok | Çevrimdışı hata durumu (taramayı etkilemez). | Tekrar dene; Sonuca dön | Adres önizlemesi | connectivity_plus yalnız bu ekranda; tarama motoru ağdan bağımsız |
| 30 | `gecmis` | Geçmiş | Geçmiş + karar filtreleri; sonuca tek dokunuşla dönüş (dosya gerekmez). | Filtre chipleri; satır; Dışa aktar (Pro); Temizle | 7 kayıt, 3 karar sınıfı | sqflite/drift; Dismissible ile kaydırıp sil; filtre FilterChip |
| 31 | `gecmis-bos` | Geçmiş (boş durum) | Geçmiş boş durumu. | Dosya seç; Örnekle dene | Boş illüstrasyon | Aynı sayfa, items.isEmpty |
| 32 | `ornekler` | Örnek dosyalarla dene | Sınıf sunumu ve mağaza incelemesi için zararsız örnekler. | Satıra dokun: taranır | 10 örnek ve beklenen karar | assets/demo-samples/ içinde; elle üretici betik (Python) repo'da; cache'e kopyalayıp tarar |
| 33 | `nasil` | Nasıl çalışır | Dersin öğretici ekranı: magic bytes tek resimle. | Örnek dosyalarla dene | İmza tablosu, 4 adım | Statik içerik; CustomPaint gerekmez |
| 34 | `err-okunamadi` | Hata: dosya okunamadı | Süresi dolan content:// URI. | Düğmeler | Hata metni | Result.error -> ErrorView widget |
| 35 | `err-buyuk` | Hata: dosya çok büyük | Boyut sınırı aşıldı: kısmi sonuç, dürüst. | Düğmeler | Hata metni | Result.error -> ErrorView widget |
| 36 | `err-sifreli` | Hata: şifreli arşiv | Şifreli ZIP. | Düğmeler | Hata metni | Result.error -> ErrorView widget |
| 37 | `err-bilinmeyen` | Hata: tür tanınmadı | Bilinmeyen tür. | Düğmeler | Hata metni | Result.error -> ErrorView widget |
| 38 | `ayarlar` | Ayarlar | Ayarlar. | Pro; satırlar | Sınır, geçmiş, tema, dil | ListView + SwitchListTile; tema ThemeMode |
| 39 | `gizlilik` | Gizlilik özeti | Mağaza zorunlu: gizlilik özeti ve politika bağlantısı. | Tam metni aç | 4 madde | url_launcher; politika sayfası herkese açık URL, iki mağaza formuna aynı adres |
| 40 | `hakkinda` | Hakkında ve lisanslar | Sürüm, lisanslar, kaynaklar, destek. | Satırlar | Sürüm, ekip, kaynaklar | showLicensePage; package_info_plus |
| 41 | `veri-sil` | Yerel verileri sil | Mağaza zorunlu: veri silme (hesap olmadığı için yalnız yerel). | Hepsini sil; Vazgeç | Silinecekler listesi | drift/sqflite deleteAll; secure_storage deleteAll; onay AlertDialog |
| 42 | `pro` | Pro / Destek ol | Dürüst, küçük tek seferlik satın alma yolu. | Pro'yu aç; Destek ol; Geri yükle | Ücretsiz/Pro farkı, fiyatlar | in_app_purchase (non-consumable "pro" + consumable "destek"); fiyatlar mağazadan okunur |
| 43 | `restore` | Satın alımı geri yükle | Geri yükleme sonucu (başarılı durum). | Tamam | Durum metni | InAppPurchase.restorePurchases(); bulunamadı durumu için aynı sayfa farklı metin |
