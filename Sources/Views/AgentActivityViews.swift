import AppKit
import SwiftUI

/// Ajan etkinliği için ortak biçimler.
enum AgentFormat {
    /// Okunaklı token sayısı: "950", "270 bin", "3,7 milyon" (İngilizcede "270K", "3.7M").
    static func tokens(_ value: Int) -> String {
        let locale = Language.locale
        func number(_ x: Double) -> String {
            x.formatted(.number.precision(.fractionLength(x < 10 ? 0...1 : 0...0)).locale(locale))
        }
        switch value {
        case ..<1_000:
            return value.formatted(.number.locale(locale))
        case ..<1_000_000:
            return Lf("%1$@ bin", "%1$@K", number(Double(value) / 1_000))
        case ..<1_000_000_000:
            return Lf("%1$@ milyon", "%1$@M", number(Double(value) / 1_000_000))
        default:
            return Lf("%1$@ milyar", "%1$@B", number(Double(value) / 1_000_000_000))
        }
    }

    /// Geçen süre saat gibi: "4:05", "1:02:33".
    static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    static func ago(_ date: Date, now: Date) -> String {
        let seconds = now.timeIntervalSince(date)
        if seconds < 60 { return L("az önce", "just now") }
        return Lf("%1$@ önce", "%1$@ ago", TimeFormatters.remaining(seconds))
    }

    static func attention(_ attention: AgentAttention) -> String {
        switch attention {
        case .question: return L("Soru soruyor", "Asking you")
        case .plan: return L("Plan onayı bekliyor", "Waiting for plan approval")
        case .permission: return L("İzin bekliyor", "Waiting for permission")
        }
    }

    static func tint(_ provider: ProviderKind) -> Color { Color(hex: provider.accentHex) }
}

// MARK: - Oturumlar kartı

/// Hangi ajanın hangi oturumu, hangi projede, ne zamandır çalışıyor; senden
/// bir şey bekleyen oturum en üstte ve turuncu. Çalışanlar hep görünür; son
/// 24 saattekilerin ilk ikisi görünür, gerisi "daha fazla" ile açılır.
struct AgentLiveCard: View {
    @EnvironmentObject private var store: AppStore
    @State private var expanded = false

    private var sessions: [AgentSession] {
        store.agentActivity.sessions.filter { session in
            (session.provider == .claude && store.settings.claudeEnabled)
                || (session.provider == .codex && store.settings.codexEnabled)
        }
    }

    var body: some View {
        let now = store.now
        let all = sessions
        let active = all.filter { $0.isWorking(at: now) }
        let recent = all.filter { !$0.isWorking(at: now) && now.timeIntervalSince($0.lastActivity) < 24 * 3600 }
        let visibleRecent = expanded ? Array(recent.prefix(12)) : Array(recent.prefix(active.isEmpty ? 3 : 2))
        VStack(alignment: .leading, spacing: 8) {
            header(active: active)
            if active.isEmpty && recent.isEmpty {
                Text(store.agentActivity.updatedAt == .distantPast
                     ? L("Oturumlar okunuyor…", "Reading sessions…")
                     : L("Son 24 saatte Claude Code ya da Codex oturumu yok.", "No Claude Code or Codex sessions in the last 24 hours."))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            if !active.isEmpty {
                VStack(spacing: 4) {
                    ForEach(active) { AgentWorkingRow(session: $0, now: now) }
                }
            }
            if !visibleRecent.isEmpty {
                VStack(spacing: 0) {
                    ForEach(visibleRecent) { AgentRecentRow(session: $0, now: now) }
                }
            }
            if recent.count > visibleRecent.count || expanded {
                MoreLessButton(expanded: $expanded,
                               more: Lf("%1$d oturum daha", "%1$d more sessions", max(0, min(recent.count, 12) - visibleRecent.count)))
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.04)))
        .help(L("Yerel oturum günlüklerinden okunur; istemler ve yanıtlar okunmaz.",
                "Read from local session logs; prompts and replies are never read."))
    }

    private func header(active: [AgentSession]) -> some View {
        let waiting = active.filter { $0.attention != nil }.count
        return HStack(spacing: 6) {
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            Text(L("Oturumlar", "Sessions"))
                .font(.system(size: 12, weight: .semibold))
            Spacer(minLength: 4)
            if waiting > 0 {
                StatusPill(text: Lf("%1$d seni bekliyor", "%1$d waiting for you", waiting), color: .orange)
            } else if !active.isEmpty {
                StatusPill(text: Lf("%1$d çalışıyor", "%1$d working", active.count), color: .green)
            } else {
                Text(L("çalışan yok", "none working"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
            }
        }
    }
}

/// Çalışan oturum: proje, geçen süre, görevin başlığı ve bu görevde yazılan token.
private struct AgentWorkingRow: View {
    let session: AgentSession
    let now: Date

    var body: some View {
        let waiting = session.attention
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                ProviderGlyph(provider: session.provider)
                Text(session.project.isEmpty ? (session.provider == .claude ? "Claude Code" : "Codex") : session.project)
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if !session.branch.isEmpty {
                    Text(session.branch)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .layoutPriority(-1)
                }
                Spacer(minLength: 4)
                if let start = session.turnStartedAt {
                    Text(AgentFormat.clock(now.timeIntervalSince(start)))
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(waiting == nil ? AgentFormat.tint(session.provider) : .orange)
                        .fixedSize()
                }
            }
            if let waiting {
                HStack(spacing: 5) {
                    Image(systemName: waiting == .question ? "questionmark.bubble.fill" : "hand.raised.fill")
                        .font(.system(size: 10.5))
                    Text(AgentFormat.attention(waiting))
                        .font(.system(size: 11.5, weight: .semibold))
                    if let since = session.attentionSince {
                        Text("· " + AgentFormat.ago(since, now: now))
                            .font(.system(size: 11))
                            .opacity(0.8)
                    }
                }
                .foregroundStyle(.orange)
                .padding(.leading, 20)
            }
            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.leading, 20)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(waiting == nil ? Color.primary.opacity(0.04) : Color.orange.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(waiting == nil ? Color.clear : Color.orange.opacity(0.45), lineWidth: 1))
    }

    /// Görevin başlığı · bu görevde yazılan token.
    private var detail: String {
        var parts: [String] = []
        if !session.title.isEmpty { parts.append(session.title) }
        if session.turnOutput > 0 { parts.append(Lf("%1$@ token yazdı", "wrote %1$@ tokens", AgentFormat.tokens(session.turnOutput))) }
        return parts.isEmpty ? L("Çalışıyor", "Working") : parts.joined(separator: " · ")
    }
}

/// Son oturum: tek satır; proje, başlık ve ne kadar önce.
private struct AgentRecentRow: View {
    let session: AgentSession
    let now: Date

    var body: some View {
        HStack(spacing: 6) {
            ProviderGlyph(provider: session.provider)
                .opacity(0.7)
            Text(heading)
                .font(.system(size: 11.5))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 4)
            Text(AgentFormat.ago(session.lastActivity, now: now))
                .font(.system(size: 10.5))
                .foregroundStyle(.tertiary)
                .fixedSize()
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 8)
        .help(Lf("%1$@ · son 7 günde %2$@ token", "%1$@ · %2$@ tokens in 7 days", heading, AgentFormat.tokens(session.tokens.fresh)))
    }

    private var heading: String {
        let project = session.project
        let title = session.title
        switch (project.isEmpty, title.isEmpty) {
        case (false, false): return "\(project) · \(title)"
        case (false, true): return project
        case (true, false): return title
        case (true, true): return session.provider == .claude ? "Claude Code" : "Codex"
        }
    }
}

// MARK: - Hesap kullanımı (sağlayıcı bölümünün içinde)

/// Bir hesabın token kullanımı: kapalıyken tek satır, açıkken ayrıntı.
struct AgentAccountUsageView: View {
    @EnvironmentObject private var store: AppStore
    let account: String
    let expanded: Bool

    var body: some View {
        if let usage = store.agentActivity.accounts[account], usage.week.fresh > 0 {
            if expanded {
                VStack(alignment: .leading, spacing: 6) {
                    VStack(spacing: 5) {
                        row(L("Bu oturum penceresinde", "In this session window"), AgentFormat.tokens(usage.window.fresh))
                        row(L("Bugün", "Today"), AgentFormat.tokens(usage.today.fresh))
                        row(L("Son 7 gün", "Last 7 days"), AgentFormat.tokens(usage.week.fresh))
                        if usage.sessionsToday > 0 {
                            row(L("Bugünkü oturum", "Sessions today"), "\(usage.sessionsToday)")
                        }
                        if usage.activeToday >= 60 {
                            row(L("Bugün çalışma süresi", "Working time today"), TimeFormatters.duration(usage.activeToday))
                        }
                        if let project = usage.topProjectToday {
                            row(L("Bugün en çok", "Most today"), project)
                        }
                    }
                    Text(L("Token: modelin yeni işlediği giriş ve çıkış; önbellekten okunanlar sayılmaz. Sağlayıcılar kalan token sayısını yayımlamaz; kalan kısım yukarıdaki yüzdelerdedir.",
                           "Tokens: new input and output the model processed; cache reads aren’t counted. Providers don’t publish remaining tokens; what’s left is in the percentages above."))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.04)))
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "text.word.spacing")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                    Text(summary(usage))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }

    private func summary(_ usage: AgentAccountUsage) -> String {
        var parts = [Lf("Bugün %1$@ token", "%1$@ tokens today", AgentFormat.tokens(usage.today.fresh))]
        if usage.sessionsToday > 0 { parts.append(Lf("%1$d oturum", "%1$d sessions", usage.sessionsToday)) }
        if usage.activeToday >= 60 { parts.append(TimeFormatters.duration(usage.activeToday)) }
        return parts.joined(separator: " · ")
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.system(size: 11.5)).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value).font(.system(size: 11.5, weight: .medium)).monospacedDigit().lineLimit(1)
        }
    }
}

// MARK: - Günün özeti (sayfanın en altında)

struct AgentTodaySummary: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        let today = store.agentActivity.today
        if today.today.fresh > 0 || today.sessionsToday > 0 {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 6) {
                    Image(systemName: "sun.max")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text(L("Bugün", "Today"))
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Text(L("tüm yapay zekâlar", "all AI"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    tile(L("Token", "Tokens"), AgentFormat.tokens(today.today.fresh), symbol: "text.word.spacing")
                    tile(L("Çalışma süresi", "Working time"), TimeFormatters.duration(today.activeToday), symbol: "timer")
                    tile(L("Oturum", "Sessions"), "\(today.sessionsToday)", symbol: "rectangle.stack")
                    tile(L("En çok", "Most"), today.topProjectToday ?? "—", symbol: "folder")
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.04)))
        }
    }

    private func tile(_ title: String, _ value: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(title, systemImage: symbol)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .labelStyle(.titleAndIcon)
            Text(value)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.04)))
    }
}

// MARK: - Parçalar

struct ProviderGlyph: View {
    @Environment(\.colorScheme) private var colorScheme
    let provider: ProviderKind

    var body: some View {
        Image(nsImage: BrandIcon.from(id: provider.rawValue).image(dark: colorScheme == .dark, size: 14))
            .resizable()
            .interpolation(.high)
            .frame(width: 14, height: 14)
    }
}

struct StatusPill: View {
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(color)
        }
        .fixedSize()
    }
}

struct MoreLessButton: View {
    @Binding var expanded: Bool
    var more: String = L("Daha fazla", "Show more")

    var body: some View {
        Button {
            withAnimation(.easeOut(duration: 0.2)) { expanded.toggle() }
        } label: {
            HStack(spacing: 4) {
                Text(expanded ? L("Daha az", "Show less") : more)
                Image(systemName: expanded ? "chevron.up" : "chevron.down").imageScale(.small)
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
