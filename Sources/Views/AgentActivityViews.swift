import AppKit
import SwiftUI

/// Ajan etkinliği için ortak biçimler.
enum AgentFormat {
    /// "claude-opus-5-5" → "Opus 5.5", "gpt-6.2-sol" → "GPT-6.2-sol".
    static func model(_ raw: String) -> String {
        guard !raw.isEmpty else { return L("Bilinmeyen model", "Unknown model") }
        var name = raw.lowercased()
        if name.hasPrefix("claude-") {
            name.removeFirst("claude-".count)
            // Tarih ekini (ör. -20260101) at.
            if let last = name.split(separator: "-").last, last.count == 8, Int(last) != nil {
                name = name.split(separator: "-").dropLast().joined(separator: "-")
            }
            let parts = name.split(separator: "-").map(String.init)
            guard let family = parts.first else { return raw }
            let version = parts.dropFirst().joined(separator: ".")
            return family.capitalized + (version.isEmpty ? "" : " " + version)
        }
        if name.hasPrefix("gpt-") { return "GPT-" + raw.dropFirst(4) }
        return raw
    }

    /// 1234 → "1,2 B", 2_400_000 → "2,4 Mn" (dile göre kısaltılır).
    static func tokens(_ value: Int) -> String {
        value.formatted(.number.notation(.compactName).precision(.fractionLength(0...1)).locale(Language.locale))
    }

    static func ago(_ date: Date, now: Date) -> String {
        let seconds = now.timeIntervalSince(date)
        if seconds < 60 { return L("az önce", "just now") }
        return Lf("%1$@ önce", "%1$@ ago", TimeFormatters.remaining(seconds))
    }
}

// MARK: - Model kullanımı (Kotalar sayfası)

/// Sağlayıcının modelleri: oturum penceresinde, bugün ve son 7 günde işlenen
/// token. Sağlayıcılar kalan token sayısını yayımlamaz, yalnızca yüzdeyi verir;
/// bu yüzden burada harcanan gösterilir, kalan yukarıdaki yüzdelerdedir.
struct AgentModelUsageList: View {
    @EnvironmentObject private var store: AppStore
    let provider: ProviderKind

    var body: some View {
        let models = store.agentActivity.models.filter { $0.provider == provider }
        if !models.isEmpty {
            let peak = max(1, models.map(\.week.fresh).max() ?? 1)
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Image(systemName: "cpu")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text(L("Modeller", "Models"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    Text(L("pencere · bugün · 7 gün", "window · today · 7 days"))
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
                ForEach(models) { usage in
                    row(usage, peak: peak)
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.04)))
        }
    }

    private func row(_ usage: AgentModelUsage, peak: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(AgentFormat.model(usage.model))
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text("\(AgentFormat.tokens(usage.window.fresh)) · \(AgentFormat.tokens(usage.today.fresh)) · \(AgentFormat.tokens(usage.week.fresh))")
                    .font(.system(size: 11, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.07))
                    Capsule().fill(Color.accentColor.opacity(0.55))
                        .frame(width: max(3, geo.size.width * CGFloat(usage.week.fresh) / CGFloat(peak)))
                }
            }
            .frame(height: 3)
        }
        .help(Lf(
            "%1$@ · oturum penceresinde %2$@, bugün %3$@, 7 günde %4$@ token. Önbellekten okunan (7 gün): %5$@. Son kullanım: %6$@.",
            "%1$@ · %2$@ in the session window, %3$@ today, %4$@ in 7 days. Read from cache (7 days): %5$@. Last used: %6$@.",
            AgentFormat.model(usage.model), AgentFormat.tokens(usage.window.fresh), AgentFormat.tokens(usage.today.fresh),
            AgentFormat.tokens(usage.week.fresh), AgentFormat.tokens(usage.week.cacheRead),
            AgentFormat.ago(usage.lastUsed, now: store.now)
        ))
    }
}

// MARK: - Oturumlar kartı

/// Hangi ajanın hangi oturumu, hangi işte, ne zamandır çalışıyor. Kotalar
/// sayfasının en üstünde durur: çalışanlar hep görünür, son 24 saattekilerin
/// ilk üçü görünür, gerisi tek tıkla açılır.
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
        let shownRecent = expanded ? Array(recent.prefix(15)) : Array(recent.prefix(3))
        VStack(alignment: .leading, spacing: 8) {
            header(active: active)
            if all.isEmpty || (active.isEmpty && recent.isEmpty) {
                Text(store.agentActivity.updatedAt == .distantPast
                     ? L("Oturumlar okunuyor…", "Reading sessions…")
                     : L("Son 24 saatte Claude Code ya da Codex oturumu yok.", "No Claude Code or Codex sessions in the last 24 hours."))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            let rows = active + shownRecent
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, session in
                    if index > 0 { Divider().opacity(0.3) }
                    AgentSessionRow(session: session, now: now)
                        .padding(.vertical, 6)
                }
            }
            if recent.count > 3 {
                Button {
                    withAnimation(.easeOut(duration: 0.2)) { expanded.toggle() }
                } label: {
                    HStack(spacing: 4) {
                        Text(expanded ? L("Daha az göster", "Show less")
                                      : Lf("%1$d oturum daha", "%1$d more sessions", min(recent.count, 15) - 3))
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                            .imageScale(.small)
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.04)))
        .help(L("Yerel oturum günlüklerinden okunur; istemler ve yanıtlar okunmaz.",
                "Read from local session logs; prompts and replies are never read."))
    }

    private func header(active: [AgentSession]) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            Text(L("Oturumlar", "Sessions"))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer(minLength: 4)
            if active.isEmpty {
                Text(L("çalışan yok", "none working"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
            } else {
                HStack(spacing: 4) {
                    Circle().fill(Color.green).frame(width: 6, height: 6)
                    Text(Lf("%1$d çalışıyor", "%1$d working", active.count))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.green)
                }
            }
        }
    }
}

private struct AgentSessionRow: View {
    @Environment(\.colorScheme) private var colorScheme
    let session: AgentSession
    let now: Date

    private var heading: String {
        if !session.title.isEmpty { return session.title }
        if !session.project.isEmpty { return session.project }
        return L("Adsız oturum", "Untitled session")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(nsImage: BrandIcon.from(id: session.provider.rawValue).image(dark: colorScheme == .dark, size: 14))
                .resizable()
                .interpolation(.high)
                .frame(width: 14, height: 14)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(heading)
                        .font(.system(size: 12.5, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 4)
                    status
                }
                Text(context)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(details)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
        .help(tooltip)
    }

    /// Klasör · dal · model
    private var context: String {
        var parts: [String] = []
        if !session.project.isEmpty { parts.append(session.project) }
        if !session.branch.isEmpty { parts.append(session.branch) }
        if !session.model.isEmpty { parts.append(AgentFormat.model(session.model)) }
        return parts.isEmpty ? (session.provider == .claude ? "Claude Code" : "Codex") : parts.joined(separator: " · ")
    }

    private var details: String {
        var parts = [Lf("7 günde %1$@ token", "%1$@ tokens in 7 days", AgentFormat.tokens(session.tokens.fresh))]
        parts.append(Lf("oturum %1$@ başladı", "started %1$@", AgentFormat.ago(session.startedAt, now: now)))
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private var status: some View {
        if session.isWorking(at: now), let start = session.turnStartedAt {
            label(Lf("Çalışıyor · %1$@", "Working · %1$@", TimeFormatters.remaining(now.timeIntervalSince(start))), color: .green)
        } else {
            Text(AgentFormat.ago(session.lastActivity, now: now))
                .font(.system(size: 10.5))
                .foregroundStyle(.tertiary)
                .fixedSize()
        }
    }

    private func label(_ text: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(color)
                .monospacedDigit()
        }
        .fixedSize()
    }

    private var tooltip: String {
        var lines = [heading, context]
        let models = session.tokensByModel.sorted { $0.value.fresh > $1.value.fresh }
        for (model, tokens) in models {
            lines.append(Lf("%1$@: %2$@ token (önbellekten %3$@)", "%1$@: %2$@ tokens (%3$@ from cache)",
                            AgentFormat.model(model), AgentFormat.tokens(tokens.fresh), AgentFormat.tokens(tokens.cacheRead)))
        }
        lines.append(Lf("Son etkinlik: %1$@", "Last activity: %1$@", AgentFormat.ago(session.lastActivity, now: now)))
        return lines.joined(separator: "\n")
    }
}
