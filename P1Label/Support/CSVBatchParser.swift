import Foundation

enum CSVBatchParser {
    static func records(from data: Data) throws -> [[String: String]] {
        guard var text = String(data: data, encoding: .utf8) else {
            throw CSVError.invalidEncoding
        }
        if text.first == "\u{FEFF}" { text.removeFirst() }
        let rows = try parseRows(text)
        guard let headerRow = rows.first else {
            throw CSVError.missingHeader
        }
        let headers = headerRow.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard headers.allSatisfy({ !$0.isEmpty }) else { throw CSVError.missingHeader }
        var seenHeaders = Set<String>()
        for header in headers where !seenHeaders.insert(header).inserted {
            throw CSVError.duplicateHeader(header)
        }
        let dataRows = rows.dropFirst().filter { row in
            row.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        }
        guard !dataRows.isEmpty else { throw CSVError.missingRecords }
        return dataRows.enumerated().map { index, row in
            var record: [String: String] = ["序号": String(index + 1)]
            for (column, key) in headers.enumerated() {
                record[key] = column < row.count ? row[column] : ""
            }
            return record
        }
    }

    private static func parseRows(_ text: String) throws -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        var index = text.startIndex

        while index < text.endIndex {
            let character = text[index]
            if character == "\"" {
                let next = text.index(after: index)
                if quoted, next < text.endIndex, text[next] == "\"" {
                    field.append("\"")
                    index = next
                } else {
                    quoted.toggle()
                }
            } else if character == ",", !quoted {
                row.append(field)
                field = ""
            } else if character.isNewline, !quoted {
                row.append(field)
                rows.append(row)
                row = []
                field = ""
            } else {
                field.append(character)
            }
            index = text.index(after: index)
        }
        guard !quoted else {
            throw CSVError.malformedQuotes
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field.trimmingCharacters(in: CharacterSet(charactersIn: "\r")))
            rows.append(row)
        }
        return rows
    }

    enum CSVError: LocalizedError {
        case invalidEncoding
        case missingHeader
        case duplicateHeader(String)
        case missingRecords
        case malformedQuotes

        var errorDescription: String? {
            switch self {
            case .invalidEncoding: "CSV 必须使用 UTF-8 编码"
            case .missingHeader: "CSV 第一行的每一列都需要字段名"
            case let .duplicateHeader(name): "CSV 字段名“\(name)”重复，请为每列使用不同的名称"
            case .missingRecords: "CSV 只有表头，请添加至少一行标签数据"
            case .malformedQuotes: "CSV 包含未闭合的引号，请检查导出文件"
            }
        }
    }
}
