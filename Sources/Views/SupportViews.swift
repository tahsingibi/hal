import AppKit
import SwiftUI

/// Hâl'in nerede yaşadığı ve kimin yaptığı: Hakkında sekmesi ve tanıtım
/// penceresi aynı bağlantıları kullanır.
enum HalLinks {
    static let site = URL(string: "https://hal.sungur.dev")!
    static let source = URL(string: "https://github.com/tahsingibi/hal")!
    static let releases = URL(string: "https://github.com/tahsingibi/hal/releases")!
    static let author = URL(string: "https://sungur.dev")!
    static let x = URL(string: "https://x.com/tahsingibi")!
    static let coffee = URL(string: "https://buymeacoffee.com/tahsingibi")!
}

/// Buy Me a Coffee'nin kendi sarısıyla kapsül düğme. Marka rengi bilerek
/// korunur: kullanıcı onu başka sitelerden tanır ve ne açacağını bilir.
struct CoffeeButton: View {
    var compact = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button { openURL(HalLinks.coffee) } label: {
            Label(L("Bana bir kahve ısmarla", "Buy me a coffee"), systemImage: "cup.and.saucer.fill")
                .font(.system(size: compact ? 12 : 13, weight: .semibold))
                .padding(.horizontal, compact ? 12 : 16)
                .padding(.vertical, compact ? 6 : 8)
                .background(Color(hex: "FFDD00"), in: Capsule())
                .foregroundStyle(.black)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help("buymeacoffee.com/tahsingibi")
        .accessibilityHint(L("Tarayıcıda Buy Me a Coffee sayfasını açar", "Opens the Buy Me a Coffee page in your browser"))
    }
}

/// Hakkında sekmesindeki destek kartı: üstte sıcak bir sarı ışık, kısa bir
/// not ve kahve düğmesi. Sayfanın geri kalanı sade kaldığı için tek renkli
/// öğe burası olur.
struct SupportCard: View {
    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            Image(systemName: "cup.and.saucer.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color(hex: "C9A800"))
                .frame(width: 44, height: 44)
                .background(Color(hex: "FFDD00").opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(L("Hâl ücretsiz ve açık kaynak.", "Hâl is free and open source."))
                    .font(.system(size: 13, weight: .semibold))
                Text(L("Kendi günüm için yaptım. İşine yarıyorsa bir kahveyle destek olabilirsin; geliştirmeye devam etmemin yakıtı bu.",
                       "I built it for my own day. If it helps you too, you can support it with a coffee; that's what keeps it going."))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            CoffeeButton(compact: true)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(RadialGradient(colors: [Color(hex: "FFDD00").opacity(0.10), .clear],
                                     center: .topLeading, startRadius: 0, endRadius: 320))
        )
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(0.035)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
    }
}

/// Bağlantı satırı: site, kaynak kodu, geliştirici. Noktayla ayrılır.
struct HalLinkRow: View {
    var body: some View {
        HStack(spacing: 10) {
            Link("hal.sungur.dev", destination: HalLinks.site)
            dot
            Link("GitHub", destination: HalLinks.source)
            dot
            Link("sungur.dev", destination: HalLinks.author)
            dot
            Link("@tahsingibi", destination: HalLinks.x)
        }
        .font(.system(size: 12))
    }

    private var dot: some View { Text("·").foregroundStyle(.tertiary) }
}
