import Foundation
import Testing
@testable import P1Label

struct CSVBatchPreviewTests {
    @MainActor
    @Test func importedRowsMatchBatchSubstitutionWithoutChangingTheDocument() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).csv")
        try Data("序号,姓名,备注\n99,小王,备注\n55,\"张,三\",{{姓名}}".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let model = AppModel()
        model.importCSV(from: url)
        await model.waitForDocumentOperation()
        let row = try #require(CSVPreviewRow(records: model.batchRecords, index: 1, serialStart: 10))
        let template = LabelLayer.text("{{序号}} {{姓名}} {{备注}} {{未知}}", x: 0, y: 0, fontSizeMM: 3)
        var hidden = template
        hidden.isHidden = true
        for kind in [LabelLayer.Kind.text, .barcode, .qrCode] {
            var layer = template
            layer.kind = kind
            #expect(row.content(for: [layer, hidden]).map(\.text) == ["11 张,三 {{姓名}} {{未知}}"])
            #expect(layer.text == template.text)
        }
        #expect(model.batchRecords[1]["序号"] == "55")
        model.clearBatchData()
        #expect(CSVPreviewRow(records: model.batchRecords, index: 1, serialStart: 10) == nil)
    }

    @Test func shorterReplacementClampsSelectionAndPreservesBlankValues() throws {
        let records = try CSVBatchParser.records(from: Data("姓名,备注\n小王,".utf8))
        let row = try #require(CSVPreviewRow(records: records, index: 25, serialStart: 0))
        #expect(row.index == 0)
        #expect(row.fields == ["序号": "0", "姓名": "小王", "备注": ""])
    }

    @Test func fieldCheckUsesOnlyVisiblePrintableLayersAndDistinguishesBlankFromMissing() {
        let visible = LabelLayer.text("{{编号}} / {{备注}} / {{编号}} / {{未闭合", x: 0, y: 0, fontSizeMM: 3)
        var hidden = LabelLayer.text("{{隐藏}}", x: 0, y: 0, fontSizeMM: 3)
        hidden.isHidden = true
        var shape = LabelLayer.text("{{图形}}", x: 0, y: 0, fontSizeMM: 3)
        shape.kind = .rectangle
        let fields = PrintJobBuilder.batchFieldNames(in: [visible, hidden, shape])
        #expect(Set(fields) == ["编号", "备注"])
        #expect(PrintJobBuilder.missingBatchFields(fields, in: ["备注": ""]) == ["编号"])
    }

    @MainActor
    @Test func batchWithMissingColumnDoesNotReachPrintConfirmation() async throws {
        let model = AppModel()
        model.addTextLayer()
        model.document.layers[0].text = "{{编号}}"
        model.batchRecords = [["编号": "0001"], ["ID": "0002"]]
        model.prepareBatchPrint()
        await model.waitForPrintPreparation()
        #expect(model.pendingPrint == nil)
        #expect(model.printStatus.contains("第 2 条批量记录缺少字段：编号"))

        model.printCopies = 1
        model.batchRecords = [["编号": "0001"], ["编号": "0002"]]
        model.prepareBatchPrint()
        await model.waitForPrintPreparation()
        #expect(model.pendingPrint?.name == "批量标签（2 张）")
    }
}
