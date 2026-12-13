import Foundation
import OSLog

enum PrintJobBuilderError: LocalizedError {
    case jobTooLarge
    case missingBatchFields(row: Int, keys: [String])

    var errorDescription: String? {
        switch self {
        case .jobTooLarge:
            "批量打印任务过大，请减少记录数量或打印份数后重试"
        case let .missingBatchFields(row, keys):
            "第 \(row) 条批量记录缺少字段：\(keys.joined(separator: "、"))；请核对模板和 CSV 列名"
        }
    }
}

struct PrintJobSettings: Sendable {
    let horizontalOffsetMM: Double
    let verticalOffsetMM: Double
    let copies: Int
    let inverted: Bool
    let paperMode: P1PaperMode
    let gapLengthMM: Int
    let darkness: Int
    let speed: Int

    func withCopies(_ copies: Int) -> PrintJobSettings {
        PrintJobSettings(
            horizontalOffsetMM: horizontalOffsetMM,
            verticalOffsetMM: verticalOffsetMM,
            copies: copies,
            inverted: inverted,
            paperMode: paperMode,
            gapLengthMM: gapLengthMM,
            darkness: darkness,
            speed: speed
        )
    }
}

enum PrintJobBuilder {
    nonisolated static let maximumJobBytes = 256 * 1_024 * 1_024

    private static let logger = Logger(
        subsystem: "com.louis.p1label",
        category: "PrintPreparation"
    )

    static func documentData(
        document: LabelDocument,
        settings: PrintJobSettings
    ) async throws -> Data {
        let worker = Task.detached(priority: .userInitiated) {
            let clock = ContinuousClock()
            let start = clock.now
            let raster = try LabelRasterizer.raster(
                document: document,
                horizontalOffsetMM: settings.horizontalOffsetMM,
                verticalOffsetMM: settings.verticalOffsetMM
            )
            try Task.checkCancellation()
            let data = repeatedPrintData(for: raster, settings: settings)
            guard !data.isEmpty else { throw PrintJobBuilderError.jobTooLarge }
            let duration = start.duration(to: clock.now)
            logger.info(
                "Prepared document job: \(data.count, privacy: .public) bytes in \(String(describing: duration), privacy: .public)"
            )
            return data
        }
        return try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: {
            worker.cancel()
        }
    }

    static func batchData(
        document: LabelDocument,
        records: [[String: String]],
        settings: PrintJobSettings,
        sourceRows: [Int]? = nil
    ) async throws -> Data {
        let worker = Task.detached(priority: .userInitiated) {
            let clock = ContinuousClock()
            let start = clock.now
            var result = Data()
            if P1PrintGeometry.supports(document.paper) {
                let rowBytes = P1Protocol.printWidthBytes + P1Protocol.rowHeaderBytes
                let copies = min(99, max(1, settings.copies))
                _ = try estimatedBatchSize(
                    recordBytes: document.paper.pixelHeight * rowBytes * copies,
                    recordCount: records.count
                )
            }
            let requiredFields = batchFieldNames(in: document.layers)
            if !requiredFields.isEmpty {
                for (recordIndex, record) in records.enumerated() {
                    try Task.checkCancellation()
                    let missing = missingBatchFields(requiredFields, in: record)
                    if !missing.isEmpty {
                        let sourceRow = sourceRows.flatMap { $0.count == records.count ? $0[recordIndex] : nil }
                        throw PrintJobBuilderError.missingBatchFields(row: sourceRow ?? (recordIndex + 1), keys: missing)
                    }
                }
            }
            // When no visible printable field depends on a row, every
            // record emits the same framed packet. Reuse it without merging
            // jobs or skipping cancellation/size checks.
            let invariantData = if requiredFields.isEmpty, let firstRecord = records.first {
                try batchRecordData(document: document, record: firstRecord, settings: settings)
            } else {
                nil as Data?
            }
            for (recordIndex, record) in records.enumerated() {
                try Task.checkCancellation()
                let recordData = try invariantData ?? batchRecordData(
                    document: document, record: record, settings: settings
                )
                if recordIndex == 0 {
                    result.reserveCapacity(try estimatedBatchSize(
                        recordBytes: recordData.count, recordCount: records.count
                    ))
                }
                result.append(recordData)
            }
            let duration = start.duration(to: clock.now)
            logger.info(
                "Prepared batch job: \(records.count, privacy: .public) labels, \(result.count, privacy: .public) bytes in \(String(describing: duration), privacy: .public)"
            )
            return result
        }
        return try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: {
            worker.cancel()
        }
    }

    private static func batchRecordData(
        document: LabelDocument,
        record: [String: String],
        settings: PrintJobSettings
    ) throws -> Data {
        try Task.checkCancellation()
        var renderedDocument = document
        for index in renderedDocument.layers.indices {
            renderedDocument.layers[index].text = substituteFields(
                in: document.layers[index].text, record: record
            )
            renderedDocument.layers[index].fitTextToPaper(document.paper)
        }
        let raster = try LabelRasterizer.raster(
            document: renderedDocument,
            horizontalOffsetMM: settings.horizontalOffsetMM,
            verticalOffsetMM: settings.verticalOffsetMM
        )
        let data = repeatedPrintData(for: raster, settings: settings)
        guard !data.isEmpty else { throw PrintJobBuilderError.jobTooLarge }
        return data
    }

    static func batchFieldNames(in layers: [LabelLayer]) -> [String] {
        var keys = Set<String>()
        for layer in layers where !layer.isHidden {
            switch layer.kind {
            case .text, .barcode, .qrCode:
                forEachTemplatePart(in: layer.text) { _, key in
                    if let key { keys.insert(key) }
                }
            case .image, .rectangle, .ellipse, .line:
                break
            }
        }
        return keys.sorted()
    }

    static func missingBatchFields(_ required: [String], in record: [String: String]) -> [String] {
        required.filter { record[$0] == nil }
    }

    static func substituteFields(in template: String, record: [String: String]) -> String {
        var result = ""
        forEachTemplatePart(in: template) { part, key in
            if let key, let value = record[key] {
                result += value
            } else {
                result += part
            }
        }
        return result
    }

    private static func forEachTemplatePart(
        in template: String,
        _ visit: (Substring, String?) -> Void
    ) {
        var remaining = template[...]
        while let opening = remaining.range(of: "{{"),
              let closing = remaining[opening.upperBound...].range(of: "}}") {
            visit(remaining[..<opening.lowerBound], nil)
            let key = String(remaining[opening.upperBound..<closing.lowerBound])
            visit(remaining[opening.lowerBound..<closing.upperBound], key)
            remaining = remaining[closing.upperBound...]
        }
        visit(remaining, nil)
    }

    static func printableRaster(_ raster: P1Raster, inverted: Bool) -> P1Raster {
        inverted ? raster.inverted() : raster
    }

    static func repeatedPrintData(
        for raster: P1Raster,
        settings: PrintJobSettings
    ) -> Data {
        let printableRaster = printableRaster(raster, inverted: settings.inverted)
        let oneJob = P1Protocol.printJob(
            raster: printableRaster,
            paperMode: settings.paperMode,
            gapLengthMM: settings.gapLengthMM,
            darkness: settings.darkness,
            speed: settings.speed
        )
        let copies = min(99, max(1, settings.copies))
        guard oneJob.count <= maximumJobBytes / copies else { return Data() }
        var result = Data()
        result.reserveCapacity(oneJob.count * copies)
        for _ in 0..<copies {
            result.append(oneJob)
        }
        return result
    }

    static func estimatedBatchSize(
        recordBytes: Int,
        recordCount: Int
    ) throws -> Int {
        let size = max(0, recordBytes).multipliedReportingOverflow(
            by: max(0, recordCount)
        )
        guard !size.overflow, size.partialValue <= maximumJobBytes else {
            throw PrintJobBuilderError.jobTooLarge
        }
        return size.partialValue
    }
}
