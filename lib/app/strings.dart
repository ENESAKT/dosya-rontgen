/// Turkish user-facing strings. Identifiers stay English.
class S {
  static const appName = 'DosyaRöntgen';
  static const tagline = 'Açmadan önce içine bak.';
  static const onDevice = 'Cihazda çalışır';
  static const noInternet = 'İnternet kullanılmıyor';
  static const notAv = 'Antivirüs değildir. Yalnızca dosyanın kendisine bakar.';

  // Onboarding
  static const skip = 'Atla';
  static const next = 'Devam';
  static const start = 'Başla';
  static const onb1Title = 'Adına değil, içine bak';
  static const onb1Body =
      'Bir dosyanın adı kolayca yalan söyler. Biz dosyanın ilk baytlarına bakıp gerçekte ne olduğunu söyleriz.';
  static const onb2Title = 'Dosyan telefonundan çıkmaz';
  static const onb2Body =
      'Tarama tamamen cihazda yapılır. İnternet gerekmez, dosya hiçbir yere yüklenmez, hesap açmazsın.';
  static const onb3Title = 'Nasıl göndereceksin?';
  static const onb3Body =
      'Ya burada "Dosya seç"e basarsın ya da başka bir uygulamada Paylaş menüsünden DosyaRöntgen\'i seçersin.';

  // Permission
  static const permTitle = 'Senden hiçbir izin istemiyoruz';
  static const permBody =
      '"Dosya seç"e bastığında telefonun kendi dosya seçicisi açılır. Yalnız seçtiğin dosyayı görürüz; depolamanın tamamına, rehbere, konuma erişmeyiz.';
  static const permSteps = [
    (
      'Sen dosyayı seçersin',
      'Sistem seçicisi (Android: Dosyalar, iOS: Dosyalar uygulaması)',
    ),
    ('Kopya geçici durur', 'Tarama biter bitmez silinir'),
    ('Geriye sonuç kalır', 'Ad, boyut, parmak izi, karar. İçerik kalmaz.'),
  ];
  static const permNote =
      'İnternet izni yalnız "VirusTotal\'da aç" dediğinde tarayıcı tarafından kullanılır; uygulamanın kendisi ağa bağlanmaz.';
  static const permOk = 'Anladım, başla';

  // Home
  static const homeKicker = 'Açmadan önce';
  static const homeTitle = 'Bir dosyanın içine bak';
  static const homeBody =
      'Adına değil baytlarına bakarız. Dosya açılmaz, hiçbir yere gönderilmez.';
  static const pickFile = 'Dosya seç';
  static const shareTitle = 'Paylaş menüsünden gönder';
  static const shareBody =
      'WhatsApp, Gmail ya da Dosyalar\'da dosyaya dokun, Paylaş de, DosyaRöntgen\'i seç.';
  static const shareAndroid = 'Android: Paylaş / Birlikte aç';
  static const shareIos = 'iOS: Paylaş sayfası';
  static const stepByStep = 'Adım adım göster';
  static const recent = 'Son taramalar';
  static const all = 'Tümü';
  static const noScansTitle = 'Henüz tarama yok';
  static const noScansBody = 'İlk dosyanı seç ya da hazır örneklerle dene.';
  static const trySamples = 'Örnek dosyalarla dene';
  static const samplesSub = 'zararsız örnek, hepsi uygulamanın içinde';
  static const tabs = ['Tara', 'Geçmiş', 'Öğren', 'Ayarlar'];

  // Share landing
  static const shareMenu = 'Paylaş menüsü';
  static const shareLandTitle = 'Başka uygulamadan gönder';
  static const shareLandBody = 'Dosyayı hiç indirmeden, olduğu yerden tara.';
  static const shareAndroidSteps = [
    'Dosyanın üzerinde Paylaş ya da Birlikte aç de.',
    'Listeden DosyaRöntgen\'i seç.',
    'Tarama kendiliğinden başlar.',
  ];
  static const shareIosSteps = [
    'Dosyaya uzun bas, Paylaş de.',
    'Paylaş sayfasında DosyaRöntgen\'i seç (yoksa "Diğer"den ekle).',
    'Paylaşılan dosyanın geçici kopyası, tarama biter bitmez silinir.',
  ];
  static const shareIosDemoNote =
      'Bu demoda iOS paylaşım uzantısı yok; iOS\'ta "Dosya seç" kullanılır.';

  // Scanning
  static const scanning = 'Taranıyor';
  static const cancel = 'Vazgeç';
  static const stepOf = 'Adım';

  // Result
  static const result = 'Sonuç';
  static const xray = 'Röntgen';
  static const nameLabel = 'Adı';
  static const contentLabel = 'İçi';
  static const topReasons = 'En önemli nedenler';
  static const allFindings = 'Tüm bulgular ve kanıtlar';
  static const seeFingerprint = 'Parmak izini gör';
  static const seeEvidence = 'Kanıtı gör';
  static const looked = 'Bakılanlar';
  static const whyCaution = 'Neden dikkat?';
  static const notLookedClean =
      'Bakmadığımız şeyler: bilinen zararlı listeleri ve kütüphanelerdeki yeni açıklar. Şüphen varsa parmak izini sorgula.';
  static const notLookedRed =
      'Bu tarama neye bakmadı: bilinen zararlı listeleriyle karşılaştırma yapılmadı (internet kullanılmadı). Parmak izini sorgulayabilirsin.';
  static const redTitle = 'Kırmızı bayrak var';
  static const cautionTitle = 'Dikkat';
  static const cleanTitle = 'Kırmızı bayrak bulunamadı';
  static const cleanSub = 'Bu, dosyanın zararsız olduğu anlamına gelmez.';

  // Findings
  static const findings = 'Bulgular';
  static const openEvidence = 'Kanıtı aç';
  static const whatToDo = 'Ne yapmalısın?';
  static const todo = [
    ('Açma, kurma, başkasına iletme.', null),
    (
      'Gönderene başka yoldan sor.',
      'Aynı sohbetten değil, telefonla ya da yüz yüze.',
    ),
    ('Sil.', 'Tarama kopyası zaten silindi; kaynaktaki dosyayı sen sil.'),
  ];
  static const high = 'Yüksek';
  static const mid = 'Orta';
  static const low = 'Düşük';
  static const falseAlarm = 'Yanlış alarm olur mu?';
  static const close = 'Kapat';
  static const evidenceTitle = 'Kanıt';
  static const expected = 'Beklenen';
  static const found = 'Bulunan';
  static const inPackage = 'Paket içinde bulunanlar';
  static const present = 'var';

  // Archive
  static const archive = 'Arşiv içeriği';
  static const archiveNote =
      'Hiçbir şey çıkarılmaz. Yalnız arşivin kendi listesi okunur.';
  static const flagged = 'İşaretli';
  static const allEntries = 'Tümü';
  static const seeArchive = 'Arşivin tüm girişlerini gör';

  // Fingerprint
  static const fingerprint = 'Parmak izi';
  static const fpBody =
      'Parmak izi, dosyanın içeriğinden çıkan kısa bir kimliktir. Aynı dosya, aynı parmak izi.';
  static const copy = 'Kopyala';
  static const copied = 'Kopyalandı';
  static const openVt = 'VirusTotal\'da aç';
  static const vtNote =
      'Tarayıcı açılır, yalnız SHA-256 adrese yazılır. Dosya yüklenmez. VirusTotal bu parmak izinin sende olduğunu görür.';
  static const ownKey = 'Kendi VirusTotal anahtarımla sorgula';
  static const ownKeySub = 'İsteğe bağlı, ayarlardan';

  // VT key
  static const vtKeyTitle = 'VirusTotal anahtarı';
  static const vtKeyBody =
      'İstersen kendi ücretsiz VirusTotal anahtarını ekleyebilirsin. Uygulama o zaman yalnız parmak izini sorgular, dosya yine gitmez.';
  static const apiKey = 'API anahtarı';
  static const vtKeyNote =
      'Bu demoda anahtar alanı çalışmaz; parmak izi sorgusu yalnız tarayıcıda açılır. Sunucumuz yok, kimseye gönderilmez.';
  static const quotaTitle = 'Kota hakkında dürüst not';
  static const quotaBody =
      'VirusTotal\'ın ücretsiz anahtarı dakikada 4, günde 500 sorguyla sınırlıdır ve ticari kullanıma kapalıdır. Bu yüzden herkes için ortak bir anahtar koymadık; her kişi kendi anahtarını alır.';
  static const save = 'Kaydet';
  static const deleteKey = 'Anahtarı sil';

  // VT offline
  static const vtOfflineTitle = 'Bu adım için internet gerekiyor';
  static const vtOfflineBody =
      'Tarama internetsiz çalışır, sonucun kayıtlı. Yalnız VirusTotal sayfasını açmak için bağlantı lazım.';
  static const vtAddress = 'Açılacak adres';
  static const retry = 'Tekrar dene';
  static const backToResult = 'Sonuca dön';

  // History
  static const history = 'Geçmiş';
  static const histEmptyTitle = 'Burada henüz bir şey yok';
  static const histEmptyBody =
      'Taradığın dosyaların sonuçları (içerikleri değil) burada saklanır.';
  static const clearHistory = 'Geçmişi temizle';
  static const today = 'Bugün';
  static const yesterday = 'Dün';
  static const filterAll = 'Tümü';
  static const filterRed = 'Kırmızı';
  static const filterCaution = 'Dikkat';
  static const filterClean = 'Bulunamadı';

  // Samples
  static const samples = 'Örnekler';
  static const samplesAllHarmless = 'Hepsi zararsız';
  static const samplesBody =
      'Örnekler yalnız yapıyı taklit eder; içlerinde çalışan kod yok. Uygulamanın içinde gelir, indirme gerekmez.';
  static const samplesFoot =
      'Örneklerin hiçbiri açılmaz ya da çıkarılmaz; yalnızca baytlarına bakılır. Bazı güvenlik araçları yine de uyarabilir.';

  // How it works
  static const how = 'Nasıl çalışır';
  static const howOneImage = 'Tek resimde';
  static const howTag = '1 · Etiket';
  static const howTagNote = 'Herkes değiştirebilir.';
  static const howBytes = '2 · Baytlar';
  static const howBytesNote =
      'Dosyanın ilk dört baytı. Değiştirmek dosyayı bozar.';
  static const howTable = [
    '50 4B 03 04 → ZIP / APK / DOCX',
    '25 50 44 46 → PDF',
    '4D 5A → Windows programı',
    'FF D8 FF → JPEG',
  ];
  static const howSteps = [
    ('Başa bak', 'İlk baytları imza tablosuyla karşılaştır.'),
    ('İçine bak', 'Paketse içindekilerin adlarını oku, açma.'),
    ('Kuralları çalıştır', 'Ters yazı, makro, PDF komutları gibi kurallar.'),
    ('Kanıtıyla söyle', 'Her bulgunun yanında bayt ve adres var.'),
  ];
  static const howFourSteps = 'Dört adım';
  static const notLooking = 'Neye bakmıyoruz';
  static const notLookingBody =
      'Virüs imza veritabanımız yok. Bilinmeyen yeni zararlıları yakalayamayız. "Kırmızı bayrak bulunamadı", "zararsız" demek değildir.';

  // Errors
  static const errUnreadableTitle = 'Dosya okunamadı';
  static const errUnreadableBody =
      'Dosyaya erişim süresi dolmuş ya da kaynak uygulama dosyayı kaldırmış olabilir. Yeniden seçmen yeterli.';
  static const errReselect = 'Dosyayı tekrar seç';
  static const errBigTitle = 'Dosya çok büyük';
  static const errBigBody =
      'Derin tarama sınırımız 256 MB. Yine de ilk baytlara bakarak türünü çıkardık; parmak izi hesaplanmadı.';
  static const errEncTitle = 'Arşiv şifreli';
  static const errEncBody =
      'İçindekileri göremedik. Şifre arşivin içini tarayıcılardan saklar; bu tek başına kırmızı bayrak değildir ama dikkat çekicidir.';
  static const errUnkTitle = 'Bu dosya türünü tanımıyoruz';
  static const errUnkBody =
      'Başlığına baktık ama tablomuzdaki hiçbir imzayla eşleşmedi. Bu, dosyanın zararsız ya da zararlı olduğu anlamına gelmez.';
  static const ok = 'Tamam';
  static const firstBytes = 'İlk baytlar';

  // Settings
  static const settings = 'Ayarlar';
  static const scanSection = 'Tarama';
  static const depthLimit = 'Derin tarama sınırı';
  static const depthLimitSub = 'Daha büyük dosyalarda yalnız başlık okunur';
  static const deleteShared = 'Paylaşılan kopyaları sil';
  static const deleteSharedSub = 'Tarama biter bitmez. Kapatılamaz.';
  static const historySection = 'Geçmiş';
  static const saveHistory = 'Geçmişi kaydet';
  static const saveHistorySub = 'Ad, boyut, parmak izi ve karar';
  static const looks = 'Görünüm';
  static const language = 'Dil';
  static const links = 'Bağlantılar';
  static const aboutSection = 'Hakkında';
  static const privacy = 'Gizlilik özeti';
  static const deleteAll = 'Tüm yerel verileri sil';
  static const aboutLicenses = 'Hakkında ve lisanslar';

  // Privacy
  static const privacyIntro =
      'Kısa hâli. Tam metin mağaza sayfalarındaki bağlantıyla aynıdır.';
  static const privacyItems = [
    ('Dosyaların cihazdan çıkmaz.', 'Tarama tamamen telefonunda yapılır.'),
    (
      'Hesap yok, reklam yok, izleyici yok.',
      'Analitik ya da reklam kütüphanesi kullanmıyoruz.',
    ),
    (
      'Sadece sonuç saklanır.',
      'Ad, boyut, parmak izi, karar, zaman. Dosya içeriği hiç saklanmaz.',
    ),
    ('İstediğin an silersin.', 'Ayarlar → Tüm yerel verileri sil.'),
  ];
  static const privacyVt =
      'Tarayıcıda VirusTotal açmayı seçersen, o siteyle parmak izi paylaşılır. Bunu yalnız sen başlatırsın.';
  static const privacyFull = 'Tam gizlilik metnini aç';

  // About
  static const aboutBody =
      'Siber Güvenliğe Giriş dersi projesi. Zararlı dosyaları açılmadan önce tespit eden mobil uygulama.';
  static const team = 'Ekip';
  static const teamNames = 'Enes · Muhammed · Yasir';
  static const notAvTitle = 'Bu bir antivirüs değildir';
  static const notAvBody =
      'Kural tabanlı bir ön bakış aracıdır. Sonuç, bir uzmanın ya da güncel bir güvenlik ürününün yerini tutmaz.';
  static const licenses = 'Açık kaynak lisansları';
  static const sources =
      'Kaynaklar: Wikipedia "List of file signatures", MITRE ATT&CK, Didier Stevens pdfid fikri, EICAR.';

  // Delete data
  static const deleteTitle = 'Tüm yerel verileri sil';
  static const deleteBody =
      'Hesabın ve sunucuda verin yok; silinecek her şey bu telefondadır.';
  static const deleteHistory = 'Tarama geçmişi';
  static const deleteSettings = 'Ayarlar';
  static const deleteTemp = 'Geçici kopyalar';
  static const deleteWarn = 'Silme geri alınamaz.';
  static const deleteConfirm = 'Hepsini sil';
  static const deleteDone = 'Yerel veriler silindi.';
}
