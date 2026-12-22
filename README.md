<p align="center">
  <img src="Resources/icon-512.png" width="128" height="128" alt="Hâl ikonu">
</p>

<h1 align="center">Hâl</h1>

<p align="center">
  macOS menü çubuğunda duran <b>kişisel durum panosu</b>.<br>
  Kotan, namaz vaktin, odağın, takvimin, sağlığın ve ödemelerin tek bir panelde.
</p>

<p align="center">
  <a href="https://github.com/tahsingibi/hal/releases/latest"><img src="https://img.shields.io/github/v/release/tahsingibi/hal?label=s%C3%BCr%C3%BCm&color=2f81f7" alt="Son sürüm"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-111?logo=apple" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-111" alt="Apple Silicon ve Intel">
  <img src="https://img.shields.io/badge/lisans-MIT-111" alt="MIT lisansı">
</p>

<p align="center">
  <a href="https://github.com/tahsingibi/hal/releases/latest/download/Hal.dmg"><b>İndir (DMG)</b></a>
  &nbsp;·&nbsp; <a href="https://hal.sungur.dev">Web sitesi</a>
  &nbsp;·&nbsp; <b>Türkçe</b> · <a href="README_EN.md">English</a>
</p>

---

## Özellikler
- **Tek menü çubuğu öğesi:** sıradaki vakit, ajan durumu ve logolarıyla dönen kotalar. Genişliği sabit; değerler değişince öğe kaymaz.
- **Kotalar:** Claude, Codex, Grok ve Google Antigravity (`agy`) kotası doğrudan CLI'lerden okunur. Plan, yenilenmeye kalan süre, Codex sıfırlama hakları.
- **Ajan oturumları:** Claude Code ve Codex hangi projede, ne zamandır çalışıyor, seni bekliyor mu. Satıra tıklayınca penceresi öne gelir.
- **Kişisel:** Bugün panosu, hafta özeti, gün sonu; otomatik odak ölçümü; namaz vakitleri ve takibi; antrenman, ilaç ve takviye, su ve protein; abonelik ve faturalar.
- **Sistem:** Uyanık tutma, ekran parlaklığı, uygulama başına ses, pil ve güç.
- **Markdown:** Araçlar › Markdown ile .md dosyalarını oku, ⌘E ile düzenle ve ⌘S ile kaydet. Finder’da tüm .md dosyalarını çift tıklayarak açmak için Ayarlar › Markdown › **.md için varsayılan yap** seçeneğini kullan.
- **Araçlar:** Video indirici (yt-dlp), Homebrew, güncellemeler, portlar, temizlik modu, pencere değiştirici.
- **Modüler:** Kapattığın modülün veri kaynağı ve bildirimleri de durur.
- Dock'ta ikon bırakmaz. Türkçe ve İngilizce arayüz, dil anında değişir. Sparkle ile güncelleme.

Bütün paneli [hal.sungur.dev](https://hal.sungur.dev) üzerindeki canlı demoda deneyebilirsin.

## Kurulum
1. [Son sürümün](https://github.com/tahsingibi/hal/releases/latest) DMG'sini indir, **Hal**'i Uygulamalar'a sürükle.
2. İlk açılışta macOS "açılamıyor" derse: Sistem Ayarları › Gizlilik ve Güvenlik › **Yine de Aç**
   (Hâl Apple tarafından notarize edilmedi; bir kere yapman yeterli).
3. Tanıtım ekranında hangi modüllerle başlayacağını seç. Sonra Ayarlar › Özellikler'den değiştirebilirsin.

İzinler yalnızca ilgili özelliği açınca istenir: Takvim için takvim, pencereye gitme, pencere değiştirici ve
temizlik modu için Erişilebilirlik, uygulama başına ses için sistem sesi kaydı.

## Kullanım
Menü çubuğundaki öğeye tıkla: panel açılır. Üstteki altı sekme **Kişisel**, **Kotalar**, **Takvim**, **Sistem**,
**Araçlar** ve **Kontroller**'dir; sırası ve görünürlüğü Ayarlar › Menü çubuğu'ndan değişir. Sağ tık menüsünde
yenile, ayarlar, araçlar, temizlik modu ve uyanık tutma vardır. Raptiye paneli sabitler, `Esc` kapatır.

```
◔ 19:20  ●  ✳ 41%
```

- **Vakit:** Hâl logosunun yanında sıradaki namaz vaktinin saati.
- **Ajan noktası:** boştayken ince halka, Claude Code ya da Codex çalışırken yeşil, sana soru sorduğunda ya da
  onay beklediğinde içinde "?" olan turuncu.
- **Kota:** açık sağlayıcılar 3,5 saniyede bir döner; %80'i geçince turuncu, %95'i geçince kırmızı.

### Markdown ve pencere geçişi

**Araçlar › Markdown** penceresine bir veya daha fazla dosya bırak ya da ⌘O ile aç.
Başlıklar, tablolar, görev listeleri, alıntılar, kod blokları ve bağlantılar okuma modunda görünür.
⌘E ile kaynak metin ve önizleme arasında geçiş yap. ⌘N yeni belge açar, ⌘S kaydeder, ⇧⌘S farklı kaydeder.

Finder’da tek bir dosya için **Birlikte Aç › Hâl** seçeneğini kullan. Tüm .md dosyaları için
**Ayarlar › Markdown › .md için varsayılan yap** düğmesine bas ve macOS sorarsa onayla.

Okurken ve düzenlerken **⌘+** ve **⌘−** ile %50–300 arasında yakınlaştır. İzleme dörtgeninde iki parmağını
açıp kapatabilir veya araç çubuğundaki düğmeleri kullanabilirsin. Yüzdeye tıklayınca ya da **⌘0** ile
%100’e dönersin. Her pencerenin yakınlaştırma düzeyi ayrı tutulur.

Ayarlar veya Markdown açıkken ⌘Tab ile Hâl’e dönebilirsin. Son pencere kapanınca Hâl Dock’tan kalkar
ve menü çubuğunda çalışır. 1.4.1’den itibaren güncelleme notları Hâl’de seçilen dili izler.
Sparkle’ın sistem düğmeleri için Hâl’i yeniden açman gerekebilir.

<details>
<summary><b>Modüller</b></summary>

| Modül | Ne yapar |
|---|---|
| Bugün | Açık modüllerin özet satırları; satıra tıklayınca ilgili sayfa açılır. Hafta özeti ve son 4 günü tamamlayan Gün Sonu da burada. |
| Odak | `focusApps` listesindeki uygulama öndeyken ve Mac boşta değilken süre kendiliğinden sayılır. Tarayıcı adresi okunmaz. |
| Kotalar | Claude (`claude` kontrol protokolü), Codex (`codex app-server`), Grok (`~/.grok/auth.json`), Antigravity (`agy usage`) ve özel kaynak. Yüzde yoksa sayı uydurulmaz. |
| İbadet | Vakitler `api.aladhan.com`'dan, şehir seçilince. Vakit işaretleme, günlük sayı ve kesintisiz seri. |
| Takvim | Bugünün kalan olayları. İzin yalnızca düğmeyle istenir. |
| Sağlık | Antrenman planı ve serisi, ilaç ve takviye dozları, su ve protein. |
| Ödemeler | Abonelik, fatura ve taksit; yenilemeden önce bildirim. |

Kayıtlar `~/Library/Application Support/Hal/` altında, 400 günlük geçmişle tutulur.
</details>

<a id="gizlilik-uygulama-ne-okur"></a>

<details>
<summary><b>Gizlilik: Hâl ne okur?</b></summary>

Hâl sandbox'lı değildir. Markdown belgeleri Mac’inde işlenir. Uzak bir görseli yüklemeyi seçersen Hâl görseli ilgili sunucudan ister.

| Ne | Nereden | Okunmayan |
|---|---|---|
| Claude kotası | `claude` CLI; yedek olarak Claude uygulamasının `plan-usage-history.json` kaydı | Anahtar zinciri, sohbetler |
| Codex kotası | `codex app-server` | `auth.json`, sohbetler |
| Ajan oturumları | `~/.claude*/projects`, `~/.codex/sessions` | İstemler, yanıtlar, araç çıktıları |
| Grok kotası | `~/.grok/auth.json` | Tarayıcı çerezleri, yönetim anahtarı |
| Antigravity kotası | `agy usage --json`; sorgu kotadan harcamaz | Google oturumu, sohbetler |
| Namaz vakitleri | `api.aladhan.com`, şehir seçilince | Konum izni istenmez |
| Takvim | EventKit, izin verilince | — |
| Temizlik modu | Erişilebilirlik | Esc sayacı dışında hiçbir tuş |
| Markdown | Açtığın dosyalar ve içlerindeki yerel görseller | Uzak görseller yalnızca yüklemeyi seçtiğinde istenir |
| Ses mikseri | Çalan süreçler | Kayıt tutulmaz |
</details>

<details>
<summary><b>Bildirimler</b></summary>

Ayarlar › Bildirimler. İzin, bir bildirim açılınca istenir; her olay bir kez bildirilir.
Vakit girince ya da 5–30 dakika önce · kota sıfırlanınca ya da eşiği aşınca · gün sonu hatırlatması ·
gün özeti · ilaç dozu · abonelik yenilemesi.
</details>

## Geliştirme
```bash
./build.sh                          # Hal.app'i bu klasöre derle (Applications'a kopyalamaz)
./build.sh --dmg                    # ayrıca dist/Hal.dmg ve SHA-256
python3 scripts/localize.py --check # çeviri kapsamı ve biçim argümanları
./scripts/verify-settings.sh        # ayar, kısayol, güç ve yerelleştirme testleri
```

| Klasör | İçerik |
|---|---|
| `Sources` | SwiftUI uygulaması; modül kaydı `Modules.swift`, durum `AppStore.swift` |
| `Sources/Views` | panel, ayarlar ve modül görünümleri |
| `Resources` | ikonlar, `tr.lproj` ve `en.lproj` metinleri |
| `Tests` | Markdown, ayar, güç okuması ve yerelleştirme testleri |
| `scripts` | yerelleştirme, ikon, doğrulama ve yayın betikleri |

`build.sh` anahtar zincirindeki ilk Apple Development veya Developer ID sertifikasıyla imzalar
(`HAL_SIGN_IDENTITY` ile değişir); sertifika yoksa ad-hoc imzalar. Görünen ad **Hâl**, dosya adı ve bundle
kimliği Türkçe karaktersiz: `Hal.app`, `dev.sungur.Hal`.

**Yeni modül:** `ModuleKind`'a bir `case` ekle, `AppStore.pages(for:)` içinde sayfasını,
`AppStore.summaryLines(for:)` içinde pano satırlarını, gerekirse `Modules.swift` içinde `Alert` olarak bildirimini yaz.

**Sürüm yayınlamak:** `Info.plist`'te `CFBundleShortVersionString`'i ve `CFBundleVersion`'ı artır,
`Sources/Changelog.swift`'e notları ekle. `./build.sh --dmg` ile DMG'yi, DMG'deki uygulamadan Sparkle zip'ini
üret; zip'i `.build/sparkle/bin/sign_update --account Hal` ile imzala ve imzayı `appcast.xml`'e yaz.
`vX.Y.Z` etiketli release'e DMG, SHA-256 ve zip'i ekle. Yayından önce `./scripts/localize-appcast.sh` ile
`appcast-tr.xml` ve `appcast-en.xml` dosyalarını üret. Üç akışı birlikte gönder. Eski sürümler
`appcast.xml` kullanır. Web sitesi her zaman son sürümün DMG’sini indirir.

<details>
<summary><b>Sürüm notları</b></summary>

Tamamı uygulamadaki Ayarlar › Yenilikler sayfasında ve [Releases](https://github.com/tahsingibi/hal/releases)'ta.

- **1.5.0** · Kotalar’da Google Antigravity (`agy`): haftalık kullanım ve yenilenme zamanı.
- **1.4.1** · Markdown’da yakınlaştırma ve ⌘Tab desteği, uygulama diline göre güncelleme notları.
- **1.4.0** · Markdown görüntüleyici ve editör, .md için varsayılan uygulama seçimi ve Ayarlar açıkken ⌘Tab desteği.
- **1.3.2:** Pencere değiştirici, macOS kısayollarını devralmadan önce klavye dinleyicisinin etkin olduğunu denetler.
- **1.3.1:** Menü çubuğu öğesi sabit genişlikte; sıra vakit · ajan noktası · kota. Hakkında'da destek kartı ve bağlantılar.
- **1.3.0:** Tek menü çubuğu öğesi, ajan durumu, oturumlar sağlayıcısının altında, Bugün özeti.
- **1.2.0:** Kotalar doğrudan CLI'lerden, Codex sıfırlama hakları, yeni temizlik modu, yeniden düzenlenen Ayarlar.
- **1.1.0:** Güç paneli, uyanık tutma kuralları, Homebrew, ses mikseri, güncellemeler.
- **1.0.0:** İlk sürüm.
</details>

## Lisans ve notlar
- [MIT](LICENSE). Sparkle kendi lisansıyla gelir.
- Claude, Codex, Grok ve Google Antigravity kendi sahiplerinin markalarıdır. Hâl bağımsız bir projedir; onlarla bağlantısı yoktur.

Yapan: [Tahsin Sungur](https://sungur.dev) · [@tahsingibi](https://x.com/tahsingibi). İşine yaradıysa
[bir kahve ısmarlayabilirsin](https://buymeacoffee.com/tahsingibi).
