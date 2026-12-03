import Foundation

/// Bir yanıtın token sayıları. `fresh` modelin yeni işlediği (giriş + önbelleğe
/// yazma + çıkış), `cached` önbellekten okunan kısımdır; önbellek okumaları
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

/// Bir ajan oturumu: Claude Code ya da Codex'te açılmış bir konuşma.
struct AgentSession: Identifiable, Equatable, Sendable {
    var id: String { "\(provider.rawValue):\(sessionID)" }
    var provider: ProviderKind
    var sessionID: String
    /// Ajanın kendi verdiği kısa başlık (Claude `ai-title`, Codex `thread_name`).
    var title: String
    var project: String
    var branch: String
    /// En son kullanılan model.
    var model: String
    var startedAt: Date
    var lastActivity: Date
    /// Açık bir görev varsa başladığı an.
    var turnStartedAt: Date?
    var tokens = AgentTokenCount()
    var tokensByModel: [String: AgentTokenCount] = [:]

    /// Görevi açık ve son on dakikada bir şey yazdıysa çalışıyordur. Uzun bir
    /// komut çalışırken günlüğe dakikalarca yazılmayabilir; on dakikadan uzun
    /// ses vermeyen açık görev ise yarıda kalmış sayılır.
    func isWorking(at now: Date) -> Bool {
        guard turnStartedAt != nil else { return false }
        return now.timeIntervalSince(lastActivity) < 10 * 60
    }
}

/// Model başına kullanım özeti.
struct AgentModelUsage: Identifiable, Equatable, Sendable {
    var id: String { "\(provider.rawValue):\(model)" }
    var provider: ProviderKind
    var model: String
    /// Sağlayıcının oturum penceresi (Claude/Codex için 5 saat) içinde.
    var window = AgentTokenCount()
    var today = AgentTokenCount()
    var week = AgentTokenCount()
    var lastUsed: Date = .distantPast
}

struct AgentActivitySnapshot: Equatable, Sendable {
    var sessions: [AgentSession] = []
    var models: [AgentModelUsage] = []
    var updatedAt: Date = .distantPast
}

/// Claude Code ve Codex'in yerel oturum günlüklerini okur. Yalnızca token
/// sayıları, model adları, zamanlar, klasör ve dal adları ile ajanların kendi
/// verdiği oturum başlıkları alınır; istemler, yanıtlar ve araç çıktıları hiç
/// çözümlenmez. Dosyalar yalnızca eklenen kısımlarıyla okunur, böylece her
/// tarama ucuzdur. Hiçbir şey ağa gönderilmez.
final class AgentActivity: @unchecked Sendable {
    static let shared = AgentActivity()

    /// Bundan eski kayıtlar tutulmaz.
    static let horizon: TimeInterval = 7 * 86_400
    /// Bundan uzun satırlar (ör. dev araç çıktıları) çözümlenmez.
    private static let maximumLine = 4 << 20

    private let queue = DispatchQueue(label: "hal.agent-activity", qos: .utility)
    private let lock = NSLock()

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
        var model = ""
        var codexSubagent = false
        var codexRoot = ""
        var codexHeaderRead = false
        var codexLastTotal = 0
        var sawUsageRecords = false
    }

    private struct Record {
        var provider: ProviderKind
        var date: Date
        var model: String
        var session: String
        var tokens: AgentTokenCount
    }

    private var cursors: [String: FileCursor] = [:]
    private var records: [String: Record] = [:]
    private var sessions: [String: AgentSession] = [:]
    private var codexTitles: [String: String] = [:]
    private var codexTitlesModified: Date = .distantPast
    private var running = false

    // MARK: Okuma

    /// Değişen günlükleri okuyup güncel özeti döndürür. Ana iş parçacığını bekletmez.
    func refresh(windowStarts: [ProviderKind: Date] = [:]) async -> AgentActivitySnapshot {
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
        for folder in [home.appendingPathComponent(".claude/projects"), home.appendingPathComponent(".config/claude/projects")] {
            for file in files(in: folder, suffix: ".jsonl", depth: 2, since: cutoff) {
                read(file, provider: .claude, now: now)
            }
        }
        let codexHome = ProcessInfo.processInfo.environment["CODEX_HOME"].map { URL(fileURLWithPath: $0) }
            ?? home.appendingPathComponent(".codex")
        for file in files(in: codexHome.appendingPathComponent("sessions"), suffix: ".jsonl", depth: 4, since: cutoff)
        where file.lastPathComponent.hasPrefix("rollout-") {
            read(file, provider: .codex, now: now)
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
    private func read(_ url: URL, provider: ProviderKind, now: Date) {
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
        var pending = Data()
        var consumed = cursor.offset
        while let chunk = try? handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            pending.append(chunk)
            var start = pending.startIndex
            while let newline = pending[start...].firstIndex(of: 0x0A) {
                let line = pending[start..<newline]
                if line.count <= Self.maximumLine {
                    switch provider {
                    case .claude: parseClaude(Data(line), state: &cursor.state, file: url, now: now)
                    case .codex: parseCodex(Data(line), state: &cursor.state, file: url, now: now)
                    default: break
                    }
                }
                consumed += UInt64(newline - start + 1)
                start = pending.index(after: newline)
            }
            pending = Data(pending[start...])
            // Sonu gelmemiş dev bir satır belleği şişirmesin; atlanır.
            if pending.count > Self.maximumLine {
                consumed += UInt64(pending.count)
                pending.removeAll()
            }
        }
        cursor.offset = consumed
        cursors[path] = cursor
    }

    // MARK: Claude

    private func parseClaude(_ line: Data, state: inout LogState, file: URL, now: Date) {
        if line.contains(#""type":"ai-title""#) {
            guard let json = object(line), let id = json["sessionId"] as? String,
                  let title = json["aiTitle"] as? String, !title.isEmpty else { return }
            update(.claude, id) { $0.title = title }
            return
        }
        let isAssistant = line.contains(#""type":"assistant""#)
        let isUser = !isAssistant && line.contains(#""type":"user""#)
        guard isAssistant || isUser else { return }
        // Yan ajanların (subagent) satırları görev açmaz ya da kapatmaz; tokenları sayılır.
        let sidechain = line.contains(#""isSidechain":true"#)

        if isUser {
            // Araç çıktıları büyük olabilir ve görevi yalnızca sürdürür; çözümlemeye gerek yok.
            if line.contains(#""tool_result""#) {
                if let id = sessionID(in: line) ?? state.session.nilIfEmpty {
                    touch(.claude, id, at: timestamp(in: line) ?? now, fallbackStart: nil)
                }
                return
            }
            guard !sidechain, let json = object(line), json["isMeta"] as? Bool != true else { return }
            adopt(json, into: &state)
            let date = date(json["timestamp"]) ?? now
            let text = messageText(json)
            // Kesinti ya da yerel komut çıktısı açık görevi kapatır.
            if text.hasPrefix("[Request interrupted by user") || text.hasPrefix("<local-command-std") {
                update(.claude, state.session) { $0.turnStartedAt = nil; $0.lastActivity = max($0.lastActivity, date) }
                return
            }
            if text.hasPrefix("<command-name>") { return }
            begin(.claude, state: state, at: date)
            return
        }

        guard let json = object(line), let message = json["message"] as? [String: Any] else { return }
        adopt(json, into: &state)
        let date = date(json["timestamp"]) ?? now
        let model = message["model"] as? String ?? ""
        if let usage = message["usage"] as? [String: Any], !model.isEmpty, !model.hasPrefix("<") {
            state.model = model
            let tokens = AgentTokenCount(
                input: int(usage["input_tokens"]), cacheWrite: int(usage["cache_creation_input_tokens"]),
                cacheRead: int(usage["cache_read_input_tokens"]), output: int(usage["output_tokens"]))
            let id = message["id"] as? String ?? ""
            let request = json["requestId"] as? String ?? ""
            let key = id.isEmpty && request.isEmpty ? "claude:\(state.session):\(date.timeIntervalSince1970)" : "claude:\(id):\(request)"
            record(key: key, Record(provider: .claude, date: date, model: model, session: state.session, tokens: tokens))
        }
        guard !state.session.isEmpty else { return }
        update(.claude, state.session) { session in
            session.lastActivity = max(session.lastActivity, date)
            if !model.isEmpty, !model.hasPrefix("<") { session.model = model }
        }
        guard !sidechain else { return }
        switch message["stop_reason"] as? String {
        case "end_turn", "stop_sequence", "max_tokens", "refusal":
            update(.claude, state.session) { $0.turnStartedAt = nil }
        case "tool_use":
            update(.claude, state.session) { if $0.turnStartedAt == nil { $0.turnStartedAt = date } }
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

    private func parseCodex(_ line: Data, state: inout LogState, file: URL, now: Date) {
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
            update(.codex, state.session) { session in
                session.startedAt = min(session.startedAt, started)
                session.project = state.project
                session.branch = state.branch
            }
        case "turn_context":
            if let model = payload["model"] as? String, !model.isEmpty { state.model = model }
            if let cwd = payload["cwd"] as? String, !cwd.isEmpty { state.project = (cwd as NSString).lastPathComponent }
            let owner = owner(state)
            guard !owner.isEmpty else { return }
            update(.codex, owner) { session in
                if !state.model.isEmpty { session.model = state.model }
                session.lastActivity = max(session.lastActivity, date)
            }
        case "token_usage_record":
            guard let usage = payload["usage"] as? [String: Any] else { return }
            state.sawUsageRecords = true
            let response = payload["response_id"] as? String ?? ""
            let key = response.isEmpty ? "codex:\(state.session):\(date.timeIntervalSince1970)" : "codex:\(response)"
            record(key: key, Record(provider: .codex, date: date, model: state.model, session: owner(state),
                                    tokens: codexTokens(usage)))
            touch(.codex, owner(state), at: date, fallbackStart: nil)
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
                       Record(provider: .codex, date: date, model: state.model, session: owner(state), tokens: codexTokens(last)))
                touch(.codex, owner(state), at: date, fallbackStart: nil)
            case "task_started":
                guard !state.codexSubagent else { return }
                let started = seconds(payload["started_at"]) ?? date
                begin(.codex, state: state, at: started)
            case "task_complete", "turn_aborted":
                guard !state.codexSubagent, !state.session.isEmpty else { return }
                let ended = seconds(payload["completed_at"]) ?? date
                update(.codex, state.session) { session in
                    session.turnStartedAt = nil
                    session.lastActivity = max(session.lastActivity, ended)
                }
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

    private func begin(_ provider: ProviderKind, state: LogState, at date: Date) {
        guard !state.session.isEmpty else { return }
        update(provider, state.session) { session in
            session.turnStartedAt = date
            session.lastActivity = max(session.lastActivity, date)
            session.startedAt = min(session.startedAt, date)
            if !state.project.isEmpty { session.project = state.project }
            if !state.branch.isEmpty { session.branch = state.branch }
            if !state.model.isEmpty { session.model = state.model }
        }
    }

    private func touch(_ provider: ProviderKind, _ id: String, at date: Date, fallbackStart: Date?) {
        guard !id.isEmpty else { return }
        update(provider, id) { $0.lastActivity = max($0.lastActivity, date) }
    }

    private func update(_ provider: ProviderKind, _ id: String, _ change: (inout AgentSession) -> Void) {
        guard !id.isEmpty else { return }
        let key = "\(provider.rawValue):\(id)"
        var session = sessions[key] ?? AgentSession(provider: provider, sessionID: id, title: "", project: "", branch: "",
                                                    model: "", startedAt: .distantFuture, lastActivity: .distantPast)
        change(&session)
        sessions[key] = session
    }

    /// Akış hâlinde yazılan yanıtlar aynı anahtarla birkaç kez görünür; en büyük okuma geçerlidir.
    private func record(key: String, _ record: Record) {
        if let existing = records[key], existing.tokens.all >= record.tokens.all { return }
        records[key] = record
        guard !record.session.isEmpty else { return }
        update(record.provider, record.session) { session in
            session.startedAt = min(session.startedAt, record.date)
            session.lastActivity = max(session.lastActivity, record.date)
        }
    }

    private func prune(before cutoff: Date) {
        records = records.filter { $0.value.date >= cutoff }
        sessions = sessions.filter { $0.value.lastActivity >= cutoff }
    }

    private func snapshot(windowStarts: [ProviderKind: Date], now: Date) -> AgentActivitySnapshot {
        let dayStart = Calendar.current.startOfDay(for: now)
        var models: [String: AgentModelUsage] = [:]
        var sessionTokens: [String: (AgentTokenCount, [String: AgentTokenCount])] = [:]
        for record in records.values {
            let key = "\(record.provider.rawValue):\(record.model)"
            var usage = models[key] ?? AgentModelUsage(provider: record.provider, model: record.model)
            usage.week = usage.week + record.tokens
            if record.date >= dayStart { usage.today = usage.today + record.tokens }
            let windowStart = windowStarts[record.provider] ?? now.addingTimeInterval(-5 * 3600)
            if record.date >= windowStart { usage.window = usage.window + record.tokens }
            usage.lastUsed = max(usage.lastUsed, record.date)
            models[key] = usage
            if !record.session.isEmpty {
                let sessionKey = "\(record.provider.rawValue):\(record.session)"
                var entry = sessionTokens[sessionKey] ?? (AgentTokenCount(), [:])
                entry.0 = entry.0 + record.tokens
                entry.1[record.model, default: AgentTokenCount()] = entry.1[record.model, default: AgentTokenCount()] + record.tokens
                sessionTokens[sessionKey] = entry
            }
        }
        var list = sessions.values.map { session -> AgentSession in
            var session = session
            if session.title.isEmpty, session.provider == .codex, let title = codexTitles[session.sessionID] {
                session.title = title
            }
            if let entry = sessionTokens[session.id] {
                session.tokens = entry.0
                session.tokensByModel = entry.1
            }
            if session.startedAt == .distantFuture { session.startedAt = session.lastActivity }
            return session
        }
        list.sort { lhs, rhs in
            let left = lhs.isWorking(at: now), right = rhs.isWorking(at: now)
            if left != right { return left }
            return lhs.lastActivity > rhs.lastActivity
        }
        return AgentActivitySnapshot(
            sessions: list,
            models: models.values.filter { $0.week.fresh > 0 }.sorted { $0.lastUsed > $1.lastUsed },
            updatedAt: now)
    }

    // MARK: Yardımcılar

    private func object(_ line: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: line)) as? [String: Any]
    }

    private func sessionID(in line: Data) -> String? {
        guard let range = line.range(of: Data(#""sessionId":""#.utf8)) else { return nil }
        let start = range.upperBound
        guard let end = line[start...].firstIndex(of: 0x22) else { return nil }
        return String(data: line[start..<end], encoding: .utf8)
    }

    private func timestamp(in line: Data) -> Date? {
        guard let range = line.range(of: Data(#""timestamp":""#.utf8)) else { return nil }
        let start = range.upperBound
        guard let end = line[start...].firstIndex(of: 0x22),
              let text = String(data: line[start..<end], encoding: .utf8) else { return nil }
        return date(text)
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
