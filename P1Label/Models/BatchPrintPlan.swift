import Foundation

/// Uses one-based data rows, excluding the CSV header.
struct BatchPrintPlan: Equatable, Sendable {
    enum Scope: Equatable, Sendable {
        case all
        case rows(String)
    }

    enum SelectionError: LocalizedError {
        case empty
        case invalid
        case outOfBounds(Int)

        var errorDescription: String? {
            switch self {
            case .empty: "请输入行号，例如 2–5、8"
            case .invalid: "行号格式不正确；请使用 2–5、8 这样的格式"
            case let .outOfBounds(maximum): "请使用 1 到 \(maximum) 之间的行号"
            }
        }
    }

    let rows: IndexSet
    let totalRows: Int

    init(scope: Scope, totalRows: Int) throws {
        guard totalRows > 0 else { throw SelectionError.empty }
        self.totalRows = totalRows
        switch scope {
        case .all:
            rows = IndexSet(integersIn: 1...totalRows)
        case let .rows(input):
            let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw SelectionError.empty }
            guard text.utf8.count <= 8_192 else { throw SelectionError.invalid }
            let normalized = text.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? text
            var selection = IndexSet()
            for piece in normalized.split(omittingEmptySubsequences: false, whereSeparator: { ",、､".contains($0) }) {
                let limits = piece.split(omittingEmptySubsequences: false, whereSeparator: { "-–—".contains($0) })
                guard (1...2).contains(limits.count),
                      let first = Self.parseRow(limits[0]),
                      let last = Self.parseRow(limits[limits.count - 1]),
                      first <= last else { throw SelectionError.invalid }
                guard first >= 1, last <= totalRows else { throw SelectionError.outOfBounds(totalRows) }
                selection.insert(integersIn: first...last)
            }
            rows = selection
        }
    }

    private static func parseRow(_ text: Substring) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
        return Int(trimmed)
    }

    var summary: String {
        if rows.count == totalRows { return "全部 \(totalRows) 行" }
        guard let first = rows.first, let last = rows.last else { return "" }
        if first == last { return "第 \(first) 行" }
        if last - first + 1 == rows.count { return "第 \(first)–\(last) 行" }
        return "第 \(first)–\(last) 行中的 \(rows.count) 行"
    }
}
