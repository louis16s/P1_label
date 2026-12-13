import Foundation
import Testing
@testable import P1Label

struct BatchRasterReuseTests {
    @Test func fixedBatchesEmitTheSameFramedBytesAsRowByRowRendering() async throws {
        let (fixed, variable, records) = fixtures(rowCount: 3)
        #expect(PrintJobBuilder.batchFieldNames(in: fixed.layers).isEmpty)
        #expect(PrintJobBuilder.batchFieldNames(in: variable.layers) == ["产品"])
        let fixedBytes = try await PrintJobBuilder.batchData(document: fixed, records: records, settings: settings)
        let rowBytes = try await PrintJobBuilder.batchData(document: variable, records: records, settings: settings)
        let one = try await PrintJobBuilder.batchData(document: fixed, records: [records[0]], settings: settings)
        #expect(!one.isEmpty)
        #expect(fixedBytes == rowBytes)
        #expect(fixedBytes == one + one + one)
    }

    @Test func benchmarkIdenticalRows() async throws {
        guard ProcessInfo.processInfo.environment["P1_BENCH_FIXED_BATCH"] == "1" else { return }
        let (fixed, variable, records) = fixtures(rowCount: 120)
        let clock = ContinuousClock()
        func measure(_ document: LabelDocument) async throws -> (Duration, Data) {
            let start = clock.now
            let output = try await PrintJobBuilder.batchData(document: document, records: records, settings: settings)
            return (start.duration(to: clock.now), output)
        }
        _ = try await measure(variable)
        _ = try await measure(fixed)
        var unshared: [Duration] = []
        var shared: [Duration] = []
        for _ in 0..<3 {
            let before = try await measure(variable)
            let after = try await measure(fixed)
            #expect(before.1 == after.1)
            unshared.append(before.0)
            shared.append(after.0)
        }
        print("BATCH-RASTER 120 rows by 2 copies: row-by-row \(unshared.sorted()[1]), reused \(shared.sorted()[1])")
    }

    private func fixtures(rowCount: Int) -> (LabelDocument, LabelDocument, [[String: String]]) {
        var fixed = DocumentTemplate.price.makeDocument()
        fixed.layers[0].autoFitsText = true
        var hidden = LabelLayer.text("{{不参与打印}}", x: 5, y: 5, fontSizeMM: 3)
        hidden.isHidden = true
        fixed.layers.append(hidden)
        var variable = fixed
        variable.layers[0].text = "{{产品}}"
        let records = (1...rowCount).map { ["产品": fixed.layers[0].text, "序号": String($0)] }
        return (fixed, variable, records)
    }

    private var settings: PrintJobSettings {
        PrintJobSettings(horizontalOffsetMM: 0.25, verticalOffsetMM: -0.125, copies: 2, inverted: true,
                         paperMode: .gap, gapLengthMM: 2, darkness: 8, speed: 2)
    }
}
