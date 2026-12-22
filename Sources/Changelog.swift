import Foundation

/// Yayınlanmış davranışın sürümü ve tarihi. Hakkında sayfası ve README aynı listeyi taşır.
enum Changelog {
    struct Release: Identifiable {
        var version: String
        var date: String
        var notesTR: [String]
        var notesEN: [String]

        var id: String { version }

        var notes: [String] { Language.isEnglish ? notesEN : notesTR }

        var dateText: String {
            let parser = DateFormatter()
            parser.locale = Locale(identifier: "en_US_POSIX")
            parser.dateFormat = "yyyy-MM-dd"
            guard let day = parser.date(from: date) else { return date }
            let out = DateFormatter()
            out.locale = Language.locale
            out.setLocalizedDateFormatFromTemplate("dMMMMy")
            return out.string(from: day)
        }
    }

    static let releases: [Release] = [
        Release(
            version: "1.5.0",
            date: "2026-12-22",
            notesTR: [
                "Kotalar’da yeni sağlayıcı: Google Antigravity. Haftalık limitin ne kadarını kullandığını ve ne zaman yenileneceğini gösterir.",
                "Ayarlar › Kotalar’dan aç. Kota agy CLI’ye sorulur; Hâl Google oturumunu okumaz ve sorgu kotandan harcamaz.",
                "Menü çubuğundaki kota döngüsünde, bildirimlerde ve eşik uyarılarında öteki sağlayıcılar gibi çalışır."
            ],
            notesEN: [
                "New provider in Quotas: Google Antigravity. See how much of the weekly limit you have used and when it renews.",
                "Turn it on in Settings › Quotas. Usage is asked of the agy CLI; Hâl never reads your Google session and checking doesn’t use up quota.",
                "It works like the other providers in the menu bar rotation, notifications and threshold alerts."
            ]
        ),
        Release(
            version: "1.4.1",
            date: "2026-12-20",
            notesTR: [
                "Markdown’da ⌘+ ve ⌘− ile yakınlaştır veya uzaklaştır. ⌘0 ile gerçek boyuta dön. İzleme dörtgeninde iki parmağını açıp kapatabilirsin.",
                "Ayarlar veya Markdown açıkken Hâl’e ⌘Tab ile dön. Son pencereyi kapatınca Hâl menü çubuğunda kalır.",
                "Bundan sonraki güncelleme notları Hâl’de seçtiğin dilde gösterilir."
            ],
            notesEN: [
                "Zoom in or out in Markdown with ⌘+ and ⌘− or pinch on the trackpad. Press ⌘0 to reset.",
                "Use ⌘Tab to return to Hâl while Settings or Markdown is open. Close the last window to return to menu bar mode.",
                "Future update notes follow the language selected in Hâl."
            ]
        ),
        Release(
            version: "1.4.0",
            date: "2026-12-20",
            notesTR: [
                "Araçlar › Markdown’da .md dosyalarını oku. ⌘E ile düzenlemeye geç, ⌘S ile kaydet.",
                "Ayarlar › Markdown’dan Hâl’i tüm .md dosyaları için varsayılan uygulama yapabilirsin.",
                "Ayarlar açıkken Hâl ⌘Tab’da ve Dock’ta görünür. Pencereyi kapatınca menü çubuğunda çalışmaya devam eder."
            ],
            notesEN: [
                "Read .md files in Tools › Markdown. Press ⌘E to edit and ⌘S to save.",
                "Set Hâl as the default app for all .md files in Settings › Markdown.",
                "Hâl appears in ⌘Tab and the Dock while Settings is open. Close the window to return to menu bar mode."
            ]
        ),
        Release(
            version: "1.3.2",
            date: "2026-12-14",
            notesTR: ["Pencere değiştirici, macOS kısayollarını devralmadan önce klavye dinleyicisinin etkin olduğunu denetler."],
            notesEN: ["The window switcher checks that its keyboard listener is active before taking over macOS shortcuts."]
        ),
        Release(
            version: "1.3.1",
            date: "2026-12-10",
            notesTR: [
                "Menü çubuğu öğesi sabit genişlikte: yüzde ya da ajan durumu değişince öğe kaymaz, tıklanan alan yerinde kalır",
                "Yeni sıra: sıradaki vakit, ajan noktası, kota; yazılar ikonlarına yaslı",
                "Ajan boştayken nokta ince bir halka olarak durur; çalışınca yeşil, seni beklerken turuncu",
                "Ayarlar › Hakkında: web sitesi, kaynak kod ve sürümler bağlantıları, destek kartı"
            ],
            notesEN: [
                "Fixed-width menu bar item: it no longer shifts when the percentage or agent status changes, so the click target stays put",
                "New order: next prayer time, agent dot, quota; labels sit right next to their icons",
                "When the agent is idle the dot stays as a thin ring; green while working, orange while waiting for you",
                "Settings › About: website, source code and releases links, plus a support card"
            ]
        ),
        Release(
            version: "1.3.0",
            date: "2026-12-03",
            notesTR: [
                "Menü çubuğu tek öğe: kotalar logolarıyla sırayla döner, yanında Hâl logosu ve sıradaki vakit; dolmak üzere olan kota turuncu, dolan kırmızı",
                "Ajan durumu menü çubuğunda: çalışırken yeşil nokta, sana soru sorduğunda ya da onay beklediğinde içinde “?” olan turuncu nokta",
                "Claude Code ve Codex oturumları kendi sağlayıcısının altında: proje, dal, ne zamandır çalıştığı, görev başlığı ve yazdığı token; tıklayınca oturumun penceresi öne gelir",
                "Birden fazla Claude Code profili (~/.claude-<ad>) ayrı hesap olarak okunur",
                "Kotaların altında “Bugün” özeti: token, çalışma süresi, oturum ve en çok çalışılan proje",
                "Panel sadeleşti: Uyanık tut, Ekranlar, Ses ve Güç “Sistem” sekmesinde; video indirici Araçlar’da",
                "Kullanılmayan sağlayıcılar tek satıra iner; süreler “4 sa 33 dk” biçiminde"
            ],
            notesEN: [
                "One menu bar item: quotas rotate with their logos, followed by the Hâl logo and the next prayer time; a nearly full quota turns orange, a full one red",
                "Agent status in the menu bar: a green dot while working, an orange dot with “?” when it asks you something or waits for approval",
                "Claude Code and Codex sessions under their provider: project, branch, how long it has been working, task title and tokens written; click to bring its window forward",
                "Several Claude Code profiles (~/.claude-<name>) are read as separate accounts",
                "A “Today” summary below the quotas: tokens, working time, sessions and the busiest project",
                "Simpler panel: Keep awake, Displays, Sound and Power under “System”; the video downloader moved to Tools",
                "Unused providers collapse to one row; durations read “4h 33m”"
            ]
        ),
        Release(
            version: "1.2.0",
            date: "2026-11-05",
            notesTR: [
                "Kotalar: Claude ve Codex kotası doğrudan CLI’lerden okunur; anahtar zinciri izin soruları ortadan kalktı ve Hâl hiçbir oturumu yenilemez",
                "Kotalar tek sayfada: plan, yenilenmeye kalan süre, pencere süresinin ne kadarının geçtiğini gösteren işaret ve Claude haftalık kullanım dağılımı",
                "Codex sıfırlama hakları: kaç hak olduğu, sıradakinin ne zaman sona ereceği ve onaylı kullanım",
                "Temizlik modu yenilendi: klavye, sistem tuşları, kaydırma ve hareketler kilitlenir; kilidi Esc’ye 5 kez basarak ya da Kilidi aç düğmesiyle açarsın",
                "Temizlik modu: karartma ya da köşede küçük gösterge; başlık ve not ekranda kalır",
                "Ayarlar yeniden düzenlendi: her sayfa aynı düzende, simgeli satırlar ve kartlar; katlanabilir kenar çubuğu",
                "Pencere değiştirici: seçilen pencere tam olarak öne gelir, başka masaüstündeki pencereler de bulunur",
                "Pencere değiştirici: sıralama gerçek kullanıma göre; kısayola tekrar basmak önceki pencereye döndürür",
                "Pencere değiştirici: hayalet ve yardımcı pencereler listeden çıkarıldı, liste çok daha hızlı açılır"
            ],
            notesEN: [
                "Quotas: Claude and Codex usage is read straight from their CLIs; Keychain prompts are gone and Hâl never refreshes anyone’s sign-in",
                "Quotas on one page: plan, time until renewal, a marker for how much of the window has passed and Claude’s weekly usage breakdown",
                "Codex resets: how many are banked, when the next one expires and use with a confirmation",
                "Cleaning mode rebuilt: the keyboard, system keys, scrolling and gestures are locked; unlock by pressing Esc 5 times or with the Unlock button",
                "Cleaning mode: a blackout or a small corner indicator; your title and note stay on screen",
                "Settings redesigned: every page shares one layout with icon rows and cards; a collapsible sidebar",
                "Window switcher: the chosen window comes forward exactly, and windows on other desktops are found too",
                "Window switcher: order follows real use; pressing the shortcut again returns to the previous window",
                "Window switcher: ghost and helper windows are filtered out and the list opens much faster"
            ]
        ),
        Release(
            version: "1.1.0",
            date: "2026-10-31",
            notesTR: [
                "Yeni menü paneli: tek satırda ikon sekmeleri, Kişisel sekmesi ve Ayarlar / Uyanık tut / Çık düğmeleri",
                "Kotalar: her sağlayıcı kendi sekmesinde",
                "Güç: pil ve sistem grafikleri, adaptör gücü, pil sıcaklığı, sağlık, döngü ve kapasite ayrıntıları",
                "Harici monitörlerde DDC ile parlaklık",
                "Hakkında sayfasından yeniden açılabilen tanıtım ekranı",
                "Pencere değiştirici: izin durumu, izin sonrası kısayolların yeniden bağlanması ve basılı tut / bırak geçişi",
                "Uyanık tutma: sayaç, seçili uygulamalar öndeyken, prizde veya harici ekrandayken, kapak kapalıyken",
                "Homebrew: arama, kurma, kaldırma, yükseltme, servisi başlatma ve durdurma",
                "Ses mikseri: çıkış sesi ve uygulama başına seviye",
                "Güncellemeler: macOS, Homebrew ve yüklü uygulamalar",
                "Menü çubuğu paneli: simge şeridi, uyanık tutma süreleri, ses mikseri ve araçlar",
                "Yenilikler kendi sayfasında"
            ],
            notesEN: [
                "New menu panel: icon tabs on one row, a Personal tab and Settings / Keep awake / Quit buttons",
                "Quotas: each provider on its own tab",
                "Power: battery and system charts, adapter power, battery temperature, health, cycles and capacity details",
                "Brightness over DDC on external monitors",
                "Introduction screen that can be reopened from About",
                "Window switcher: permission status, shortcut reconnection after granting access and hold-and-release switching",
                "Keep awake: a timer, while selected apps are frontmost, while on power or an external display, and while the lid is closed",
                "Homebrew: search, install, remove, upgrade, start and stop services",
                "Volume mixer: output level and a level per app",
                "Updates: macOS, Homebrew and installed apps",
                "Menu bar panel: icon rail, keep-awake durations, volume mixer and tools",
                "What's New on its own page"
            ]
        ),
        Release(
            version: "1.0.0",
            date: "2026-10-16",
            notesTR: [
                "Bugün panosu, hafta özeti ve gün sonu",
                "Odak ölçümü",
                "Kotalar: Claude, Codex, Grok ve özel kaynak",
                "İbadet ve namaz takibi",
                "Takvim",
                "Sağlık: su, protein, antrenman, ilaç ve takviye",
                "Ödemeler",
                "İndirici (yt-dlp)",
                "Portlar",
                "Temizlik modu",
                "Uyanık tutma: sürekli",
                "Bildirimler, Türkçe ve İngilizce, Sparkle ile sürüm sorusu"
            ],
            notesEN: [
                "Today board, week summary and end of day",
                "Focus tracking",
                "Quotas: Claude, Codex, Grok and custom sources",
                "Prayer times and prayer tracking",
                "Calendar",
                "Health: water, protein, workouts, medication and supplements",
                "Payments",
                "Downloader (yt-dlp)",
                "Ports",
                "Cleaning mode",
                "Keep awake: always on",
                "Notifications, Turkish and English, Sparkle update prompt"
            ]
        )
    ]
}
