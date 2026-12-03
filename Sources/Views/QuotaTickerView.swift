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

@MainActor final class MenuBarDigestModel: ObservableObject {
    @Published var digest = AppStore.MenuBarDigest()
}

/// Menü çubuğundaki tek Hâl öğesi: ajan durumu noktası, sırayla dönen kota
/// okuması (sağlayıcı logosu ve yüzdesi) ve Hâl logosuyla sıradaki vakit. Hepsi
/// tek bir öğede, menü çubuğu metniyle aynı boyda ve renkte durur.
struct MenuBarDigestView: View {
    @ObservedObject var model: MenuBarDigestModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        let digest = model.digest
        HStack(spacing: 7) {
            switch digest.agents {
            case .idle:
                EmptyView()
            case .working:
                Circle().fill(Color.green).frame(width: 6, height: 6)
            case .attention:
                // Ajan senden yanıt bekliyor: menü çubuğunda göze çarpan turuncu etiket.
                HStack(spacing: 3) {
                    Image(systemName: attentionSymbol(digest.attention))
                        .font(.system(size: 10.5, weight: .bold))
                    Text(attentionWord(digest.attention))
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .frame(height: 17)
                .background(Capsule().fill(Color.orange))
                .opacity(pulse ? 0.7 : 1)
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
                }
                .onDisappear { pulse = false }
            }
            if let quota = digest.quota {
                ZStack {
                    segment(icon: quota.icon.templateImage(size: 15), text: quota.text)
                        .id(quota.id)
                        .transition(reduceMotion ? .opacity : .asymmetric(
                            insertion: .move(edge: .bottom).combined(with: .opacity),
                            removal: .move(edge: .top).combined(with: .opacity)))
                }
                .clipped()
                .animation(.easeInOut(duration: reduceMotion ? 0.12 : 0.28), value: quota.id)
            }
            segment(icon: BrandIcon.app.templateImage(size: 15), text: digest.prayer)
        }
        .padding(.horizontal, 4)
        .frame(height: 22)
        .foregroundStyle(.primary)
        .fixedSize()
        .accessibilityHidden(true)
    }

    private func attentionSymbol(_ attention: AgentAttention?) -> String {
        switch attention {
        case .plan: return "list.bullet.clipboard.fill"
        case .permission: return "hand.raised.fill"
        default: return "questionmark.bubble.fill"
        }
    }

    private func attentionWord(_ attention: AgentAttention?) -> String {
        switch attention {
        case .plan: return L("Plan", "Plan")
        case .permission: return L("İzin", "Allow")
        default: return L("Soru", "Question")
        }
    }

    private func segment(icon: NSImage, text: String?) -> some View {
        HStack(spacing: 4) {
            Image(nsImage: icon).renderingMode(.template).resizable().frame(width: 15, height: 15)
            if let text {
                Text(text)
                    .font(.system(size: 13))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
        }
    }
}

/// Yerel düğme tek tıklama hedefi ve erişilebilirlik öğesi kalır.
final class MenuBarDigestHost: NSHostingView<MenuBarDigestView> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
