import Foundation

/// Bir yanıtın token sayıları. `fresh` modelin yeni işlediği (giriş + önbelleğe
/// yazma + çıkış), `cacheRead` önbellekten okunan kısımdır; önbellek okumaları
/// çok büyük sayılar tutar ama limitlere çok az yansır, bu yüzden ayrı durur.
struct AgentTokenCount: Equatable, Sendable {
    var input = 0
    var cacheWrite = 0
    var cacheRead = 0
    var output = 0

    var fresh: Int { input + cacheWrite + output }
    var all: Int { fresh + cacheRead }

    static func + (lhs: Self, rhs: Self) -> Self {
        Self(input: lhs.input + rhs.input, cacheWrite: lhs.cacheWrite + rhs.cacheWrite,
             cacheRead: lhs.cacheRead + rhs.cacheRead, output: lhs.output + rhs.output)
    }
}

/// Ajanın senden beklediği şey.
enum AgentAttention: Equatable, Sendable {
    /// Bir soru sordu (Claude `AskUserQuestion`, Codex `request_user_input`).
    case question
    /// Planını onaylamanı bekliyor (Claude `ExitPlanMode`).
    case plan
    /// Bir aracı çalıştırmak için izin istiyor. Günlük izin penceresini yazmaz;
    /// normalde anında biten bir aracın sonucu gecikince izin beklediği anlaşılır.
    case permission
}

/// Bir ajan oturumu: Claude Code ya da Codex'te açılmış bir konuşma.
struct AgentSession: Identifiable, Equatable, Sendable {
    var id: String { "\(account):\(sessionID)" }
    var provider: ProviderKind
    /// Hangi hesaba ait: "claude", "claude-is" (ek Claude profili) ya da "codex".
    var account: String
    var sessionID: String
    /// Ajanın kendi verdiği kısa başlık (Claude `ai-title`, Codex `thread_name`).
    var title: String
    var project: String
    var branch: String
    var startedAt: Date
    var lastActivity: Date
    /// Açık bir görev varsa başladığı an.
    var turnStartedAt: Date?
    /// Son görevin bittiği an.
    var turnEndedAt: Date?
    var attention: AgentAttention?
    /// Beklemenin başladığı an.
    var attentionSince: Date?
    /// Son 7 günde işlenen token.
    var tokens = AgentTokenCount()
    /// Açık görevde ajanın yazdığı token.
    var turnOutput = 0

    /// Görevi açık ve son on dakikada bir şey yazdıysa çalışıyordur. Uzun bir
    /// komut çalışırken günlüğe dakikalarca yazılmayabilir; on dakikadan uzun
    /// ses vermeyen açık görev ise yarıda kalmış sayılır. Senden bir şey
    /// bekleyen oturum, beklediği sürece çalışıyor sayılır.
    func isWorking(at now: Date) -> Bool {
        guard turnStartedAt != nil else { return false }
        if attention != nil { return now.timeIntervalSince(lastActivity) < 6 * 3600 }
        return now.timeIntervalSince(lastActivity) < 10 * 60
    }
}

/// Bir hesabın (Claude, ek Claude profili ya da Codex) kullanım özeti.
struct AgentAccountUsage: Equatable, Sendable {
    /// Sağlayıcının 5 saatlik oturum penceresi içinde.
    var window = AgentTokenCount()
    var today = AgentTokenCount()
    var week = AgentTokenCount()
    var sessionsToday = 0
    /// Bugün ajanın gerçekten çalıştığı süre (yanıtlar arası beş dakikadan kısa boşluklar).
    var activeToday: TimeInterval = 0
    var topProjectToday: String?
}

struct AgentActivitySnapshot: Equatable, Sendable {
    var sessions: [AgentSession] = []
    /// Hesap kimliğine göre ("claude", "claude-is", "codex").
    var accounts: [String: AgentAccountUsage] = [:]
    /// Bugün en çok token işlenen proje (bütün hesaplar).
    var topProjectToday: String?
    var updatedAt: Date = .distantPast

    /// Bütün hesapların bugünkü toplamı.
    var today: AgentAccountUsage {
        var total = AgentAccountUsage()
        for usage in accounts.values {
            total.today = total.today + usage.today
            total.sessionsToday += usage.sessionsToday
            total.activeToday += usage.activeToday
        }
        total.topProjectToday = topProjectToday
        return total
    }
}

/// Claude Code ve Codex'in yerel oturum günlüklerini okur. Yalnızca token
/// sayıları, zamanlar, klasör ve dal adları, ajanların kendi verdiği oturum
/// başlıkları ve senden yanıt bekleyen araçların adları alınır; istemler,
/// yanıtlar ve araç çıktıları hiç çözümlenmez. Dosyalar yalnızca eklenen
/// kısımlarıyla okunur, böylece her tarama ucuzdur. Hiçbir şey ağa gönderilmez.
final class AgentActivity: @unchecked Sendable {
    static let shared = AgentActivity()

    /// Bundan eski kayıtlar tutulmaz.
    static let horizon: TimeInterval = 7 * 86_400
    /// Bundan uzun satırlar (ör. dev araç çıktıları) çözümlenmez.
    private static let maximumLine = 4 << 20
    /// Normalde anında biten araçlar: sonuçları bu kadar gecikirse izin bekleniyordur.
    private static let quickTools: Set<String> = ["Edit", "Write", "MultiEdit", "NotebookEdit", "Read", "Glob", "Grep",
                                                  "WebFetch", "WebSearch"]
    private static let permissionDelay: TimeInterval = 8

    private let queue = DispatchQueue(label: "hal.agent-activity", qos: .utility)

    private struct FileCursor {
        var offset: UInt64 = 0
        var inode: UInt64 = 0
        var state = LogState()
    }

    /// Satırdan satıra taşınan dosya bağlamı.
    private struct LogState {
        var session = ""
        var project = ""
        var branch = ""
        var codexSubagent = false
        var codexRoot = ""
        var codexHeaderRead = false
        var codexLastTotal = 0
        var sawUsageRecords = false
    }

    private struct Record {
        var account: String
        var date: Date
        var session: String
        var tokens: AgentTokenCount
    }

    private struct PendingTool {
        var kind: Kind
        var since: Date
        enum Kind { case question, plan, quick }
    }

    private var cursors: [String: FileCursor] = [:]
    private var records: [String: Record] = [:]
    private var sessions: [String: AgentSession] = [:]
    /// Oturum kimliğine göre sonucu gelmemiş, senden yanıt bekleyebilecek araçlar.
    private var pending: [String: [String: PendingTool]] = [:]
    private var codexTitles: [String: String] = [:]
    private var codexTitlesModified: Date = .distantPast

    // MARK: Hesaplar

    /// Claude Code'un yapılandırma klasörleri: varsayılan `~/.claude` ve
    /// `CLAUDE_CONFIG_DIR` ile açılmış `~/.claude-<ad>` profilleri.
    struct ClaudeProfile: Equatable, Sendable {
        /// "claude" ya da "claude-<ad>".
        var account: String
        /// Ek profilin görünen adı; varsayılanda nil.
        var name: String?
        /// Ek profilin klasörü; varsayılanda nil.
        var directory: URL?
    }

    static func claudeProfiles(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [ClaudeProfile] {
        var profiles = [ClaudeProfile(account: "claude", name: nil, directory: nil)]
        let names = (try? FileManager.default.contentsOfDirectory(atPath: home.path)) ?? []
        for name in names.sorted() where name.hasPrefix(".claude-") {
            let folder = home.appendingPathComponent(name, isDirectory: true)
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory), isDirectory.boolValue,
                  FileManager.default.fileExists(atPath: folder.appendingPathComponent(".claude.json").path)
                    || FileManager.default.fileExists(atPath: folder.appendingPathComponent("projects").path)
            else { continue }
            let suffix = String(name.dropFirst(".claude-".count))
            guard !suffix.isEmpty else { continue }
            profiles.append(ClaudeProfile(account: "claude-\(suffix)", name: suffix.capitalized, directory: folder))
        }
        return profiles
    }

    // MARK: Okuma

    /// Değişen günlükleri okuyup güncel özeti döndürür. Ana iş parçacığını bekletmez.
    /// `windowStarts`: hesap kimliğine göre 5 saatlik oturum penceresinin başlangıcı.
    func refresh(windowStarts: [String: Date] = [:]) async -> AgentActivitySnapshot {
        await withCheckedContinuation { continuation in
            queue.async {
                self.scan()
                continuation.resume(returning: self.snapshot(windowStarts: windowStarts, now: Date()))
            }
        }
    }

    private var home: URL { FileManager.default.homeDirectoryForCurrentUser }

    private func scan() {
        let now = Date()
        let cutoff = now.addingTimeInterval(-Self.horizon)
        loadCodexTitles()
        for profile in Self.claudeProfiles(home: home) {
            let roots = profile.directory.map { [$0.appendingPathComponent("projects")] }
                ?? [home.appendingPathComponent(".claude/projects"), home.appendingPathComponent(".config/claude/projects")]
            for folder in roots {
                for file in files(in: folder, suffix: ".jsonl", depth: 2, since: cutoff) {
                    read(file, account: profile.account, now: now)
                }
            }
        }
        let codexHome = ProcessInfo.processInfo.environment["CODEX_HOME"].map { URL(fileURLWithPath: $0) }
            ?? home.appendingPathComponent(".codex")
        for file in files(in: codexHome.appendingPathComponent("sessions"), suffix: ".jsonl", depth: 4, since: cutoff)
        where file.lastPathComponent.hasPrefix("rollout-") {
            read(file, account: "codex", now: now)
        }
        prune(before: cutoff)
    }

    /// Belirli derinlikteki, `since` sonrasında değişmiş dosyalar.
    private func files(in folder: URL, suffix: String, depth: Int, since: Date) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: folder, includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        var result: [URL] = []
        let base = folder.pathComponents.count
        for case let url as URL in enumerator {
            if url.pathComponents.count - base > depth { enumerator.skipDescendants(); continue }
            guard url.lastPathComponent.hasSuffix(suffix),
                  let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey]),
                  values.isRegularFile == true, let modified = values.contentModificationDate, modified >= since
            else { continue }
            result.append(url)
        }
        return result
    }

    /// Dosyanın son okunan yerden sonrasını satır satır işler.
    private func read(_ url: URL, account: String, now: Date) {
        let path = url.path
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              let size = (attributes[.size] as? NSNumber)?.uint64Value else { return }
        let inode = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0
        var cursor = cursors[path] ?? FileCursor()
        // Dosya kısaldıysa ya da yerine yenisi geldiyse baştan okunur.
        if cursor.inode != inode || size < cursor.offset { cursor = FileCursor(); cursor.inode = inode }
        guard size > cursor.offset, let handle = try? FileHandle(forReadingFrom: url) else {
            cursors[path] = cursor
            return
        }
        defer { try? handle.close() }
        try? handle.seek(toOffset: cursor.offset)
        var buffer = Data()
        var consumed = cursor.offset
        while let chunk = try? handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            buffer.append(chunk)
            var start = buffer.startIndex
            while let newline = buffer[start...].firstIndex(of: 0x0A) {
                let line = buffer[start..<newline]
                if line.count <= Self.maximumLine {
                    if account == "codex" {
                        parseCodex(Data(line), state: &cursor.state, now: now)
                    } else {
                        parseClaude(Data(line), account: account, state: &cursor.state, now: now)
                    }
                }
                consumed += UInt64(newline - start + 1)
                start = buffer.index(after: newline)
            }
            buffer = Data(buffer[start...])
            // Sonu gelmemiş dev bir satır belleği şişirmesin; atlanır.
            if buffer.count > Self.maximumLine {
                consumed += UInt64(buffer.count)
                buffer.removeAll()
            }
        }
        cursor.offset = consumed
        cursors[path] = cursor
    }

    // MARK: Claude

    private func parseClaude(_ line: Data, account: String, state: inout LogState, now: Date) {
        if line.contains(#""type":"ai-title""#) {
            guard let json = object(line), let id = json["sessionId"] as? String,
                  let title = json["aiTitle"] as? String, !title.isEmpty else { return }
            update(.claude, account, id) { $0.title = title }
            return
        }
        let isAssistant = line.contains(#""type":"assistant""#)
        let isUser = !isAssistant && line.contains(#""type":"user""#)
        guard isAssistant || isUser else { return }
        // Yan ajanların (subagent) satırları görev açmaz ya da kapatmaz; tokenları sayılır.
        let sidechain = line.contains(#""isSidechain":true"#)

        if isUser {
            // Araç çıktıları büyük olabilir ve görevi yalnızca sürdürür; tam çözümlemeye
            // gerek yok. Yalnızca bekleyen araçların kimlikleri aranır.
            if line.contains(#""tool_result""#) {
                guard let id = sessionID(in: line) ?? state.session.nilIfEmpty else { return }
                let key = "\(account):\(id)"
                if let waiting = pending[key], !waiting.isEmpty {
                    for callID in toolUseIDs(in: line) { pending[key]?[callID] = nil }
                }
                touch(.claude, account, id, at: timestamp(in: line) ?? now)
                return
            }
            guard !sidechain, let json = object(line), json["isMeta"] as? Bool != true else { return }
            adopt(json, into: &state)
            let date = date(json["timestamp"]) ?? now
            let text = messageText(json)
            // Kesinti ya da yerel komut çıktısı açık görevi kapatır.
            if text.hasPrefix("[Request interrupted by user") || text.hasPrefix("<local-command-std") {
                end(.claude, account, state.session, at: date)
                return
            }
            if text.hasPrefix("<command-name>") { return }
            begin(.claude, account, state: state, at: date)
            return
        }

        guard let json = object(line), let message = json["message"] as? [String: Any] else { return }
        adopt(json, into: &state)
        let date = date(json["timestamp"]) ?? now
        let model = message["model"] as? String ?? ""
        if let usage = message["usage"] as? [String: Any], !model.isEmpty, !model.hasPrefix("<") {
            let tokens = AgentTokenCount(
                input: int(usage["input_tokens"]), cacheWrite: int(usage["cache_creation_input_tokens"]),
                cacheRead: int(usage["cache_read_input_tokens"]), output: int(usage["output_tokens"]))
            let id = message["id"] as? String ?? ""
            let request = json["requestId"] as? String ?? ""
            let key = id.isEmpty && request.isEmpty ? "\(account):\(state.session):\(date.timeIntervalSince1970)" : "\(account):\(id):\(request)"
            record(key: key, Record(account: account, date: date, session: state.session, tokens: tokens), provider: .claude)
        }
        guard !state.session.isEmpty else { return }
        touch(.claude, account, state.session, at: date)
        // Senden yanıt bekleyebilecek araç çağrıları; yan ajanınki de pencereyi açar.
        for block in message["content"] as? [[String: Any]] ?? [] where block["type"] as? String == "tool_use" {
            guard let callID = block["id"] as? String, let name = block["name"] as? String else { continue }
            let kind: PendingTool.Kind?
            switch name {
            case "AskUserQuestion": kind = .question
            case "ExitPlanMode": kind = .plan
            default: kind = Self.quickTools.contains(name) ? .quick : nil
            }
            if let kind { pending["\(account):\(state.session)", default: [:]][callID] = PendingTool(kind: kind, since: date) }
        }
        guard !sidechain else { return }
        switch message["stop_reason"] as? String {
        case "end_turn", "stop_sequence", "max_tokens", "refusal":
            end(.claude, account, state.session, at: date)
        case "tool_use":
            update(.claude, account, state.session) { if $0.turnStartedAt == nil { $0.turnStartedAt = date } }
        default:
            break
        }
    }

    private func adopt(_ json: [String: Any], into state: inout LogState) {
        if let id = json["sessionId"] as? String, !id.isEmpty { state.session = id }
        if let cwd = json["cwd"] as? String, !cwd.isEmpty { state.project = (cwd as NSString).lastPathComponent }
        if let branch = json["gitBranch"] as? String { state.branch = branch == "HEAD" ? "" : branch }
    }

    /// Kişinin kendi yazdığı metin; araç sonuçları hariç.
    private func messageText(_ json: [String: Any]) -> String {
        let content = (json["message"] as? [String: Any])?["content"]
        if let text = content as? String { return text.trimmingCharacters(in: .whitespacesAndNewlines) }
        let blocks = content as? [[String: Any]] ?? []
        return blocks.compactMap { $0["type"] as? String == "text" ? $0["text"] as? String : nil }
            .joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Codex

    private func parseCodex(_ line: Data, state: inout LogState, now: Date) {
        let account = "codex"
        let owner = owner(state)
        // Codex sana soru sorduğunda bir araç çağırır; sonucu senin yanıtındır.
        if line.contains(#""type":"response_item""#) {
            let asks = line.contains("request_user_input")
            let waiting = !(pending["\(account):\(owner)"]?.isEmpty ?? true)
            guard asks || (waiting && line.contains("_output")),
                  let json = object(line), let payload = json["payload"] as? [String: Any],
                  let callID = payload["call_id"] as? String else { return }
            let date = date(json["timestamp"]) ?? now
            switch payload["type"] as? String {
            case "function_call", "custom_tool_call":
                if (payload["name"] as? String)?.hasPrefix("request_user_input") == true {
                    pending["\(account):\(owner)", default: [:]][callID] = PendingTool(kind: .question, since: date)
                }
            case "function_call_output", "custom_tool_call_output":
                pending["\(account):\(owner)"]?[callID] = nil
            default:
                break
            }
            touch(.codex, account, owner, at: date)
            return
        }
        let interesting = line.contains(#""type":"session_meta""#) || line.contains(#""type":"turn_context""#)
            || line.contains(#""type":"token_usage_record""#)
            || (line.contains(#""type":"event_msg""#)
                && (line.contains(#""type":"token_count""#) || line.contains(#""type":"task_started""#)
                    || line.contains(#""type":"task_complete""#) || line.contains(#""type":"turn_aborted""#)))
        guard interesting, let json = object(line), let payload = json["payload"] as? [String: Any] else { return }
        let date = date(json["timestamp"]) ?? now
        switch json["type"] as? String {
        case "session_meta":
            guard !state.codexHeaderRead else { return }
            state.codexHeaderRead = true
            state.session = payload["id"] as? String ?? ""
            if let cwd = payload["cwd"] as? String, !cwd.isEmpty { state.project = (cwd as NSString).lastPathComponent }
            if let git = payload["git"] as? [String: Any], let branch = git["branch"] as? String { state.branch = branch }
            let source = payload["source"] as? [String: Any]
            state.codexSubagent = source?["subagent"] != nil || source?["internal"] != nil
            let root = payload["session_id"] as? String ?? ""
            if state.codexSubagent, !root.isEmpty, root != state.session { state.codexRoot = root }
            guard !state.codexSubagent, !state.session.isEmpty else { return }
            let started = self.date(payload["timestamp"]) ?? date
            update(.codex, account, state.session) { session in
                session.startedAt = min(session.startedAt, started)
                session.project = state.project
                session.branch = state.branch
            }
        case "turn_context":
            if let cwd = payload["cwd"] as? String, !cwd.isEmpty { state.project = (cwd as NSString).lastPathComponent }
            touch(.codex, account, owner, at: date)
        case "token_usage_record":
            guard let usage = payload["usage"] as? [String: Any] else { return }
            state.sawUsageRecords = true
            let response = payload["response_id"] as? String ?? ""
            let key = response.isEmpty ? "codex:\(state.session):\(date.timeIntervalSince1970)" : "codex:\(response)"
            record(key: key, Record(account: account, date: date, session: owner, tokens: codexTokens(usage)), provider: .codex)
        case "event_msg":
            switch payload["type"] as? String {
            case "token_count":
                // Eski günlükler yanıt kaydı yazmaz; birikimli toplamın artışı kullanılır.
                guard !state.sawUsageRecords, let info = payload["info"] as? [String: Any],
                      let total = info["total_token_usage"] as? [String: Any] else { return }
                let sum = int(total["total_tokens"])
                guard sum > state.codexLastTotal else { return }
                state.codexLastTotal = sum
                guard let last = info["last_token_usage"] as? [String: Any] else { return }
                record(key: "codex:\(state.session):total:\(sum)",
                       Record(account: account, date: date, session: owner, tokens: codexTokens(last)), provider: .codex)
            case "task_started":
                guard !state.codexSubagent else { return }
                begin(.codex, account, state: state, at: seconds(payload["started_at"]) ?? date)
            case "task_complete", "turn_aborted":
                guard !state.codexSubagent, !state.session.isEmpty else { return }
                end(.codex, account, state.session, at: seconds(payload["completed_at"]) ?? date)
            default:
                break
            }
        default:
            break
        }
    }

    /// Bir yan ajanın tokenları onu başlatan oturuma yazılır.
    private func owner(_ state: LogState) -> String {
        state.codexSubagent && !state.codexRoot.isEmpty ? state.codexRoot : state.session
    }

    /// Codex'te giriş sayısı önbellekten okunanı da içerir.
    private func codexTokens(_ usage: [String: Any]) -> AgentTokenCount {
        let input = int(usage["input_tokens"]), cached = int(usage["cached_input_tokens"])
        return AgentTokenCount(input: max(0, input - cached), cacheWrite: int(usage["cache_write_input_tokens"]),
                               cacheRead: cached, output: int(usage["output_tokens"]))
    }

    private func loadCodexTitles() {
        let codexHome = ProcessInfo.processInfo.environment["CODEX_HOME"].map { URL(fileURLWithPath: $0) }
            ?? home.appendingPathComponent(".codex")
        let url = codexHome.appendingPathComponent("session_index.jsonl")
        guard let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
              modified > codexTitlesModified, let data = try? Data(contentsOf: url) else { return }
        codexTitlesModified = modified
        for line in data.split(separator: 0x0A) {
            guard let json = object(Data(line)), let id = json["id"] as? String,
                  let name = json["thread_name"] as? String, !name.isEmpty else { continue }
            codexTitles[id] = name
        }
    }

    // MARK: Durum

    private func begin(_ provider: ProviderKind, _ account: String, state: LogState, at date: Date) {
        guard !state.session.isEmpty else { return }
        pending["\(account):\(state.session)"] = nil
        update(provider, account, state.session) { session in
            session.turnStartedAt = date
            session.turnOutput = 0
            session.lastActivity = max(session.lastActivity, date)
            session.startedAt = min(session.startedAt, date)
            if !state.project.isEmpty { session.project = state.project }
            if !state.branch.isEmpty { session.branch = state.branch }
        }
    }

    private func end(_ provider: ProviderKind, _ account: String, _ id: String, at date: Date) {
        guard !id.isEmpty else { return }
        pending["\(account):\(id)"] = nil
        update(provider, account, id) { session in
            session.turnStartedAt = nil
            session.turnEndedAt = date
            session.lastActivity = max(session.lastActivity, date)
        }
    }

    private func touch(_ provider: ProviderKind, _ account: String, _ id: String, at date: Date) {
        guard !id.isEmpty else { return }
        update(provider, account, id) { $0.lastActivity = max($0.lastActivity, date) }
    }

    private func update(_ provider: ProviderKind, _ account: String, _ id: String, _ change: (inout AgentSession) -> Void) {
        guard !id.isEmpty else { return }
        let key = "\(account):\(id)"
        var session = sessions[key] ?? AgentSession(provider: provider, account: account, sessionID: id, title: "",
                                                    project: "", branch: "", startedAt: .distantFuture,
                                                    lastActivity: .distantPast)
        change(&session)
        sessions[key] = session
    }

    /// Akış hâlinde yazılan yanıtlar aynı anahtarla birkaç kez görünür; en büyük okuma geçerlidir.
    private func record(key: String, _ record: Record, provider: ProviderKind) {
        let previous = records[key]
        if let previous, previous.tokens.all >= record.tokens.all { return }
        records[key] = record
        guard !record.session.isEmpty else { return }
        let added = record.tokens.output - (previous?.tokens.output ?? 0)
        update(provider, record.account, record.session) { session in
            session.startedAt = min(session.startedAt, record.date)
            session.lastActivity = max(session.lastActivity, record.date)
            if let start = session.turnStartedAt, record.date >= start { session.turnOutput += max(0, added) }
        }
    }

    private func prune(before cutoff: Date) {
        records = records.filter { $0.value.date >= cutoff }
        sessions = sessions.filter { $0.value.lastActivity >= cutoff }
        pending = pending.filter { sessions[$0.key] != nil && !$0.value.isEmpty }
    }

    private func snapshot(windowStarts: [String: Date], now: Date) -> AgentActivitySnapshot {
        let dayStart = Calendar.current.startOfDay(for: now)
        var accounts: [String: AgentAccountUsage] = [:]
        var sessionTokens: [String: AgentTokenCount] = [:]
        var todayTimes: [String: [Date]] = [:]
        var todayProjects: [String: [String: Int]] = [:]
        for record in records.values {
            var usage = accounts[record.account] ?? AgentAccountUsage()
            usage.week = usage.week + record.tokens
            let windowStart = windowStarts[record.account] ?? now.addingTimeInterval(-5 * 3600)
            if record.date >= windowStart { usage.window = usage.window + record.tokens }
            if record.date >= dayStart {
                usage.today = usage.today + record.tokens
                if !record.session.isEmpty { todayTimes["\(record.account):\(record.session)", default: []].append(record.date) }
            }
            accounts[record.account] = usage
            if !record.session.isEmpty {
                sessionTokens["\(record.account):\(record.session)", default: AgentTokenCount()] =
                    sessionTokens["\(record.account):\(record.session)", default: AgentTokenCount()] + record.tokens
            }
        }
        // Bugünkü aktif süre: aynı oturumdaki ardışık yanıtlar arasında beş
        // dakikadan kısa boşluklar çalışma sayılır.
        for (key, times) in todayTimes {
            let sorted = times.sorted()
            var active: TimeInterval = 0
            for (earlier, later) in zip(sorted, sorted.dropFirst()) {
                let gap = later.timeIntervalSince(earlier)
                if gap < 300 { active += gap }
            }
            guard let session = sessions[key] else { continue }
            accounts[session.account, default: AgentAccountUsage()].activeToday += active
            accounts[session.account, default: AgentAccountUsage()].sessionsToday += 1
            if !session.project.isEmpty {
                todayProjects[session.account, default: [:]][session.project, default: 0] += sessionTokens[key]?.fresh ?? 0
            }
        }
        var allProjects: [String: Int] = [:]
        for (account, projects) in todayProjects {
            accounts[account]?.topProjectToday = projects.max { $0.value < $1.value }?.key
            for (project, tokens) in projects { allProjects[project, default: 0] += tokens }
        }
        var list = sessions.values.map { session -> AgentSession in
            var session = session
            if session.title.isEmpty, session.provider == .codex, let title = codexTitles[session.sessionID] {
                session.title = title
            }
            session.tokens = sessionTokens[session.id] ?? AgentTokenCount()
            if session.startedAt == .distantFuture { session.startedAt = session.lastActivity }
            // Bekleyen araçlardan senden yanıt isteyen en önemlisi.
            let waiting = (pending[session.id] ?? [:]).values
            if let question = waiting.filter({ $0.kind == .question }).min(by: { $0.since < $1.since }) {
                session.attention = .question; session.attentionSince = question.since
            } else if let plan = waiting.filter({ $0.kind == .plan }).min(by: { $0.since < $1.since }) {
                session.attention = .plan; session.attentionSince = plan.since
            } else if let quick = waiting.filter({ $0.kind == .quick && now.timeIntervalSince($0.since) >= Self.permissionDelay })
                .min(by: { $0.since < $1.since }), session.lastActivity <= quick.since.addingTimeInterval(1) {
                session.attention = .permission; session.attentionSince = quick.since
            }
            if session.attention != nil, session.turnStartedAt == nil { session.turnStartedAt = session.attentionSince }
            return session
        }
        list.sort { lhs, rhs in
            if (lhs.attention != nil) != (rhs.attention != nil) { return lhs.attention != nil }
            let left = lhs.isWorking(at: now), right = rhs.isWorking(at: now)
            if left != right { return left }
            return lhs.lastActivity > rhs.lastActivity
        }
        return AgentActivitySnapshot(sessions: list, accounts: accounts,
                                     topProjectToday: allProjects.max { $0.value < $1.value }?.key, updatedAt: now)
    }

    // MARK: Yardımcılar

    private func object(_ line: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: line)) as? [String: Any]
    }

    private func sessionID(in line: Data) -> String? {
        stringValue(after: #""sessionId":""#, in: line)
    }

    private func timestamp(in line: Data) -> Date? {
        stringValue(after: #""timestamp":""#, in: line).flatMap { date($0) }
    }

    /// Satırdaki bütün `"tool_use_id":"…"` değerleri; satır çözümlenmeden bulunur.
    private func toolUseIDs(in line: Data) -> [String] {
        let marker = Data(#""tool_use_id":""#.utf8)
        var ids: [String] = []
        var searchStart = line.startIndex
        while let range = line.range(of: marker, in: searchStart..<line.endIndex) {
            guard let end = line[range.upperBound...].firstIndex(of: 0x22) else { break }
            if let id = String(data: line[range.upperBound..<end], encoding: .utf8) { ids.append(id) }
            searchStart = end
        }
        return ids
    }

    private func stringValue(after marker: String, in line: Data) -> String? {
        guard let range = line.range(of: Data(marker.utf8)) else { return nil }
        let start = range.upperBound
        guard let end = line[start...].firstIndex(of: 0x22) else { return nil }
        return String(data: line[start..<end], encoding: .utf8)
    }

    private static let iso: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    private static let isoPlain = ISO8601DateFormatter()

    private func date(_ value: Any?) -> Date? {
        guard let text = value as? String else { return nil }
        return Self.iso.date(from: text) ?? Self.isoPlain.date(from: text)
    }

    private func seconds(_ value: Any?) -> Date? {
        guard let number = value as? NSNumber, number.doubleValue > 0 else { return nil }
        let raw = number.doubleValue
        return Date(timeIntervalSince1970: raw > 100_000_000_000 ? raw / 1000 : raw)
    }

    private func int(_ value: Any?) -> Int {
        guard let number = value as? NSNumber, number.doubleValue.isFinite, number.doubleValue > 0 else { return 0 }
        return Int(min(number.doubleValue, 1e12))
    }
}

private extension Data {
    func contains(_ needle: String) -> Bool {
        range(of: Data(needle.utf8)) != nil
    }
}

/// Ajan günlüklerinin bulunduğu klasörleri macOS dosya olaylarıyla izler. Bir
/// ajan günlüğe bir şey yazınca (ör. sana soru sordu) yaklaşık bir saniye
/// içinde haber verir; zamanlayıcıyı beklemek gerekmez.
final class AgentLogWatcher {
    private var stream: FSEventStreamRef?
    private let onChange: () -> Void

    init(onChange: @escaping () -> Void) {
        self.onChange = onChange
    }

    deinit { stop() }

    func start() {
        stop()
        let home = FileManager.default.homeDirectoryForCurrentUser
        var paths = AgentActivity.claudeProfiles(home: home).map { profile in
            (profile.directory ?? home.appendingPathComponent(".claude")).appendingPathComponent("projects").path
        }
        let codexHome = ProcessInfo.processInfo.environment["CODEX_HOME"].map { URL(fileURLWithPath: $0) }
            ?? home.appendingPathComponent(".codex")
        paths.append(codexHome.appendingPathComponent("sessions").path)
        paths = paths.filter { FileManager.default.fileExists(atPath: $0) }
        guard !paths.isEmpty else { return }
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            Unmanaged<AgentLogWatcher>.fromOpaque(info).takeUnretainedValue().onChange()
        }
        guard let stream = FSEventStreamCreate(nil, callback, &context, paths as CFArray,
                                               FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 1.0,
                                               FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer))
        else { return }
        FSEventStreamSetDispatchQueue(stream, DispatchQueue.main)
        FSEventStreamStart(stream)
        self.stream = stream
    }

    func stop() {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }
}
