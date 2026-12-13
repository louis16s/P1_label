import Foundation
import Observation
import Synchronization

// The first write can fail after delivering bytes. Neither transport can
// prove how many labels came out, even if a write reports no progress.
final class PrintWriteAttempt: Sendable {
    private let started = Mutex(false)
    var mayHaveSentData: Bool { started.withLock { $0 } }
    func willWrite() { started.withLock { $0 = true } }
}

struct PrintHistoryEntry: Identifiable, Codable, Equatable, Sendable {
    enum Status: String, Codable, Sendable {
        case sending
        case succeeded
        case failed
        case cancelled

        var displayName: String {
            switch self {
            case .sending: "正在发送"
            case .succeeded: "已发送"
            case .failed: "失败"
            case .cancelled: "已取消"
            }
        }
    }

    let id: UUID
    let name: String
    let createdAt: Date
    let connection: String
    let byteCount: Int
    var status: Status
    var detail: String?
}

@MainActor
@Observable
final class PrintHistoryStore {
    private static let checkOutput = "可能已出纸，请核对后只补打缺少的标签"
    private static let maximumEntryCount = 50
    private static let maximumRetryPayloadBytes = 32 * 1_024 * 1_024
    private static let defaultPersistenceKey = "printHistoryMetadata.v1"

    private(set) var entries: [PrintHistoryEntry]
    var hasActiveJobs: Bool { entries.contains { $0.status == .sending } }
    @ObservationIgnored private let preferences: UserDefaults
    @ObservationIgnored private let persistenceKey: String
    @ObservationIgnored private var retryPayloads: [UUID: PendingPrint] = [:]
    @ObservationIgnored private var retryOrder: [UUID] = []
    @ObservationIgnored private var retainedPayloadBytes = 0

    init(
        preferences: UserDefaults = .standard,
        persistenceKey: String = PrintHistoryStore.defaultPersistenceKey
    ) {
        self.preferences = preferences
        self.persistenceKey = persistenceKey
        if let data = preferences.data(forKey: persistenceKey),
           let decoded = try? JSONDecoder().decode([PrintHistoryEntry].self, from: data) {
            entries = Array(decoded.prefix(Self.maximumEntryCount)).map { entry in
                var restored = entry
                restored = Self.limited(restored)
                if restored.status == .sending {
                    restored.status = .cancelled
                    restored.detail = "\(Self.checkOutput)；上次退出时发送未完成"
                }
                return restored
            }
        } else {
            entries = []
        }
        persist()
    }

    @discardableResult
    func begin(_ job: PendingPrint, connection: String) -> UUID {
        let id = UUID()
        entries.insert(
            PrintHistoryEntry(
                id: id,
                name: Self.limited(job.name, maximumCharacters: 200),
                createdAt: Date(),
                connection: Self.limited(connection, maximumCharacters: 100),
                byteCount: job.data.count,
                status: .sending,
                detail: nil
            ),
            at: 0
        )
        retain(job, for: id)
        trimEntries()
        persist()
        return id
    }

    func markSucceeded(_ id: UUID) {
        update(id, status: .succeeded, detail: nil)
    }

    func markFailed(_ id: UUID, message: String) {
        update(id, status: .failed, detail: PrinterStatusText.normalize(message))
    }

    func markCancelled(_ id: UUID, detail: String? = nil) {
        update(id, status: .cancelled, detail: detail)
    }

    func finishInterrupted(
        _ id: UUID, attempt: PrintWriteAttempt, cancelled: Bool, reason: String
    ) -> (message: String, restorePending: Bool) {
        let uncertain = attempt.mayHaveSentData
        let cause = cancelled ? "用户取消了任务" : PrinterStatusText.normalize(reason)
        let detail = uncertain ? "\(Self.checkOutput)；\(cause)" : "未发送：\(cause)"
        update(id, status: cancelled ? .cancelled : .failed, detail: detail, releasePayload: uncertain)
        return (detail, !uncertain && !cancelled)
    }

    private func releaseRetryPayload(_ id: UUID) {
        retryOrder.removeAll { $0 == id }
        if let removed = retryPayloads.removeValue(forKey: id) {
            retainedPayloadBytes -= removed.data.count
        }
    }

    func canRetry(_ id: UUID) -> Bool {
        retryPayloads[id] != nil && entries.contains { $0.id == id && $0.status != .sending }
    }

    func retryJob(_ id: UUID) -> PendingPrint? {
        canRetry(id) ? retryPayloads[id] : nil
    }

    func clear() {
        guard !hasActiveJobs else { return }
        entries.removeAll()
        retryPayloads.removeAll()
        retryOrder.removeAll()
        retainedPayloadBytes = 0
        persist()
    }

    private func update(
        _ id: UUID, status: PrintHistoryEntry.Status, detail: String?, releasePayload: Bool = false
    ) {
        guard let index = entries.firstIndex(where: { $0.id == id && $0.status == .sending }) else { return }
        if releasePayload { releaseRetryPayload(id) }
        entries[index].status = status
        entries[index].detail = detail.map { Self.limited($0, maximumCharacters: 500) }
        persist()
    }

    private func retain(_ job: PendingPrint, for id: UUID) {
        guard job.data.count <= Self.maximumRetryPayloadBytes else { return }
        while retainedPayloadBytes + job.data.count > Self.maximumRetryPayloadBytes,
              let oldest = retryOrder.first {
            releaseRetryPayload(oldest)
        }
        retryPayloads[id] = job
        retryOrder.append(id)
        retainedPayloadBytes += job.data.count
    }

    private func trimEntries() {
        guard entries.count > Self.maximumEntryCount else { return }
        let removedIDs = Set(entries.dropFirst(Self.maximumEntryCount).map(\.id))
        entries.removeLast(entries.count - Self.maximumEntryCount)
        for id in removedIDs { releaseRetryPayload(id) }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        preferences.set(data, forKey: persistenceKey)
    }

    private static func limited(_ entry: PrintHistoryEntry) -> PrintHistoryEntry {
        PrintHistoryEntry(
            id: entry.id,
            name: limited(entry.name, maximumCharacters: 200),
            createdAt: entry.createdAt,
            connection: limited(entry.connection, maximumCharacters: 100),
            byteCount: max(0, entry.byteCount),
            status: entry.status,
            detail: entry.detail.map { limited($0, maximumCharacters: 500) }
        )
    }

    private static func limited(_ value: String, maximumCharacters: Int) -> String {
        guard value.count > maximumCharacters else { return value }
        return String(value.prefix(maximumCharacters - 1)) + "…"
    }
}
