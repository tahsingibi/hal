import AppKit
import SwiftUI

enum QuotaRotation {
    static func next(in ids: [String], after current: String?) -> String? {
        guard !ids.isEmpty else { return nil }
        guard let current, let index = ids.firstIndex(of: current) else { return ids.first }
        return ids[(index + 1) % ids.count]
    }
}
struct QuotaTickerValue: Equatable {
    var id: String
    var title: String
    var icon: BrandIcon
}
@MainActor final class QuotaTickerModel: ObservableObject {
    @Published var value = QuotaTickerValue(id: "", title: "…", icon: .app)
}
struct QuotaTickerView: View {
    @ObservedObject var model: QuotaTickerModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        ZStack {
            HStack(spacing: 5) {
                Image(nsImage: model.value.icon.templateImage(size: 16)).renderingMode(.template).frame(width: 16, height: 16)
                Text(model.value.title).font(.system(size: 12)).monospacedDigit()
                    .contentTransition(.numericText())
            }
            .id(model.value.id)
            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .move(edge: .top).combined(with: .opacity)))
        }
        .frame(width: 68, height: 22)
        .foregroundStyle(.primary)
        .clipped()
        .animation(.easeInOut(duration: reduceMotion ? 0.12 : 0.28), value: model.value)
        .accessibilityHidden(true)
    }
}
/// Preserve the native status button as the sole hit target and AX element.
final class QuotaTickerHost: NSHostingView<QuotaTickerView> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

// MARK: - Tek öğe menü çubuğu

/// Menü çubuğundaki tek Hâl öğesi: ajan durumu noktası, sırayla dönen kota
/// okuması (sağlayıcı logosu ve yüzdesi) ve Hâl logosuyla sıradaki vakit. Hepsi
/// tek bir öğede, menü çubuğu metniyle aynı boyda ve renkte durur.
///
/// Değer doğrudan verilir (gözlenen bir model yerine): öğenin genişliği yeni
/// içerikle aynı anda ölçülür, içerik değişince parçalar üst üste binmez.
struct MenuBarDigestView: View {
    var digest: AppStore.MenuBarDigest
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 7) {
            // Vakit her zaman SS:dd biçiminde, genişliği sabit; değişken kota ona yaslanır.
            segment(icon: BrandIcon.app.templateImage(size: 15), text: digest.prayer)
            if digest.showsAgents {
                // Ajan noktası, ait olduğu kotanın hemen önünde. Her durumda aynı yuvayı
                // kaplar; ajan başlayıp bitince öğe kaymaz.
                AgentStatusDot(state: digest.agents, attention: digest.attention)
                    .frame(width: 12, height: 12)
            }
            if let quota = digest.quota {
                segment(icon: quota.icon.templateImage(size: 15), text: quota.text, tint: Self.tint(quota.percent),
                        reserve: Self.quotaReserve)
                    .id(quota.id)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .move(edge: .bottom).combined(with: .opacity),
                        removal: .move(edge: .top).combined(with: .opacity)))
            }
        }
        .padding(.horizontal, 4)
        .frame(height: 22)
        .clipped()
        .animation(.easeInOut(duration: reduceMotion ? 0.12 : 0.28), value: digest.quota?.id)
        .foregroundStyle(.primary)
        .fixedSize()
        .accessibilityHidden(true)
    }

    /// Dolmak üzere olan kota paneli açmadan görünsün: %80'de turuncu, %95'te kırmızı.
    static func tint(_ percent: Double) -> Color? {
        if percent >= 0.95 { return .red }
        if percent >= 0.8 { return .orange }
        return nil
    }

    /// Değişen değerler sabit genişlikte bir yuvaya yazılır: yüzde 9'dan 100'e
    /// çıksa, sağlayıcı değişse ya da metin kalınlaşsa da öğenin genişliği, yani
    /// tıklama alanı ve soldaki menü çubuğu öğelerinin yeri oynamaz. Yuva en geniş
    /// olası metinle (kalın "100%") ölçülür; metin ikona yaslanır, artan boşluk
    /// öğenin sağ ucunda kalır. Kota bu yüzden en sonda durur.
    private func segment(icon: NSImage, text: String?, tint: Color? = nil, reserve: String? = nil) -> some View {
        HStack(spacing: 4) {
            Image(nsImage: icon).renderingMode(.template).resizable().frame(width: 15, height: 15)
            if let text {
                let label = Text(text)
                    .font(.system(size: 13, weight: tint == nil ? .regular : .semibold))
                    .monospacedDigit()
                    .foregroundStyle(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.primary))
                    .lineLimit(1)
                    .fixedSize()
                if let reserve {
                    Text(reserve)
                        .font(.system(size: 13, weight: .semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                        .hidden()
                        .overlay(alignment: .leading) { label }
                } else {
                    label
                }
            }
        }
    }

    /// Kota yuvasının ölçüldüğü en geniş metin.
    static let quotaReserve = "100%"
}

/// Ajan durumu: boştayken soluk halka; çalışırken yeşil nokta; senden yanıt beklerken (soru, plan
/// onayı, izin) içinde soru işareti olan, yavaşça nabız atan turuncu nokta.
private struct AgentStatusDot: View {
    let state: AppStore.MenuBarDigest.AgentState
    let attention: AgentAttention?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        switch state {
        case .idle:
            // Kapalı bir durum ışığı: yer tutar ama dikkat çekmez.
            Circle().strokeBorder(Color.primary.opacity(0.35), lineWidth: 1).frame(width: 6, height: 6)
        case .working:
            Circle().fill(Color.green).frame(width: 7, height: 7)
        case .attention:
            ZStack {
                Circle().fill(Color.orange)
                Text(attention == .permission ? "!" : "?")
                    .font(.system(size: 8.5, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(width: 12, height: 12)
            .scaleEffect(pulse ? 1 : 0.86)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1).repeatForever(autoreverses: true)) { pulse = true }
            }
            .onDisappear { pulse = false }
        }
    }
}

/// Yerel düğme tek tıklama hedefi ve erişilebilirlik öğesi kalır.
final class MenuBarDigestHost: NSHostingView<MenuBarDigestView> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
