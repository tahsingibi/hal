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

// MARK: - Bir hesabın oturumları (sağlayıcı bölümünün içinde)

/// Bu hesabın oturumları: senden bir şey bekleyen en üstte ve turuncu, sonra
/// çalışanlar, sonra son 24 saattekilerin ilk ikisi; gerisi "daha fazla" ile açılır.
struct AgentSessionList: View {
    @EnvironmentObject private var store: AppStore
    let account: String
    @State private var expanded = false

    var body: some View {
        let now = store.now
        let mine = store.agentActivity.sessions.filter { $0.account == account }
        let active = mine.filter { $0.isWorking(at: now) }
        let recent = mine.filter { !$0.isWorking(at: now) && now.timeIntervalSince($0.lastActivity) < 24 * 3600 }
        let visibleRecent = expanded ? Array(recent.prefix(12)) : Array(recent.prefix(2))
        if !active.isEmpty || !recent.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(L("Oturumlar", "Sessions"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    let waiting = active.filter { $0.attention != nil }.count
                    if waiting > 0 {
                        StatusPill(text: Lf("%1$d seni bekliyor", "%1$d waiting for you", waiting), color: .orange)
                    } else if !active.isEmpty {
                        StatusPill(text: Lf("%1$d çalışıyor", "%1$d working", active.count), color: .green)
                    }
                }
                ForEach(active) { AgentWorkingRow(session: $0, now: now) }
                if !visibleRecent.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(visibleRecent) { AgentRecentRow(session: $0, now: now) }
                    }
                }
                if recent.count > 2 {
                    MoreLessButton(expanded: $expanded,
                                   more: Lf("%1$d oturum daha", "%1$d more sessions", min(recent.count, 12) - 2))
                }
            }
            .help(L("Yerel oturum günlüklerinden okunur; istemler ve yanıtlar okunmaz.",
                    "Read from local session logs; prompts and replies are never read."))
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
                LiveDot(color: waiting == nil ? .green : .orange)
                    .frame(width: 14)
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
                        .foregroundStyle(waiting == nil ? Color.green : Color.orange)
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
            .fill(waiting == nil ? Color.green.opacity(0.08) : Color.orange.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(waiting == nil ? Color.green.opacity(0.25) : Color.orange.opacity(0.45), lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { AgentSessionFocus.focus(session) }
        .help(L("Oturumun penceresine git", "Go to the session’s window"))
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
            Circle().fill(Color.primary.opacity(0.25)).frame(width: 5, height: 5)
                .frame(width: 14)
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
        .contentShape(Rectangle())
        .onTapGesture { AgentSessionFocus.focus(session) }
        .help(Lf("%1$@ · son 7 günde %2$@ token · pencereye gitmek için tıkla", "%1$@ · %2$@ tokens in 7 days · click to go to its window",
                 heading, AgentFormat.tokens(session.tokens.fresh)))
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

/// Bir hesabın bugünkü kullanımı, tek satır.
struct AgentAccountUsageView: View {
    @EnvironmentObject private var store: AppStore
    let account: String

    var body: some View {
        if let usage = store.agentActivity.accounts[account], usage.today.fresh > 0 {
            HStack(spacing: 6) {
                Image(systemName: "text.word.spacing")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                Text(summary(usage))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .help(L("Modelin bugün yeni işlediği token; önbellekten okunanlar sayılmaz.",
                    "Tokens the model newly processed today; cache reads aren’t counted."))
        }
    }

    private func summary(_ usage: AgentAccountUsage) -> String {
        var parts = [Lf("Bugün %1$@ token", "%1$@ tokens today", AgentFormat.tokens(usage.today.fresh))]
        if usage.sessionsToday > 0 { parts.append(Lf("%1$d oturum", "%1$d sessions", usage.sessionsToday)) }
        if usage.activeToday >= 60 { parts.append(TimeFormatters.duration(usage.activeToday)) }
        return parts.joined(separator: " · ")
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

/// Yalnızca çalışan oturumun yanında duran, hafifçe nabız atan nokta.
private struct LiveDot: View {
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        ZStack {
            Circle().fill(color.opacity(0.3)).frame(width: 12, height: 12).scaleEffect(pulse ? 1 : 0.5).opacity(pulse ? 0 : 1)
            Circle().fill(color).frame(width: 7, height: 7)
        }
        .frame(width: 12, height: 12)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) { pulse = true }
        }
    }
}

/// Bir oturumun çalıştığı pencereyi öne getirir: terminal, editör ya da ajanın
/// kendi uygulaması. Pencere başlığında oturumun başlığı ya da proje adı aranır;
/// bulunamazsa ajanın kendi uygulaması (yoksa ilk açık terminal) öne gelir.
@MainActor
enum AgentSessionFocus {
    private static let hosts: [String] = [
        "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "dev.warp.Warp-Stable",
        "net.kovidgoyal.kitty", "org.alacritty", "com.github.wez.wezterm",
        "com.microsoft.VSCode", "com.todesktop.230313mzl4w4u92", "dev.zed.Zed", "com.exafunction.windsurf",
        "com.openai.codex", "com.anthropic.claudefordesktop"
    ]

    static func focus(_ session: AgentSession) {
        let apps = NSWorkspace.shared.runningApplications.filter { hosts.contains($0.bundleIdentifier ?? "") }
        var best: (score: Int, app: NSRunningApplication, element: AXUIElement)?
        if AXIsProcessTrusted() {
            for app in apps {
                let ax = AXUIElementCreateApplication(app.processIdentifier)
                AXUIElementSetMessagingTimeout(ax, 0.2)
                for window in SwitcherWindowQuery.value(ax, kAXWindowsAttribute) as? [AXUIElement] ?? [] {
                    let title = (SwitcherWindowQuery.value(window, kAXTitleAttribute) as? String ?? "").lowercased()
                    guard !title.isEmpty else { continue }
                    var score = 0
                    if !session.title.isEmpty, title.contains(session.title.lowercased()) { score += 2 }
                    if !session.project.isEmpty, title.contains(session.project.lowercased()) { score += 1 }
                    if score > (best?.score ?? 0) { best = (score, app, window) }
                }
            }
        }
        if let best {
            let row = SwitcherWindow(id: "agent", pid: best.app.processIdentifier, bundleID: best.app.bundleIdentifier ?? "",
                                     appName: best.app.localizedName ?? "", title: "", icon: NSImage(), element: best.element,
                                     windowID: SwitcherWindowQuery.windowID(best.element), minimized: false, fullscreen: false,
                                     frame: nil, order: 0)
            SwitcherActivator.activate(row, sourcePID: NSWorkspace.shared.frontmostApplication?.processIdentifier)
            return
        }
        // Başlıkla eşleşen pencere yok: ajanın kendi uygulaması, yoksa ilk açık terminal ya da editör.
        let own = session.provider == .codex ? "com.openai.codex" : "com.anthropic.claudefordesktop"
        let fallback = apps.first { $0.bundleIdentifier == own } ?? apps.first
        fallback?.activate(options: [])
    }
}
